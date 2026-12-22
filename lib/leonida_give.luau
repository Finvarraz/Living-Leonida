--!strict
-- Living Leonida: handing a follower what's in your hand (a beer, a coffee...).
--
-- Hold a drink near someone who's with you and a GIVE prompt shows on them. The
-- handover is the game's own, the one Lucia gets: you hold it out, they take it,
-- and they drink it in their own time. The companion pairing is paused while it
-- changes hands (leonida_reply) and put back after.
--
-- Shapes read from the game's handlers (1.0.2.1):
--   _HANDOVER_ITEM_TO_PED  you, them, 1 (give what's in your hand)
--   _HAS_SOCIAL_INTERACTION_OPTION  you, them, 1 -> what you hold can be given
--     and their hands are free
--   GET_ITEM_INTERACTION_ITEM_ID  ped, b -> the item in use (0 = none)

local L = require("leonida_core")
local Prompt = require("prompt_helpers")
local UI = require("ui_kit")
local VehicleHelpers = require("vehicle_helpers")

local call, crew, distance, exists = L.call, L.crew, L.distance, L.exists
local is_dead, log, player_ped, pos_of = L.is_dead, L.log, L.player_ped, L.pos_of

type Live = L.Live

local GIVE = 1

local Give = {
    REACH_M = 1.95, -- how close they must be
    STEP_S = 0.15, -- how often it looks
    TAKE_S = 6.0, -- how long a handover gets
    prompt = nil :: number?,
    owner = nil :: Live?, -- who the prompt is on
    owner_ped = nil :: string?,
    look_at = 0.0, -- the next look
    wait_until = 0.0, -- no prompt before this
    giving = nil :: { l: Live, ped: string, item: number, until_s: number }?,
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
    Give.prompt, Give.owner, Give.owner_ped = nil, nil, nil
end

local function fighting(ped: string): boolean
    local ok, yes = call("PED::IS_PED_IN_COMBAT", "h,h->b", ped, L.NO_ENTITY_HANDLE)
    return ok and yes == true
end

local function can_take(me: string, ped: string): boolean
    local ok, yes = call("TASK::_HAS_SOCIAL_INTERACTION_OPTION", "h,h,i32->b", me, ped, GIVE)
    return ok and yes == true
end

-- The nearest follower who could take what you're holding.
local function taker(me: string): Live?
    if item_of(me) == 0 or is_dead(me) or L.on_mission() or L.screen_busy() or L.app.open or L.phone_out()
        or UI.is_open(L.page) or (L.Cover ~= nil and L.Cover.target ~= nil)
        or VehicleHelpers.current_vehicle(me) ~= nil then
        return nil
    end
    local here = pos_of(me)
    if here == nil then
        return nil
    end
    local best, best_d = nil :: Live?, Give.REACH_M
    for _, l in crew do
        local ped = l.ped
        if l.phase == "with_you" and l.partner_follow == true and ped ~= nil and exists(ped) and not is_dead(ped) then
            local p = pos_of(ped)
            -- Whoever has the prompt keeps it unless someone is clearly closer.
            local d = if p ~= nil then distance(here, p) - (if Give.owner == l then 0.2 else 0) else math.huge
            if d < best_d and VehicleHelpers.current_vehicle(ped) == nil and not fighting(ped) and can_take(me, ped) then
                best, best_d = l, d
            end
        end
    end
    return best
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
    Give.giving = { l = l, ped = ped, item = item, until_s = now + Give.TAKE_S }
end

-- Waits for it to change hands, then lets the pairing come back.
local function watch(g: { l: Live, ped: string, item: number, until_s: number }, me: string, now: number)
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
    local g = Give.giving
    if g ~= nil then
        drop_prompt()
        watch(g, me, now)
        return
    end
    local l = if now >= Give.wait_until then taker(me) else nil
    if pressed then
        drop_prompt()
        if l ~= nil and l == owner then
            give(l, me, now)
        end
        return
    end
    if id ~= nil and (l == nil or l ~= owner or l.ped ~= Give.owner_ped or not Prompt.exists(id)) then
        drop_prompt()
    end
    if Give.prompt == nil and l ~= nil then
        local made, why = Prompt.on(l.ped :: string, "GIVE TO " .. string.upper(l.m.name), 0, 0, 0)
        if made ~= nil then
            Give.prompt, Give.owner, Give.owner_ped = made, l, l.ped
            log("give: prompt on " .. l.m.id .. (if why ~= nil then " " .. why else ""))
        else
            log("give: no prompt: " .. tostring(why))
            Give.wait_until = now + 3
        end
    end
end

return Give
