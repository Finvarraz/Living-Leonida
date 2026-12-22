--!strict
-- Living Leonida: whose phone it is.
--
-- Jason and Lucia each have their own message threads and their own chats
-- ("for:" in leonida_chats). The secure line (Niko, story contacts such as Raul)
-- is the crew's, so both see it. Closeness, abilities and outfits are shared too.

local L = require("leonida_core")

local call, log = L.call, L.log

local Who: any = {
    CHECK_S = 1.0,
    NAMES = { jason = "Jason", lucia = "Lucia" },
    HASHES = { [0x072B3FF4] = "jason", [0xD058819F] = "lucia" },
    now = "jason",
    check_at = 0.0,
    kept = {} :: { [string]: { any } }, -- texts on their way when you switched, for when you're back
}
L.Who = Who

-- The secure line: one thread, whoever is holding the phone.
function Who.shared(id: string): boolean
    local m = L.Secure.member(id)
    return (m ~= nil and m.line == true) or (L.Story ~= nil and L.Story.replies[id] ~= nil)
end

-- What someone's thread (or anything else of yours with them) is kept under.
-- Jason's stay under the plain name, as they were before Lucia had her own.
function Who.key(id: string): string
    return if Who.now == "jason" or Who.shared(id) then id else Who.now .. "." .. id
end

function Who.name(): string
    return Who.NAMES[Who.now]
end

-- You're playing the other one now.
function Who.switch(to: string)
    if to == Who.now then
        return
    end
    local Secure, app = L.Secure, L.app
    if L.Pickup ~= nil then
        L.Pickup.cancel("you switched", "Had to go. Call me when you're free.") -- lands on the phone it was for
    end
    -- Theirs wait. Texts of a chat are sent again by the chat itself.
    local mine, stay = {}, {}
    for _, q in Secure.queue do
        if Who.shared(q.id) then
            table.insert(stay, q)
        elseif not q.chat then
            table.insert(mine, q)
        end
    end
    Who.kept[Who.now] = mine
    Who.now = to
    pcall(vise.storage.set, "who", to)
    Secure.queue = stay
    for _, q in Who.kept[to] or {} do
        Secure.say(q.id, q.text, q.offer, 9)
    end
    Who.kept[to] = nil
    Secure.list_threads()
    if app.open then
        app.view, app.member, app.sel = "list", nil, 1
    end
    log("who: " .. Who.name() .. "'s phone")
end

function Who.tick()
    local now = vise.time.clock()
    if now < Who.check_at then
        return
    end
    Who.check_at = now + Who.CHECK_S
    local ok, hash = call("PLAYER::_GET_PLAYER_CHARACTER_HASH", "i32->u32", 0)
    local id = if ok and type(hash) == "number" then Who.HASHES[hash] else nil
    if id == nil or id == Who.now or L.screen_busy() then
        return
    end
    local oks, busy = call("PLAYER::_GET_PLAYER_CHARACTER_SWAP_ACTIVE", "->b")
    if oks and busy == true then
        return -- halfway through switching
    end
    Who.switch(id)
end

do
    local ok, v = pcall(vise.storage.get, "who")
    if ok and type(v) == "string" and Who.NAMES[v] ~= nil then
        Who.now = v
    end
end

return Who
