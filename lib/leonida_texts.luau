--!strict
-- Living Leonida: text conversations.
--
-- Runs the chats written in leonida_chats: reads them, decides when one starts,
-- sends their texts one by one, offers your replies in the thread (Messages tab),
-- and carries on down the branch you picked. Where each chat stands is saved with
-- its thread, so it's still there after a restart. A mistake in one chat is logged
-- (and shown) with its line, and leaves the others working.

local L = require("leonida_core")

local Cash = require("cash")
local Who = require("leonida_who")

local call, log, now_s, on_mission, app = L.call, L.log, L.now_s, L.on_mission, L.app

local Texts: any = {
    FIRST_S = 180, -- quiet after loading
    EVERY_MIN_S = 1500, EVERY_MAX_S = 2700, -- between chats starting
    MAX_OPEN = 3, -- no new ones while this many wait on your answer
    AWAY_GAP_S = 9.0, -- between texts while you're not looking (one notification shows every 8 s)
    MAX_REPLIES = 3,
    LINES = 40, -- of the file, read per frame
    reading = nil :: any, -- while the file is being read
    -- Chats about something you did together ("when:")
    AFTER_S = 150, -- they've been gone this long before texting about it
    SPACE_S = 300, -- at least this long after another chat started
    FORGET_S = 86400, -- too old to bring up
    HEIST_S = 300, HEIST_MIN = 100, -- money in this soon after a hold-up, and how much, makes it a heist
    chats = {}, -- in the file's order
    by_id = {},
    unread = false, -- the file couldn't be read at all
    broken = {} :: { [string]: boolean }, -- chats left out over a mistake
    problems = {} :: { string },
    test = nil :: string?,
    test_at = nil :: number?,
    next_at = nil :: number?, -- Unix time
    done = {} :: { [string]: boolean },
    again = {} :: { [string]: boolean }, -- hangouts sent before that may come round again
    last_out = {} :: { [string]: string }, -- who -> their last hangout chat, never twice in a row
    known = {} :: { [string]: boolean },
    events = {} :: { [string]: { [string]: number } }, -- who -> what happened -> when (Unix time)
    away_since = {} :: { [string]: number },
    last_start = 0,
    step_at = 0.0, look_at = 0.0,
    holdup = nil :: { until_s: number, money: number }?,
}
L.Texts = Texts

-- Reading the file ------------------------------------------------------------------------

-- What phones and word processors type instead of the plain characters the kit's font has.
local PLAIN = { ["\226\128\152"] = "'", ["\226\128\153"] = "'", ["\226\128\156"] = '"', ["\226\128\157"] = '"',
    ["\226\128\166"] = "...", ["\226\128\147"] = "-", ["\226\128\148"] = "-", ["\194\160"] = " " }
local UNITS = { s = 1, sec = 1, seconds = 1, min = 60, mins = 60, minute = 60, minutes = 60, h = 3600, hour = 3600,
    hours = 3600 }
local SETTINGS = { from = true, bond = true, hours = true, after = true, needs = true, unless = true,
    when = true, hangout = true, ["for"] = true }
local FOR = { jason = true, lucia = true, either = true }
local WHEN = { heist = true, hurt = true, dance = true, drink = true }

local function trim(s: string): string
    return (string.gsub(string.gsub(s, "^%s+", ""), "%s+$", ""))
end

local function bond_index(name: string): number?
    for i, lv in L.BOND_LEVELS do
        if string.lower(lv.name) == name then
            return i
        end
    end
    return nil
end

-- One [thing] on a line of its own; nil and why when it isn't one we know.
local function read_order(text: string): (any, string?)
    local bond = string.match(text, "^bond%s*([%+%-]?%d+)$")
    if bond ~= nil then
        return { kind = "bond", n = tonumber(bond) }, nil
    end
    local word = string.match(text, "^remember%s+([%w_]+)$")
    if word ~= nil then
        return { kind = "remember", word = word }, nil
    end
    if text == "pickup" then
        return { kind = "pickup" }, nil
    end
    local n, unit = string.match(text, "^wait%s+(%d+)%s*(%a+)$")
    if n ~= nil and unit ~= nil and UNITS[unit] ~= nil then
        return { kind = "wait", s = (tonumber(n) :: number) * UNITS[unit] }, nil
    end
    return nil, "don't know [" .. text .. "]"
end

-- The chats in `source`, and what's wrong with it. A chat with a mistake is left out.
-- `broken`: the names of those. Read in steps of a few lines, as the game limits how
-- much a script does in one go and the file can be any length: call step() until it
-- says true, then the result is in what's returned.
function Texts.reader(source: string): any
    local R: any = { chats = {}, problems = {}, test = nil, broken = {} }
    local rows, problems = {} :: { any }, R.problems
    local n, pos = 0, 1

    -- The next line of the file; false when there are none left.
    local function read_line(): boolean
        if pos > #source then
            return false
        end
        local stop = string.find(source, "\n", pos, true) or #source + 1
        local line = string.sub(source, pos, stop - 1)
        pos = stop + 1
        n += 1
        if string.find(line, "[\194\226]") ~= nil then
            for from, to in PLAIN do
                line = string.gsub(line, from, to)
            end
        end
        line = string.gsub(line, "\t", "    ")
        local text = trim(line)
        if text ~= "" and string.sub(text, 1, 1) ~= "#" then
            table.insert(rows, { indent = #(string.match(line, "^ *") :: string), text = text, line = n })
        end
        return true
    end

    local at = 1
    local bad = nil :: string? -- the first mistake in the chat being read

    local function wrong(row: any, why: string)
        bad = bad or string.format("line %d: %s", row.line, why)
    end

    -- Everything at one indent, up to the first line further left.
    local function block(indent: number): { any }
        local out = {} :: { any }
        while at <= #rows and bad == nil do
            local r = rows[at]
            if string.match(r.text, "^===") or r.indent < indent then
                break
            elseif r.indent > indent then
                wrong(r, "indented too far (or not lined up with the lines above)")
                break
            elseif string.sub(r.text, 1, 1) == ">" then
                local ask = { kind = "ask", options = {} :: { any } }
                while at <= #rows and rows[at].indent == indent and string.sub(rows[at].text, 1, 1) == ">" do
                    local o = rows[at]
                    local say = trim(string.sub(o.text, 2))
                    if say == "" then
                        wrong(o, "this reply is empty")
                    end
                    at += 1
                    local body = {} :: { any }
                    if at <= #rows and rows[at].indent > indent and not string.match(rows[at].text, "^===") then
                        body = block(rows[at].indent)
                        if bad == nil and at <= #rows and rows[at].indent > indent
                            and not string.match(rows[at].text, "^===") then
                            wrong(rows[at], "not lined up with the lines above")
                        end
                    end
                    table.insert(ask.options, { text = say, body = body })
                    if #ask.options > Texts.MAX_REPLIES then
                        wrong(o, "more than " .. Texts.MAX_REPLIES .. " replies in a row")
                    end
                    if bad ~= nil then
                        break
                    end
                end
                table.insert(out, ask)
            else
                local inside = string.match(r.text, "^%[(.*)%]$")
                if inside ~= nil then
                    local order, why = read_order(string.lower(trim(inside)))
                    if order == nil then
                        wrong(r, why or "?")
                    else
                        table.insert(out, order)
                    end
                else
                    table.insert(out, { kind = "text", text = r.text })
                end
                at += 1
            end
        end
        return out
    end

    local chats, names, broken = R.chats, {} :: { [string]: boolean }, R.broken

    -- The next chat, or a line that's in none.
    local function read_chat()
        local r = rows[at]
        local id = string.match(r.text, "^===%s*([%w_]+)%s*=*$")
        if id == nil then
            local t = string.match(r.text, "^test:%s*([%w_]*)$")
            if t ~= nil then
                R.test = if t ~= "" then string.lower(t) else nil
            else
                table.insert(problems, string.format("line %d: %s", r.line, if string.match(r.text, "^===")
                    then "a chat's name is letters, numbers and _ only" else "this isn't in any chat"))
            end
            at += 1
            if string.match(r.text, "^===") then
                while at <= #rows and not string.match(rows[at].text, "^===") do
                    at += 1 -- what's under a bad name goes with it
                end
            end
            return
        end
        at += 1
        bad = nil
        id = string.lower(id)
        local c: any = { id = id }
        while at <= #rows do
            local key, value = string.match(rows[at].text, "^(%a+):%s*(.*)$")
            if key == nil or not SETTINGS[string.lower(key)] then
                break
            end
            key, value = string.lower(key), string.lower(trim(value :: string))
            if key == "hours" then
                local a, b = string.match(value, "^(%d+)%s*%-%s*(%d+)$")
                c.h1, c.h2 = tonumber(a), tonumber(b)
                if c.h1 == nil or c.h2 == nil or c.h1 > 24 or c.h2 > 24 then
                    wrong(rows[at], "hours are written like 18-23")
                end
            elseif key == "bond" then
                c.bond = bond_index(value)
                if c.bond == nil then
                    wrong(rows[at], "no such level: " .. value)
                end
            elseif key == "when" then
                c.when = {} :: { string }
                for word in string.gmatch(value, "[%w_]+") do
                    if not WHEN[word] then
                        wrong(rows[at], "when: is heist, hurt, dance or drink, not " .. word)
                    end
                    table.insert(c.when, word)
                end
                if #c.when == 0 then
                    wrong(rows[at], "when: is empty")
                end
            elseif key == "hangout" then
                if value ~= "yes" and value ~= "no" then
                    wrong(rows[at], "hangout: is yes or no")
                end
                c.hangout = value == "yes"
            elseif key == "for" then
                if not FOR[value] then
                    wrong(rows[at], "for: is jason, lucia or either")
                end
                c.whose = value
            elseif value == "" then
                wrong(rows[at], key .. ": is empty")
            elseif key == "from" and L.Secure.member(value) == nil then
                wrong(rows[at], "nobody called " .. value)
            else
                c[key] = value
            end
            at += 1
        end
        if c.from == nil then
            wrong(r, "no from: line")
        end
        if c.hangout and c.when ~= nil then
            wrong(r, "a hangout chat can't have when:")
        end
        if names[id] then
            wrong(r, "another chat has this name already")
        end
        if bad == nil then
            c.body = if at <= #rows then block(rows[at].indent) else {}
            if bad == nil and at <= #rows and not string.match(rows[at].text, "^===") then
                wrong(rows[at], "not lined up with the lines above")
            end
            if bad == nil and #c.body == 0 then
                wrong(r, "nothing in it")
            end
        end
        if bad ~= nil then
            table.insert(problems, id .. ", " .. bad)
            broken[id] = true
            while at <= #rows and not string.match(rows[at].text, "^===") do
                at += 1
            end
        else
            names[id] = true
            table.insert(chats, c)
        end
    end

    local function finish_up()
        for _, c in chats do
            if c.after ~= nil and not names[c.after] then
                table.insert(problems, c.id .. ": waits for " .. c.after .. ", which isn't here")
            end
        end
        if R.test ~= nil and not names[R.test] then
            table.insert(problems, "test: there's no chat called " .. R.test)
            R.test = nil
        end
    end

    local lines_done = false
    function R.step(): boolean
        if not lines_done then
            for _ = 1, Texts.LINES do
                if not read_line() then
                    lines_done = true
                    break
                end
            end
            return false
        end
        local from = at
        while at <= #rows and at - from < Texts.LINES do
            read_chat()
        end
        if at <= #rows then
            return false
        end
        finish_up()
        return true
    end
    return R
end

-- All of it at once, for short ones.
function Texts.read(source: string): ({ any }, { string }, string?, { [string]: boolean })
    local R = Texts.reader(source)
    while not R.step() do
    end
    return R.chats, R.problems, R.test, R.broken
end

-- Following a chat ------------------------------------------------------------------------

-- `path`: the replies picked so far, a digit each. Gives what comes after the last
-- one up to your next reply, and that choice (nil: the chat ends there). Nil when
-- the path doesn't fit the chat any more (it was rewritten).
function Texts.follow(chat: any, path: string): ({ any }?, any)
    local stack = { { body = chat.body, i = 1 } }
    local items, picked = {} :: { any }, 0
    while #stack > 0 do
        local f = stack[#stack]
        local it = f.body[f.i]
        if it == nil then
            table.remove(stack)
            continue
        end
        f.i += 1
        if it.kind ~= "ask" then
            table.insert(items, it)
        elseif picked == #path then
            return items, it
        else
            picked += 1
            local o = it.options[tonumber(string.sub(path, picked, picked)) or 0]
            if o == nil then
                return nil, nil
            end
            items = {}
            table.insert(stack, { body = o.body, i = 1 })
        end
    end
    if picked < #path then
        return nil, nil
    end
    return items, nil
end

local function keep(name: string, value: any)
    local ok, err = pcall(vise.storage.set, "texts." .. name, value)
    if not ok then
        log("texts: could not save " .. name .. ": " .. tostring(err))
    end
end

local function live(id: string): any
    for _, l in L.crew do
        if l.m.id == id then
            return l
        end
    end
    return nil
end

local function queued(id: string): any
    for _, q in L.Secure.queue do
        if q.id == id then
            return q
        end
    end
    return nil
end

-- The replies you can pick in their thread now, if they're waiting on one.
function Texts.ask(id: string): { any }?
    local s = L.Secure.thread(id).chat
    local c = if s ~= nil then Texts.by_id[s.id] else nil
    if c == nil or queued(id) ~= nil then
        return nil
    end
    local items, ask = Texts.follow(c, s.path)
    return if items ~= nil and ask ~= nil and s.sent >= #items then ask.options else nil
end

function Texts.pick(id: string, n: number)
    local ask = Texts.ask(id)
    local o = if ask ~= nil then ask[n] else nil
    if o == nil then
        return
    end
    local s = L.Secure.thread(id).chat
    s.path ..= tostring(n)
    s.sent, s.wait_until, s.no_pickup = 0, nil, nil
    app.tbtn, app.tscroll = 1, 0
    L.play_sound("select")
    L.Secure.deliver(id, "you", o.text)
end

-- When what this chat is about last happened with them (nil: it hasn't, or long ago).
local function occasion(c: any): (number?, string?)
    local best, which = nil :: number?, nil :: string?
    for _, what in c.when do
        local at = (Texts.events[Who.key(c.from)] or {})[what]
        if at ~= nil and now_s() - at < Texts.FORGET_S and (best == nil or at > best) then
            best, which = at, what
        end
    end
    return best, which
end

function Texts.start(c: any)
    local t = L.Secure.thread(c.from)
    t.chat = { id = c.id, path = "", sent = 0 }
    t.intro = true
    Texts.last_start = now_s()
    if c.when ~= nil then
        local _, what = occasion(c)
        if what ~= nil then
            Texts.events[Who.key(c.from)][what] = nil -- one chat about it, not one after another
            keep("events", Texts.events)
        end
    end
    L.Secure.add(c.from)
    L.Secure.save(c.from)
    log(string.format("texts: %s from %s", c.id, c.from))
end

-- It's been sent: once only, or for a hangout, until they've sent all the others.
local function used(id: string, chat: string)
    Texts.done[chat] = true
    keep("done", Texts.done)
    if Texts.again[chat] then
        Texts.again[chat] = nil
        keep("again", Texts.again)
    end
    local c = Texts.by_id[chat]
    if c ~= nil and c.hangout then
        Texts.last_out[id] = chat
        keep("last_out", Texts.last_out)
    end
end

local function finish(id: string, c: any)
    L.Secure.thread(id).chat = nil
    L.Secure.save(id)
    used(id, c.id)
    log("texts: " .. c.id .. " finished")
end

-- Something you did with someone that they may text about later.
function Texts.happened(id: string, what: string)
    local key = Who.key(id) -- it was the one you were playing who was there
    Texts.events[key] = Texts.events[key] or {}
    Texts.events[key][what] = now_s()
    keep("events", Texts.events)
    log(string.format("texts: %s, %s", key, what))
end

local function money(): number?
    if not Cash.available() then
        return nil
    end
    local total = 0
    for _, account in { "wallet", "bank", "stash" } do
        local b = Cash.balance(account :: any)
        if b == nil then
            return nil
        end
        total += b
    end
    return total
end

-- You're holding someone up with the crew around (leonida_cover).
function Texts.held_up()
    local h = Texts.holdup
    local have = if h ~= nil then h.money else money()
    if have ~= nil then
        Texts.holdup = { until_s = vise.time.clock() + Texts.HEIST_S, money = have }
    end
end

-- After a hold-up: money coming in makes it a heist for everyone with you.
local function watch_holdup(now: number)
    local h = Texts.holdup
    if h == nil then
        return
    elseif now > h.until_s or on_mission() then
        Texts.holdup = nil
        return
    end
    local have = money()
    if have == nil or have < h.money then
        h.money = have or h.money -- spent some
    elseif have - h.money >= Texts.HEIST_MIN then
        Texts.holdup = nil
        for _, l in L.crew do
            if l.phase == "with_you" then
                Texts.happened(l.m.id, "heist")
            end
        end
    end
end

-- Still to be sent, this time round.
local function unsent(c: any): boolean
    return not Texts.done[c.id] or (c.hangout == true and Texts.again[c.id] == true)
end

-- Whether what it asks for has come about: whose phone it is (Jason's unless it
-- says otherwise), closeness, other chats, words.
local function allowed(c: any, l: any): boolean
    local whose = c.whose or "jason"
    if whose ~= "either" and whose ~= Who.now then
        return false
    end
    return not ((c.after ~= nil and not Texts.done[c.after]) or (c.needs ~= nil and not Texts.known[c.needs])
        or (c.unless ~= nil and Texts.known[c.unless] == true)
        or (c.bond ~= nil and (L.bond_level(l.saved)) < c.bond))
end

-- Whether they have a hangout chat left to send besides this one. One waiting for its
-- hour counts; one that needs you to be closer first doesn't hold up the others.
local function others_left(id: string, besides: string?): boolean
    local l = live(id)
    for _, c in Texts.chats do
        if l ~= nil and c.hangout and c.from == id and c.id ~= besides and unsent(c) and allowed(c, l) then
            return true
        end
    end
    return false
end

-- Anyone who has sent all their hangout chats starts over.
local function next_round()
    for _, l in L.crew do
        local id = l.m.id
        if L.Secure.thread(id).chat == nil and not others_left(id, nil) then
            local n = 0
            for _, c in Texts.chats do
                if c.hangout and c.from == id and Texts.done[c.id] and allowed(c, l) then
                    Texts.again[c.id] = true
                    n += 1
                end
            end
            if n > 0 then
                keep("again", Texts.again)
                log(string.format("texts: %s starts over, %d hangout chats", id, n))
            end
        end
    end
end

-- Whether a chat can start now. Never while they're with you, and never twice; a
-- hangout comes round again once they've sent the rest of theirs.
function Texts.ready(c: any, hour: number): boolean
    local l = live(c.from)
    if not unsent(c) or l == nil or l.phase ~= "home" or L.Secure.thread(c.from).chat ~= nil
        or L.Secure.pending(c.from) ~= nil then
        return false
    end
    if c.when ~= nil and (occasion(c) == nil or now_s() - (Texts.away_since[c.from] or now_s()) < Texts.AFTER_S) then
        return false
    end
    if not allowed(c, l) or (c.hangout and Texts.last_out[c.from] == c.id and others_left(c.from, c.id)) then
        return false
    end
    if c.h1 ~= nil and c.h2 ~= nil then
        return if c.h1 <= c.h2 then hour >= c.h1 and hour < c.h2 else hour >= c.h1 or hour < c.h2
    end
    return true
end

-- How long before their next text: a moment to type it, or enough for its own
-- notification while you're not looking.
local function gap(id: string, text: string): number
    return if L.Secure.visible(id) then math.clamp(1.3 + #text * 0.035, 1.6, 4.5) else Texts.AWAY_GAP_S
end

-- Carries on the chat in one thread.
local function carry_on(id: string, now: number)
    local s = L.Secure.thread(id).chat
    if s == nil then
        return
    end
    local c = Texts.by_id[s.id]
    if c == nil and Texts.broken[s.id] then
        return -- a typo in it: carries on once that's fixed
    end
    local items, ask = nil :: { any }?, nil :: any
    if c ~= nil then
        items, ask = Texts.follow(c, s.path)
    end
    if c == nil or items == nil then
        log("texts: " .. s.id .. " was changed or removed; dropped")
        used(id, s.id) -- not again from the top
        L.Secure.thread(id).chat = nil
        L.Secure.save(id)
        return
    end
    local q = queued(id)
    if q ~= nil then
        if q.chat and L.Secure.visible(id) then
            q.at = math.min(q.at, now + gap(id, q.text)) -- you're looking now: no need to space them out
        end
        return
    end
    if s.wait_until ~= nil then
        if now_s() < s.wait_until then
            return
        end
        s.wait_until = nil
    end
    local it = items[s.sent + 1]
    if it == nil then
        if ask == nil then
            finish(id, c)
        end
    elseif it.kind == "text" and s.no_pickup then
        s.sent += 1 -- what they'd have said about where they are
    elseif it.kind == "text" then
        local l = live(id)
        if not L.Secure.visible(id) and (on_mission()
            or (l ~= nil and l.phase ~= "home" and l.phase ~= "waiting")) then
            return -- busy, or they're right there with you: it keeps
        end
        local first = s.path == "" and s.sent == 0
        table.insert(L.Secure.queue, { id = id, text = it.text, chat = true,
            at = now + (if first then 0 else gap(id, it.text)),
            landed = function()
                s.sent += 1
            end })
    else
        s.sent += 1
        if it.kind == "wait" then
            s.wait_until = now_s() + it.s
        elseif it.kind == "pickup" then
            local l = live(id)
            if l == nil or not L.Pickup.start(l) then
                s.no_pickup = true
                L.Secure.say(id, "Actually just call me when you're ready.", nil, 1.5)
            end
        elseif it.kind == "remember" then
            Texts.known[it.word] = true
            keep("known", Texts.known)
        elseif it.kind == "bond" then
            local l = live(id)
            if l ~= nil then
                L.add_bond(l, it.n, "text")
            end
        end
        L.Secure.save(id)
    end
end

local function wanted(): boolean
    local me = L.player_ped()
    local ok, stars = false, nil
    if me ~= nil then
        ok, stars = call("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", me)
    end
    return ok and type(stars) == "number" and stars > 0
end

local function use(R: any)
    Texts.chats, Texts.problems, Texts.test, Texts.broken = R.chats, R.problems, R.test, R.broken
    Texts.by_id = {}
    for _, c in Texts.chats do
        Texts.by_id[c.id] = c
    end
    log(string.format("texts: %d chats read, %d problems", #Texts.chats, #Texts.problems))
    for _, p in Texts.problems do
        log("texts: " .. p)
    end
end

function Texts.load(source: string)
    local R = Texts.reader(source)
    while not R.step() do
    end
    use(R)
end

local loaded_at = vise.time.clock()
local said_problems = false

function Texts.tick()
    if Texts.reading ~= nil then
        -- A bit per frame. Nothing else until it's all read: a chat that isn't there yet
        -- would look like one that was taken out.
        local ok, over = pcall(Texts.reading.step)
        if not ok then
            Texts.problems = { "leonida_chats can't be read: " .. tostring(over) }
            log("texts: " .. Texts.problems[1])
            Texts.reading, Texts.unread = nil, true
        elseif over then
            use(Texts.reading)
            Texts.reading = nil
        end
        return
    elseif Texts.unread then
        return -- it couldn't be read: every chat stays where it is
    end
    local now = vise.time.clock()
    if now < Texts.step_at then
        return
    end
    Texts.step_at = now + 0.2
    if not said_problems and now >= loaded_at + 4 then
        said_problems = true
        if #Texts.problems > 0 then
            L.Notice.show("Texts: " .. Texts.problems[1] .. (if #Texts.problems > 1
                then string.format(" (and %d more)", #Texts.problems - 1) else ""), 10)
        end
    end
    if Texts.test ~= nil and now >= loaded_at + 5 then
        -- Sent from the top, whatever its conditions and however often it was sent.
        local c = Texts.by_id[Texts.test]
        Texts.test = nil
        Texts.done[c.id] = nil
        for i = #L.Secure.queue, 1, -1 do
            if L.Secure.queue[i].id == c.from then
                table.remove(L.Secure.queue, i)
            end
        end
        Texts.start(c)
    end
    for _, id in table.clone(L.Secure.order) do
        carry_on(id, now)
    end
    if now < Texts.look_at then
        return
    end
    Texts.look_at = now + 5
    watch_holdup(now)
    for _, l in L.crew do
        if l.phase ~= "home" or Texts.away_since[l.m.id] == nil then
            Texts.away_since[l.m.id] = now_s()
        end
    end
    if Texts.next_at == nil or L.tile_id == nil or app.open or on_mission()
        or #L.Secure.queue > 0 or wanted() then
        return
    end
    local hour = (L.Secure.clock())
    local list = {} :: { any }
    -- Something you just did together comes first, without the long wait.
    if now_s() - Texts.last_start >= Texts.SPACE_S then
        for _, c in Texts.chats do
            if c.when ~= nil and Texts.ready(c, hour) then
                table.insert(list, c)
            end
        end
        if #list > 0 then
            Texts.start(list[math.random(#list)])
            Texts.next_at = math.max(Texts.next_at, now_s() + Texts.EVERY_MIN_S)
            keep("next", Texts.next_at)
            return
        end
    end
    if now_s() < Texts.next_at then
        return
    end
    local open = 0
    for _, id in L.Secure.order do
        if L.Secure.thread(id).chat ~= nil then
            open += 1
        end
    end
    if open >= Texts.MAX_OPEN then
        return
    end
    next_round()
    for _, c in Texts.chats do
        if c.when == nil and Texts.ready(c, hour) then
            table.insert(list, c)
        end
    end
    if #list > 0 then
        Texts.start(list[math.random(#list)])
        Texts.next_at = now_s() + math.random(Texts.EVERY_MIN_S, Texts.EVERY_MAX_S)
        keep("next", Texts.next_at)
    end
end

-- What's saved: chats finished, words remembered, when the next may come.
for _, name in { "done", "known", "again" } do
    local ok, v = pcall(vise.storage.get, "texts." .. name)
    if ok and type(v) == "table" then
        for k, on in v :: any do
            if type(k) == "string" and on == true then
                Texts[name][k] = true
            end
        end
    end
end
do
    local ok, v = pcall(vise.storage.get, "texts.events")
    if ok and type(v) == "table" then
        for id, list in v :: any do
            if type(id) == "string" and type(list) == "table" then
                Texts.events[id] = {}
                for what, at in list do
                    if type(what) == "string" and type(at) == "number" then
                        Texts.events[id][what] = at
                    end
                end
            end
        end
    end
end
do
    local ok, v = pcall(vise.storage.get, "texts.last_out")
    if ok and type(v) == "table" then
        for id, chat in v :: any do
            if type(id) == "string" and type(chat) == "string" then
                Texts.last_out[id] = chat
            end
        end
    end
end
do
    local ok, v = pcall(vise.storage.get, "texts.next")
    local soonest = now_s() + Texts.FIRST_S
    Texts.next_at = if ok and type(v) == "number"
        then math.clamp(v, soonest, now_s() + Texts.EVERY_MAX_S) else soonest
end
-- Everyone you've texted with keeps their thread.
L.Secure.list_threads()
local ok, source = pcall(require, "leonida_chats")
if ok and type(source) == "string" then
    Texts.reading = Texts.reader(source)
else
    Texts.unread = true
    Texts.problems = { "leonida_chats can't be read: " .. tostring(source) }
    log("texts: " .. Texts.problems[1])
end

return Texts
