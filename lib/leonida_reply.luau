--!strict
-- Living Leonida: followers answering when you talk to them.
--
-- A follower is paired with you as the game's companion (their icon, walking
-- beside you, not turning on you). While paired, Talk makes Jason use the lines
-- meant for Lucia and the follower stays quiet. Without the pairing the game
-- runs its normal conversation: ordinary lines, and answers in their own voice.
-- So the pairing is paused only while you're locked on to them, and put back
-- once you've both finished. They keep their follow task and still ignore your
-- hits throughout; their companion icon goes with the pairing, so it's gone
-- for that moment.

local L = require("leonida_core")
local VehicleHelpers = require("vehicle_helpers")

local call, crew, distance, exists = L.call, L.crew, L.distance, L.exists
local is_dead, log, player_ped, pos_of = L.is_dead, L.log, L.player_ped, L.pos_of

type Live = L.Live

local Reply = {
    REACH_M = 10.0, -- no need to ask about anyone further away
    LET_GO_S = 1.0, -- lock-on released this long before the pairing can come back
    QUIET_S = 1.0, -- neither of you speaking this long
    ANSWER_S = 4.0, -- how long they get to start answering after your line
    who = nil :: Live?, -- whose pairing is paused
    ped = nil :: string?,
    locked_at = 0.0, -- last moment you were locked on to them
    spoke_at = 0.0, -- last moment either of you was speaking
    my_line_at = nil :: number?, -- your line that hasn't been answered yet
    mine = 0, theirs = 0, -- the lines playing now
    retry_at = 0.0, tries = 0,
    hold_until = 0.0, -- kept paused until then while you hand them something (leonida_give)
}
L.Reply = Reply

-- Whether this member's pairing is paused (their follow task is left alone then).
function Reply.holds(l: Live): boolean
    return Reply.who == l
end

local function line_of(ped: string): number
    local ok, line = call("AUDIO::_GET_PLAYING_SPEECH_CONTEXT", "h->u32", ped)
    return if ok and type(line) == "number" then line else 0
end

local function speaking(ped: string): boolean
    local ok, yes = call("AUDIO::IS_ANY_SPEECH_PLAYING", "h->b", ped)
    return ok and yes == true
end

local function fighting(ped: string): boolean
    local ok, yes = call("PED::IS_PED_IN_COMBAT", "h,h->b", ped, L.NO_ENTITY_HANDLE)
    return ok and yes == true
end

-- With you, on foot, and nothing more pressing going on.
local function free_to_talk(l: Live, me: string): boolean
    local ped = l.ped
    return l.phase == "with_you" and l.partner_follow == true and l.covering == nil
        and ped ~= nil and exists(ped) and not is_dead(ped) and not fighting(ped)
        and (L.Cover == nil or L.Cover.target == nil)
        and VehicleHelpers.current_vehicle(me) == nil and VehicleHelpers.current_vehicle(ped) == nil
end

local function locked_on(pid: any, ped: string): boolean
    local ok, yes = call("PLAYER::IS_PLAYER_TARGETTING_ENTITY", "u64,h,b->b", pid, ped, false)
    return ok and yes == true
end

local function pause(l: Live, me: string, now: number)
    local ped = l.ped :: string
    local ok, err = call("PED::_REMOVE_FOLLOWER_FROM_PED", "h,h,b,b->", me, ped, true, true)
    if not ok then
        log(string.format("reply: %s's pairing can't be paused: %s", l.m.id, tostring(err)))
        return
    end
    Reply.who, Reply.ped = l, ped
    Reply.locked_at, Reply.spoke_at, Reply.my_line_at = now, 0, nil
    Reply.mine, Reply.theirs = line_of(me), line_of(ped)
    Reply.retry_at, Reply.tries = 0, 0
    log(string.format("reply: %s's pairing paused", l.m.id))
end

local function forget()
    Reply.who, Reply.ped, Reply.my_line_at = nil, nil, nil
    Reply.hold_until = 0
end

-- Pauses their pairing (or keeps it paused) for a handover, at most `seconds`.
function Reply.hold(l: Live, me: string, now: number, seconds: number)
    if Reply.who == nil then
        pause(l, me, now)
    end
    if Reply.who == l then
        Reply.hold_until = now + seconds
    end
end

-- The handover is over: the pairing comes back as it does after a talk.
function Reply.release(l: Live)
    if Reply.who == l then
        Reply.hold_until = 0
    end
end

-- Pairs them again; tried up to five times, half a second apart.
local function resume(l: Live, me: string, now: number, why: string)
    if now < Reply.retry_at then
        return
    end
    Reply.retry_at = now + 0.5
    Reply.tries += 1
    if L.pair_again(l.ped :: string, me) then
        log(string.format("reply: %s paired again (%s)", l.m.id, why))
        forget()
    elseif Reply.tries >= 5 then
        log(string.format("reply: %s would not pair again (%s)", l.m.id, why))
        forget()
    end
end

-- Logs who says what, and counts a chat the way talking at their spot does.
local function listen(l: Live, ped: string, me: string, now: number)
    local mine, theirs = line_of(me), line_of(ped)
    if mine ~= 0 and mine ~= Reply.mine then
        Reply.my_line_at = now
        log(string.format("reply: you say 0x%08X", mine))
    end
    if theirs ~= 0 and theirs ~= Reply.theirs then
        log(string.format("reply: %s says 0x%08X%s", l.m.id, theirs,
            if Reply.my_line_at ~= nil then " (answering you)" else ""))
        if Reply.my_line_at ~= nil then
            Reply.my_line_at = nil
            local t = vise.perf.now_ms() / 1000
            if t - (l.talked_at or -L.CHAT_EVERY_S) >= L.CHAT_EVERY_S then
                l.talked_at = t
                L.add_bond(l, L.BOND_CHAT, "talk")
            end
        end
    end
    Reply.mine, Reply.theirs = mine, theirs
    if mine ~= 0 or theirs ~= 0 or speaking(me) or speaking(ped) then
        Reply.spoke_at = now
    end
end

function Reply.tick()
    local me = player_ped()
    if me == nil then
        return
    end
    local now = vise.time.clock()
    local okid, pid = call("PLAYER::PLAYER_ID", "->u64")
    if not okid then
        return
    end

    local who = Reply.who
    if who ~= nil then
        local ped = Reply.ped :: string
        if who.ped ~= ped or not exists(ped) or is_dead(ped) or who.phase ~= "with_you" then
            forget() -- gone, down or sent home: that takes the pairing apart itself
            return
        end
        if not free_to_talk(who, me) then
            resume(who, me, now, "something came up")
            return
        end
        listen(who, ped, me, now)
        if locked_on(pid, ped) then
            Reply.locked_at = now
            return
        end
        if now < Reply.hold_until then
            return
        end
        if now - Reply.locked_at < Reply.LET_GO_S or now - Reply.spoke_at < Reply.QUIET_S then
            return
        end
        local asked = Reply.my_line_at
        if asked ~= nil and now - asked < Reply.ANSWER_S then
            return
        end
        resume(who, me, now, if asked ~= nil then "no answer came" else "done talking")
        return
    end

    local here = pos_of(me)
    if here == nil then
        return
    end
    for _, l in crew do
        local ped = l.ped
        if l.phase == "with_you" and ped ~= nil then
            local p = pos_of(ped)
            if p ~= nil and distance(here, p) <= Reply.REACH_M and locked_on(pid, ped) and free_to_talk(l, me) then
                pause(l, me, now)
                return
            end
        end
    end
end

return Reply
