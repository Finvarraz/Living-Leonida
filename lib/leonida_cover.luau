--!strict
-- Living Leonida: crew backing you up when you draw on someone.
--
-- Aim at a person (free aim or lock-on) and the crew walking with you draw and
-- cover the people around them, nearest to your target first (any spare one
-- covers your target too). They keep following you while they aim, and don't
-- fire. Fire, and they go for whoever you were aiming at; the game's own combat
-- takes it from there. Four seconds without aiming at anyone and they stand
-- down and walk with you again. Nothing happens until you aim at someone, so
-- sneaking in stays quiet, and so does locking on or aiming with a drink or
-- nothing in your hands. Each one stands a few metres off the person they
-- cover, so they spread round the room; with two or more, the one nearest
-- the door you came in by watches it. Like Lucia, they draw 2-5 s after you do, wherever
-- you are. When your gun is away and they're not covering or
-- fighting, they put theirs away too (after a cover or a gunfight).
--
-- A store hold-up aims for you, and the game doesn't report that as aiming at
-- anyone: with your gun out, someone intimidated near you counts as your target.
--
-- Shapes read from the game's handlers (1.0.2.1):
--   TASK_FOLLOW_ENTITY_WHILE_AIMING_AT_ENTITY  ped, follow, aim at, shoot (b),
--     duration ms (-1 forever; 0 or less cancels), distance, speed, flags
--   GET_PED_NEARBY_PEDS  ped, out (a game array: count at +8, entry size at
--     +0x10, 16-byte handles from +0x28), type filter (-1 any)
--   GET_ENTITY_PLAYER_IS_FREE_AIMING_AT / GET_PLAYER_TARGET_ENTITY  player, out handle
--   GET_CURRENT_PED_WEAPON  ped, out hash, i32, b -> found
--   _GET_DEFAULT_UNARMED_WEAPON_HASH  ped -> hash

local L = require("leonida_core")
local NpcDirector = require("npc_director")
local VehicleHelpers = require("vehicle_helpers")

local call, crew, distance, exists = L.call, L.crew, L.distance, L.exists
local is_dead, log, player_ped, pos_of = L.is_dead, L.log, L.player_ped, L.pos_of

type Live = L.Live
type Pos = { x: number, y: number, z: number }

local Cover = {
    STEP_S = 0.25, -- how often it looks
    HOLD_S = 4.0, -- after you stop aiming at anyone, before they stand down
    REACH_M = 20.0, -- how far from you they'll cover someone
    AROUND_M = 12.0, -- how far from your target, in the same building, counts as around them
    SPREAD_M = 4.5, -- how far from the person they cover they hold (spreads them round the room)
    SPEED = 1.0, -- walking pace while covering
    DOOR_IN_M = 2.5, -- how far inside the door the door watcher stands
    door = nil :: { x: number, y: number, z: number, room: number }?, -- where you walked in
    outside = nil :: Pos?, -- where you last stood outdoors
    room = 0, -- the building you're in (0 outdoors)
    step = 0.0,
    target = nil :: string?, -- the person you're aiming at (or last aimed at)
    until_s = 0.0, -- covering lasts until this clock time
    fired = false, -- you fired during this stand-off
    redo_at = 0.0, -- the next re-pick, at the soonest
    HOLSTER_S = 2.0, -- your gun away this long before they put theirs away
    calm_since = nil :: number?, -- since when your gun has been away
    holster_at = 0.0, -- the next holster check
    said_read = false, -- the weapon reading logged once
    DRAW_MIN_S = 2.0, DRAW_MAX_S = 5.0, -- after you draw, they draw within this window
    armed_since = nil :: number?, -- when your gun came out
    draw_round = 0, -- counts your draws
    INTIMIDATED_M = 15.0, -- how close an intimidated person must be to count as your target
    scan_at = 0.0, -- the next look for intimidated people (the list costs the game an allocation)
    said_none = false, -- "gun out, no one in your sights" logged for this draw
}
L.Cover = Cover

local function handle_in(b: buffer): string?
    local h = buffer.readstring(b, 0, 16)
    if h == string.rep("\0", 16) or not vise.native.handle_valid(h) then
        return nil
    end
    return h
end

local function is_person(ped: string): boolean
    local okp, isped = call("ENTITY::IS_ENTITY_A_PED", "h->b", ped)
    if not okp or isped ~= true or not exists(ped) or is_dead(ped) then
        return false
    end
    local okh, human = call("PED::IS_PED_HUMAN", "h->b", ped)
    return okh and human == true
end

-- Crew peds and Lucia: never someone to cover.
local function ours(ped: string): boolean
    for _, l in crew do
        if l.ped == ped then
            return true
        end
    end
    local okp, partner = call("PLAYER::_GET_PARTNER_PED", "->h")
    return okp and partner == ped
end

-- Whether `ped` has nothing in their hands (nil when it can't be read).
local function empty_handed(ped: string): boolean?
    local okd, bare = call("WEAPON::_GET_DEFAULT_UNARMED_WEAPON_HASH", "h->i32", ped)
    local out = buffer.create(8)
    local okc, got = call("WEAPON::GET_CURRENT_PED_WEAPON", "h,buf,i32,b->b", ped, out, 0, true)
    if not okd or type(bare) ~= "number" or not okc then
        return nil
    end
    if got ~= true then
        return true
    end
    return buffer.readu32(out, 0) == bit32.band(bare, 0xFFFFFFFF)
end

-- Whether what's in your hands is a weapon. A drink isn't: aiming one (to throw
-- it) or locking on empty-handed threatens nobody.
local AIMING_ITEM, HOLDING_ITEM = 1865178390, 1139749282 -- item states seen with a beer in hand
local function threatening(me: string): boolean
    if empty_handed(me) == true then
        return false
    end
    local ok, state = call("TASK::GET_ITEM_INTERACTION_STATE", "h->i32", me)
    return not (ok and (state == AIMING_ITEM or state == HOLDING_ITEM))
end

-- The person you're aiming at, if any.
local function aimed_at(me: string): string?
    if not threatening(me) then
        return nil
    end
    local okid, pid = call("PLAYER::PLAYER_ID", "->u64")
    if not okid then
        return nil
    end
    for _, native in { "PLAYER::GET_ENTITY_PLAYER_IS_FREE_AIMING_AT", "PLAYER::GET_PLAYER_TARGET_ENTITY" } do
        local out = buffer.create(16)
        local ok, got = call(native, "u64,buf->b", pid, out)
        local ped = if ok and got == true then handle_in(out) else nil
        if ped ~= nil and is_person(ped) and not ours(ped) then
            return ped
        end
    end
    return nil
end

-- Everyone the game counts as near `me` (the list it keeps for each ped).
local function people_near(me: string): { string }
    local out = {} :: { string }
    local slot = buffer.create(8)
    local ok = call("PED::GET_PED_NEARBY_PEDS", "h,buf,i32->", me, slot, -1)
    if not ok then
        return out
    end
    local arr = buffer.readu32(slot, 0) + buffer.readu32(slot, 4) * 4294967296
    if arr == 0 then
        return out
    end
    local head = vise.memory.read(arr, 0x28)
    if head == nil then
        return out
    end
    local n, size = buffer.readu32(head, 8), buffer.readu32(head, 0x10)
    if n == 0 or n > 64 or size < 16 or size > 64 then
        return out
    end
    local body = vise.memory.read(arr + 0x28, n * size)
    if body == nil then
        return out
    end
    for i = 0, n - 1 do
        local ped = buffer.readstring(body, i * size, 16)
        if vise.native.handle_valid(ped) and ped ~= me then
            table.insert(out, ped)
        end
    end
    return out
end
L.people_near = people_near

-- With your gun out, the nearest intimidated person within reach (a store
-- hold-up aims for you, and that isn't reported as aiming). Looked for once a
-- second; nil the rest of the time.
local function held_up(me: string, now: number): string?
    if now < Cover.scan_at then
        return nil
    end
    Cover.scan_at = now + 1
    if empty_handed(me) ~= false then
        Cover.said_none = false
        return nil
    end
    local here = pos_of(me)
    if here == nil then
        return nil
    end
    -- The one you're holding up stays your target while they're alive and close.
    local held = Cover.target
    if held ~= nil and exists(held) and not is_dead(held) then
        local p = pos_of(held)
        if p ~= nil and distance(here, p) <= Cover.INTIMIDATED_M then
            return held
        end
    end
    local best, best_d = nil :: string?, Cover.INTIMIDATED_M
    for _, ped in people_near(me) do
        local p = pos_of(ped)
        local d = if p ~= nil then distance(here, p) else math.huge
        if d < best_d and is_person(ped) and not ours(ped) then
            local oki, scared = call("PED::_IS_PED_INTIMIDATED", "h->b", ped)
            if oki and scared == true then
                best, best_d = ped, d
            end
        end
    end
    if best ~= nil then
        if best ~= Cover.target then
            log(string.format("cover: someone %.1f m away has their hands up", best_d))
        end
    elseif not Cover.said_none and Cover.target == nil then
        Cover.said_none = true
        log("cover: your gun is out, no one in your sights")
    end
    return best
end

-- Crew walking with you, on foot.
local function backup(me: string): { Live }
    local out = {} :: { Live }
    if VehicleHelpers.current_vehicle(me) ~= nil then
        return out
    end
    for _, l in crew do
        local ped = l.ped
        if l.phase == "with_you" and ped ~= nil and exists(ped) and not is_dead(ped)
            and VehicleHelpers.current_vehicle(ped) == nil then
            table.insert(out, l)
        end
    end
    return out
end

local no_gun_said: { [Live]: boolean } = {}

-- Their main gun in their hands (the aim task doesn't draw one).
local function draw(l: Live)
    local ped = l.ped :: string
    if empty_handed(ped) == false then
        return
    end
    local w = l.weapons
    local hash = if w ~= nil then w.main_hash else nil
    if hash == nil then
        if not no_gun_said[l] then
            no_gun_said[l] = true
            log(string.format("cover: %s has no gun on record to draw (call them again)", l.m.id))
        end
        return
    end
    local ok = call("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", ped, hash, true, 0, false, false, 0)
    log(string.format("cover: %s draws %s%s", l.m.id, if w ~= nil then w.main else "?", if ok then "" else " (refused)"))
end

local last_holster: { [Live]: number } = {} -- one try per member every 10 s

local function holster(l: Live, now: number)
    if now < (last_holster[l] or 0) then
        return
    end
    last_holster[l] = now + 10
    local ped = l.ped :: string
    local okd, bare = call("WEAPON::_GET_DEFAULT_UNARMED_WEAPON_HASH", "h->i32", ped)
    if not okd or type(bare) ~= "number" then
        return
    end
    local ok = call("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", ped, bit32.band(bare, 0xFFFFFFFF),
        true, 0, false, false, 0)
    log(string.format("cover: %s puts their gun away%s", l.m.id, if ok then "" else " (refused)"))
end

-- Like Lucia: you draw, and each of them draws a few seconds later (once per
-- draw of yours). Your gun away for a moment, and they're not covering or
-- fighting: theirs goes away too.
local draw_plan: { [Live]: { round: number, at: number, done: boolean } } = {}

local function match_your_gun(team: { Live }, me: string, now: number)
    local mine = empty_handed(me)
    if not Cover.said_read then
        Cover.said_read = true
        log("cover: your hands read as " .. (if mine == nil then "unreadable" elseif mine then "empty" else "armed"))
    end
    if mine == false then
        if Cover.armed_since == nil then
            Cover.armed_since = now
            Cover.draw_round += 1
        end
        for _, l in team do
            local plan = draw_plan[l]
            if plan == nil or plan.round ~= Cover.draw_round then
                plan = { round = Cover.draw_round, at = (Cover.armed_since :: number) + Cover.DRAW_MIN_S
                    + math.random() * (Cover.DRAW_MAX_S - Cover.DRAW_MIN_S), done = false }
                draw_plan[l] = plan
            end
            if not plan.done and now >= plan.at then
                plan.done = true
                draw(l)
            end
        end
    elseif mine == true then
        Cover.armed_since = nil
    end
    if now < Cover.holster_at then
        return
    end
    Cover.holster_at = now + 1
    if mine ~= true or Cover.target ~= nil then
        Cover.calm_since = nil
        return
    end
    Cover.calm_since = Cover.calm_since or now
    if now - (Cover.calm_since :: number) < Cover.HOLSTER_S then
        return
    end
    for _, l in team do
        local ped = l.ped :: string
        local okc, fighting = call("PED::IS_PED_IN_COMBAT", "h,h->b", ped, L.NO_ENTITY_HANDLE)
        if l.covering == nil and not (okc and fighting == true) and empty_handed(ped) == false then
            holster(l, now)
        end
    end
end

local function interior_of(ped: string): number?
    local ok, id = call("INTERIOR::GET_INTERIOR_FROM_ENTITY", "h->i32", ped)
    return if ok and type(id) == "number" then id else nil
end

-- They go and stand a few metres from the person they cover, gun on them,
-- and move with them (shoot off, no time limit).
local function cover(l: Live, me: string, victim: string, why: string)
    if l.covering == victim then
        return
    end
    local ped = l.ped :: string
    draw(l)
    local ok, err = call("TASK::TASK_FOLLOW_ENTITY_WHILE_AIMING_AT_ENTITY", "h,h,h,b,i32,f32,f32,i32->",
        ped, victim, victim, false, -1, Cover.SPREAD_M, Cover.SPEED, 0)
    if ok then
        l.covering, l.cover_warned = victim, nil
        log(string.format("cover: %s covers %s", l.m.id, why))
    else
        log(string.format("cover: %s couldn't take aim: %s", l.m.id, tostring(err)))
    end
end

local DOOR = "door" -- `covering` for the one watching the door
local door_spot: { [Live]: Pos } = {}
local at_door_said: { [Live]: boolean } = {}

-- A couple of metres inside where you walked in, gun on the doorway
-- (go-to-point-while-aiming: pace, arrival radius, 0, flags 0 = no firing, pattern unused).
local function watch_door(l: Live, me: string)
    local d, here = Cover.door, pos_of(me)
    if d == nil or here == nil then
        return
    end
    local dx, dy = here.x - d.x, here.y - d.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.5 then
        return
    end
    local ux, uy = dx / len, dy / len
    local into = math.min(Cover.DOOR_IN_M, len)
    local spot = { x = d.x + ux * into, y = d.y + uy * into, z = here.z }
    local ped = l.ped :: string
    draw(l)
    local ok, err = call("TASK::TASK_GO_TO_COORD_WHILE_AIMING_AT_COORD", "h,v3,v3,f32,f32,i32,i32,i32,h->",
        ped, spot.x, spot.y, spot.z, d.x - ux * 2, d.y - uy * 2, d.z + 0.5, Cover.SPEED, 0.5, 0, 0, 0,
        L.NO_ENTITY_HANDLE)
    if ok then
        l.covering, l.cover_warned = DOOR, nil
        door_spot[l], at_door_said[l] = spot, nil
        log(string.format("cover: %s watches the door (%.1f m from you)", l.m.id, len))
    else
        log(string.format("cover: %s couldn't take the door: %s", l.m.id, tostring(err)))
    end
end

local function stand_down(l: Live, why: string)
    if l.covering == nil then
        return
    end
    l.covering = nil
    door_spot[l] = nil
    if l.ped ~= nil and exists(l.ped) then
        NpcDirector.clear_tasks(l.ped, false)
    end
    log(string.format("cover: %s stands down (%s)", l.m.id, why))
end

-- Who each follower covers: the people around your target, nearest first, one
-- each; anyone left over covers your target.
local function assign(team: { Live }, me: string, target: string)
    local here, at = pos_of(me), pos_of(target)
    if here == nil or at == nil then
        return
    end
    -- With two or more of them inside, the one nearest the door (or already on it) watches it.
    local d = Cover.door
    if #team >= 2 and d ~= nil and Cover.room ~= 0 and d.room == Cover.room and distance(here, d) <= 30 then
        local watcher, best = nil :: Live?, math.huge
        for _, l in team do
            local p = pos_of(l.ped :: string)
            local dd = if l.covering == DOOR then -1 elseif p ~= nil then distance(p, d) else math.huge
            if dd < best then
                watcher, best = l, dd
            end
        end
        if watcher ~= nil then
            if watcher.covering ~= DOOR then
                watch_door(watcher, me)
            end
            local rest = {} :: { Live }
            for _, l in team do
                if l ~= watcher then
                    table.insert(rest, l)
                end
            end
            team = rest
        end
    end
    local room = interior_of(target)
    local pool = {} :: { { ped: string, d: number } }
    for _, ped in people_near(me) do
        local p = if ped ~= target and is_person(ped) and not ours(ped) then pos_of(ped) else nil
        if p ~= nil and distance(here, p) <= Cover.REACH_M and distance(at, p) <= Cover.AROUND_M
            and interior_of(ped) == room then
            table.insert(pool, { ped = ped, d = distance(at, p) })
        end
    end
    table.sort(pool, function(a, b)
        return a.d < b.d
    end)
    local taken: { [string]: boolean } = {}
    -- Keep anyone already covering someone still in the pool.
    for _, l in team do
        for _, c in pool do
            if l.covering == c.ped and not taken[c.ped] then
                taken[c.ped] = true
            end
        end
    end
    local next_i = 1
    for _, l in team do
        if l.covering ~= nil and taken[l.covering] then
            continue
        end
        while next_i <= #pool and taken[pool[next_i].ped] do
            next_i += 1
        end
        local pick = pool[next_i]
        if pick ~= nil then
            taken[pick.ped] = true
            cover(l, me, pick.ped, string.format("someone %.1f m from your target", pick.d))
        else
            cover(l, me, target, "your target")
        end
    end
    log(string.format("cover: %d with you, %d %s around your target", #team, #pool,
        if #pool == 1 then "person" else "people"))
end

local function engage(team: { Live }, target: string)
    for _, l in team do
        l.covering = nil
        door_spot[l] = nil
        l.engaged_until = vise.time.clock() + 6
        draw(l)
        local ped = l.ped :: string
        local ok = NpcDirector.set_combat_target(ped, target)
        log(string.format("cover: %s goes for your target%s", l.m.id, if ok then "" else " (refused)"))
    end
end

function Cover.tick(dt: number)
    Cover.step -= dt
    if Cover.step > 0 then
        return
    end
    Cover.step = Cover.STEP_S
    local me = player_ped()
    local now = vise.time.clock()
    -- Where you walked in: your last outdoor spot when you enter a building.
    if me ~= nil then
        local room = interior_of(me) or Cover.room
        if room == 0 then
            Cover.outside = pos_of(me)
        elseif Cover.room == 0 and Cover.outside ~= nil then
            local o = Cover.outside :: Pos
            Cover.door = { x = o.x, y = o.y, z = o.z, room = room }
        end
        Cover.room = room
    end
    local team = if me ~= nil and not is_dead(me) and not L.on_mission() then backup(me) else {}
    if me == nil or #team == 0 then
        if Cover.target ~= nil then
            for _, l in crew do
                stand_down(l, "no one with you")
            end
            Cover.target, Cover.fired = nil, false
        end
        return
    end
    -- You fired: they go for whoever you were aiming at.
    local okf, firing = call("PED::IS_PED_SHOOTING", "h->b", me)
    if okf and firing == true and Cover.target ~= nil and not Cover.fired then
        local t = Cover.target :: string
        Cover.fired = true
        if exists(t) and not is_dead(t) then
            log("cover: you fired")
            engage(team, t)
        end
    end
    local aim = aimed_at(me)
    if aim == nil then
        aim = held_up(me, now)
    end
    if aim ~= nil then
        if aim ~= Cover.target then
            log("cover: you're aiming at someone")
            Cover.target, Cover.fired = aim, false
            L.Texts.held_up() -- money coming in soon after makes it a heist
            Cover.until_s, Cover.redo_at = now + Cover.HOLD_S, now + 1
            assign(team, me, aim)
        end
        Cover.until_s = now + Cover.HOLD_S
    end
    match_your_gun(team, me, now)
    if Cover.target == nil then
        return
    end
    if now >= Cover.until_s then
        for _, l in crew do
            stand_down(l, "you lowered your gun")
        end
        Cover.target, Cover.fired = nil, false
        return
    end
    if Cover.fired then
        return
    end
    -- Someone they cover dropped or left: pick again. A follower who fires
    -- while covering is logged (the shoot flag may read the other way).
    local redo = false
    local here = pos_of(me)
    for _, l in team do
        local c = l.covering
        if c == DOOR then
            local spot, p = door_spot[l], pos_of(l.ped :: string)
            if spot ~= nil and p ~= nil and distance(p, spot) < 1.2 and not at_door_said[l] then
                at_door_said[l] = true
                log(string.format("cover: %s is at the door", l.m.id))
            end
        elseif c == nil or not exists(c) or is_dead(c) then
            redo = true
        elseif here ~= nil and (pos_of(c) == nil or distance(here, pos_of(c) :: Pos) > Cover.REACH_M + 5) then
            redo = true -- the one they cover ran off
        else
            local oks, shooting = call("PED::IS_PED_SHOOTING", "h->b", l.ped :: string)
            if oks and shooting == true and not l.cover_warned then
                l.cover_warned = true
                log(string.format("cover: %s fired while covering", l.m.id))
            end
        end
    end
    local t = Cover.target :: string
    if redo and now >= Cover.redo_at and exists(t) and not is_dead(t) then
        Cover.redo_at = now + 1
        assign(team, me, t)
    end
end

return Cover
