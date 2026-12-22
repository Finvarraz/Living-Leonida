--!strict
-- Living Leonida: story beats.
--
-- Lore that fills in around the game's own story: secure-line messages that
-- arrive once you reach a chapter. Each beat is sent once (saved), never during
-- a mission or while the Crew app is open, and lands as a typed thread on the
-- Secure tab with the usual notification.
--
-- The chapter: VISE lists every story mission with its chapter
-- (vise.story.list_missions) and which story nodes are active now; your chapter
-- is the highest one among the active nodes it knows. Read as soon as the Crew
-- app is on the phone (or two minutes in, if it never gets a tile), then every
-- ten minutes until every beat is sent; after that, not at all. Each reading is
-- logged ("story: chapter ...").
--
-- Messages use the kit's font, which has no accented i: write Spanish without it.
--
-- To add a beat: an entry in Story.beats (id, the chapter it waits for, who
-- sends it and their messages). The sender's thread joins the Secure tab when
-- their first beat arrives; Story.replies is what they say if you call them.

local L = require("leonida_core")

local log, on_mission, app = L.log, L.on_mission, L.app

local Story: any = {
    check_at = nil :: number?, -- the next reading: the first once the Crew app is on the phone
    loaded_at = vise.time.clock(),
    EVERY_S = 600, -- then every ten minutes, while a beat is still to come
    chapter = nil :: number?, -- the last reading
    chapters = nil :: { [number]: number }?, -- node hash -> chapter, from the mission list
    said_unavailable = false,
    -- A beat waiting for a quiet moment (chapter reached during a mission).
    due = nil :: any,
}
L.Story = Story

-- Story beats, in story order. Each message: { text, seconds after the one
-- before }. Keep gaps at 9 or more: one notification shows every 8 seconds.
Story.beats = {
    {
        id = "raul_back", chapter = 5, from = "raul",
        -- Raul (the crew's leader: calm, loyal, secretive) died at the end of
        -- chapter 4, as far as anyone knows. He didn't: to fool Valentina, who set
        -- him up, he and Andrea put a drugged-up double in his place, who didn't
        -- know how it would end. He's laid low since; now he's bringing the crew
        -- back. His texts are short and plain.
        msgs = {
            { "Oye. It's me. Don't call this number.", 0 },
            { "Yeah. Estoy vivo.", 9 },
            { "Valentina wanted me dead. I let her think she got it.", 9 },
            { "Andrea found a guy who looked enough like me. Junkie. Owed money all over town.", 9 },
            { "We kept him high and told him what to say. Pobre diablo didn't know.", 9 },
            { "Been laying low since.", 9 },
            { "Getting the crew back together. Ni una palabra.", 9 },
        },
    },
}

-- What a beat's sender says if you call them on the secure line afterwards.
Story.replies = {
    raul = {
        "Ahora no.",
        "Later.",
        "I'll call you.",
        "Keep your head down.",
        "Busy. Luego.",
    },
}

local function done(id: string): boolean
    local ok, v = pcall(vise.storage.get, "story." .. id)
    return ok and v == true
end

-- Their thread on the Secure tab, once their first beat has come.
function Story.add_contact(id: string)
    local Secure = L.Secure
    if table.find(Secure.order, id) == nil then
        table.insert(Secure.order, id)
    end
end

-- Senders whose beats came before this load keep their thread on the tab.
function Story.list_contacts()
    for _, b in Story.beats do
        if done(b.id) then
            Story.add_contact(b.from)
        end
    end
end
Story.list_contacts()

-- Your chapter now: the highest chapter among the active story nodes the
-- mission list knows (nil if the story can't be read).
function Story.read_chapter(): number?
    if type(vise.story) ~= "table" then
        if not Story.said_unavailable then
            Story.said_unavailable = true
            log("story: this VISE has no story API")
        end
        return nil
    end
    if Story.chapters == nil then
        local ok, list = pcall(vise.story.list_missions)
        if not ok or type(list) ~= "table" then
            return nil
        end
        local map: { [number]: number } = {}
        for _, m in list :: any do
            if type(m) == "table" and type(m.node) == "number" and type(m.chapter) == "number" then
                map[m.node] = m.chapter
            end
        end
        Story.chapters = map
    end
    pcall(vise.story.flow_refresh)
    local okc, count = pcall(vise.story.flow_active_count)
    if not okc or type(count) ~= "number" then
        if not Story.said_unavailable then
            Story.said_unavailable = true
            log("story: the story flow can't be read (" .. tostring(count) .. ")")
        end
        return nil
    end
    local best, known = nil :: number?, 0
    local map = Story.chapters :: { [number]: number }
    for i = 0, count - 1 do
        local okn, node = pcall(vise.story.flow_active_node, i)
        local ch = if okn and type(node) == "number" then map[node] else nil
        if ch ~= nil then
            known += 1
            if best == nil or ch > best then
                best = ch
            end
        end
    end
    log(string.format("story: chapter %s (%d of %d active story nodes in the mission list)", tostring(best),
        known, count))
    return best
end

-- Sends a beat: the sender's thread joins the tab and the messages arrive typed.
function Story.send(b: any)
    local Secure = L.Secure
    pcall(vise.storage.set, "story." .. b.id, true)
    Story.add_contact(b.from)
    local t = Secure.thread(b.from)
    t.intro = true
    Secure.save(b.from)
    for _, m in b.msgs do
        Secure.say(b.from, m[1], nil, m[2])
    end
    log(string.format("story: %s sent by %s (chapter %s)", b.id, b.from, tostring(Story.chapter)))
end

-- Whether any beat is still to come.
function Story.pending(): boolean
    for _, b in Story.beats do
        if not done(b.id) then
            return true
        end
    end
    return false
end

function Story.tick(dt: number)
    local _ = dt
    local now = vise.time.clock()
    if Story.check_at == nil then
        if L.tile_id == nil and now < Story.loaded_at + 120 then
            return -- not until the Crew app is on the phone
        end
        Story.check_at = if Story.pending() then now else math.huge
    end
    if now >= Story.check_at then
        Story.check_at = now + Story.EVERY_S
        if not Story.pending() then
            Story.check_at = math.huge -- everything sent: no more readings
            return
        end
        local ch = Story.read_chapter()
        if ch ~= nil then
            Story.chapter = ch
            if Story.due == nil then
                for _, b in Story.beats do
                    if ch >= b.chapter and not done(b.id) then
                        Story.due = b
                        break
                    end
                end
            end
        end
    end
    -- A quiet moment: no mission, the app closed, nothing else on its way.
    if Story.due ~= nil and not on_mission() and not app.open and #L.Secure.queue == 0 then
        local b = Story.due
        Story.due = nil
        Story.send(b)
        Story.check_at = math.min(Story.check_at, now + 60) -- the next beat, if one's due too
    end
end

return Story
