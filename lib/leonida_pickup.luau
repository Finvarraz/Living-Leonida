--!strict
-- Living Leonida: picking someone up.
--
-- A chat's [pickup] line (leonida_texts) has them wait for you: at one of the saved
-- spots nearest to you but not too near, or beside a road when none is in reach. It's
-- marked on your map with a route. They're put there as you get close, and join you
-- when you pull up or walk up. One person at a time. It carries on after a restart.

local L = require("leonida_core")

local Cash = require("cash")
local GameUI = require("game_ui")
local NpcDirector = require("npc_director")
local VehicleHelpers = require("vehicle_helpers")
local ViseHelpers = require("vise_helpers")
local WorldNav = require("world_nav")

local call, exists, is_dead, log, now_s = L.call, L.exists, L.is_dead, L.log, L.now_s

type Live = L.Live

local Pickup: any = {
    NEAR_M = 250, FAR_M = 1600, -- how far from you a spot may be
    PICK_FROM = 4, -- one of this many nearest
    MODEL_M = 450, SPAWN_M = 150, DROP_M = 230, -- load them, put them there, take them out again
    WAIT_S = 900, -- how long they wait for you
    CAR_M = 18, FOOT_M = 5, STILL = 1.5, -- close enough to come along, and a stopped car (m/s)
    STEP_S = 0.2,
    ACTS = { "stand_smoke", "stand_cellphone", "stand_armscrossed", "stand_wait", "stand_generic" },
    STYLE = 0x811F9939, -- BLIP_STYLE_BUDDY, as on followers
    active = nil,
    saved = {} :: { any }, -- the spots saved in game
    shipped = {} :: { any },
    last = nil :: any, -- the last one used
    step_at = 0.0,
}
L.Pickup = Pickup

local function dist(ax: number, ay: number, bx: number, by: number): number
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

local function keep(key: string, value: any)
    local ok, err = pcall(vise.storage.set, key, value)
    if not ok then
        log("pickup: could not save " .. key .. ": " .. tostring(err))
    end
end

-- Spots ------------------------------------------------------------------------------------

local function good(s: any): boolean
    return type(s) == "table" and type(s.x) == "number" and type(s.y) == "number"
        and type(s.z) == "number" and type(s.h) == "number"
end

function Pickup.keep_spots()
    keep("pickup.places", Pickup.saved)
end

-- One of the nearest spots that isn't too near (not the last one again, if there's a choice).
function Pickup.spot(x: number, y: number): any
    local near = {} :: { any }
    for _, list in { Pickup.saved, Pickup.shipped } do
        for _, s in list do
            local d = dist(x, y, s.x, s.y)
            if d >= Pickup.NEAR_M and d <= Pickup.FAR_M then
                table.insert(near, { s = s, d = d })
            end
        end
    end
    table.sort(near, function(a: any, b: any)
        return a.d < b.d
    end)
    while #near > Pickup.PICK_FROM do
        table.remove(near)
    end
    if #near > 1 then
        for i, n in near do
            if n.s == Pickup.last then
                table.remove(near, i)
                break
            end
        end
    end
    return if #near > 0 then near[math.random(#near)].s else nil
end

-- Starting and ending ------------------------------------------------------------------------

local function store(p: any)
    keep("pickup.now", if p == nil then false else { id = p.l.m.id, x = p.x, y = p.y, z = p.z, h = p.h,
        saved = p.saved, started = p.started })
end

local function mark(p: any)
    local id, why = GameUI.blip({ coords = { p.x, p.y, p.z }, style = Pickup.STYLE, text = p.l.m.name })
    p.blip = id
    if id == nil then
        log("pickup: no map marker: " .. tostring(why))
    end
    pcall(WorldNav.set_waypoint, p.x, p.y, p.z)
end

-- Takes the marks off. A destination you've set yourself since stays.
local function close(p: any)
    Pickup.active = nil
    store(nil)
    if p.blip ~= nil then
        pcall(GameUI.remove_blip, p.blip)
        p.blip = nil
    end
    local ok, to = pcall(GameUI.map.destination.get)
    if ok and to ~= nil and dist(to.x, to.y, p.x, p.y) < 60 then
        pcall(WorldNav.clear_waypoint)
    end
end

local function begin(l: Live, at: any, started: number)
    local p = { l = l, x = at.x, y = at.y, z = at.z, h = at.h or 0, saved = at.saved, started = started,
        phase = "travel", spawn_at = 0.0, fails = 0, act_at = 0.0, blip = nil, marked = false }
    Pickup.active = p
    L.set_phase(l, "waiting")
    store(p)
end

-- Has them wait for you somewhere. False when it can't be done now.
function Pickup.start(l: Live): boolean
    local me = L.player_ped()
    local here = if me ~= nil then L.pos_of(me) else nil
    local why = nil :: string?
    if me == nil or here == nil or is_dead(me) then
        why = "no player"
    elseif Pickup.active ~= nil then
        why = "someone is waiting already"
    elseif l.phase ~= "home" then
        why = "they're " .. l.phase
    elseif L.on_mission() or L.Jobs.active ~= nil then
        why = "you're busy"
    elseif l.ped ~= nil and exists(l.ped) and L.on_screen(l.ped) then
        why = "you're looking at them"
    else
        local fee = L.recruit_fee(l)
        local bank = if fee > 0 and Cash.available() then Cash.balance("bank") else nil
        if bank ~= nil and bank < fee then
            why = "not enough in the bank"
        end
    end
    local at: any = nil
    if why == nil and here ~= nil then
        local s = Pickup.spot(here.x, here.y)
        if s ~= nil then
            at = { x = s.x, y = s.y, z = s.z, h = s.h, saved = true }
            Pickup.last = s
        else
            local r = L.Jobs.plan()
            at = if r ~= nil then { x = r.x, y = r.y, z = r.z, saved = false } else nil
        end
        why = if at == nil then "nowhere to wait" else nil
    end
    if why ~= nil or here == nil then
        log(string.format("pickup: not %s: %s", l.m.id, why or "?"))
        return false
    end
    if l.ped ~= nil then
        L.despawn(l)
    end
    begin(l, at, now_s())
    log(string.format("pickup: %s at %s (%.0f, %.0f), %.0f m from you", l.m.id, if at.saved then "a saved spot" else "a roadside", at.x, at.y,
        dist(at.x, at.y, here.x, here.y)))
    return true
end

-- Off home without you, with a text saying so.
function Pickup.cancel(why: string, text: string?)
    local p = Pickup.active
    if p == nil then
        return
    end
    close(p)
    local l = p.l
    if l.ped ~= nil and exists(l.ped) then
        L.send_off(l, why)
    else
        l.ped = nil
        L.set_phase(l, "home")
    end
    if text ~= nil then
        L.Secure.say(l.m.id, text, nil, 1.5)
    end
    log("pickup: " .. l.m.id .. " off: " .. why)
end

-- You're calling them over instead: back to where a call starts from.
function Pickup.called(l: Live)
    local p = Pickup.active
    if p ~= nil and p.l == l then
        close(p)
    end
    local me = L.player_ped()
    local here = if me ~= nil then L.pos_of(me) else nil
    local at = if l.ped ~= nil and exists(l.ped) then L.pos_of(l.ped) else nil
    if l.ped ~= nil and (here == nil or at == nil or (L.distance(here, at) > 40 and not L.on_screen(l.ped))) then
        L.despawn(l)
    end
    L.set_phase(l, "home")
    log("pickup: " .. l.m.id .. " called over instead")
end

local function collect(p: any)
    local l = p.l
    if not L.pay_fee(l) then
        Pickup.cancel("couldn't pay") -- the notice says why
        return
    end
    close(p)
    l.phase = "home" -- where joining you starts from
    if L.take_resident(l) then
        L.add_bond(l, L.BOND_CALL, "picked up")
        log("pickup: " .. l.m.id .. " picked up")
    else
        L.refund_fee(l)
        L.despawn(l)
        L.refresh_page()
    end
end

-- Being there --------------------------------------------------------------------------------

local function ground(x: number, y: number, z: number): number?
    local out, norm = buffer.create(8), buffer.create(16)
    local ok, hit = call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", x, y, z + 1.5, out, norm)
    return if ok and hit == true then buffer.readf32(out, 0) else nil
end

local function place(p: any, now: number, d: number)
    local l = p.l
    local x, y, z, h = p.x, p.y, p.z, p.h
    if p.saved then
        -- Only once the ground there is loaded, or they'd fall through it.
        local g = ground(x, y, z)
        if (g == nil or math.abs(g - z) > 1.2) and d > 25 then
            p.spawn_at = now + 0.5
            return
        end
    else
        x, y, z = L.Jobs.kerb(p.x, p.y, p.z)
        h = math.atan2(p.x - x, y - p.y) + math.pi -- facing the road
        h = if dist(x, y, p.x, p.y) < 0.5 then math.random() * math.pi * 2 else h
    end
    p.phase = "placing"
    L.director:spawn_async({
        model = l.m.model, x = x, y = y, z = z, heading = h, snap_ground = not p.saved, mission_entity = true,
        block_non_temp_events = true, behavior = "none", tag = l.m.id, timeout_ms = 15000,
    }, function(ped: string?, err: string?)
        if Pickup.active ~= p or l.phase ~= "waiting" then
            if ped ~= nil then
                L.director:delete(ped)
            end
            return
        end
        if ped == nil then
            p.phase, p.spawn_at, p.fails = "travel", vise.time.clock() + 2, p.fails + 1
            log(string.format("pickup: %s not placed (%s)", l.m.id, tostring(err)))
            if p.fails >= 4 then
                Pickup.cancel("couldn't be placed", "Something came up. Call me when you're free.")
            end
            return
        end
        l.ped = ped
        p.phase, p.fails, p.act_at = "waiting", 0, vise.time.clock() + 0.5
        ViseHelpers.set_ped_relationship_group_hash(ped, L.COMPANION_GROUP)
        L.Tough.apply(ped, l.m.id)
        l.hp_seen, l.hurt_at, l.heal_acc = nil, nil, nil
        local list = l.m.outfits
        local pick = if list ~= nil then list[L.outfit_index(l)] else nil
        if pick ~= nil then
            L.dress(l, pick.hash)
        end
        if not p.saved then
            p.x, p.y, p.z = x, y, z
            if p.blip ~= nil then
                call("MAP::SET_BLIP_COORDS", "i32,v3->", p.blip, x, y, z)
            end
        end
        log(string.format("pickup: %s placed at %.0f, %.0f", l.m.id, x, y))
    end)
end

function Pickup.tick()
    local now = vise.time.clock()
    local p = Pickup.active
    if p == nil or now < Pickup.step_at then
        return
    end
    Pickup.step_at = now + Pickup.STEP_S
    local l = p.l
    if l.phase ~= "waiting" then
        close(p) -- sent home or taken by something else
        return
    end
    local me = L.player_ped()
    local here = if me ~= nil then L.pos_of(me) else nil
    if me == nil or here == nil or L.screen_busy() then
        return
    elseif L.on_mission() then
        Pickup.cancel("mission", "You look busy. I'll catch you later.")
        return
    end
    if not p.marked then
        p.marked = true
        mark(p)
    end
    local d = dist(here.x, here.y, p.x, p.y)
    if now_s() - p.started > Pickup.WAIT_S and d > 100 then
        Pickup.cancel("waited long enough", "I'm heading home. Hit me up another time.")
        return
    end
    if p.phase == "travel" then
        if d < Pickup.MODEL_M and not p.asked then
            p.asked = true
            local hash = NpcDirector.resolve_model_hash(l.m.model)
            if hash ~= nil then
                call("STREAMING::REQUEST_MODEL", "u64->", hash)
            end
        end
        if d < Pickup.SPAWN_M and now >= p.spawn_at then
            place(p, now, d)
        end
        return
    elseif p.phase == "placing" then
        return
    end
    local ped = l.ped
    if ped == nil or not exists(ped) then
        l.ped = nil
        p.phase, p.spawn_at = "travel", now + 1
        return
    elseif is_dead(ped) then
        close(p)
        L.to_hospital(l)
        return
    end
    local at = L.pos_of(ped)
    if at == nil then
        return
    end
    local gap = L.distance(here, at)
    if gap > Pickup.DROP_M and not L.on_screen(ped) then
        L.despawn(l)
        p.phase, p.spawn_at = "travel", now + 1
        return
    end
    local car = VehicleHelpers.current_vehicle(me)
    if is_dead(me) then
        return
    elseif car ~= nil then
        local ok, speed = VehicleHelpers.get_speed_mps(car)
        if gap < Pickup.CAR_M and ok and speed < Pickup.STILL then
            collect(p)
            return
        end
    elseif gap < Pickup.FOOT_M then
        collect(p)
        return
    end
    if now >= p.act_at and not L.Jobs.busy(ped) then
        p.act_at = now + math.random(25, 45)
        NpcDirector.set_scenario(ped, Pickup.ACTS[math.random(#Pickup.ACTS)], { keep_blocking = true })
    end
end

-- Picks up where the last session left off (someone still waiting).
function Pickup.resume()
    local ok, s = pcall(vise.storage.get, "pickup.now")
    if not ok or type(s) ~= "table" or type(s.id) ~= "string" or type(s.x) ~= "number" or type(s.y) ~= "number"
        or type(s.z) ~= "number" or type(s.started) ~= "number" then
        return
    end
    for _, l in L.crew do
        if l.m.id == s.id and l.phase == "home" and now_s() - s.started < Pickup.WAIT_S then
            begin(l, { x = s.x, y = s.y, z = s.z, h = tonumber(s.h) or 0, saved = s.saved == true }, s.started)
            log("pickup: " .. s.id .. " still waiting")
            return
        end
    end
    store(nil)
end

-- The script is going: only the marker, so they're still waiting when it's back.
function Pickup.unload()
    local p = Pickup.active
    if p ~= nil and p.blip ~= nil then
        pcall(GameUI.remove_blip, p.blip)
        p.blip = nil
    end
end

do
    local ok, v = pcall(vise.storage.get, "pickup.places")
    local old = not (ok and type(v) == "table")
    if old then
        ok, v = pcall(vise.storage.get, "pickup.spots") -- the first ones: h was divided by 57.3 once too often
    end
    if ok and type(v) == "table" then
        for _, s in v :: any do
            if good(s) then
                table.insert(Pickup.saved, { x = s.x, y = s.y, z = s.z, h = if old then math.deg(s.h) else s.h })
            end
        end
        if old then
            Pickup.keep_spots()
        end
        log(string.format("pickup: %d spots%s", #Pickup.saved, if old then ", directions put right" else ""))
    end
    local okl, list = pcall(require, "leonida_spots")
    if okl and type(list) == "table" then
        for _, s in list :: any do
            local own = false -- saved here as well
            for _, mine in Pickup.saved do
                own = own or (good(s) and dist(s.x, s.y, mine.x, mine.y) < 3)
            end
            if good(s) and not own then
                table.insert(Pickup.shipped, s)
            end
        end
    end
end

return Pickup
