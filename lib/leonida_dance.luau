--!strict
-- Living Leonida: followers dancing when you do.
--
-- Start dancing and the crew with you join in where they stand, a second or so
-- apart, in the same style (hip-hop, techno, rock, latin) with a move of their
-- own. Stop, and they stop and walk with you again. A fight, a car, aiming or
-- walking off ends it too.
--
-- The dances are the game's own scenarios. Which one someone is doing comes from
-- _GET_SCENARIO_TYPE_OF_POINT_PED_IS_USING (ped -> type hash, 0x6C8555B7 = none).
-- Your own dancing (the prompt on a dance floor) isn't one of them. The game gives
-- you another way of moving for it, "edm_dancing", whose name it keeps on you. The
-- game won't load that one for followers, so they do standing dances in its style.
--
-- Also here: what they do on a boat. Stand about on deck with the boat (nearly) still
-- and they settle in: the boat's own seats, sunbeds and railings if it has any, else a
-- smoke, a drink, a sit-down or some fishing where they stand. Walk off and they follow.
-- The same in a club, which is anywhere several people are dancing or there's a DJ: free
-- stools, sofas and places at the bar near you, else a drink, a smoke or a dance.

local L = require("leonida_core")
local NpcDirector = require("npc_director")
local VehicleHelpers = require("vehicle_helpers")

local call, crew, distance, exists = L.call, L.crew, L.distance, L.exists
local is_dead, log, player_ped, pos_of = L.is_dead, L.log, L.player_ped, L.pos_of

type Live = L.Live
type Move = { name: string, hash: number, energy: number }
type Dancer = { ped: string, style: string, stage: string, at: number, move: Move?, tries: number,
    waits: number, since: number? } -- since: when they really started
type Spot = { point: string, name: string, x: number, y: number, z: number, bad: boolean? }
type Mate = { ped: string, stage: string, at: number, till: number, name: string, kind: string, spot: Spot?,
    off: number, far: number, on_at: number, walk_till: number?, warped: boolean? }

local function hash_of(name: string): number
    return bit32.band(vise.joaat(name), 0xFFFFFFFF)
end

local ENERGY = { low = 1, med = 2, high = 3, max = 4 }

-- What followers do, by style.
local MOVES: { [string]: { Move } } = {}
for style, names in {
    hiphop = { "stand_dance_hiphop_low", "stand_dance_hiphop_med", "stand_dance_hiphop_high" },
    techno = { "stand_dance_techno_low", "stand_dance_techno_med", "stand_dance_techno_high", "stand_dance_techno_max",
        "stand_dance_techno_handsinair_low", "stand_dance_techno_handsinair_med", "stand_dance_techno_handsinair_high",
        "stand_dance_techno_handsinair_max" },
    rock = { "stand_dance_rock_low", "stand_dance_rock_med", "stand_dance_rock_high", "stand_dance_rock_max" },
    latin = { "stand_dance_latin_low", "stand_dance_latin_med", "stand_dance_latin_high" },
} do
    MOVES[style] = {}
    for _, name in names do
        local last = string.match(name, "_(%a+)$") :: string
        table.insert(MOVES[style], { name = name, hash = hash_of(name), energy = ENERGY[last] or 2 })
    end
end

-- Every dance the game has a name for, to recognise yours.
local KNOWN: { [number]: { name: string, style: string, energy: number } } = {}
for _, name in {
    "lean_bar_front_dance_rock_med", "lean_bar_onback_dance_drink_rock_med", "lean_booth_dance_twerk",
    "lean_railing_dance_twerk", "lean_railing_front_dance_hiphop_med",
    "lean_railing_front_dance_hiphop_withproprhand_low", "lean_railing_front_dance_sexy",
    "lean_railing_front_dance_techno_med", "lean_railing_onback_dance_drink_rock_med",
    "lean_railing_onback_dance_hiphop_withproprhand_low", "lean_railing_onback_dance_techno_low",
    "lean_railing_onright_dance_hiphop_med", "stand_dance_drunk_med", "stand_dance_hiphop_cringe_med",
    "stand_dance_hiphop_high", "stand_dance_hiphop_low", "stand_dance_hiphop_med", "stand_dance_hiphop_sexy_high",
    "stand_dance_hiphop_sexy_low", "stand_dance_hiphop_sexy_max", "stand_dance_hiphop_sexy_med",
    "stand_dance_hiphop_smoke", "stand_dance_hiphop_withproprhand_low", "stand_dance_hiphop_withproprhand_med",
    "stand_dance_latin_cellphone_low", "stand_dance_latin_drink_low", "stand_dance_latin_drink_med",
    "stand_dance_latin_high", "stand_dance_latin_low", "stand_dance_latin_med",
    "stand_dance_latin_sexy_cellphone_high", "stand_dance_latin_sexy_cellphone_low",
    "stand_dance_latin_sexy_drink_low", "stand_dance_latin_sexy_handsinair_high", "stand_dance_latin_sexy_high",
    "stand_dance_latin_sexy_low", "stand_dance_rock_drink_high", "stand_dance_rock_drink_low",
    "stand_dance_rock_drink_max", "stand_dance_rock_drink_med", "stand_dance_rock_high", "stand_dance_rock_low",
    "stand_dance_rock_max", "stand_dance_rock_med", "stand_dance_rock_sexy_high", "stand_dance_rock_sexy_low",
    "stand_dance_rock_sexy_max", "stand_dance_rock_sexy_med", "stand_dance_techno_cringe_high",
    "stand_dance_techno_cringe_max", "stand_dance_techno_cringe_med", "stand_dance_techno_handsinair_high",
    "stand_dance_techno_handsinair_low", "stand_dance_techno_handsinair_max", "stand_dance_techno_handsinair_med",
    "stand_dance_techno_high", "stand_dance_techno_low", "stand_dance_techno_max", "stand_dance_techno_med",
    "stand_dance_techno_sexy_high", "stand_dance_techno_sexy_low", "stand_dance_techno_sexy_max",
    "stand_dance_techno_sexy_med", "stand_dance_twerk",
} do
    local style = "hiphop" -- drunk, twerk and the rest
    for s in MOVES do
        if string.find(name, "_" .. s, 1, true) then
            style = s
        end
    end
    KNOWN[hash_of(name)] = { name = name, style = style, energy = ENERGY[string.match(name, "_(%a+)$") or ""] or 2 }
end

local Dance = {
    STEP_S = 0.2, -- how often it looks
    NEAR_M = 12.0, -- who joins in
    FAR_M = 16.0, -- you've walked off
    JOIN_MIN_S = 0.8, JOIN_MAX_S = 3.0, -- after you start, each joins within this window
    STOP_S = 0.8, -- not dancing this long counts as stopped
    CHECK_S = 3.0, -- then see that they really are dancing
    next_at = 0.0,
    style = nil :: string?, energy = 2, -- what you're dancing
    seen_at = 0.0, -- last moment you were dancing
    said = 0, -- the last dance logged
    AROUND_M = 12.0, -- whose dancing sets the style
    floor = nil :: string?, -- the dance floor dance you're doing
    COUNTS_S = 15.0, -- dancing with you this long is something they may text about
    force = nil :: string?, -- test tools: act as if you dance this style
    dancers = {} :: { [Live]: Dancer },
    mates = {} :: { [Live]: Mate }, -- settled in on a boat
}
L.Dance = Dance

-- Whether this member is dancing (their follow task is left alone then).
function Dance.holds(l: Live): boolean
    return Dance.dancers[l] ~= nil or Dance.mates[l] ~= nil
end

-- The name of a dance from its type hash, for the log.
function Dance.name_of(hash: number): string?
    local k = KNOWN[hash]
    return if k ~= nil then k.name else nil
end

function Dance.type_of(ped: string): number
    local ok, hash = call("TASK::_GET_SCENARIO_TYPE_OF_POINT_PED_IS_USING", "h->u32", ped)
    return if ok and type(hash) == "number" then hash else 0
end

local MOTION_KEY = 0x739C90E9 -- "motiontypename"

-- Ways of moving that are dances. Only "edm_dancing" has been seen in game; the
-- others are likely names for the other kinds of music, harmless if they don't exist.
local MOTIONS = {} :: { [number]: { style: string, name: string } }
for style, kinds in {
    techno = "edm techno house trance dubstep electronic rave",
    hiphop = "hiphop hip_hop trap rap rnb twerk dancehall",
    rock = "rock punk metal country",
    latin = "latin reggaeton salsa bachata merengue cumbia",
    any = "club pop disco funk party", -- as the people around you
} do
    for _, kind in string.split(kinds, " ") do
        MOTIONS[hash_of(kind .. "_dancing")] = { style = style, name = kind }
    end
end

-- The name (hash) of how `ped` is moving, 0 when unknown.
function Dance.motion_of(ped: string): number
    local ok, v = call("PED::_GET_PED_BLACKBOARD_HASH", "h,u32->u32", ped, MOTION_KEY)
    return if ok and type(v) == "number" then v else 0
end

-- The style most people around you are dancing (hip-hop when nobody is).
local function style_around(me: string, here: L.Pos): (string, number)
    local count: { [string]: number }, energy: { [string]: number } = {}, {}
    local best = nil :: string?
    for _, ped in L.people_near(me) do
        local k = KNOWN[Dance.type_of(ped)]
        local p = if k ~= nil then pos_of(ped) else nil
        if k ~= nil and p ~= nil and distance(here, p) <= Dance.AROUND_M then
            count[k.style] = (count[k.style] or 0) + 1
            energy[k.style] = (energy[k.style] or 0) + k.energy
            if best == nil or count[k.style] > count[best] then
                best = k.style
            end
        end
    end
    if best == nil then
        return "hiphop", 2
    end
    return best, math.floor(energy[best] / count[best] + 0.5)
end

local function fighting(ped: string): boolean
    local ok, yes = call("PED::IS_PED_IN_COMBAT", "h,h->b", ped, L.NO_ENTITY_HANDLE)
    return ok and yes == true
end

-- With you, on foot, and nothing more pressing going on.
local function free(l: Live): boolean
    local ped = l.ped
    return l.phase == "with_you" and l.partner_follow == true and l.covering == nil and l ~= L.exploring
        and (l.engaged_until or 0) <= vise.time.clock() and ped ~= nil and exists(ped) and not is_dead(ped)
        and not fighting(ped) and VehicleHelpers.current_vehicle(ped) == nil and not L.Reply.holds(l)
end

-- A move in your style near your energy, not one someone else is doing if it can be helped.
local function pick(style: string, energy: number, not_this: Move?): Move
    local taken: { [string]: boolean } = {}
    for _, d in Dance.dancers do
        if d.move ~= nil then
            taken[d.move.name] = true
        end
    end
    local best, best_score = {} :: { Move }, math.huge
    for _, m in MOVES[style] do
        local score = math.max(0, math.abs(m.energy - energy) - 1) + (if taken[m.name] then 2 else 0)
            + (if m == not_this then 10 else 0)
        if score < best_score then
            best, best_score = { m }, score
        elseif score == best_score then
            table.insert(best, m)
        end
    end
    return best[math.random(#best)]
end

local function join_time(now: number): number
    return now + Dance.JOIN_MIN_S + math.random() * (Dance.JOIN_MAX_S - Dance.JOIN_MIN_S)
end

-- `clear`: end the move too (not when a fight or a car has already replaced it).
local function leave(l: Live, clear: boolean, why: string)
    local d = Dance.dancers[l]
    if d == nil then
        return
    end
    Dance.dancers[l] = nil
    if d.since ~= nil and vise.time.clock() - d.since >= Dance.COUNTS_S then
        L.Texts.happened(l.m.id, "dance")
    end
    if clear and d.stage ~= "waiting" and exists(d.ped) then
        NpcDirector.clear_tasks(d.ped, false)
    end
    if d.stage ~= "waiting" then
        log(string.format("dance: %s stops (%s)", l.m.id, why))
    end
end

local function step(l: Live, d: Dancer, now: number)
    if now < d.at then
        return
    end
    if d.stage == "waiting" or d.stage == "changing" then
        local m = pick(d.style, Dance.energy, d.move)
        d.move, d.stage, d.at, d.waits = m, "starting", now + Dance.CHECK_S, 0
        local ok = NpcDirector.set_scenario(d.ped, m.hash, { keep_blocking = true })
        log(string.format("dance: %s does %s%s", l.m.id, m.name, if ok then "" else " (refused)"))
    elseif d.stage == "starting" then
        local m = d.move :: Move
        local doing = Dance.type_of(d.ped)
        if doing == m.hash then
            d.stage, d.since = "dancing", d.since or now
            log(string.format("dance: %s is dancing", l.m.id))
        elseif KNOWN[doing] ~= nil and d.waits < 6 then
            d.waits += 1 -- still finishing the last move
            d.at = now + 1
        elseif d.tries < 2 then
            d.tries += 1
            d.stage = "changing" -- another move
            log(string.format("dance: %s isn't doing it (0x%08X), trying another", l.m.id, doing))
        else
            d.stage = "dancing" -- left as they are until you stop
            log(string.format("dance: %s isn't doing it (0x%08X)", l.m.id, doing))
        end
    elseif d.stage == "stopping" then
        leave(l, true, "you stopped")
    end
end

-- On a boat -------------------------------------------------------------------

local Deck = {
    SETTLE_S = 4.0, SETTLE_M = 3.0, -- you've stayed within this of one spot for this long
    NEAR_M = 14.0, FAR_M = 16.0, -- who settles in; how far you walk before they come along
    SLOW = 1.0, FAST = 2.5, -- boat speed (m/s) they start at, and the one that ends it
    LOOK_M = 20.0, -- how far around you the boat's own spots are looked for
    WALK_S = 8.0, -- to reach a spot on foot, then they're put on it
    GRACE_S = 2.0, -- a hop or a stumble doesn't count as leaving the boat
    on = false, on_at = -math.huge, find_at = 0.0, said = false,
    boat = nil :: string?, spots = {} :: { Spot }, look = 0, fast_s = 0.0,
    spot_at = nil :: L.Pos?, since = 0.0,
    club = false, club_at = -math.huge, dancers_at = -math.huge, looked_from = nil :: L.Pos?,
    CLUB_M = 22.0, CLUB_STAY_S = 20.0, -- how near the dancing is; how long a lull may last
    CLUB_LOOK_M = 12.0, CLUB_WALK_S = 20.0,
    bad = {} :: { [string]: boolean }, -- didn't take on this game: not tried again
}
Dance.Deck = Deck

-- Spots a boat can come with, by the game's names for what's done there.
local SPOTS = string.split("sit_ledge_fishing sit_armchair_fishing stand_fishing sit_sunbathe sit_chair sit_chair_drink "
    .. "sit_chair_smoke sit_chairmuskoka sit_chair_attable_drink sit_chair_noback sit_sofa_middle sit_sofa_middle_drink "
    .. "sit_sofa_middle_smoke sit_sofa_leftside sit_sofa_leftside_drink sit_sofa_leftside_smoke sit_sofa_rightside "
    .. "sit_sofa_rightside_drink sit_sofa_rightside_smoke sit_bench_drink sit_barstool sit_barstool_atbar_drink "
    .. "sit_barstool_atbar_smoke sit_ledge sit_ledge_drink sit_ledge_smoke sit_ledge_feetup sit_ledge_pool sit_railing "
    .. "lean_railing lean_railing_front lean_railing_front_drink lean_railing_front_smoke lean_railing_onback "
    .. "lean_railing_onback_drink lean_railing_onback_smoke lean_railing_onleft_drink lean_railing_onleft_smoke "
    .. "lean_railing_onright_drink lean_railing_onright_smoke lean_bar_front", " ")

-- What they do where they stand, by kind. Fishing only at the edge, facing the water.
local ON_DECK: { [string]: { string } } = {
    smoke = { "stand_smoke" },
    drink = { "stand_drink", "stand_drink_cellphone", "stand_cheer_drink" },
    sit = { "sit_ground_drink", "sit_ground_smoke", "sit_ground" },
    fish = { "stand_fishing" },
    rest = { "stand_binoculars", "stand_cellphone", "stand_armscrossed", "stand_wait" },
}
-- In a club: places looked for near you, and what they do where they stand.
local CLUB_SPOTS = string.split("sit_barstool sit_barstool_drink sit_barstool_cellphone sit_barstool_atbar_drink "
    .. "sit_barstool_atbar_smoke sit_barstool_atbar_cellphone sit_barstool_atbar_waiting "
    .. "sit_barstool_atbar_interested_left sit_barstool_atbar_interested_left_drink "
    .. "sit_barstool_atbar_interested_right sit_barstool_atbar_interested_right_drink "
    .. "sit_barstool_withback_atbar_drink sit_barstool_withback_atbar_smoke sit_barstool_withback_atbar_cellphone "
    .. "sit_barstool_withback_atbar_waiting sit_chair sit_chair_drink sit_chair_smoke sit_chair_cellphone "
    .. "sit_chair_drink_cocktailglass_posh sit_chair_attable sit_chair_attable_drink sit_chair_attable_smoke "
    .. "sit_chair_attable_cellphone sit_armchair sit_armchair_drink sit_armchair_smoke sit_sofa_middle "
    .. "sit_sofa_middle_drink sit_sofa_middle_smoke sit_sofa_leftside sit_sofa_leftside_drink sit_sofa_leftside_smoke "
    .. "sit_sofa_rightside sit_sofa_rightside_drink sit_sofa_rightside_smoke sit_sofa_interested_left "
    .. "sit_sofa_interested_right sit_bench_drink lean_bar_front lean_bar_onback lean_bar_onback_drink lean_bar_onleft "
    .. "lean_bar_onleft_drink lean_bar_onright lean_bar_onright_drink lean_counter lean_wall_back lean_wall_back_drink "
    .. "lean_wall_back_smoke lean_wall_onleft_drink lean_wall_onright_drink lean_railing_front lean_railing_front_drink "
    .. "lean_railing_onback lean_railing_onback_drink", " ")
local IN_CLUB: { [string]: { string } } = {
    drink = { "stand_drink", "stand_drink_cellphone", "stand_cheer_drink" },
    smoke = { "stand_smoke" },
    rest = { "stand_cellphone", "stand_armscrossed", "stand_generic" },
}
-- One of these going on is enough to call it a club.
local CLUB_SIGNS: { [number]: boolean } = {}
for _, name in { "prop_djbooth_hiphop", "prop_djbooth_joh", "prop_djbooth_latin", "prop_djbooth_techno",
    "dance_dj_hiphop", "stand_dance_sexy_waiting_dancer" } do
    CLUB_SIGNS[hash_of(name)] = true
end
local NO_SCENARIO = 0x6C8555B7

local function kind_of(name: string): string
    for _, k in { "dance", "fishing", "smoke", "drink", "sit" } do
        if string.find(name, k, 1, true) then
            return if k == "fishing" then "fish" else k
        end
    end
    return "rest"
end

local function on_boat(ped: string): boolean
    local ok, yes = call("PED::IS_PED_IN_ANY_BOAT", "h->b", ped)
    return ok and yes == true
end

local function speed_of(ent: string): number
    local ok, v = call("ENTITY::GET_ENTITY_SPEED", "h->f32", ent)
    return if ok and type(v) == "number" then v else math.huge
end

-- Which boat they're standing on: the nearby one the game says they're on. (Its "riding"
-- record, _GET_PED_RIDING_VEHICLE, stays empty for someone just standing on deck.)
local function boat_under(ped: string): string?
    local slot = buffer.create(8)
    if not call("PED::GET_PED_NEARBY_VEHICLES", "h,buf->", ped, slot) then
        return nil
    end
    local arr = buffer.readu32(slot, 0) + buffer.readu32(slot, 4) * 4294967296
    local head = if arr ~= 0 then vise.memory.read(arr, 0x28) else nil
    if head == nil then
        return nil
    end
    local n, size = buffer.readu32(head, 8), buffer.readu32(head, 0x10)
    if n == 0 or n > 64 or size < 16 or size > 64 then
        return nil
    end
    local body = vise.memory.read(arr + 0x28, n * size)
    if body == nil then
        return nil
    end
    for k = 0, n - 1 do
        local veh = buffer.readstring(body, k * size, 16)
        if vise.native.handle_valid(veh) then
            local ok, yes = call("PED::IS_PED_ON_SPECIFIC_VEHICLE", "h,h->b", ped, veh)
            if ok and yes == true then
                return veh
            end
        end
    end
    return nil
end

local function room_of(ent: string): number
    local ok, id = call("INTERIOR::GET_INTERIOR_FROM_ENTITY", "h->i32", ent)
    return if ok and type(id) == "number" then id else 0
end

-- Whether people are dancing around you (three or more, in the same building), or there's a DJ.
local function look_for_club(me: string, here: L.Pos, now: number)
    local ours: { [string]: boolean } = {}
    for _, l in crew do
        if l.ped ~= nil then
            ours[l.ped] = true
        end
    end
    local room, dancing, sign = room_of(me), 0, false
    local seen: { [number]: number } = {}
    for _, ped in L.people_near(me) do
        local p = if ours[ped] then nil else pos_of(ped)
        if p ~= nil and distance(here, p) <= Deck.CLUB_M and room_of(ped) == room then
            local doing = Dance.type_of(ped)
            if CLUB_SIGNS[doing] then
                sign = true
            elseif KNOWN[doing] ~= nil or MOTIONS[Dance.motion_of(ped)] ~= nil then
                dancing += 1
            end
            if doing ~= 0 and doing ~= NO_SCENARIO then
                seen[doing] = (seen[doing] or 0) + 1
            end
        end
    end
    if sign or dancing >= 3 then
        Deck.dancers_at = now
        if not Deck.club then
            local list = {}
            for doing, n in seen do
                table.insert(list, string.format("0x%08X x%d", doing, n))
            end
            log(string.format("club: you're in one (%d dancing%s; people here: %s)", dancing,
                if sign then ", a DJ" else "", table.concat(list, " ")))
        end
    end
    Deck.club = now - Deck.dancers_at <= Deck.CLUB_STAY_S
end

local function kinds_here(): { string }
    return if Deck.boat == nil and Deck.club then CLUB_SPOTS else SPOTS
end

-- Looks for the boat's own spots, or the club's near you, a few kinds at a time.
local function look_for_spots(boat: string?, here: L.Pos)
    local kinds = kinds_here()
    if Deck.look >= #kinds then
        return
    end
    for _ = 1, 5 do
        Deck.look += 1
        local name = kinds[Deck.look]
        if name == nil then
            break
        end
        local ok, point = call("TASK::FIND_SCENARIO_OF_TYPE_HASH", "v3,u32,f32,b,b->h", here.x, here.y, here.z,
            hash_of(name), if boat ~= nil then Deck.LOOK_M else Deck.CLUB_LOOK_M, false, false)
        if ok and type(point) == "string" and point ~= L.NO_ENTITY_HANDLE then
            local ok_e, owner = call("TASK::_GET_SCENARIO_POINT_ENTITY", "h->h", point)
            local ok_c, x, y, z = call("TASK::_SCENARIO_POINT_GET_COORDS", "h,b->v3", point, true)
            -- The boat's, not the dock's. In a club: on your floor.
            if ok_c and type(x) == "number"
                and (if boat ~= nil then ok_e and owner == boat else math.abs(z - here.z) < 1.8) then
                table.insert(Deck.spots, { point = point, name = name, x = x, y = y, z = z })
            end
        end
    end
    if Deck.look >= #kinds then
        local names = {}
        for _, s in Deck.spots do
            table.insert(names, s.name)
        end
        log(string.format("deck: this %s has %d spots %s (%s)", if boat ~= nil then "boat" else "club", #names,
            if boat ~= nil then "of its own" else "near you", table.concat(names, ", ")))
    end
end

-- The way to face to have open water in front of them, nil when they're not at the edge.
local function water_side(ped: string, at: L.Pos): number?
    for k = 0, 7 do
        local a = k * math.pi / 4
        local x, y = at.x - math.sin(a) * 1.8, at.y + math.cos(a) * 1.8
        local function open(x1: number, y1: number, z1: number, z2: number): boolean
            local ok, shape = call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE",
                "v3,v3,i32,h,i32->i32", x1, y1, z1, x, y, z2, 1 + 2 + 16 + 256, ped, 4) -- map, vehicles, objects
            if not ok or type(shape) ~= "number" or shape == 0 then
                return false
            end
            local hit = buffer.create(16)
            local ok_r, status = call("SHAPETEST::GET_SHAPE_TEST_RESULT", "i32,buf,buf,buf,buf,b->i32", shape, hit,
                buffer.create(16), buffer.create(16), buffer.create(16), false)
            return ok_r and status == 2 and buffer.readi32(hit, 0) == 0
        end
        if open(at.x, at.y, at.z + 0.5, at.z + 0.5) and open(x, y, at.z + 0.5, at.z - 2.5) then
            return a
        end
    end
    return nil
end

-- Gives them something to do: a spot of the boat's nobody has, or something where they stand.
local function settle(l: Live, m: Mate, at: L.Pos, now: number)
    local doing: { [string]: number }, taken: { [string]: boolean } = {}, {}
    local club = Deck.boat == nil and Deck.club
    for other, o in Dance.mates do
        if other ~= l and o.stage ~= "waiting" then
            doing[o.kind] = (doing[o.kind] or 0) + 1
            if o.spot ~= nil then
                taken[o.spot.point] = true
            end
        end
    end
    local last = m.name
    m.spot, m.warped, m.till = nil, nil, now + 45 + math.random() * 50
    if math.random() < 0.7 then
        local free_spots = {}
        for _, s in Deck.spots do
            if not s.bad and not taken[s.point] and s.name ~= last then
                local ok, used = call("TASK::_IS_SCENARIO_OCCUPIED", "h,b->b", s.point, false)
                if ok and used ~= true then
                    table.insert(free_spots, s)
                end
            end
        end
        if #free_spots > 0 then
            local s = free_spots[math.random(#free_spots)]
            -- The boat may have drifted since it was found.
            local ok, x, y, z = call("TASK::_SCENARIO_POINT_GET_COORDS", "h,b->v3", s.point, true)
            if ok and type(x) == "number" then
                s.x, s.y, s.z = x, y, z
            end
            m.spot, m.name, m.kind, m.stage, m.at = s, s.name, kind_of(s.name), "walking", now + 1
            m.walk_till = now + (if club then Deck.CLUB_WALK_S else Deck.WALK_S)
            call("TASK::TASK_USE_NEAREST_SCENARIO_TO_COORD", "h,v3,f32,i32,b,b,b,b->", m.ped, s.x, s.y, s.z, 0.6,
                120000, false, false, false, false)
            log(string.format("deck: %s heads for %s", l.m.id, s.name))
            return
        end
    end
    local water = if club then nil else water_side(m.ped, at)
    local choices = if club then table.clone(IN_CLUB) else ON_DECK
    if club then
        choices.dance = {}
        local style = style_around(m.ped, at)
        for _, move in MOVES[style] do
            if move.energy <= 2 then
                table.insert(choices.dance, move.name)
            end
        end
    end
    local best, best_kind, best_score = nil :: string?, "", math.huge
    -- By kind first, so a kind with more versions doesn't come up more often.
    for kind, names in choices do
        local usable = {}
        for _, name in names do
            if not Deck.bad[name] and name ~= last and (kind ~= "fish" or water ~= nil) then
                table.insert(usable, name)
            end
        end
        if #usable > 0 then
            local score = (doing[kind] or 0) * 2 + (if kind == m.kind then 1.5 else 0)
                + (if kind == "rest" then 0.6 elseif kind == "fish" then -0.3 else 0) + math.random() * 1.5
            if score < best_score then
                best, best_kind, best_score = usable[math.random(#usable)], kind, score
            end
        end
    end
    if best == nil and last ~= "" and not Deck.bad[last] and ON_DECK[kind_of(last)] ~= nil
        and string.find(last, "stand_", 1, true) == 1 and kind_of(last) ~= "fish" then
        best, best_kind = last, kind_of(last) -- the only thing that works here
    end
    if best == nil then
        m.stage, m.at = "settled", now + 5
        return
    end
    m.name, m.kind, m.stage, m.at = best, best_kind, "starting", now + Dance.CHECK_S
    if m.kind == "fish" and water ~= nil then
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", m.ped, water)
    end
    local ok = NpcDirector.set_scenario(m.ped, hash_of(best), { keep_blocking = true })
    log(string.format("deck: %s does %s%s", l.m.id, best, if ok then "" else " (refused)"))
end

local function get_up(l: Live, clear: boolean, why: string)
    local m = Dance.mates[l]
    if m == nil then
        return
    end
    Dance.mates[l] = nil
    if m.stage ~= "waiting" then
        if clear and exists(m.ped) then
            NpcDirector.clear_tasks(m.ped, false)
        end
        log(string.format("deck: %s gets up (%s)", l.m.id, why))
    end
end

local function mate_step(l: Live, m: Mate, at: L.Pos, now: number)
    if now < m.at then
        return
    end
    local doing = Dance.type_of(m.ped)
    local idle = doing == 0 or doing == NO_SCENARIO
    if m.stage == "waiting" or m.stage == "changing" then
        settle(l, m, at, now)
    elseif m.stage == "walking" then
        local s = m.spot :: Spot
        if not idle then
            m.stage, m.at, m.off = "settled", now + 5, 0
            log(string.format("deck: %s settled at %s", l.m.id, m.name))
        elseif now < (m.walk_till or 0) then
            m.at = now + 1 -- on the way
        elseif not m.warped and Deck.boat ~= nil then -- nobody pops onto a stool in a club
            m.warped, m.at = true, now + Dance.CHECK_S
            call("TASK::TASK_USE_NEAREST_SCENARIO_TO_COORD_WARP", "h,v3,f32,i32,b,b,b,b->", m.ped, s.x, s.y, s.z, 0.6,
                120000, false, false, false, false)
        else
            s.bad = true
            log(string.format("deck: %s can't use %s", l.m.id, m.name))
            NpcDirector.clear_tasks(m.ped, false)
            m.stage, m.at = "changing", now + 1
        end
    elseif m.stage == "starting" then
        if doing == hash_of(m.name) then
            m.stage, m.at, m.off = "settled", now + 5, 0
            log(string.format("deck: %s settled, %s", l.m.id, m.name))
        elseif not idle and m.off < 5 then
            m.off, m.at = m.off + 1, now + 1 -- still finishing the last thing
        else
            Deck.bad[m.name] = true
            log(string.format("deck: %s doesn't work here (0x%08X)", m.name, doing))
            m.stage, m.at, m.off = "changing", now + 0.5, 0
        end
    elseif now >= m.till then
        NpcDirector.clear_tasks(m.ped, false) -- the game plays the way out of it
        m.stage, m.at = "changing", now + 3
    else
        m.at = now + 5
        m.off = if idle then m.off + 1 else 0
        if m.off >= 2 then
            m.stage, m.at, m.off = "changing", now + 0.5, 0 -- something ended it
        end
    end
end

-- Why someone with you isn't settling in, for the log.
local function why_not(l: Live, here: L.Pos): string
    local ped = l.ped
    if ped == nil or not exists(ped) then
        return "not here"
    end
    local p = pos_of(ped)
    return if not Deck.club and not on_boat(ped) then "not on the boat" elseif L.Reply.holds(l) then "talking"
        elseif fighting(ped) then "fighting" elseif VehicleHelpers.current_vehicle(ped) ~= nil then "in a seat"
        elseif l.partner_follow ~= true then "not walking with you" elseif l.covering ~= nil then "covering someone"
        elseif p == nil or distance(here, p) > Deck.NEAR_M then "too far off" else "busy"
end

local function deck_tick(me: string, here: L.Pos, busy: boolean, now: number)
    local with_you = false
    for _, l in crew do
        with_you = with_you or l.phase == "with_you"
    end
    if not with_you then
        Deck.on, Deck.club, Deck.dancers_at = false, false, -math.huge
        table.clear(Dance.mates)
        return
    end
    local afloat = on_boat(me)
    if not busy and now >= Deck.club_at then
        Deck.club_at = now + 2
        if afloat then
            Deck.club, Deck.dancers_at = false, -math.huge
        else
            look_for_club(me, here, now)
        end
    end
    if afloat or Deck.club then
        Deck.on_at = now
    end
    if busy or Dance.style ~= nil or now - Deck.on_at > Deck.GRACE_S then
        Deck.on = false
        for l, m in Dance.mates do
            get_up(l, not fighting(m.ped) and l.covering == nil, "you left")
        end
        return
    end
    if not Deck.on then
        Deck.on, Deck.boat, Deck.find_at, Deck.said = true, nil, 0, false
        Deck.spots, Deck.look, Deck.spot_at, Deck.fast_s = {}, 0, nil, 0
    end
    if afloat and Deck.club ~= true and now >= Deck.find_at then
        Deck.find_at = now + 2
        local found = boat_under(me)
        if found ~= nil and found ~= Deck.boat then
            Deck.boat, Deck.spots, Deck.look = found, {}, 0
        end
    end
    if Deck.club and Deck.boat ~= nil then
        Deck.boat, Deck.spots, Deck.look = nil, {}, 0 -- straight off a boat and into a club
    end
    local boat = Deck.boat
    -- Not sure which boat it is: they still settle in, just without its own spots.
    local speed = if boat ~= nil then speed_of(boat) elseif not Deck.club and speed_of(me) > 6 then math.huge else 0
    Deck.fast_s = if speed > Deck.FAST then Deck.fast_s + Dance.STEP_S else 0
    if Deck.spot_at == nil or distance(here, Deck.spot_at) > Deck.SETTLE_M then
        Deck.spot_at, Deck.since = here, now
    end
    local settled = now - Deck.since >= Deck.SETTLE_S and speed < Deck.SLOW
    if settled and Deck.club and (Deck.looked_from == nil or distance(here, Deck.looked_from) > 6) then
        Deck.looked_from, Deck.spots, Deck.look = here, {}, 0 -- another part of the club
    elseif not Deck.club then
        Deck.looked_from = nil
    end
    if settled and (boat ~= nil or Deck.club) then
        look_for_spots(boat, here)
    end
    local ready = settled and ((boat == nil and not Deck.club) or Deck.look >= #kinds_here())
    if not Deck.said and now - Deck.since >= Deck.SETTLE_S + 4 then
        Deck.said = true
        log(if Deck.club then "deck: you've stopped in a club"
            else string.format("deck: you've stopped on a boat (%s, %.1f m/s)",
                if boat ~= nil then "known" else "not sure which", speed))
        for _, l in crew do
            if l.phase == "with_you" and Dance.mates[l] == nil then
                log(string.format("deck: %s stays up: %s", l.m.id, why_not(l, here)))
            end
        end
    end
    for _, l in crew do
        local m = Dance.mates[l]
        if m == nil then
            if ready and Dance.dancers[l] == nil and free(l) and (Deck.club or on_boat(l.ped :: string)) then
                local p = pos_of(l.ped :: string)
                if p ~= nil and distance(here, p) <= Deck.NEAR_M then
                    Dance.mates[l] = { ped = l.ped :: string, stage = "waiting", at = now + math.random() * 4,
                        till = 0, name = "", kind = "", off = 0, far = 0, on_at = now }
                end
            end
            continue
        end
        if Deck.club or (exists(m.ped) and on_boat(m.ped)) then
            m.on_at = now
        end
        local p = if l.ped == m.ped and exists(m.ped) then pos_of(m.ped) else nil
        if l.ped ~= m.ped or l.phase ~= "with_you" or p == nil or is_dead(m.ped) then
            Dance.mates[l] = nil -- gone, down or sent home
        elseif fighting(m.ped) or l.covering ~= nil or (l.engaged_until or 0) > now or l == L.exploring
            or VehicleHelpers.current_vehicle(m.ped) ~= nil then
            get_up(l, false, "something came up")
        elseif now - m.on_at > Deck.GRACE_S then
            get_up(l, true, "not on the boat any more")
        elseif Deck.fast_s > 1 then
            get_up(l, true, "the boat's moving")
        else
            m.far = if distance(here, p) > Deck.FAR_M then m.far + Dance.STEP_S else 0
            if m.far > 1 then
                get_up(l, true, "you walked off")
            else
                mate_step(l, m, p, now)
            end
        end
    end
end

function Dance.tick()
    local now = vise.time.clock()
    if now < Dance.next_at then
        return
    end
    Dance.next_at = now + Dance.STEP_S
    local me = player_ped()
    local here = if me ~= nil and not is_dead(me) then pos_of(me) else nil
    if me == nil or here == nil then
        return
    end
    -- What you're doing.
    local hash = Dance.type_of(me)
    local mine = KNOWN[hash]
    local floor = if mine == nil and Dance.force == nil then MOTIONS[Dance.motion_of(me)] else nil
    if mine ~= nil or Dance.force ~= nil or floor ~= nil then
        if floor ~= nil then
            if Dance.floor ~= floor.name then
                Dance.floor = floor.name
                local around, energy = style_around(me, here)
                Dance.style = if floor.style == "any" then around else floor.style
                Dance.energy = energy
                log("dance: you're dancing on the floor (" .. floor.name .. ", " .. (Dance.style :: string) .. ")")
            end
        else
            Dance.floor = nil
            Dance.style = if mine ~= nil then mine.style else Dance.force
            Dance.energy = if mine ~= nil then mine.energy else 2
        end
        Dance.seen_at = now
        if mine ~= nil and Dance.said ~= hash then
            Dance.said = hash
            log("dance: you're dancing " .. mine.name)
        end
    elseif Dance.style ~= nil and now - Dance.seen_at >= Dance.STOP_S then
        Dance.style, Dance.said, Dance.floor = nil, 0, nil
        log("dance: you stopped")
    end
    local style = Dance.style
    local busy = L.on_mission() or (L.Cover ~= nil and L.Cover.target ~= nil) or fighting(me)
        or VehicleHelpers.current_vehicle(me) ~= nil
    for _, l in crew do
        local d = Dance.dancers[l]
        if d == nil then
            if style ~= nil and not busy and free(l) then
                local p = pos_of(l.ped :: string)
                if p ~= nil and distance(here, p) <= Dance.NEAR_M then
                    Dance.mates[l] = nil -- up from what they were doing on deck
                    Dance.dancers[l] = { ped = l.ped :: string, style = style, stage = "waiting", at = join_time(now),
                        move = nil, tries = 0, waits = 0 }
                end
            end
            continue
        end
        if l.ped ~= d.ped or l.phase ~= "with_you" or not exists(d.ped) or is_dead(d.ped) then
            Dance.dancers[l] = nil -- gone, down or sent home
        elseif fighting(d.ped) or l.covering ~= nil or (l.engaged_until or 0) > now
            or VehicleHelpers.current_vehicle(d.ped) ~= nil or l == L.exploring then
            leave(l, false, "something came up")
        elseif busy then
            leave(l, true, "something came up")
        else
            local p = pos_of(d.ped)
            if p == nil or distance(here, p) > Dance.FAR_M then
                leave(l, true, "you walked off")
            elseif style == nil then
                if d.stage == "waiting" then
                    leave(l, false, "you stopped")
                elseif d.stage ~= "stopping" then
                    d.stage, d.at = "stopping", now + math.random() * 1.2
                end
            elseif d.stage == "stopping" then
                d.stage = "dancing" -- you carried on
            elseif style ~= d.style and d.stage == "dancing" then
                d.style, d.stage, d.at, d.tries = style, "changing", join_time(now), 0 -- another kind of dance
            end
            if Dance.dancers[l] ~= nil and d.stage ~= "dancing" then
                step(l, d, now)
            end
        end
    end
    deck_tick(me, here, busy, now)
end

return Dance
