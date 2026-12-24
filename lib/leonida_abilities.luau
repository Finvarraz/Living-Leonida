--!strict
-- Living Leonida: crew abilities.
--
-- What each member can do for you (Karim: lose a star, Andrea, Felipe, Raul's payouts),
-- what it costs (more until you're friends), its cooldown, and the ability notification.

local L = require("leonida_core")

local Cash = require("cash")
local Draw = require("ui_kit_draw")
local UI = require("ui_kit")
local VehicleHelpers = require("vehicle_helpers")

local NO_ENTITY_HANDLE, Notice, call, crew = L.NO_ENTITY_HANDLE, L.Notice, L.call, L.crew
local log, now_s, on_mission, player_ped = L.log, L.now_s, L.on_mission, L.player_ped
local store, BOND_LEVELS, C, app = L.store, L.BOND_LEVELS, L.C, L.app
local bank_read = L.bank_read

type Live = L.Live

-- Abilities ------------------------------------------------------------------------------
-- Some of the crew can do something for you over the phone, wherever they are.
-- Every ability can be used from the start; until you're close enough (`level`,
-- Friend) each use costs double (Ability.cost), and the card says what it will
-- cost once you are. Raul's always-on cut pays half until then. Using one starts
-- a cooldown that survives a restart. (saved.unlocked: paid for under the old
-- one-off unlock, which counts as friends.) desc: what it does, in a sentence or
-- two; prices: what a use costs at the friend price (amount, and what for when
-- there's more than one). Their card on the Abilities tab shows these in place
-- of their bio, with Cost and Cooldown rows (Ability.info). Each one also has
-- (added further down, where the natives they use are in scope):
--   need(l): where it stands off cooldown: "ready", "idle" (nothing to do yet)
--     or "blocked", the line over its button, what a use costs now (from
--     Ability.cost) and the button's label;
--   act(l, me, cost): does it, once paid; returns the notification's title and body.
-- passive: always on (no button); need() says "active" or "idle".
type AbilityDef = { name: string, desc: string, level: number, cooldown_s: number, passive: boolean?,
    prices: { { any } }?,
    need: ((l: any) -> (string, string, number, string))?, act: ((l: any, me: string, cost: number) -> (string, string))? }
local Ability = L.fill(L.Ability, {
    list = {
        -- Karim takes a star off by scrambling police dispatch; at one star he
        -- wipes you from their system (record, witnesses, recognition), so it stays off.
        karim = { name = "Lose a star", level = 3, cooldown_s = 60,
            prices = { { 1000, "a star" }, { 2000, "for the last" } },
            desc = "He gets into police dispatch from anywhere and takes a star off. At one star he wipes you "
                .. "from their system, so it stays off." },
        -- Andrea gets your description out of police records: once you've lost
        -- them, officers stop recognising your face and outfit.
        andrea = { name = "Clear description", level = 3, cooldown_s = 300, prices = { { 3000 } },
            desc = "Once you've lost the cops, she gets your description out of police records, so officers "
                .. "stop recognising your face and outfit." },
        -- Felipe gets your vehicle off the police hot list: once you've lost
        -- them, officers stop recognising the car you're in (or last drove).
        felipe = { name = "Clean plates", level = 3, cooldown_s = 300, prices = { { 2500 } },
            desc = "Once you've lost the cops, he swaps the plates and gets your vehicle off the police hot "
                .. "list, so officers stop recognising it." },
        -- Raul moves whatever you take for more: while he's with you, money you
        -- earn comes with more on top (Ability.raul_rate, Ability.watch).
        raul = { name = "Raul's cut", level = 3, cooldown_s = 0, passive = true,
            desc = "Bring him along and he moves whatever you take for more. Nothing to press." },
    } :: { [string]: AbilityDef },
    -- Raul's cut: your money (cash, bank and stash together) a second ago, each
    -- account's share, and what Crew itself added since (refunds aren't earnings).
    cut = { total = nil :: number?, last = {} :: { [string]: number }, ours = 0, wait = 0.0 },
})

-- Whether they're close enough for the friend price (or paid the old unlock).
function Ability.friends(l: Live): boolean
    local ab = Ability.list[l.m.id]
    return l.saved.unlocked == true or (ab ~= nil and L.bond_level(l.saved) >= ab.level)
end

-- What a use costs now: double until you're friends.
Ability.MARKUP = 2
function Ability.cost(l: Live, base: number): number
    return if Ability.friends(l) then base else base * Ability.MARKUP
end

-- What their card adds until you're friends: the price it drops to, and when.
function Ability.friend_note(l: Live, cost: number): string
    if Ability.friends(l) or cost <= 0 then
        return ""
    end
    local ab = Ability.list[l.m.id]
    return string.format(" %s once you're %s.", Cash.format(cost // Ability.MARKUP),
        string.lower(BOND_LEVELS[ab.level].name) .. "s")
end

-- Their card's description on the Abilities tab: what it does, rows of
-- { label, value } (Cost, or Pays for Raul, and Cooldown) at today's price, and
-- until you're friends a note on what it drops to ("" once you are).
function Ability.info(l: Live): (string, { { string } }, string)
    local ab = Ability.list[l.m.id]
    local friends_as = string.lower(BOND_LEVELS[ab.level].name) .. "s"
    local rows: { { string } } = {}
    local note = ""
    if ab.passive then
        local pct = math.floor(Ability.raul_rate(l) * 100 + 0.5)
        table.insert(rows, { "Pays", string.format("%d%% extra on what you earn", pct) })
        note = Ability.raul_later(l)
    else
        local parts = {}
        for _, p in ab.prices or {} do
            local amount = Cash.format(Ability.cost(l, p[1]))
            table.insert(parts, if p[2] then amount .. " " .. p[2] else amount)
        end
        table.insert(rows, { "Cost", table.concat(parts, ", ") })
        if not Ability.friends(l) then
            note = string.format("Half price once you're %s.", friends_as)
        end
    end
    local cd = ab.cooldown_s
    table.insert(rows, { "Cooldown", if cd <= 0 then "None"
        elseif cd % 60 == 0 then string.format("%d minute%s", cd // 60, if cd == 60 then "" else "s")
        else string.format("%d seconds", cd) })
    return ab.desc, rows, note
end

-- Raul's cut: 10%, 50% once you're friends, 75% as family.
function Ability.raul_rate(l: Live): number
    return if L.bond_level(l.saved) >= #BOND_LEVELS then 0.75 elseif Ability.friends(l) then 0.5 else 0.1
end

-- What it goes up to next, and when ("" at the top).
function Ability.raul_later(l: Live): string
    local rate = Ability.raul_rate(l)
    return if rate >= 0.75 then "" elseif rate >= 0.5 then "75% once you're family." else "50% once you're friends."
end

-- Your ped and your wanted stars (0 when they can't be read).
function Ability.stars(): (string?, number)
    local me = player_ped()
    if me == nil then
        return nil, 0
    end
    local ok, stars = call("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", me)
    return me, if ok and type(stars) == "number" then stars else 0
end

-- Karim: one star off for $1,000. The last one ($2,000) goes the game's own way
-- plus a wipe of what the police have on you; setting the level to 0 instead
-- leaves red stars up and witnesses report you again.
Ability.list.karim.need = function(l: Live): (string, string, number, string)
    local _, stars = Ability.stars()
    if stars <= 0 then
        return "idle", "Ready when you're wanted.", 0, Ability.list.karim.name
    end
    local cost = Ability.cost(l, if stars <= 1 then 2000 else 1000)
    return "ready", string.format("%s %s for %s.", l.m.name, if stars <= 1 then "wipes you from the police system"
        else "scrambles police dispatch and takes a star off", Cash.format(cost)), cost,
        if stars <= 1 then "Clear the last star" else Ability.list.karim.name
end
Ability.list.karim.act = function(l: Live, me: string, cost: number): (string, string)
    local _, stars = Ability.stars()
    if stars >= 2 then
        call("PLAYER::SET_PLAYER_WANTED_LEVEL", "h,i32->", me, stars - 1)
        return Ability.list.karim.name, string.format("%s scrambled police dispatch. Paid %s.", l.m.name, Cash.format(cost))
    end
    call("PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "h->", me)
    call("LAW::_CLEAR_CRIME_RECORD_FOR_PED", "h,b->", me, true)
    call("LAW::_ABSOLVE_PED_CRIMES", "h,i32,h->", me, 0, NO_ENTITY_HANDLE)
    call("LAW::_ABSOLVE_PED_FROM_WITNESSES", "h,i32,b->", me, 0, true)
    call("LAW::_ABSOLVE_PED_RECOGNITION", "h,i32,h->", me, 0, NO_ENTITY_HANDLE)
    return "Clear the last star", string.format("%s wiped you from the police system. Paid %s.", l.m.name, Cash.format(cost))
end

-- Whether the police know your face and your outfit: the game's recognition of
-- you (3 recognised, 1 not) by the local police (0), counting what's on record
-- from earlier sightings, not only what they see now.
function Ability.known(me: string): (boolean, boolean)
    local okf, face = call("LAW::_GET_RECOGNITION_STATE_FOR_PED_IDENTITY", "h,i32,h,b,b->u32", me, 0,
        NO_ENTITY_HANDLE, true, false)
    local oko, outfit = call("LAW::_GET_RECOGNITION_STATE_FOR_PED_APPEARANCE", "h,i32,h,b,b->u32", me, 0,
        NO_ENTITY_HANDLE, true, false)
    return okf and face == 3, oko and outfit == 3
end

-- Andrea: $3,000 clears the police record of your face and outfit (the game's
-- crimes-for-faction record is what recognition is checked against).
Ability.list.andrea.need = function(l: Live): (string, string, number, string)
    local name = Ability.list.andrea.name
    local me, stars = Ability.stars()
    if me == nil then
        return "blocked", "", 0, name
    elseif stars > 0 then
        return "blocked", "Lose the cops first.", 0, name
    end
    local face, outfit = Ability.known(me)
    if not face and not outfit then
        return "idle", "Ready when the police know your look.", 0, name
    end
    local what = if face and outfit then "face and outfit" elseif face then "face" else "outfit"
    local cost = Ability.cost(l, 3000)
    return "ready", string.format("The police know your %s. %s clears it for %s.", what, l.m.name, Cash.format(cost)),
        cost, name
end
Ability.list.andrea.act = function(l: Live, me: string, cost: number): (string, string)
    call("LAW::_CLEAR_PED_CRIMES_FOR_FACTION", "h,i32,h->", me, 0, NO_ENTITY_HANDLE)
    call("LAW::_ABSOLVE_PED_RECOGNITION", "h,i32,h->", me, 0, NO_ENTITY_HANDLE)
    return Ability.list.andrea.name, string.format("%s got your description out of police records. Paid %s.", l.m.name,
        Cash.format(cost))
end

-- Felipe: the vehicle the police would know you by: the one you're in, or the
-- last one you drove.
function Ability.vehicle(me: string): string?
    local veh = VehicleHelpers.current_vehicle(me)
    if veh ~= nil then
        return veh
    end
    local ok, last = call("PLAYER::GET_PLAYERS_LAST_VEHICLE", "->h")
    if ok and type(last) == "string" and last ~= NO_ENTITY_HANDLE and vise.native.handle_valid(last) then
        return last
    end
    return nil
end

-- The police's recognition of your vehicle (3 recognised, 1 not), read the way
-- face and outfit are (Ability.known). Changes are logged, to see it in play.
local car_seen = { state = -1 }
function Ability.car_state(me: string): number
    local ok, v = call("LAW::_GET_RECOGNITION_STATE_FOR_PED_VEHICLE", "h,i32,h,b,b->u32", me, 0,
        NO_ENTITY_HANDLE, true, false)
    local state = if ok and type(v) == "number" then v else -1
    if state ~= car_seen.state then
        log(string.format("felipe: police recognition of your vehicle %s -> %s", tostring(car_seen.state),
            tostring(state)))
        car_seen.state = state
    end
    return state
end

local PLATES_COST = 2500
Ability.list.felipe.need = function(l: Live): (string, string, number, string)
    local name = Ability.list.felipe.name
    local me, stars = Ability.stars()
    if me == nil then
        return "blocked", "", 0, name
    elseif stars > 0 then
        return "blocked", "Lose the cops first.", 0, name
    end
    if Ability.vehicle(me) == nil or Ability.car_state(me) ~= 3 then
        return "idle", "Ready when the police know your vehicle.", 0, name
    end
    local cost = Ability.cost(l, PLATES_COST)
    return "ready", string.format("The police know your vehicle. %s swaps the plates for %s.", l.m.name,
        Cash.format(cost)), cost, name
end

-- Which call clears only the vehicle isn't proven yet: the narrowest go first
-- (the car's wanted flag, then recognition absolved for that car alone), and the
-- general absolve (which also clears face and outfit) only if they don't. Each
-- step's result is logged, so the ones that do nothing can go later.
Ability.list.felipe.act = function(l: Live, me: string, cost: number): (string, string)
    local veh = Ability.vehicle(me)
    local steps: { { any } } = {
        { "wanted flag off", "VEHICLE::SET_VEHICLE_IS_WANTED", "h,b->", veh, false },
        { "absolve for the car", "LAW::_ABSOLVE_PED_RECOGNITION", "h,i32,h->", me, 0, veh },
        { "absolve all", "LAW::_ABSOLVE_PED_RECOGNITION", "h,i32,h->", me, 0, NO_ENTITY_HANDLE },
    }
    for _, st in steps do
        if st[4] ~= nil then
            local ok = call(st[2], st[3], table.unpack(st, 4))
            local now = Ability.car_state(me)
            log(string.format("felipe: %s: %s, vehicle recognition now %d", st[1], if ok then "ok" else "refused", now))
            if now ~= 3 then
                break
            end
        end
    end
    return Ability.list.felipe.name, string.format("%s swapped the plates. The police won't know your vehicle. Paid %s.",
        l.m.name, Cash.format(cost))
end

-- Raul: on whenever he's with you.
Ability.list.raul.need = function(l: Live): (string, string, number, string)
    local pct = math.floor(Ability.raul_rate(l) * 100 + 0.5)
    local later = Ability.raul_later(l)
    later = if later ~= "" then " " .. later else ""
    if l.phase == "with_you" and not on_mission() then
        return "active", string.format("Active: everything you earn pays %d%% more.%s", pct, later), 0,
            Ability.list.raul.name
    end
    return "idle", "Active while he's with you." .. later, 0, Ability.list.raul.name
end

-- Where their ability stands: "cooldown", "blocked" (can't be used right now),
-- "idle" (nothing for it to do yet), "active" (passive, on) or "ready", with the
-- line the card shows over its button.
function Ability.state(l: Live): (string, string)
    local ab = Ability.list[l.m.id]
    local left = (l.saved.ability_at or 0) - now_s()
    if left > 0 then
        local secs = math.ceil(left)
        return "cooldown", string.format("Ready again in %d:%02d.", secs // 60, secs % 60)
    end
    if l.phase == "hospital" then
        return "blocked", l.m.name .. " is recovering."
    elseif on_mission() then
        return "blocked", "Not during a mission."
    end
    local kind, line, cost = (ab.need :: any)(l)
    if kind ~= "ready" then
        return kind, line
    end
    local bank = L.bank_balance()
    if bank ~= nil and bank < cost then
        return "blocked", "Costs " .. Cash.format(cost) .. ". Not enough in the bank." .. Ability.friend_note(l, cost)
    end
    return "ready", line .. Ability.friend_note(l, cost)
end

-- The button's label, kept short (the price is in the line above it).
function Ability.label(l: Live): string
    local ab = Ability.list[l.m.id]
    local _, _, _, label = (ab.need :: any)(l)
    return label
end

-- What happened, as Crew's notification card (with their portrait when given).
function Ability.notify(title: string, body: string, face: string?)
    Notice.card(title, body, face, "CREW")
end

-- Raul's cut, once a second and only while he's unlocked and with you (no
-- native calls otherwise): your money is read across cash, bank and stash, so
-- moving it between them isn't earning; a rise of $100 or more gets his rate on top,
-- paid into the account it landed in.
function Ability.watch(dt: number)
    local cut = Ability.cut
    cut.wait -= dt
    if cut.wait > 0 then
        return
    end
    cut.wait = 1
    local raul: Live? = nil
    for _, l in crew do
        if l.m.id == "raul" then
            raul = l
        end
    end
    if raul == nil or raul.phase ~= "with_you" or on_mission() or not Cash.available() then
        cut.total, cut.ours = nil, 0
        return
    end
    local now: { [string]: number } = {}
    local total = 0
    for _, acct in { "wallet", "bank", "stash" } do
        local b = Cash.balance(acct :: any)
        if b == nil then
            cut.total = nil
            return
        end
        now[acct] = b
        total += b
    end
    local gain = if cut.total ~= nil then total - cut.total - cut.ours else 0
    if gain >= 100 then
        local where, most = "wallet", -math.huge
        for acct, b in now do
            local d = b - (cut.last[acct] or b)
            if d > most then
                where, most = acct, d
            end
        end
        local bonus = math.floor(gain * Ability.raul_rate(raul) + 0.5)
        local r = Cash.add(where :: any, bonus, "crew: raul's cut")
        bank_read.at = -1
        if r.ok then
            total += bonus
            now[where] += bonus
            L.play_sound("earn")
            Ability.notify(Ability.list.raul.name, string.format("%s moved the take for more. +%s.", raul.m.name,
                Cash.format(bonus)), raul.m.face)
            log(string.format("raul's cut: %s on %s earned (%s)", Cash.format(bonus), Cash.format(gain), where))
        end
    end
    cut.total, cut.last, cut.ours = total, now, 0
end

-- Pays for a use, does it, says so and starts the cooldown.
function Ability.use(l: Live): boolean
    local ab = Ability.list[l.m.id]
    local me = player_ped()
    local kind, _, cost = (ab.need :: any)(l)
    if me == nil or kind ~= "ready" then
        return false
    end
    local paid = Cash.spend("bank", cost, "crew ability: " .. l.m.id)
    bank_read.at = -1
    if not paid.ok then
        Notice.show(string.format("%s wants %s for that. %s.", l.m.name, Cash.format(cost), paid.reason or "Not enough money"), 4)
        return false
    end
    local title, body = (ab.act :: any)(l, me, cost)
    Ability.notify(title, body, l.m.face)
    l.saved.ability_at = now_s() + ab.cooldown_s
    store(l.m, l.saved)
    log(string.format("%s used %s for %s", l.m.id, title, Cash.format(cost)))
    return true
end

-- The card's focused button: their ability's (2) only when they have one, and
-- always when their main button has nothing to do.
function Ability.focus(l: Live): number
    local ab = Ability.list[l.m.id]
    -- From the Abilities tab the card shows only the ability.
    if app.tab == "abilities" and ab ~= nil then
        return 2
    end
    -- An always-on ability has no button of its own to move to.
    local has = { L.card_action(l) ~= nil, ab ~= nil and not ab.passive, L.card_options(l) }
    if has[app.btn] then
        return app.btn
    end
    return if has[1] then 1 elseif has[3] then 3 elseif has[2] then 2 else 1
end

function Ability.press(l: Live)
    local kind = Ability.state(l)
    if kind == "ready" then
        if Ability.use(l) then
            L.play_sound("spend")
        end
    end
end

-- Who the list shows: everyone, or on the Abilities tab those with one.
function Ability.shown(): { Live }
    if app.tab ~= "abilities" then
        return crew
    end
    local out: { Live } = {}
    for _, l in crew do
        if Ability.list[l.m.id] ~= nil then
            table.insert(out, l)
        end
    end
    return out
end

-- A card button: filled when focused, quieter when not, greyed when it can't be pressed.
function Ability.button(label: string, x: number, y: number, w: number, h: number, focus: boolean, live: boolean)
    local fill = if focus then (if live then C.text else C.grey) else C.faint
    Draw.round_rect(x, y, w, h, h / 2, fill)
    local bcap = h * 0.3
    while bcap > h * 0.16 and Draw.measure(label, Draw.cap_size(bcap, "bold"), "bold") > w - h * 0.5 do
        bcap *= 0.95 -- a long label in a narrow button is set smaller
    end
    UI.text(label, x + w / 2, y + (h - bcap) / 2, { size = Draw.cap_size(bcap, "bold"), face = "bold",
        color = if focus then C.ink elseif live then C.text else C.grey, align = "center", capline = true,
        max_width = w - h * 0.4 })
end

return L
