--!strict
-- Living Leonida: handing a follower what's in your hand (a beer, a coffee...) or a loot bag.
--
-- Hold a drink near someone who's with you and a GIVE prompt shows on them. The
-- handover is the game's own, the one Lucia gets: you hold it out, they take it,
-- and they drink it in their own time. The companion pairing is paused while it
-- changes hands (leonida_reply) and put back after.
--
-- Carrying a loot bag, the prompt gives them that instead, mid-robbery too: the same
-- handover, up to two bags each. Standing still by someone who has one while you
-- have none, it takes one back.
--
-- Shapes read from the game's handlers (1.0.2.1):
--   _HANDOVER_ITEM_TO_PED  you, them, 1 (give what's in your hand)
--   _HAS_SOCIAL_INTERACTION_OPTION  you, them, 1 -> what you hold can be given
--     and their hands are free; 3 in either: a carried bag (carry type 1), and they
--     carry fewer than two
--   GET_ITEM_INTERACTION_ITEM_ID  ped, b -> the item in use (0 = none)

local L = require("leonida_core")
local Prompt = require("prompt_helpers")
local UI = require("ui_kit")
local VehicleHelpers = require("vehicle_helpers")

local call, crew, distance, exists = L.call, L.crew, L.distance, L.exists
local is_dead, log, player_ped, pos_of = L.is_dead, L.log, L.player_ped, L.pos_of

type Live = L.Live

local GIVE, BAG = 1, 3
local BAG_CARRY = 1 -- how the game says a loot bag is carried (a stack of cash in hand is 0)
local LOOT_TASK = 0x16B
local CASH_ITEM = 0x7C407083 -- currency_cash

type Kind = "drink" | "bag" | "back" -- back: they hand one to you

local Give = {
    REACH_M = 1.95, -- how close they must be
    STEP_S = 0.15, -- how often it looks
    TAKE_S = 6.0, -- how long a handover gets
    BAG_S = 8.0, -- ...and a bag
    prompt = nil :: number?,
    owner = nil :: Live?, -- who the prompt is on
    owner_ped = nil :: string?,
    kind = nil :: Kind?, -- what the prompt does
    look_at = 0.0, -- the next look
    wait_until = 0.0, -- no prompt before this
    yours = {} :: { [string]: number }, -- ped -> bags you gave them and haven't had back
    -- Bag -> whether your money may be in it. False only for one that turned up on you
    -- outside a robbery and that nothing went into since.
    money = {} :: { [string]: boolean },
    bag = nil :: string?, -- the last one on you
    seen_none = false, -- you've been without one since the mod loaded
    loaded = {} :: { [string]: boolean }, -- ped -> one of the bags you gave them may have your money
    giving = nil :: { l: Live, ped: string, item: number, until_s: number, kind: Kind, bag: string? }?,
}
L.Give = Give

-- The item someone is using (0 = nothing in their hands).
local function item_of(ped: string): number
    local ok, item = call("TASK::GET_ITEM_INTERACTION_ITEM_ID", "h,b->u32", ped, true)
    return if ok and type(item) == "number" then item else 0
end

local function drop_prompt()
    local id = Give.prompt
    if id ~= nil and not Prompt.remove(id) and Prompt.exists(id) then
        return -- still there: tried again on the next look
    end
    Give.prompt, Give.owner, Give.owner_ped, Give.kind = nil, nil, nil, nil
end

local function fighting(ped: string): boolean
    local ok, yes = call("PED::IS_PED_IN_COMBAT", "h,h->b", ped, L.NO_ENTITY_HANDLE)
    return ok and yes == true
end

local function can_take(from: string, to: string, how: number): boolean
    local ok, yes = call("TASK::_HAS_SOCIAL_INTERACTION_OPTION", "h,h,i32->b", from, to, how)
    return ok and yes == true
end

-- Whether what they carry first is a loot bag.
function Give.has_bag(ped: string): boolean
    local ok, bag = call("PED::_GET_FIRST_ENTITY_PED_IS_CARRYING", "h->h", ped)
    if not ok or type(bag) ~= "string" or not vise.native.handle_valid(bag) or not exists(bag) then
        return false
    end
    local okt, kind = call("ENTITY::_GET_CARRIABLE_ENTITY_CARRY_TYPE", "h->i32", bag)
    return okt and kind == BAG_CARRY
end

local function bags_of(ped: string): number
    local ok, n = call("ENTITY::_GET_NUMBER_OF_FILLED_CARRY_SLOTS", "h->i32", ped)
    return if ok and type(n) == "number" then n else 0
end

local function bag_of(ped: string): string?
    if not Give.has_bag(ped) then
        return nil
    end
    local ok, bag = call("PED::_GET_FIRST_ENTITY_PED_IS_CARRYING", "h->h", ped)
    return if ok and type(bag) == "string" then bag else nil
end

-- You put money in the bag you have.
function Give.you_took()
    if Give.bag ~= nil then
        Give.money[Give.bag] = true
    end
end

-- Keeps track of which of your bags are still empty.
local function know_bag(me: string)
    local okt, looting = call("TASK::GET_IS_TASK_ACTIVE", "h,i32->b", me, LOOT_TASK)
    looting = okt and looting == true
    if looting then
        Give.you_took()
    end
    if bags_of(me) == 0 then
        Give.seen_none = Give.seen_none or not looting
        return
    end
    local bag = bag_of(me)
    if bag == nil then
        return
    end
    if Give.money[bag] == nil then
        Give.money[bag] = not Give.seen_none or L.Cover.Loot.place ~= nil
    end
    Give.bag = bag
    if looting then
        Give.you_took()
    end
end

-- What the game says is in a bag, for the log only: not known to be right yet.
local function contents(bag: string?): string
    if bag == nil then
        return "?"
    end
    local ok, id = call("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_OBJECT", "h->i32", bag)
    if not ok or type(id) ~= "number" or id == -1 or id == 0 then
        return "no list"
    end
    local okv, valid = call("INVENTORY::_INVENTORY_GET_INVENTORY_IS_VALID", "i32->b", id)
    if not okv or valid ~= true then
        return "bad list"
    end
    local okn, n = call("INVENTORY::_INVENTORY_GET_ITEM_QUANTITY_WITH_ITEMID", "i32,u32,b->u64", id, CASH_ITEM, false)
    return if okn then "cash " .. tostring(n) else "unread"
end
Give.contents = contents

-- What could change hands now: the drink you hold, else the bag you carry, else theirs.
local function on_offer(me: string): Kind?
    if item_of(me) ~= 0 then
        return if L.Cover.target == nil then "drink" else nil
    end
    local okt, looting = call("TASK::GET_IS_TASK_ACTIVE", "h,i32->b", me, LOOT_TASK)
    if okt and looting == true then
        return nil
    end
    if bags_of(me) > 0 then
        return if Give.has_bag(me) then "bag" else nil
    end
    local oks, speed = call("ENTITY::GET_ENTITY_SPEED", "h->f32", me)
    return if L.Cover.target == nil and oks and type(speed) == "number" and speed < 0.3 then "back" else nil
end

-- The nearest follower something could change hands with, and what.
local function taker(me: string): (Live?, Kind?)
    if is_dead(me) or L.on_mission() or L.screen_busy() or L.app.open or L.phone_out()
        or UI.is_open(L.page) or VehicleHelpers.current_vehicle(me) ~= nil then
        return nil, nil
    end
    local kind = on_offer(me)
    local here = pos_of(me)
    if kind == nil or here == nil then
        return nil, nil
    end
    local now = vise.time.clock()
    local function able(ped: string): boolean
        if kind == "drink" then
            return can_take(me, ped, GIVE)
        elseif kind == "bag" then
            return can_take(me, ped, BAG)
        end
        return Give.has_bag(ped) and can_take(ped, me, BAG)
    end
    local best, best_d = nil :: Live?, Give.REACH_M
    for _, l in crew do
        local ped = l.ped
        if l.phase == "with_you" and l.partner_follow == true and (l.looting_until or 0) <= now and ped ~= nil and exists(ped) and not is_dead(ped) then
            local p = pos_of(ped)
            -- Whoever has the prompt keeps it unless someone is clearly closer.
            local d = if p ~= nil then distance(here, p) - (if Give.owner == l then 0.2 else 0) else math.huge
            if d < best_d and VehicleHelpers.current_vehicle(ped) == nil and not fighting(ped) and able(ped) then
                best, best_d = l, d
            end
        end
    end
    return best, kind
end

-- A bag changing hands: whoever gives it, and whoever gets it.
local function hand_bag(l: Live, me: string, now: number, kind: Kind)
    local ped = l.ped :: string
    local from, to = if kind == "bag" then me else ped, if kind == "bag" then ped else me
    L.Reply.hold(l, me, now, Give.BAG_S)
    l.covering = nil
    l.looting_until, l.engaged_until = now + Give.BAG_S, now + Give.BAG_S -- nobody to cover meanwhile
    local had = bags_of(from)
    local bag = bag_of(from)
    if kind == "bag" then
        log(string.format("give: that bag %s (game: %s)", if bag ~= nil and Give.money[bag] == false then "is empty"
            else "may have your money in it", contents(bag)))
    end
    local ok, err = call("TASK::_HANDOVER_ITEM_TO_PED", "h,h,i32->", from, to, BAG)
    log(string.format("give: %s %s%s", if kind == "bag" then "bag to" else "bag from", l.m.id,
        if ok then "" else " refused: " .. tostring(err)))
    Give.giving = { l = l, ped = ped, item = had, until_s = now + (if ok then Give.BAG_S else 0), kind = kind, bag = bag }
end

local function give(l: Live, me: string, now: number)
    local ped = l.ped :: string
    local item = item_of(me)
    L.Reply.hold(l, me, now, Give.TAKE_S)
    local ok, err = call("TASK::_HANDOVER_ITEM_TO_PED", "h,h,i32->", me, ped, GIVE)
    if not ok then
        log(string.format("give: %s couldn't be given it: %s", l.m.id, tostring(err)))
        L.Reply.release(l)
        return
    end
    log(string.format("give: you hold out item 0x%08X to %s", item, l.m.id))
    Give.giving = { l = l, ped = ped, item = item, until_s = now + Give.TAKE_S, kind = "drink" }
end

-- Waits for it to change hands, then lets the pairing come back.
local function watch(g: { l: Live, ped: string, item: number, until_s: number, kind: Kind, bag: string? }, me: string, now: number)
    if g.kind ~= "drink" then
        local here = exists(g.ped)
        local done = here and bags_of(if g.kind == "bag" then me else g.ped) < g.item
        if not done and here and now < g.until_s then
            return
        end
        log(string.format("give: bag %s (you carry %d, %s %d)", if done then "changed hands" else "stayed put",
            bags_of(me), g.l.m.id, if here then bags_of(g.ped) else 0))
        if done then
            local n = (Give.yours[g.ped] or 0) + (if g.kind == "bag" then 1 else -1)
            Give.yours[g.ped] = if n > 0 then n else nil
            local bag = g.bag
            if g.kind == "bag" then
                if bag == nil or Give.money[bag] ~= false then
                    Give.loaded[g.ped] = true
                    L.Notice.show(string.format("If there's money in that bag, take it back from %s before you leave. A dye pack could ruin it.", g.l.m.name), 6)
                end
                Give.bag = nil
            elseif bag ~= nil and (Give.money[bag] == nil or (g.l.take or 0) > 0 or Give.loaded[g.ped]) then
                Give.money[bag] = true
            end
            if n <= 0 then
                Give.loaded[g.ped] = nil
            end
        end
        if done and g.kind == "back" and bags_of(g.ped) == 0 then
            g.l.take = nil -- you have what they collected
        end
        g.l.looting_until, g.l.engaged_until = now + 1, now + 1 -- a moment to finish the move
        Give.giving, Give.wait_until = nil, now + 1.5
        L.Reply.release(g.l)
        return
    end
    local took = exists(g.ped) and item_of(g.ped) == g.item and item_of(me) ~= g.item
    if not took and now < g.until_s and exists(g.ped) then
        return
    end
    log(string.format("give: %s %s", g.l.m.id, if took then "took it" else "didn't take it"))
    if took then
        L.Texts.happened(g.l.m.id, "drink")
    end
    Give.giving, Give.wait_until = nil, now + 1
    L.Reply.release(g.l)
end

function Give.tick()
    local me = player_ped()
    if me == nil then
        return
    end
    local now = vise.time.clock()
    local id, owner = Give.prompt, Give.owner
    local pressed = id ~= nil and Prompt.pressed(id)
    if not pressed and now < Give.look_at then
        return
    end
    Give.look_at = now + Give.STEP_S
    know_bag(me)
    local g = Give.giving
    if g ~= nil then
        drop_prompt()
        watch(g, me, now)
        return
    end
    local l, kind = nil :: Live?, nil :: Kind?
    if now >= Give.wait_until then
        l, kind = taker(me)
    end
    if pressed then
        local meant = Give.kind
        drop_prompt()
        if l ~= nil and l == owner and kind == meant then
            if kind == "drink" then
                give(l, me, now)
            else
                hand_bag(l, me, now, kind :: Kind)
            end
        end
        return
    end
    if id ~= nil and (l == nil or l ~= owner or kind ~= Give.kind or l.ped ~= Give.owner_ped or not Prompt.exists(id)) then
        drop_prompt()
    end
    if Give.prompt == nil and l ~= nil then
        local words = if kind == "bag" then "GIVE BAG TO " elseif kind == "back" then "TAKE BAG FROM " else "GIVE TO "
        local made, why = Prompt.on(l.ped :: string, words .. string.upper(l.m.name), 0, 0, 0)
        if made ~= nil then
            Give.prompt, Give.owner, Give.owner_ped = made, l, l.ped
            Give.kind = kind
            log("give: prompt on " .. l.m.id .. (if why ~= nil then " " .. why else ""))
        else
            log("give: no prompt: " .. tostring(why))
            Give.wait_until = now + 3
        end
    end
end

return Give
