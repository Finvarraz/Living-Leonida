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
-- you are. Their roles change who does what (see Robbery roles below). When your gun is away and they're not covering or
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
local Cash = require("cash")
local NpcDirector = require("npc_director")
local VehicleHelpers = require("vehicle_helpers")
local ViseHelpers = require("vise_helpers")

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
    array_type = nil :: number?, -- where the nearby-people array says its type is (Loot.base)
    ROLES = {} :: { any }, -- filled in below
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
    Cover.array_type = buffer.readu32(head, 0x20) + buffer.readu32(head, 0x24) * 4294967296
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

-- Crew walking with you, on foot (someone busy with a register or a bag too).
local function on_foot(me: string): { Live }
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

-- ...and those of them free to cover someone.
local function free_of(everyone: { Live }, now: number): { Live }
    local out = {} :: { Live }
    for _, l in everyone do
        if (l.looting_until or 0) <= now then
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

-- The guns on their backs only show while you have one out. (Hidden there, a gun still
-- shows in their hands; the pistols on their hips are left alone.) The game keeps the
-- setting per person, so it's only sent when it changes, and now and then in case the
-- game put it back.
local BACK = { 9, 10 } -- where the body carries long guns; seen in game: an LMG at 9
local BACK_AGAIN_S = 5
local backs = { at = 0.0, away_from = nil :: number?, show = nil :: boolean?,
    sent = {} :: { [Live]: { ped: string, show: boolean, at: number } } }

local function show_backs(me: string, now: number)
    if now < backs.at then
        return
    end
    backs.at = now + 0.25
    local mine = empty_handed(me)
    if mine == false and threatening(me) then
        backs.show, backs.away_from = true, nil
    elseif mine ~= nil then
        backs.away_from = backs.away_from or now
        if backs.show == nil or now - (backs.away_from :: number) >= 1 then
            backs.show = false -- not while you're only swapping guns
        end
    end
    local show = backs.show
    if show == nil then
        return
    end
    for _, l in crew do
        local ped, sent = l.ped, backs.sent[l]
        if ped == nil or l.weapons == nil or not exists(ped) or is_dead(ped) then
            backs.sent[l] = nil
        elseif sent == nil or sent.ped ~= ped or sent.show ~= show or now - sent.at > BACK_AGAIN_S then
            local ok, err = true, nil :: any
            for _, spot in BACK do
                local okc, e = call("WEAPON::_SET_PED_WEAPON_ATTACH_POINT_VISIBILITY", "h,i32,b->", ped, spot, show)
                ok, err = ok and okc, err or (if okc then nil else e)
            end
            if sent == nil or sent.ped ~= ped or sent.show ~= show then
                log(string.format("cover: gun on %s's back %s%s", l.m.id, if show then "shown" else "hidden",
                    if ok then "" else " (refused: " .. tostring(err) .. ")"))
            end
            backs.sent[l] = { ped = ped, show = show, at = now }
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

-- Robbery roles ----------------------------------------------------------------------------------
-- Each of them has a job for robberies, picked under Options on their card and
-- kept (saved.role): backup (what everyone did before roles), collector, crowd
-- control or door. Roles start when you hold someone up. Collectors empty the
-- registers with the game's own looting task, one register each, while the rest
-- hold the room; then they back you up. A fight doesn't stop them (they don't react
-- to it while they're on a register) unless they're below half their health; they stop
-- when you leave.
-- The game drops an emptied place and brings it back full about 20 s later, with you
-- still in it: each register is only emptied once a visit (Loot.done), or they never stop.
-- Bank money can hold dye packs, and theirs go off a little way from the bank (your
-- jammer seems to cover only what you carry). So once you're out, their bag goes before
-- that, and they hold the cash. That goes for an empty bag you gave them too. Once you send
-- them home they fence it, keep their cut and send you the rest on BuckMe.
-- One that may have your own money in it stays: how much is yours can't be told, so then
-- it all waits till you take the bag back or they go home.
--
-- What's in the registers is read from the game's list of robbable places (no
-- native lists it without a script struct). The list sits at a fixed offset in the
-- game's image; the image's own address comes from the nearby-people array, whose
-- header points at its array type in the image, and is only used once the image's
-- build stamp matches. Any other build: collectors are backup.
--   a place: +0x184 its hash, +0x40 registers (pointer, u16 count)
--   a register: +0xE4 how many stacks, +0xE8 the stacks (0x28 each: +4 dollars,
--     +0xC where it is: 0-2 inside, 4 out on the counter (a teller put it there), 5 taken)
--   _STUFF_ROBBERY_ITEM_FOR_PED  ped, mode (2 loot), place, kind (2 register), index,
--     object, other ped, event, speed (-1 default), b. Takes whatever isn't taken yet,
--     on the counter or inside
--   _STUFF_ROBBERY_ITEM_FROM_OBJECT  ped, place, kind, index, object, other ped: what the
--     game's own robbers use on money already out; the second try when the first stalls
type Role = { id: string, name: string, about: string }
Cover.ROLES = {
    { id = "backup", name = "Backup", about = "Covers people, or the door if nobody else has it." },
    { id = "collect", name = "Collector", about = "Empties the registers, even in a fight, unless badly hurt." },
    { id = "crowd", name = "Crowd control", about = "Keeps a gun on people the whole time." },
    { id = "door", name = "Door", about = "Watches the way you came in." },
} :: { Role }

function Cover.role(l: Live): Role
    for _, r in Cover.ROLES do
        if r.id == l.saved.role then
            return r
        end
    end
    return Cover.ROLES[1]
end

local ARRAY_TYPE, BUILD_STAMP = 0x0ABC47D8, 0x6AF783D4 -- 1.0.2.1 -- vise-validate: model-hash
local PLACES, PLACE_COUNT, PLACES_MAX = 0x0AB767F0, 0x0AB76970, 48 -- vise-validate: model-hash
local REGISTER = 2
local ON_COUNTER, TAKEN = 4, 5 -- where a stack is
-- How they get to a register. The game turns climbing off for companions indoors and
-- for anyone covering, so they'd walk round to the door behind the counter. This is one
-- of its own companion path profiles: climbing on, no way costs extra. Set over the top
-- of whatever they're doing, it stays till it's cleared.
local OVER_THE_COUNTER = 0x8D921CDE
local LOOT_EVENT = bit32.band(vise.joaat("grabloot"), 0xFFFFFFFF)
local LOOT_TASK = 0x16B

type Place = { at: number, hash: number }
-- left: dollars not taken yet, inside or out; at: when that last changed; out: of those, on the counter
type Register = { left: number, at: number, out: number }
type Job = {
    i: number,
    left: number,
    moved: number,
    tries: number,
    from: number,
    ped: string,
    vaulted: boolean?,
    sent: number, -- when they were last told
}

local Loot = {
    STEP_S = 0.5,
    NEAR_M = 15.0, -- how close the game's nearest robbable place must be
    STUCK_S = 20.0, -- nothing out of the register this long: told again, then another register
    SKIP_S = 20.0, -- a register that gave nothing is left alone this long, or till a teller puts money out
    HURT = 0.5, -- below this much of their health they leave the money and look after themselves
    PULLED_S = 3.0, -- a fight took them off the register: sent back after this long
    BUSY_S = 6.0, -- money left it this recently and none of ours is on it: someone else's
    FAR_M = 45.0, -- this far from where it started, it's over
    next_at = 0.0, look_at = 0.0,
    base = nil :: (number | boolean)?, -- the image's address; false: not a build we know
    place = nil :: Place?, -- being robbed, with a collector along
    from = nil :: Pos?,
    indoors = false,
    out_at = nil :: number?, -- since when you've been outside
    registers = {} :: { [number]: Register },
    skip = {} :: { [number]: number }, -- register -> not before this time
    jobs = {} :: { [Live]: Job },
    said_done = false,
    LEFT_S = 5.0, -- outside this long: the visit is over
    done = {} :: { [number]: { [number]: boolean } }, -- place -> registers emptied this visit
    finished = {} :: { [number]: boolean }, -- places with nothing left this visit
    gone_out_at = nil :: number?,
    -- Passing you the money: how often their bag was removed, when to look again.
    passing = {} :: { [Live]: { ped: string, tries: number, at: number, gone: boolean, said: boolean } },
    passed = 0, -- since the last notice
    -- Money they're holding (saved.owed) goes to a fence when they go home. Your part
    -- (saved.fence) reaches your BuckMe account once that's done and your stars are gone.
    CUT = 0.1, -- what they keep
    FENCE_S = 120, -- how long it takes, and up to this much longer
    FENCE_MORE_S = 60,
    CLEAR_S = 3.0, -- your stars must have been gone this long
    MIN_SEND = 1000, -- BuckMe nearly full: less room than this isn't worth sending
    clear_from = nil :: number?,
    full_said = {} :: { [Live]: boolean },
    no_room_read = 0, -- times in a row BuckMe's room couldn't be read
    room_logged = false,
    pay_at = 0.0,
}
Cover.Loot = Loot

local function peek(addr: number, n: number): buffer?
    local ok, b = pcall(vise.memory.read, addr, n)
    return if ok and b ~= nil then b :: buffer else nil
end

local function peek_u64(b: buffer, off: number): number
    return buffer.readu32(b, off) + buffer.readu32(b, off + 4) * 4294967296
end

-- The image's address, worked out once.
local function image_base(me: string): number?
    if Loot.base == nil then
        people_near(me)
        local kind = Cover.array_type
        if kind == nil then
            return nil -- nobody near to have a list of: asked again later
        end
        local base = kind - ARRAY_TYPE
        local head = if base > 0 and base % 65536 == 0 then peek(base, 0x90) else nil
        local good = head ~= nil and buffer.readu16(head, 0) == 0x5A4D and buffer.readu32(head, 0x3C) == 0x78
            and buffer.readu32(head, 0x80) == BUILD_STAMP
        Loot.base = if good then base else false
        log("roles: " .. (if good then "registers can be read" else "not a game version collectors know"))
    end
    return if type(Loot.base) == "number" then Loot.base else nil
end

local function place_near(me: string, here: Pos): Place?
    local base = image_base(me)
    if base == nil then
        return nil
    end
    local ok, hash = call("SCRIPT::_GET_NEAREST_ROBBERY_SITE", "v3,f32,b,b->u32", here.x, here.y, here.z, Loot.NEAR_M,
        false, false)
    if not ok or type(hash) ~= "number" or hash == 0 then
        return nil
    end
    local nb = peek(base + PLACE_COUNT, 4)
    local n = if nb ~= nil then buffer.readu32(nb, 0) else 0
    local all = if n > 0 and n <= PLACES_MAX then peek(base + PLACES, n * 8) else nil
    if all == nil then
        return nil
    end
    for i = 0, n - 1 do
        local at = peek_u64(all, i * 8)
        local hb = if at ~= 0 then peek(at + 0x184, 4) else nil
        if hb ~= nil and buffer.readu32(hb, 0) == hash then
            return { at = at, hash = hash }
        end
    end
    return nil
end

Cover.place_near = place_near

-- Reads the place's registers; false when the place isn't there any more.
local function read_registers(place: Place, now: number): boolean
    local hb = peek(place.at + 0x184, 4)
    local head = peek(place.at + 0x40, 16)
    if hb == nil or head == nil or buffer.readu32(hb, 0) ~= place.hash then
        return false
    end
    local n = buffer.readu16(head, 8)
    local list = if n > 0 and n <= 64 then peek(peek_u64(head, 0), n * 8) else nil
    if list == nil then
        return n == 0
    end
    for i = 0, n - 1 do
        local at = peek_u64(list, i * 8)
        local nb = if at ~= 0 then peek(at + 0xE4, 4) else nil
        local stacks = if nb ~= nil then buffer.readu32(nb, 0) else 0
        local body = if stacks > 0 and stacks <= 32 then peek(at + 0xE8, stacks * 0x28) else nil
        local left, out = 0, 0
        local known = Loot.registers[i]
        if body == nil and known ~= nil and known.left > 0 then
            continue -- can't be read just now (being unloaded, say): not the same as emptied
        end
        local done = Loot.done[place.hash]
        if done ~= nil and done[i] then
            body = nil -- filled up again by the game
        end
        if body ~= nil then
            for k = 0, stacks - 1 do
                local where = buffer.readu32(body, k * 0x28 + 0xC)
                local dollars = math.max(0, buffer.readi32(body, k * 0x28 + 4))
                left += if where ~= TAKEN then dollars else 0
                out += if where == ON_COUNTER then dollars else 0
            end
            if left == 0 then
                done = done or {}
                done[i] = true
                Loot.done[place.hash] = done
            end
        end
        local r = Loot.registers[i]
        if r == nil then
            Loot.registers[i] = { left = left, at = -math.huge, out = out }
            continue
        end
        if r.left ~= left then
            local theirs = false
            for _, j in Loot.jobs do
                theirs = theirs or j.i == i
            end
            if left < r.left and not theirs then
                L.Give.you_took()
            end
            r.left, r.at = left, now
        end
        if out > r.out then
            -- A teller is putting money out: worth going back for, and no one there is stuck.
            Loot.skip[i] = nil
            for _, j in Loot.jobs do
                if j.i == i then
                    j.moved = now
                end
            end
            if r.out == 0 then
                log(string.format("roles: a teller is putting register %d's money on the counter", i))
            end
        end
        r.out = out
    end
    return true
end

local function is_vaulting(ped: string): boolean
    local okv, vaulting = call("PED::IS_PED_VAULTING", "h->b", ped)
    if okv and vaulting == true then
        return true
    end
    local okc, climbing = call("PED::IS_PED_CLIMBING", "h->b", ped)
    return okc and climbing == true
end

-- Off the register: free for whatever comes next.
local function stop_job(l: Live, why: string, clear: boolean)
    local j = Loot.jobs[l]
    if j == nil then
        return
    end
    Loot.jobs[l] = nil
    l.looting_until, l.engaged_until = nil, nil
    if exists(j.ped) then
        call("PED::_CLEAR_PED_PATH_PROFILE_OVERRIDE", "h->", j.ped)
        call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", j.ped, false)
        if clear and l.ped == j.ped then
            NpcDirector.clear_tasks(j.ped, false)
        end
    end
    log(string.format("roles: %s off register %d after %.0f s, $%d in it (%s); $%d on them", l.m.id, j.i,
        vise.time.clock() - j.from, j.left, why, l.take or 0))
end

local function stop_looting(why: string, clear: boolean)
    for _, l in crew do
        stop_job(l, why, clear)
    end
    if Loot.place ~= nil then
        log("roles: robbery over (" .. why .. ")")
    end
    Loot.place, Loot.from, Loot.out_at, Loot.said_done = nil, nil, nil, false
    table.clear(Loot.registers)
    table.clear(Loot.skip)
end

local function in_fight(ped: string): boolean
    local ok, yes = call("PED::IS_PED_IN_COMBAT", "h,h->b", ped, L.NO_ENTITY_HANDLE)
    return ok and yes == true
end

local function badly_hurt(ped: string): boolean
    local okh, hp = call("ENTITY::GET_ENTITY_HEALTH", "h->i32", ped)
    local okm, max = call("ENTITY::GET_ENTITY_MAX_HEALTH", "h->i32", ped)
    return okh and okm and type(hp) == "number" and type(max) == "number" and max > 0 and hp < max * Loot.HURT
end

local function send_to(l: Live, place: Place, i: number, again: boolean): boolean
    local ped, none = l.ped :: string, L.NO_ENTITY_HANDLE
    call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", ped, true) -- shots don't pull them away
    if again or l.covering ~= nil or in_fight(ped) then
        NpcDirector.clear_tasks(ped, false)
    end
    l.covering = nil
    local okp, errp = call("PED::_SET_PED_PATH_PROFILE", "h,u32->", ped, OVER_THE_COUNTER)
    if not okp then
        log("roles: no vaulting for " .. l.m.id .. ": " .. tostring(errp))
    end
    local out = Loot.registers[i].out
    local ok, err
    if again and out > 0 then
        ok, err = call("TASK::_STUFF_ROBBERY_ITEM_FROM_OBJECT", "h,u32,i32,i32,h,h->", ped, place.hash, REGISTER, i,
            none, none)
    else
        ok, err = call("TASK::_STUFF_ROBBERY_ITEM_FOR_PED", "h,i32,u32,i32,i32,h,h,u32,f32,b->", ped, 2, place.hash,
            REGISTER, i, none, none, LOOT_EVENT, -1.0, false)
    end
    log(string.format("roles: %s %s register %d ($%d, $%d of it on the counter)%s", l.m.id,
        if not again then "goes for" elseif out > 0 then "told another way:" else "told again:", i,
        Loot.registers[i].left, out, if ok then "" else " (refused: " .. tostring(err) .. ")"))
    return ok
end

-- The first register with money left that nobody's on; one with money out on the counter before any other.
local function free_register(now: number): number?
    local taken: { [number]: boolean } = {}
    for _, j in Loot.jobs do
        taken[j.i] = true
    end
    local i, best = 0, nil :: number?
    while Loot.registers[i] ~= nil do
        local r = Loot.registers[i]
        if r.left > 0 and not taken[i] and now - r.at > Loot.BUSY_S and now >= (Loot.skip[i] or 0) then
            if r.out > 0 then
                return i
            end
            best = best or i
        end
        i += 1
    end
    return best
end

local function work(l: Live, place: Place, now: number)
    local ped = l.ped :: string
    local j = Loot.jobs[l]
    if j ~= nil and j.ped ~= ped then
        stop_job(l, "gone", false)
        j = nil
    end
    if badly_hurt(ped) then
        stop_job(l, "badly hurt", true)
        return -- back to it once they've healed past that
    end
    if j ~= nil then
        if not j.vaulted and is_vaulting(ped) then
            j.vaulted = true
            log(string.format("roles: %s goes over the counter to register %d", l.m.id, j.i))
        end
        local left = Loot.registers[j.i].left
        if left < j.left then
            if l.take_ped ~= ped then
                l.take, l.take_ped = 0, ped
            end
            l.take = (l.take or 0) + j.left - left
            j.left, j.moved = left, now
        end
        if left <= 0 then
            stop_job(l, "empty", false)
        elseif now - j.moved > Loot.STUCK_S then
            local okt, on_it = call("TASK::GET_IS_TASK_ACTIVE", "h,i32->b", ped, LOOT_TASK)
            log(string.format("roles: %s stuck at register %d (looting task %s)", l.m.id, j.i,
                if okt then tostring(on_it) else "?"))
            j.tries += 1
            if j.tries >= 2 then
                Loot.skip[j.i] = now + Loot.SKIP_S
                stop_job(l, "stuck", true)
            else
                j.moved, j.sent = now, now
                send_to(l, place, j.i, true)
            end
        elseif now - j.sent > Loot.PULLED_S and in_fight(ped) then
            log(string.format("roles: a fight pulled %s off register %d", l.m.id, j.i))
            j.sent = now
            send_to(l, place, j.i, false)
        end
    end
    if Loot.jobs[l] == nil then
        local i = free_register(now)
        if i == nil then
            return
        end
        if not send_to(l, place, i, false) then
            call("PED::_CLEAR_PED_PATH_PROFILE_OVERRIDE", "h->", ped)
            call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", ped, false)
            Loot.skip[i] = now + Loot.SKIP_S
            return
        end
        Loot.jobs[l] = { i = i, left = Loot.registers[i].left, moved = now, tries = 0, from = now, ped = ped, sent = now }
    end
    l.looting_until, l.engaged_until = now + 2, now + 2
end

local function collect(everyone: { Live }, me: string, now: number)
    if now < Loot.next_at then
        return
    end
    Loot.next_at = now + Loot.STEP_S
    local collectors = {} :: { Live }
    for _, l in everyone do
        if Cover.role(l).id == "collect" then
            table.insert(collectors, l)
        end
    end
    local here = pos_of(me)
    if here == nil then
        return
    end
    local place = Loot.place
    if place == nil then
        if #collectors == 0 or Cover.target == nil or Cover.room == 0 or now < Loot.look_at then
            return
        end
        Loot.look_at = now + 3
        place = place_near(me, here)
        if place == nil or Loot.finished[place.hash] then
            return
        end
        Loot.place, Loot.from, Loot.indoors, Loot.out_at = place, here, true, nil
        log(string.format("roles: robbing 0x%08X with %d to collect", place.hash, #collectors))
    end
    -- You walked out, or it unloaded: they come with you.
    Loot.out_at = if Loot.indoors and Cover.room == 0 then Loot.out_at or now else nil
    if (Loot.out_at ~= nil and now - (Loot.out_at :: number) > 1.5) or distance(here, Loot.from :: Pos) > Loot.FAR_M then
        stop_looting("you left", true)
        return
    end
    if not read_registers(place, now) then
        stop_looting("the place is gone", true)
        return
    end
    for l in table.clone(Loot.jobs) do
        if not table.find(collectors, l) then
            stop_job(l, "not collecting", l.phase == "with_you")
        end
    end
    for _, l in collectors do
        if (l.looting_until or 0) <= now or Loot.jobs[l] ~= nil then
            work(l, place, now)
        end
    end
    if not Loot.said_done and #collectors > 0 and next(Loot.registers) ~= nil then
        for _, r in Loot.registers do
            if r.left > 0 then
                return
            end
        end
        Loot.said_done = true
        Loot.finished[place.hash] = true
        L.Notice.show("The registers are empty.", 4)
    end
end

-- Your wanted stars; nil when they can't be read.
local function stars_of(me: string): number?
    local ok, stars = call("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", me)
    return if ok and type(stars) == "number" then stars else nil
end

-- What they collected, held till you send them home.
local function owe(l: Live)
    local take = l.take or 0
    l.saved.owed = (l.saved.owed or 0) + take
    L.store(l.m, l.saved)
    log(string.format("roles: %s holds $%d ($%d in all)", l.m.id, take, l.saved.owed :: number))
    l.take, l.take_ped = nil, nil
end

-- Sent home (or gone home some other way): off to the fence with what they're holding.
local function start_fencing()
    local names, gross, net = {}, 0, 0
    for _, l in crew do
        local owed = l.saved.owed or 0
        if owed > 0 and (l.phase == "leaving" or l.phase == "home") then
            local yours = math.max(1, math.floor(owed * (1 - Loot.CUT) + 0.5))
            l.saved.owed = nil
            l.saved.fence = (l.saved.fence or 0) + yours
            l.saved.fence_at = L.now_s() + Loot.FENCE_S + math.random(0, Loot.FENCE_MORE_S)
            L.store(l.m, l.saved)
            Loot.full_said[l] = nil
            log(string.format("roles: %s fences $%d, $%d of it yours", l.m.id, owed, yours))
            table.insert(names, l.m.name)
            gross += owed
            net += yours
        end
    end
    if #names > 0 then
        local who = if #names == 1 then names[1] .. " is"
            else table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names] .. " are"
        L.Notice.show(string.format("%s off to fence %s. You get %s on BuckMe when it's done.", who,
            Cash.format(gross), Cash.format(net)), 7)
    end
end

-- What BuckMe still takes. nil: can't tell right now; huge: can't tell at all.
local function buckme_room(): number?
    local ok, room = ViseHelpers.get_bank_room()
    if ok then
        Loot.no_room_read = 0
        return room
    end
    Loot.no_room_read += 1
    return if Loot.no_room_read > 6 then math.huge else nil
end

-- Sends you your part of what's been fenced, one of them at a time. Only what BuckMe has
-- room for: the rest stays with them till there's more.
local function send_shares(now: number)
    if now < Loot.pay_at then
        return
    end
    Loot.pay_at = now + 0.5
    if not Loot.room_logged then
        local ok, room = ViseHelpers.get_bank_room()
        if ok then
            Loot.room_logged = true
            log(string.format("roles: BuckMe has room for $%d", room))
        end
    end
    start_fencing()
    local today = L.now_s()
    local who: Live? = nil
    for _, l in crew do
        local s = l.saved
        if s.fence ~= nil and (l.phase == "leaving" or l.phase == "home") then
            -- Never further off than it can be, whatever the clock did.
            local left = math.min((s.fence_at or 0) - today, Loot.FENCE_S + Loot.FENCE_MORE_S)
            s.fence_at = today + left
            if left <= 0 and (who == nil or (Loot.full_said[who] and not Loot.full_said[l])) then
                who = l
            end
        end
    end
    local me = player_ped()
    local stars = if me ~= nil and not is_dead(me) then stars_of(me) else nil
    if who == nil or stars ~= 0 or Loot.place ~= nil or L.on_mission() or L.screen_busy() then
        Loot.clear_from = nil
        return
    end
    Loot.clear_from = Loot.clear_from or now
    if now - (Loot.clear_from :: number) < Loot.CLEAR_S then
        return
    end
    local l = who :: Live
    local yours = l.saved.fence :: number
    local room = buckme_room()
    if room == nil then
        Loot.pay_at = now + 5
        return
    end
    if room < math.min(yours, Loot.MIN_SEND) then
        Loot.pay_at = now + 10
        if not Loot.full_said[l] then
            Loot.full_said[l] = true
            log(string.format("roles: %s can't send $%d, BuckMe has room for $%d", l.m.id, yours, room))
            L.Notice.show(string.format("Your BuckMe account is full. %s will send your %s when there's room.",
                l.m.name, Cash.format(yours)), 7)
        end
        return
    end
    local sum = math.min(yours, math.floor(room))
    local paid = Cash.add("bank", sum, "crew: fenced by " .. l.m.id)
    local rest = yours - sum
    log(string.format("roles: %s sends $%d on BuckMe, $%d still to come (%s)", l.m.id, sum, rest,
        if paid.ok then "paid" else tostring(paid.reason)))
    if not paid.ok then
        Loot.pay_at = now + 10
        return
    end
    l.saved.fence = if rest > 0 then rest else nil
    l.saved.fence_at = if rest > 0 then l.saved.fence_at else nil
    L.store(l.m, l.saved)
    L.bank_read.at = -1
    Loot.pay_at = now + 7 -- one notice at a time
    Loot.full_said[l] = if rest > 0 then true else nil
    if paid.to_wallet ~= nil then
        L.Notice.show(string.format("%s sent you %s. BuckMe was full, so %s of it came in cash.", l.m.name,
            Cash.format(sum), Cash.format(paid.to_wallet)), 6)
    elseif rest > 0 then
        L.Notice.show(string.format("%s sent you %s on BuckMe. It's full now, so you get the other %s when there's room.",
            l.m.name, Cash.format(sum), Cash.format(rest)), 7)
    else
        L.Notice.show(string.format("%s fenced the take and sent you %s on BuckMe.", l.m.name, Cash.format(sum)), 6)
    end
end

-- Out of the place: collectors get the money out of their bags before a dye pack ruins it.
local function pass_money(now: number)
    local out = Loot.gone_out_at ~= nil and now - (Loot.gone_out_at :: number) > 1.5
    local waiting = false
    for _, l in crew do
        local ped, take, p = l.ped, l.take or 0, Loot.passing[l]
        if take <= 0 or ped == nil or l.take_ped ~= ped or not exists(ped) or is_dead(ped) then
            Loot.passing[l] = nil
            continue
        end
        if p == nil or p.ped ~= ped then
            p = { ped = ped, tries = 0, at = 0, gone = false, said = false }
            Loot.passing[l] = p
        end
        local busy = Loot.jobs[l] ~= nil or (L.Give.giving ~= nil and L.Give.giving.l == l)
        if not (out or p.gone) or busy or p.said then
            continue
        end
        if L.Give.loaded[ped] then
            p.said = true
            log(string.format("roles: %s has a bag with your money, keeps the $%d till you take it or they go home", l.m.id, take))
            L.Notice.show(string.format("%s still has your bag. Take it back before a dye pack goes off.", l.m.name), 6)
            continue
        end
        waiting = true
        if now < p.at then
            continue
        end
        p.at = now + 0.5
        if L.Give.has_bag(ped) then
            if p.tries >= 4 then
                p.said = true
                log(string.format("roles: %s's bag can't be removed, keeps the $%d till they go home", l.m.id, take))
                continue
            end
            p.tries += 1
            local ok, bag = call("PED::_GET_FIRST_ENTITY_PED_IS_CARRYING", "h->h", ped)
            if ok and type(bag) == "string" then
                local held = L.Give.contents(bag)
                -- Only removes what a script owns, and blanks the handle when it did.
                call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", bag, true, true)
                local b = buffer.fromstring(bag)
                local okd, err = call("ENTITY::_DELETE_CARRIABLE", "buf->", b)
                local blank = okd and buffer.readu32(b, 0) == 0 and buffer.readu32(b, 4) == 0
                p.gone = p.gone or blank
                log(string.format("roles: %s's bag %s (game: %s)", l.m.id, if blank then "removed" else "still there", held))
                if not okd then
                    log("roles: bag not removed: " .. tostring(err))
                end
            end
        elseif p.gone then
            L.Give.yours[ped] = nil
            owe(l)
            Loot.passed += take
        else
            log(string.format("roles: %s has no bag any more, $%d lost", l.m.id, take))
            L.Notice.show(string.format("%s lost the bag with the money.", l.m.name), 5)
            l.take, l.take_ped = nil, nil
        end
    end
    if Loot.passed > 0 and not waiting then
        L.Notice.show(string.format("Your crew has %s from the registers. Send them home and they'll fence it.",
            Cash.format(Loot.passed)), 6)
        Loot.passed = 0
    end
end

-- They're going home, and the bag goes with them: whatever they collected themselves gets
-- fenced. (Taken off them first, it's in your hands.)
function Cover.settle(l: Live)
    stop_job(l, "going home", false)
    local ped, take, p = l.ped, l.take or 0, Loot.passing[l]
    if take > 0 and ped ~= nil and l.take_ped == ped and exists(ped) and not is_dead(ped)
        and (L.Give.has_bag(ped) or (p ~= nil and p.ped == ped and p.gone)) then
        owe(l)
    end
    Loot.passing[l] = nil
    l.take, l.take_ped = nil, nil
end

-- A new job for them, from now: mid-robbery they drop what they're doing and take it up.
function Cover.set_role(l: Live, id: string)
    if Cover.role(l).id == id then
        return
    end
    l.saved.role = if id == "backup" then nil else id
    L.store(l.m, l.saved)
    log(string.format("roles: %s is %s", l.m.id, id))
    stop_job(l, "new role", true)
    stand_down(l, "new role")
    L.refresh_page()
end

-- Who each follower covers: the people around your target, nearest first, one
-- each; anyone left over covers your target.
local function assign(team: { Live }, me: string, target: string)
    local here, at = pos_of(me), pos_of(target)
    if here == nil or at == nil then
        return
    end
    -- Whoever has the door for a role watches it. Failing that, with two or more of them inside,
    -- the one nearest it (or already on it), but never someone on crowd control.
    local d = Cover.door
    local posted = {} :: { Live }
    for _, l in team do
        if Cover.role(l).id == "door" then
            table.insert(posted, l)
        end
    end
    if #posted == 0 and #team >= 2 then
        for _, l in team do
            if Cover.role(l).id ~= "crowd" then
                table.insert(posted, l)
            end
        end
    end
    if #posted > 0 and d ~= nil and Cover.room ~= 0 and d.room == Cover.room and distance(here, d) <= 30 then
        local watcher, best = nil :: Live?, math.huge
        for _, l in posted do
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
        -- Out for a while: next time you go in is a new visit.
        Loot.gone_out_at = if room == 0 then Loot.gone_out_at or now else nil
        if Loot.gone_out_at ~= nil and now - (Loot.gone_out_at :: number) > Loot.LEFT_S then
            table.clear(Loot.done)
            table.clear(Loot.finished)
        end
    end
    pass_money(now)
    send_shares(now)
    if me ~= nil and not is_dead(me) then
        show_backs(me, now)
    end
    local everyone = if me ~= nil and not is_dead(me) and not L.on_mission() then on_foot(me) else {}
    if me == nil or #everyone == 0 then
        if Loot.place ~= nil then
            stop_looting("no one with you", false)
        end
        if Cover.target ~= nil then
            for _, l in crew do
                stand_down(l, "no one with you")
            end
            Cover.target, Cover.fired = nil, false
        end
        return
    end
    collect(everyone, me, now)
    local team = free_of(everyone, now)
    -- You fired: they go for whoever you were aiming at.
    local okf, firing = call("PED::IS_PED_SHOOTING", "h->b", me)
    if okf and firing == true and Cover.target ~= nil and not Cover.fired then
        local t = Cover.target :: string
        Cover.fired = true
        if exists(t) and not is_dead(t) then
            log("cover: you fired")
            engage(team, t) -- not whoever's on a register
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
            Loot.next_at = 0 -- collectors go straight to work, not to cover someone first
            collect(everyone, me, now)
            team = free_of(everyone, now)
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
