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

local L = require("leonida_core")
local NpcDirector = require("npc_director")
local VehicleHelpers = require("vehicle_helpers")

local call, crew, distance, exists = L.call, L.crew, L.distance, L.exists
local is_dead, log, player_ped, pos_of = L.is_dead, L.log, L.player_ped, L.pos_of

type Live = L.Live
type Move = { name: string, hash: number, energy: number }
type Dancer = { ped: string, style: string, stage: string, at: number, move: Move?, tries: number,
    waits: number, since: number? } -- since: when they really started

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
}
L.Dance = Dance

-- Whether this member is dancing (their follow task is left alone then).
function Dance.holds(l: Live): boolean
    return Dance.dancers[l] ~= nil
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
end

return Dance
