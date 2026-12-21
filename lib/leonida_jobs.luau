--!strict
-- Living Leonida: Niko's contracts.
--
-- Plans a target somewhere across town, marks the search area, spawns him on the
-- pavement when you get close, reveals him when you find him, and pays out (or
-- not) when he's dead (or the job fails).

local L = require("leonida_core")

local Cash = require("cash")
local GameUI = require("game_ui")
local WorldNav = require("world_nav")

local NO_ENTITY_HANDLE, Notice, call, crew = L.NO_ENTITY_HANDLE, L.Notice, L.call, L.crew
local director, exists, is_dead, load_saved = L.director, L.exists, L.is_dead, L.load_saved
local log, now_s, on_mission, on_screen = L.log, L.now_s, L.on_mission, L.on_screen
local player_ped, pos_of, store, Secure = L.player_ped, L.pos_of, L.store, L.Secure
local bank_read = L.bank_read

local Jobs: any = L.fill(L.Jobs, { active = nil })
-- Who the target looks like, per offer (GTA VI's own model names, from VISE's mods menu).
Jobs.looks = {
    ["Find the borrower"] = { "a_m_x_aa_genpopshabby_casual_mixed_low_00", "a_m_x_aa_genpop_casual_mixed_low_00",
        "a_m_x_aa_daywear_casual_mixed_mid_00" },
    ["Close a corner"] = { "a_m_y_aa_criminalinnercity_casual_mixed_low_00", "a_m_x_aa_criminalcity_casual_mixed_mid_00",
        "a_m_x_aa_criminalcitycrime_casual_mixed_mid_00" },
    ["Quiet the courier"] = { "a_m_y_aa_criminalscammer_casual_mixed_low_00", "a_m_x_aa_criminalcitycrime_casual_mixed_mid_00",
        "a_m_x_aa_localdaywear_casual_mixed_mid_00" },
}
Jobs.any_look = { "a_m_x_aa_criminalcity_casual_mixed_mid_00", "a_m_x_aa_genpop_casual_mixed_mid_00",
    "a_m_y_aa_genpop_casual_mixed_mid_00" }
Jobs.names = { "Arben Gashi", "Leka Marku", "Tony Ferrante", "Ricky Salas", "Dion Kapllani", "Mark Ventura",
    "Eddie Rourke", "Besnik Lala", "Sal Moretti", "Gjon Prenga" }
Jobs.CIRCLE = 30 -- the search circle's radius (m)
Jobs.STYLE_AREA = 0x1857A152 -- BLIP_STYLE_OBJECTIVE: a red circle
Jobs.STYLE_TARGET = vise.joaat("BLIP_STYLE_ENEMY") -- a red marker on the target

-- REMOVE_BLIP reads the blip from the address of a 4-byte i32, not its value.
function Jobs.remove_blip(id: number?)
    if id ~= nil and id ~= 0 then
        local b = buffer.create(4)
        buffer.writei32(b, 0, id)
        call("MAP::REMOVE_BLIP", "buf->", b)
    end
end

function Jobs.dist(ax: number, ay: number, bx: number, by: number): number
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

-- The nearest road point to x, y (3 floats written at 0/4/8), or nil.
function Jobs.road(x: number, y: number, z: number): (number?, number?, number?)
    local node, head = buffer.create(32), buffer.create(16)
    local ok, found = call("PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING", "v3,buf,buf,i32->b", x, y, z, node, head, 1)
    if not ok or found ~= true then
        return nil
    end
    return buffer.readf32(node, 0), buffer.readf32(node, 4), buffer.readf32(node, 8)
end

-- Off the road beside a road point: walkable ground a few metres out (the
-- pavement, usually), looked for all round it; the game's own safe spot for a
-- person if that finds nothing; the point itself only as a last resort.
function Jobs.on_road(x: number, y: number, z: number): boolean
    local ok, v = call("PATH::IS_POINT_ON_ROAD", "v3->b", x, y, z)
    return ok and v == true
end

function Jobs.kerb(x: number, y: number, z: number): (number, number, number)
    for _, d in { 8, 11, 15, 6 } do
        local turn = math.random() * math.pi * 2
        for k = 0, 7 do
            local a = turn + k * math.pi / 4
            local ok, nx, ny, nz = call("PATH::_FIND_CLOSEST_NAVMESH_POINT", "v3,f32,i32->v3",
                x + math.cos(a) * d, y + math.sin(a) * d, z, 4.0, 3)
            if ok and type(nz) == "number" and not (nx == 0 and ny == 0) and Jobs.dist(nx, ny, x, y) < 25
                and math.abs(nz - z) < 6 and not Jobs.on_road(nx, ny, nz) then
                return nx, ny, nz
            end
        end
    end
    local safe = buffer.create(32)
    local ok, found = call("PATH::GET_SAFE_COORD_FOR_PED", "v3,b,buf,i32->b", x, y, z, true, safe, 0)
    if ok and found == true then
        local sx, sy, sz = buffer.readf32(safe, 0), buffer.readf32(safe, 4), buffer.readf32(safe, 8)
        if not Jobs.on_road(sx, sy, sz) then
            return sx, sy, sz
        end
    end
    return x, y, z
end

-- Fighting or running: what they're doing then is theirs to finish.
function Jobs.busy(ped: string): boolean
    local okc, fighting = call("PED::IS_PED_IN_COMBAT", "h,h->b", ped, NO_ENTITY_HANDLE)
    local okf, fleeing = call("PED::IS_PED_FLEEING", "h->b", ped)
    return (okc and fighting == true) or (okf and fleeing == true)
end

-- A place for a target: a road point 450 m to 1 km from you (none at sea).
function Jobs.plan(): { x: number, y: number, z: number }?
    local me = player_ped()
    local here = if me ~= nil then pos_of(me) else nil
    if here == nil then
        return nil
    end
    for _ = 1, 16 do
        local a = math.random() * math.pi * 2
        local d = 450 + math.random() * 550
        local cx, cy = here.x + math.sin(a) * d, here.y + math.cos(a) * d
        local rx, ry, rz = Jobs.road(cx, cy, here.z)
        if rx ~= nil and ry ~= nil and rz ~= nil and Jobs.dist(rx, ry, cx, cy) < 120
            and Jobs.dist(rx, ry, here.x, here.y) > 350 then
            return { x = rx, y = ry, z = rz }
        end
    end
    return nil
end

-- "1.2 km north-east" from you, for an offer's card.
function Jobs.where(x: number, y: number): string
    local me = player_ped()
    local here = if me ~= nil then pos_of(me) else nil
    if here == nil then
        return "Leonida"
    end
    local d = Jobs.dist(x, y, here.x, here.y)
    local dirs = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }
    local ang = math.deg(math.atan2(x - here.x, y - here.y)) % 360
    local dir = dirs[math.floor((ang + 22.5) / 45) % 8 + 1]
    return (if d >= 1000 then string.format("%.1f km", d / 1000) else string.format("%d m", math.floor(d / 10) * 10))
        .. " " .. dir
end

-- The look of someone who lives here: the model of a person near x, y (not you,
-- not the crew, not an animal), as "0x..." for the director. Their model is
-- already loaded, so the target appears at once and fits the area.
function Jobs.local_look(x: number, y: number, z: number): string?
    local me = player_ped()
    local skip: { [string]: boolean } = {}
    if me ~= nil then
        skip[me] = true
    end
    for _, l in crew do
        if l.ped ~= nil then
            skip[l.ped] = true
        end
    end
    for i = 0, 12 do
        local a, r = i * math.pi / 6, if i == 0 then 0 else 25 + (i % 3) * 20
        local out = buffer.create(16)
        local ok, found = call("PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b", x + math.cos(a) * r,
            y + math.sin(a) * r, z, 40.0, true, true, out, false, false, false, false)
        local ped = if ok and found == true then buffer.readstring(out, 0, 16) else nil
        if ped ~= nil and not skip[ped] and vise.native.handle_valid(ped) and not is_dead(ped) then
            local okh, human = call("PED::IS_PED_HUMAN", "h->b", ped)
            local okm, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", ped)
            if okh and human == true and okm and model ~= nil and model ~= 0 and model ~= "0x0000000000000000" then
                return if type(model) == "number" then string.format("0x%016X", model) else tostring(model)
            end
        end
    end
    return nil
end

-- Their relationship with you, for a crew member who may be hidden from the list.
function Jobs.bond(id: string, points: number)
    for _, l in crew do
        if l.m.id == id then
            L.add_bond(l, points, "job")
            return
        end
    end
    local m = Secure.member(id)
    if m ~= nil then
        local s = load_saved(m)
        s.bond = math.max(0, s.bond + points)
        store(m, s)
    end
end

-- Starts the job an offer describes. False (and why) when it can't.
function Jobs.start(from: string, o: any, lead: string?): (boolean, string?)
    if Jobs.active ~= nil then
        return false, "busy"
    elseif on_mission() then
        return false, "mission"
    end
    local me = player_ped()
    local here = if me ~= nil then pos_of(me) else nil
    if o.x ~= nil and here ~= nil then
        local d = Jobs.dist(o.x, o.y, here.x, here.y)
        if d > 1600 or d < 250 then
            o.x = nil -- you've moved since the offer: somewhere near you now
        end
    end
    if o.x == nil then
        local spot = Jobs.plan()
        if spot == nil then
            return false, "nowhere"
        end
        o.x, o.y, o.z = spot.x, spot.y, spot.z
    end
    local name = o.target or Jobs.names[math.random(1, #Jobs.names)]
    local looks = Jobs.looks[o.title] or Jobs.any_look
    local a = math.random() * math.pi * 2
    local off = 8 + math.random() * 12
    local j = { from = from, offer = o, name = name, pay = o.pay, x = o.x, y = o.y, z = o.z,
        cx = o.x + math.sin(a) * off, cy = o.y + math.cos(a) * off, phase = "travel", started = vise.time.clock(),
        ped = nil :: string?, area = nil :: number?, mark = nil :: number?, spawn_at = 0.0, lost_s = 0.0,
        model = looks[math.random(1, #looks)], fails = 0 }
    Jobs.active = j
    local okb, id = call("MAP::BLIP_ADD_FOR_RADIUS", "u32,v3,f32,b->i32", Jobs.STYLE_AREA, j.cx, j.cy, j.z,
        Jobs.CIRCLE + 0.0, false)
    j.area = if okb and type(id) == "number" and id ~= 0 then id else nil
    pcall(WorldNav.set_waypoint, j.cx, j.cy, j.z)
    Secure.say(from, (lead or "") .. string.format("His name is %s. He hangs around the place I marked on your map.", name), nil, 1.6)
    Secure.say(from, "How you do it is your business. Just make sure it is done.", nil, 2.0)
    Notice.show("Go to the marked area and find " .. name .. ".", 8)
    log(string.format("job: hit on %s at %.0f, %.0f for %s", name, j.x, j.y, Cash.format(j.pay)))
    return true
end

-- Ends the job: what they say, and tidying up. `how`: "done", "failed" or "off".
function Jobs.finish(how: string, line: string?)
    local j = Jobs.active
    if j == nil then
        return
    end
    Jobs.active = nil
    if how == "off" and j.phase == "paying" then
        how, line = "done", "" -- the script is going: pay now rather than lose it
    end
    -- The next offer: ten minutes after a job ends, or straight away if it was called off.
    local t = Secure.thread(j.from)
    t.next_offer = if how == "off" then 0 else now_s() + 600
    Secure.save(j.from)
    if j.phase ~= "paying" then -- Jobs.down tidied up already (and the map may be yours again)
        Jobs.remove_blip(j.area)
        if j.mark ~= nil then
            pcall(GameUI.remove_blip, j.mark)
        end
        pcall(WorldNav.clear_waypoint)
    end
    if j.ped ~= nil then
        if how == "done" or is_dead(j.ped) then
            director:release(j.ped) -- the body stays for the game to clear
        else
            director:delete(j.ped)
        end
    end
    if how == "done" then
        local r = Cash.add("bank", j.pay, "crew job: " .. j.from)
        bank_read.at = -1
        if r.ok then
            L.play_sound("earn")
        end
        Jobs.bond(j.from, 25)
        local who = Secure.member(j.from)
        local name = if who then who.name else "Your contact"
        if r.ok and r.to_wallet then
            Notice.show(string.format("%s paid %s. Your BuckMe account is full: %s of it came in cash.", name,
                Cash.format(j.pay), Cash.format(r.to_wallet)), 7)
        else
            Notice.show(string.format("%s paid %s into your bank.", name, Cash.format(j.pay)), 6)
        end
        if line ~= "" then
            Secure.say(j.from, line or "The money is in your account. Good work.", nil, 1.5)
        end
    elseif how == "failed" then
        Jobs.bond(j.from, -10)
        Secure.say(j.from, line or "The job is off.", nil, 2.5)
    elseif line ~= nil then
        Secure.say(j.from, line, nil, 2.5)
    end
    log(string.format("job: hit on %s %s", j.name, how))
end

-- The target is down: the marks go now, the money later. Niko hears about it a
-- few seconds on and pays once the heat has died down: 15 s with no stars.
Jobs.WORD_S, Jobs.CLEAR_S = 3, 15
function Jobs.down(j: any)
    j.phase = "paying"
    Jobs.remove_blip(j.area)
    j.area = nil
    if j.mark ~= nil then
        pcall(GameUI.remove_blip, j.mark)
        j.mark = nil
    end
    pcall(WorldNav.clear_waypoint)
    if j.ped ~= nil then
        director:release(j.ped) -- the body stays for the game to clear
        j.ped = nil
    end
    j.word_at, j.clear_since = vise.time.clock() + Jobs.WORD_S, nil
    Notice.show(j.name .. " is dead.", 4)
    log(string.format("job: %s is down; paying once clear", j.name))
end

-- While waiting to be paid: Niko's word, then the money once you're clear.
function Jobs.payout(j: any)
    local now = vise.time.clock()
    if now < j.word_at then
        return
    end
    local _, stars = L.Ability.stars()
    if not j.told then
        j.told = true
        if stars > 0 then
            j.warned = true
            Secure.say(j.from, "I have word the target is down. You have police on you. Lose them, then you get paid.",
                nil, 1.2)
        else
            Secure.say(j.from, "I have word the target is down. You will be paid shortly, once the heat dies down.",
                nil, 1.2)
        end
    end
    if stars > 0 then
        j.clear_since = nil
        if not j.warned then
            j.warned = true
            Secure.say(j.from, "Police are on you. Lose them first, then you get paid.", nil, 1.2)
        end
        return
    end
    j.clear_since = j.clear_since or now
    if now - j.clear_since >= Jobs.CLEAR_S then
        Jobs.finish("done")
    end
end

-- Every tick while a job runs.
function Jobs.tick(dt: number)
    local j = Jobs.active
    if j == nil then
        return
    end
    local me = player_ped()
    local here = if me ~= nil then pos_of(me) else nil
    if me == nil or here == nil then
        return
    end
    if j.phase == "paying" then
        Jobs.payout(j)
        return
    end
    if on_mission() then
        Jobs.finish("off", "Forget the job. Too much attention right now.")
        return
    elseif is_dead(me) then
        Jobs.finish("failed", "You got yourself killed. The job is off.")
        return
    elseif vise.time.clock() - j.started > 25 * 60 then
        Jobs.finish("failed", "Too slow. He is gone, and so is the job.")
        return
    end
    -- On the way: put them there once you're close enough for the area to be loaded.
    if j.phase == "travel" then
        if Jobs.dist(here.x, here.y, j.x, j.y) < 200 and vise.time.clock() >= j.spawn_at then
            local look = if j.fails == 0 then j.model else Jobs.local_look(j.x, j.y, j.z)
                or Jobs.local_look(here.x, here.y, here.z)
            if look == nil then
                j.spawn_at = vise.time.clock() + 2 -- nobody about yet to take after
                return
            end
            j.phase = "spawning"
            local sx, sy, sz = Jobs.kerb(j.x, j.y, j.z)
            director:spawn_async({
                model = look,
                x = sx, y = sy, z = sz, heading = math.random() * math.pi * 2,
                snap_ground = true, mission_entity = true, block_non_temp_events = false,
                behavior = "none", tag = "job_target", timeout_ms = 15000, -- a busy street can take 4-5 s
            }, function(ped: string?, err: string?)
                if Jobs.active ~= j then
                    if ped ~= nil then
                        director:delete(ped)
                    end
                    return
                end
                if ped == nil then
                    log("job: target not placed (" .. tostring(err) .. ", model " .. look .. "); trying again")
                    j.phase, j.spawn_at, j.fails = "travel", vise.time.clock() + 2, j.fails + 1
                    return
                end
                j.ped = ped
                j.phase = "hunt"
                -- Something a local would do nearby (a bench, a wall to lean on, a
                -- call); Jobs.tick has them walk about if there's nothing.
                call("TASK::TASK_USE_NEAREST_SCENARIO_TO_COORD", "h,v3,f32,i32,b,b,b,b->",
                    ped, sx, sy, sz, 40.0, -1, false, false, false, false)
                j.check_at = vise.time.clock() + 5
                log(string.format("job: %s placed at %.0f, %.0f, %.1f m from the road point%s (model %s)", j.name,
                    sx, sy, Jobs.dist(sx, sy, j.x, j.y), if Jobs.on_road(sx, sy, sz) then ", ON the road" else "", look))
            end)
        end
        return
    end
    local ped = j.ped
    if ped == nil then
        return
    end
    if not exists(ped) then
        Jobs.finish("failed", "He is gone. The job is off.")
        return
    end
    if is_dead(ped) then
        Jobs.down(j)
        return
    end
    local at = pos_of(ped)
    if at == nil then
        return
    end
    local gap = Jobs.dist(here.x, here.y, at.x, at.y)
    -- Never stood about: not at a spot of their own, and still, they go for a walk.
    if j.phase ~= "travel" and vise.time.clock() >= (j.check_at or 0) then
        j.check_at = vise.time.clock() + 8
        local oku, using = call("PED::IS_PED_USING_ANY_SCENARIO", "h->b", ped)
        local oks, speed = call("ENTITY::GET_ENTITY_SPEED", "h->f32", ped)
        if oku and using ~= true and oks and type(speed) == "number" and speed < 0.3
            and not Jobs.busy(ped) then
            call("TASK::TASK_WANDER_STANDARD", "h,f32,i32->", ped, 10.0, 0)
            log("job: target walking about")
        end
    end
    if j.phase == "hunt" then
        -- Before you've seen them, the circle keeps up with them.
        if j.area ~= nil and Jobs.dist(at.x, at.y, j.cx, j.cy) > 25 then
            local a = math.random() * math.pi * 2
            local off = 6 + math.random() * 8
            j.cx, j.cy = at.x + math.sin(a) * off, at.y + math.cos(a) * off
            call("MAP::SET_BLIP_COORDS", "i32,v3->", j.area, j.cx, j.cy, at.z)
        end
        -- You're in the area and can see them (or right on top of them): mark them.
        local in_area = Jobs.dist(here.x, here.y, j.cx, j.cy) < Jobs.CIRCLE + 10
        if (in_area and gap < 70 and on_screen(ped)) or gap < 20 then
            j.phase = "revealed"
            Jobs.remove_blip(j.area)
            j.area = nil
            pcall(WorldNav.clear_waypoint)
            local id = GameUI.blip({ entity = ped, style = Jobs.STYLE_TARGET, text = j.name })
            j.mark = if type(id) == "number" then id else nil
            Notice.show("Kill " .. j.name .. ".", 6)
            log("job: target spotted")
        end
        return
    end
    -- Marked: losing them for long ends it.
    if gap > 220 then
        j.lost_s += dt
        if j.lost_s > 8 then
            Jobs.finish("failed", "He got away. My employers will not be happy.")
        end
    else
        j.lost_s = 0
    end
end

return L
