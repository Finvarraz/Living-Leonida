--!strict
-- Living Leonida: the encrypted line.
--
-- Message threads (the Messages tab): Niko, story contacts such as Raul (leonida_story)
-- and the crew's text conversations (leonida_texts): their lines, offers you can
-- take or turn down, typing and connecting, saving, and drawing the thread in
-- the Crew app.

local L = require("leonida_core")

local Cash = require("cash")
local Who = require("leonida_who")
local Draw = require("ui_kit_draw")
local UI = require("ui_kit")

local Notice, call, log, now_s = L.Notice, L.call, L.log, L.now_s
local on_mission, Ability, C, CREW = L.on_mission, L.Ability, L.C, L.CREW
local Jobs, app = L.Jobs, L.app

type Member = L.Member

-- The Secure tab's state (functions under "Secure messages").
local Secure: any = L.fill(L.Secure, {
    order = { "niko" }, -- contacts with a secure thread, as the tab lists them
    threads = {}, -- Who.key(id) -> thread, loaded on first use
    queue = {}, -- replies on their way: { id, text, offer, at }
    connect_until = 0.0, -- "Connecting secure line" until then
    quiet_until = 0.0, -- one notification at a time
    intro_at = vise.time.clock() + 120, -- Niko's first message, two minutes in
    max_scroll = 0.0,
})

type SecureOffer = { title: string, area: string, pay: number, state: string, x: number?, y: number?, z: number? }
type SecureMsg = { from: string, text: string, hh: number, mm: number, offer: SecureOffer?, shown_at: number? }
type SecureThread = { msgs: { SecureMsg }, unread: number, intro: boolean, next_offer: number, loaded: boolean,
    last: number, -- when the newest message came (Unix time), for the order of the list
    chat: { id: string, path: string, sent: number, wait_until: number? }? } -- the conversation going on (leonida_texts)

-- What Niko says. Offers go to a contract once jobs exist.
Secure.lines = {
    intro = {
        "This line is encrypted. Use it for work, not your phone's messages.",
        "My employers do not like being read. Neither do I.",
        "When there is work, you hear it here first.",
    },
    quiet = {
        "Nothing today. I will message you.",
        "Quiet week. Enjoy it, it does not last.",
        "If I need you, you will know.",
        "No work. Go and live a little.",
    },
    offers = {
        { text = "A man borrowed from my employers and now he hides from them. They want him found. Not talked to.",
            title = "Find the borrower", area = "Vice City", pay = 6000 },
        { text = "Someone has been selling on my employers' corners. He needs to stop. Permanently.",
            title = "Close a corner", area = "Leonida Keys", pay = 8000 },
        { text = "A courier talks too much to the wrong people. My employers want him quiet.",
            title = "Quiet the courier", area = "Port Gellhorn", pay = 7000 },
    },
}

function Secure.member(id: string): Member?
    for _, m in CREW do
        if m.id == id then
            return m
        end
    end
    return nil
end

function Secure.clock(): (number, number)
    local okh, hh = call("CLOCK::GET_CLOCK_HOURS", "->i32")
    local okm, mm = call("CLOCK::GET_CLOCK_MINUTES", "->i32")
    return if okh and type(hh) == "number" then hh else 0, if okm and type(mm) == "number" then mm else 0
end

function Secure.thread(id: string): SecureThread
    local key = Who.key(id)
    local t = Secure.threads[key]
    if t ~= nil then
        return t
    end
    t = { msgs = {}, unread = 0, intro = false, next_offer = 0, loaded = true, last = 0, chat = nil }
    local ok, v = pcall(vise.storage.get, "secure." .. key)
    if ok and type(v) == "table" then
        local s = v :: any
        t.unread = if type(s.unread) == "number" then s.unread else 0
        t.intro = s.intro == true
        t.last = if type(s.last) == "number" then s.last else 0
        if type(s.chat) == "table" and type(s.chat.id) == "string" and type(s.chat.path) == "string" then
            t.chat = { id = s.chat.id, path = s.chat.path, sent = tonumber(s.chat.sent) or 0,
                wait_until = tonumber(s.chat.wait_until) }
        end
        t.next_offer = if type(s.next_offer) == "number" then s.next_offer else 0
        if type(s.msgs) == "table" then
            for _, m in s.msgs do
                if type(m) == "table" and type(m.text) == "string" then
                    local o = if type(m.offer) == "table" then m.offer else nil
                    table.insert(t.msgs, { from = if m.from == "you" then "you" else id, text = m.text,
                        hh = tonumber(m.hh) or 0, mm = tonumber(m.mm) or 0, shown_at = -1,
                        offer = if o ~= nil then { title = tostring(o.title), area = tostring(o.area),
                            pay = tonumber(o.pay) or 0, state = tostring(o.state), x = tonumber(o.x), y = tonumber(o.y),
                            z = tonumber(o.z) } else nil })
                end
            end
        end
    end
    Secure.threads[key] = t
    return t
end

function Secure.save(id: string)
    local t = Secure.thread(id)
    while #t.msgs > 40 do
        table.remove(t.msgs, 1)
    end
    local msgs = {}
    for _, m in t.msgs do
        table.insert(msgs, { from = m.from, text = m.text, hh = m.hh, mm = m.mm, offer = m.offer })
    end
    local ok, err = pcall(vise.storage.set, "secure." .. Who.key(id), { msgs = msgs, unread = t.unread, intro = t.intro,
        next_offer = t.next_offer, last = t.last, chat = t.chat })
    if not ok then
        log("could not save secure thread " .. id .. ": " .. tostring(err))
    end
end

-- Gives someone a thread in the list.
function Secure.add(id: string)
    if table.find(Secure.order, id) == nil then
        table.insert(Secure.order, id)
        Secure.unsorted = true
    end
end

-- The threads on this phone: the secure line, and everyone you've texted with.
function Secure.list_threads()
    Secure.order = { "niko" }
    if L.Story ~= nil then
        L.Story.list_contacts()
    end
    for _, m in CREW do
        local t = Secure.thread(m.id)
        if #t.msgs > 0 or t.chat ~= nil then
            Secure.add(m.id)
        end
    end
    Secure.sort()
end

-- Newest conversation first. Not while the app is open: rows would move under you.
function Secure.sort()
    Secure.unsorted = false
    local place: { [string]: number } = {}
    for i, id in Secure.order do
        place[id] = i
    end
    table.sort(Secure.order, function(a: string, b: string)
        local x, y = Secure.thread(a).last, Secure.thread(b).last
        return if x ~= y then x > y else place[a] < place[b]
    end)
end

-- The offer still waiting on an answer, if any.
function Secure.pending(id: string): SecureOffer?
    local msgs = Secure.thread(id).msgs
    for i = #msgs, 1, -1 do
        local o = msgs[i].offer
        if o ~= nil then
            return if o.state == "open" then o else nil
        end
    end
    return nil
end

function Secure.connecting(): boolean
    return vise.time.clock() < Secure.connect_until
end

-- Whether their thread is on screen now (so a new message isn't unread).
function Secure.visible(id: string): boolean
    return app.open and app.view == "thread" and app.thread == id and not Secure.connecting()
end

function Secure.unread_total(): number
    local n = 0
    for _, id in Secure.order do
        n += Secure.thread(id).unread
    end
    return n
end

-- Adds a message to their thread. One from them off screen counts as unread and
-- says so with a notification that leaves you free to move.
function Secure.deliver(id: string, from: string, text: string, offer: SecureOffer?)
    local t = Secure.thread(id)
    local hh, mm = Secure.clock()
    table.insert(t.msgs, { from = from, text = text, hh = hh, mm = mm, offer = offer })
    t.last = now_s()
    Secure.unsorted = true
    if from ~= "you" then
        if Secure.visible(id) then
            L.play_sound("secure")
        else
            t.unread += 1
            local now = vise.time.clock()
            if now >= Secure.quiet_until then
                Secure.quiet_until = now + 8
                local m = Secure.member(id)
                L.play_sound("secure")
                Notice.card(if m ~= nil then m.name else id, text, if m ~= nil then m.face else nil,
                    if (m ~= nil and m.line) or (L.Story ~= nil and L.Story.replies[id] ~= nil) then "SECURE MESSAGE" else "MESSAGE")
            end
        end
    end
    Secure.save(id)
end

-- Their replies arrive one by one, typed (`at`: when each lands).
function Secure.say(id: string, text: string, offer: SecureOffer?, gap: number?)
    local last = Secure.queue[#Secure.queue]
    local at = math.max(vise.time.clock(), if last ~= nil then last.at else 0) + (gap or 1.4)
    table.insert(Secure.queue, { id = id, text = text, offer = offer, at = at })
end

function Secure.typing(id: string): boolean
    local q = Secure.queue[1]
    return q ~= nil and q.id == id and vise.time.clock() >= q.at - 1.2
end

-- Jobs ------------------------------------------------------------------------------------
-- Work the crew give you over the secure line. One job at a time. A hit: the
-- target hangs around a spot near a road; a small red circle on the map marks
-- the area, and once you're there and can see them, a marker locks onto them.
-- Kill them for the pay; lose them, die or run out of time and it's off. A
-- story mission starting calls it off with no penalty. Not kept past a restart.

-- You called them: what they say back once the line connects.
function Secure.answer(id: string)
    -- Story contacts (Raul) have their own short replies, no work.
    local own = if L.Story ~= nil then L.Story.replies[id] else nil
    if own ~= nil then
        Secure.say(id, own[math.random(1, #own)], nil, 1.6)
        return
    end
    if id ~= "niko" then
        return
    end
    local t = Secure.thread(id)
    local lines = Secure.lines
    if not t.intro then
        t.intro = true
        for i, line in lines.intro do
            Secure.say(id, line, nil, if i == 1 then 1.6 else 1.8)
        end
        return
    end
    local spot = if Jobs.active == nil and now_s() >= t.next_offer and Secure.pending(id) == nil
        then Jobs.plan() else nil
    if Jobs.active ~= nil and Jobs.active.from == id and Jobs.active.phase == "paying" then
        Secure.say(id, "Patience. The money is coming.", nil, 1.6)
    elseif Jobs.active ~= nil and Jobs.active.from == id then
        Secure.say(id, "You have a job. Finish it, then we talk.", nil, 1.6)
    elseif Secure.pending(id) ~= nil then
        Secure.say(id, "The offer still stands.", nil, 1.6)
    elseif spot ~= nil then
        local pick = lines.offers[math.random(1, #lines.offers)]
        Secure.say(id, pick.text, { title = pick.title, area = Jobs.where(spot.x, spot.y), pay = pick.pay,
            state = "open", x = spot.x, y = spot.y, z = spot.z }, 1.8)
    else
        Secure.say(id, lines.quiet[math.random(1, #lines.quiet)], nil, 1.6)
    end
end

-- Opens their thread: the line connects, then they answer.
function Secure.enter(id: string, called: boolean)
    app.tab, app.view, app.thread = "secure", "thread", id
    app.tscroll, app.tbtn = 0, 1
    Secure.connect_until = vise.time.clock() + (if called then 1.1 else 0)
    if called then
        Secure.queue = {}
        Secure.answer(id)
        local q = Secure.queue[1]
        if q ~= nil then
            -- Count the first reply from when the line is up.
            local shift = Secure.connect_until - vise.time.clock()
            for _, e in Secure.queue do
                e.at += shift
            end
        end
    end
end

-- You answered an offer.
function Secure.reply(id: string, take: boolean)
    local o = Secure.pending(id)
    if o == nil then
        return
    end
    local t = Secure.thread(id)
    L.play_sound("select")
    if take and Jobs.active ~= nil then
        Secure.deliver(id, "you", "I'm in.")
        Secure.say(id, "One job at a time. Finish the one you have.", nil, 1.5)
        return
    elseif take and on_mission() then
        Secure.deliver(id, "you", "I'm in.")
        Secure.say(id, "Not now. You have too much attention on you.", nil, 1.5)
        return
    end
    o.state = if take then "taken" else "passed"
    t.next_offer = now_s() + 600
    Secure.deliver(id, "you", if take then "I'm in." else "Not this time.")
    if take then
        o.area = if o.x ~= nil and o.y ~= nil then Jobs.where(o.x, o.y) else o.area
        local ok, why = Jobs.start(id, o, "Good. ")
        if not ok then
            o.state = "passed"
            Secure.say(id, "He has moved on. I will be in touch.", nil, 1.5)
            log("secure: " .. id .. " job could not start: " .. tostring(why))
        end
        Secure.save(id)
    else
        Secure.say(id, "Your choice. There will be others.", nil, 1.5)
    end
end

-- Every tick: replies landing, and Niko's first message.
function Secure.tick(dt: number)
    local _ = dt
    local now = vise.time.clock()
    local q = Secure.queue[1]
    if q ~= nil and now >= q.at then
        table.remove(Secure.queue, 1)
        if q.landed ~= nil then
            q.landed()
        end
        Secure.deliver(q.id, q.id, q.text, q.offer)
    end
    if Secure.unsorted and not app.open then
        Secure.sort()
    end
    -- Niko introduces the line himself a couple of minutes into free roam.
    local t = Secure.thread("niko")
    if not t.intro and #Secure.queue == 0 and now >= Secure.intro_at and not on_mission() and not app.open then
        t.intro = true
        Secure.save("niko")
        for i, line in Secure.lines.intro do
            Secure.say("niko", line, nil, if i == 1 then 0 else 2.5)
        end
    end
end

-- Drawing ---------------------------------------------------------------------------------

function Secure.face(id: string, cx: number, cy: number, d: number)
    local m = Secure.member(id)
    local f = if m ~= nil and m.face ~= nil then L.face_pic(m.face) else nil
    if f ~= nil then
        Draw.shape("circle", cx - d / 2, cy - d / 2, d, d, C.line)
        Draw.image(f, cx - d / 2, cy - d / 2, d, d)
    else
        Draw.shape("circle", cx - d / 2, cy - d / 2, d, d, C.faint)
        UI.text(string.sub(if m ~= nil then m.name else id, 1, 1), cx, cy - d * 0.18,
            { size = L.cap(d * 0.36, "bold"), face = "bold", color = C.text, align = "center", capline = true })
    end
end

-- The text as it decrypts: scrambled characters settle into words left to right.
function Secure.scramble(text: string, p: number): string
    if p >= 1 then
        return text
    end
    local glyphs = "#$%&*+=?@0123456789ABCDEFXZ"
    local tick = math.floor(vise.time.clock() * 24)
    local out = table.create(#text)
    local n = #text
    for i = 1, n do
        local ch = string.sub(text, i, i)
        if ch == " " or i / n <= p then
            out[i] = ch
        else
            local k = ((i * 31 + tick * 7) % #glyphs) + 1
            out[i] = string.sub(glyphs, k, k)
        end
    end
    return table.concat(out)
end

function Secure.lock(x: number, y: number, s: number, c: { number })
    if not Draw.icon("lock", x, y, s, s, c) then
        Draw.round_rect(x + s * 0.2, y + s * 0.45, s * 0.6, s * 0.45, s * 0.08, c)
        Draw.frame(x + s * 0.32, y + s * 0.12, s * 0.36, s * 0.4, s * 0.09, c)
    end
end

-- The Secure tab: one row per contact.
function Secure.draw_rows(x: number, top: number, w: number, bottom: number, pad: number, h: number)
    local row_h = h * 0.115
    local d = row_h * 0.62
    local visible = math.max(1, math.floor((bottom - top) / row_h))
    local first = math.clamp(app.sel - math.floor(visible / 2), 1, math.max(1, #Secure.order - visible + 1))
    for i = first, math.min(#Secure.order, first + visible - 1) do
        local id = Secure.order[i]
        local ry = top + (i - first) * row_h
        if ry + row_h > bottom then
            break
        end
        local t = Secure.thread(id)
        local m = Secure.member(id)
        if i == app.sel then
            Draw.round_rect(x + pad * 0.5, ry + 2, w - pad, row_h - 4, row_h * 0.18, C.select)
        end
        Secure.face(id, x + pad + d / 2, ry + row_h / 2, d)
        local tx = x + pad + d + pad * 0.8
        local maxw = x + w - pad - tx
        local name_cap = row_h * 0.17
        UI.text(if m ~= nil then m.name else id, tx, ry + row_h * 0.27, { size = L.cap(name_cap, "bold"), face = "bold",
            color = C.text, capline = true, max_width = maxw * 0.7 })
        local last = t.msgs[#t.msgs]
        local stat_cap = row_h * 0.13
        local sy = ry + row_h * 0.27 + name_cap + row_h * 0.14
        if last ~= nil then
            UI.text(string.format("%d:%02d", last.hh, last.mm), x + w - pad, ry + row_h * 0.27,
                { size = L.cap(stat_cap), color = C.muted, align = "right", capline = true })
        end
        local dot = row_h * 0.11
        local preview = if last == nil then "Encrypted line"
            elseif last.from == "you" then "You: " .. last.text else last.text
        if t.unread > 0 then
            Draw.shape("circle", x + w - pad - dot, sy + (stat_cap - dot) / 2, dot, dot, C.accent)
        end
        UI.text(preview, tx, sy, { size = L.cap(stat_cap), color = if t.unread > 0 then C.text else C.muted,
            capline = true, max_width = maxw - dot * 2 })
        if i < #Secure.order then
            Draw.rect(tx, ry + row_h - 1, x + w - pad - tx, 1, C.line)
        end
    end
end

-- The replies you can pick, one under the other above `bottom`. Returns their top.
function Secure.draw_replies(options: { any }, x: number, bottom: number, w: number, pad: number, h: number): number
    local size, ip = L.cap(h * 0.02, "bold"), h * 0.017
    local wrap = w - pad * 2 - ip * 3
    local gap = h * 0.01
    local by = bottom
    for i = #options, 1, -1 do
        local _, th = UI.text(options[i].text, 0, 0, { size = size, face = "bold", wrap = wrap, line_gap = h * 0.005,
            measure = true })
        local bh = th + ip * 2
        local on = i == app.tbtn
        by -= bh
        Draw.round_rect(x + pad, by, w - pad * 2, bh, math.min(bh / 2, h * 0.028), if on then C.text else C.faint)
        UI.text(options[i].text, x + pad + ip * 1.5, by + ip, { size = size, face = "bold", wrap = wrap,
            line_gap = h * 0.005, color = if on then C.ink else C.text })
        by -= gap
    end
    return by + gap
end

-- Their thread: header, messages newest at the bottom, and the offer's buttons.
function Secure.draw_thread(x: number, y: number, w: number, h: number, pad: number)
    local id = app.thread or "niko"
    local t = Secure.thread(id)
    local m = Secure.member(id)
    local now = vise.time.clock()
    -- Header.
    local d = h * 0.07
    local hy = y + h * 0.025
    Secure.face(id, x + pad + d / 2, hy + d / 2, d)
    local nx = x + pad + d + pad * 0.6
    local name_cap = h * 0.026
    UI.text(if m ~= nil then m.name else id, nx, hy + d * 0.14, { size = L.cap(name_cap, "bold"), face = "bold",
        color = C.text, capline = true })
    local sub_cap = h * 0.017
    local ls = sub_cap * 1.5
    Secure.lock(nx, hy + d * 0.14 + name_cap + h * 0.012 - ls * 0.2, ls, C.green)
    UI.text("Secure line", nx + ls * 1.1, hy + d * 0.14 + name_cap + h * 0.014, { size = L.cap(sub_cap),
        color = C.green, capline = true })
    local head_b = hy + d + h * 0.02
    Draw.rect(x + pad, head_b, w - pad * 2, 1, C.line)
    -- Connecting.
    if Secure.connecting() then
        local s = h * 0.06
        local cy = y + h * 0.42
        Secure.lock(x + w / 2 - s / 2, cy - s, s, C.muted)
        local dots = string.rep(".", 1 + math.floor(now * 3) % 3)
        UI.text("Connecting secure line" .. dots, x + w / 2, cy + h * 0.025, { size = L.cap(h * 0.02), color = C.muted,
            align = "center", capline = true })
        return
    end
    t.unread = 0
    -- Footer: the offer's buttons, or the encryption note.
    local offer = Secure.pending(id)
    local bh = h * 0.06
    local foot_t
    if offer ~= nil and not Secure.typing(id) then
        local by = y + h - pad * 0.6 - bh
        local bw = (w - pad * 2 - pad * 0.4) / 2
        Ability.button("Take the job", x + pad, by, bw, bh, app.tbtn == 1, true)
        Ability.button("Not now", x + pad + bw + pad * 0.4, by, bw, bh, app.tbtn == 2, true)
        foot_t = by - h * 0.015
    elseif L.Texts ~= nil and L.Texts.ask(id) ~= nil then
        foot_t = Secure.draw_replies(L.Texts.ask(id), x, y + h - pad * 0.6, w, pad, h) - h * 0.015
    else
        local fc = h * 0.015
        local fy = y + h - pad * 0.6 - fc
        local tw = Draw.measure("End-to-end encrypted", L.cap(fc), "plain")
        Secure.lock(x + w / 2 - tw / 2 - fc * 1.7, fy - fc * 0.3, fc * 1.5, C.grey)
        UI.text("End-to-end encrypted", x + w / 2 + fc * 0.2, fy, { size = L.cap(fc), color = C.grey, align = "center",
            capline = true })
        foot_t = fy - h * 0.02
    end
    -- Messages, from the bottom up.
    local area_t = head_b + h * 0.015
    local tsize = L.cap(h * 0.021)
    local gap = h * 0.012
    local ip = w * 0.035
    local maxw = w * 0.68
    local line_gap = h * 0.006
    local cursor = foot_t + (app.tscroll or 0)
    if Secure.typing(id) then
        local bw2, bh2 = w * 0.16, h * 0.045
        local by = cursor - bh2
        if by >= area_t and by + bh2 <= foot_t then
            Draw.round_rect(x + pad, by, bw2, bh2, bh2 * 0.45, C.faint)
            for k = 0, 2 do
                local on = math.floor(now * 4) % 3 == k
                local s = bh2 * 0.2
                Draw.shape("circle", x + pad + bw2 * (0.28 + k * 0.22) - s / 2, by + (bh2 - s) / 2, s, s,
                    if on then C.text else C.muted)
            end
        end
        cursor = by - gap
    end
    local total = foot_t - cursor
    for i = #t.msgs, 1, -1 do
        local msg = t.msgs[i]
        local mine = msg.from == "you"
        local tw2, th2 = UI.text(msg.text, 0, 0, { size = tsize, wrap = maxw - ip * 2, line_gap = line_gap,
            measure = true })
        local bw2 = math.min(maxw, tw2 + ip * 2)
        local bh2 = th2 + ip * 1.4
        local card_h = 0
        if msg.offer ~= nil then
            card_h = h * 0.115
            bw2 = maxw
        end
        local stamp_h = h * 0.022
        local block = bh2 + card_h + stamp_h
        local top = cursor - block
        if top >= area_t and cursor <= foot_t + 1 then
            if msg.shown_at == nil then
                msg.shown_at = now
            end
            local p = if msg.shown_at < 0 then 1 else (now - msg.shown_at) / 0.6
            local bx = if mine then x + w - pad - bw2 else x + pad
            Draw.round_rect(bx, top, bw2, bh2 + card_h, h * 0.018, if mine then C.accent else C.faint)
            UI.text(Secure.scramble(msg.text, p), bx + ip, top + ip * 0.7, { size = tsize, wrap = maxw - ip * 2,
                line_gap = line_gap, color = if mine then C.ink else C.text })
            if msg.offer ~= nil then
                local o = msg.offer
                local cy = top + bh2
                Draw.rect(bx + ip, cy, bw2 - ip * 2, 1, C.line)
                local cc = h * 0.019
                UI.text("CONTRACT", bx + ip, cy + h * 0.016, { size = L.cap(h * 0.013, "bold"), face = "bold",
                    color = C.accent, capline = true })
                UI.text(o.title, bx + ip, cy + h * 0.038, { size = L.cap(cc, "bold"), face = "bold", color = C.text,
                    capline = true, max_width = bw2 - ip * 2 })
                local state = if o.state == "taken" then "  ·  Taken" elseif o.state == "passed" then "  ·  Passed" else ""
                local area = if o.state == "open" and o.x ~= nil and o.y ~= nil then Jobs.where(o.x, o.y) else o.area
                UI.text(area .. "  ·  " .. Cash.format(o.pay) .. state, bx + ip, cy + h * 0.038 + cc + h * 0.014,
                    { size = L.cap(h * 0.016), color = C.muted, capline = true, max_width = bw2 - ip * 2 })
            end
            UI.text(string.format("%d:%02d", msg.hh, msg.mm), if mine then bx + bw2 else bx, top + bh2 + card_h
                + h * 0.008, { size = L.cap(h * 0.012), color = C.grey, align = if mine then "right" else "left",
                capline = true })
        elseif top < area_t then
            msg.shown_at = msg.shown_at or -1
        end
        cursor = top - gap
        total += block + gap
    end
    Secure.max_scroll = math.max(0, total - (foot_t - area_t))
    if #t.msgs == 0 and not Secure.typing(id) then
        UI.text("No messages yet.", x + w / 2, y + h * 0.42, { size = L.cap(h * 0.02), color = C.muted,
            align = "center", capline = true })
    end
end

return L
