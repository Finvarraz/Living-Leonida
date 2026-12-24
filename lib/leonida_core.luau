--!strict
-- Living Leonida: shared basics for every crew file.
--
-- Helpers (log, call, positions, missions), the shared types, saved data per
-- member, the crew list, the NPC spawner and the objective line (Notice).
--
-- `L` is the table every file shares. Each file adds what others need from it
-- (L.despawn, L.Hangout...), so a file can use anything another file defines.
-- The shared tables at the end are made here so any file can hold on to them.

local L: any = {}

-- Fills a shared table (made below, before any feature loads) with its fields.
function L.fill(t: any, fields: any): any
    for k, v in fields do
        t[k] = v
    end
    return t
end


local NpcDirector = require("npc_director")
local UI = require("ui_kit")
local ViseHelpers = require("vise_helpers")
local WorldNav = require("world_nav")

local PREFIX = "crew: "
export type Outfit = { hash: number, name: string, pic: string? } -- pic: under scripts/

export type Member = {
    id: string,
    name: string,
    model: string,
    him: string, -- "him" / "her", for the page's wording
    role: string,
    bio: string,
    face: string?, -- round picture for the app (under scripts/)
    outfits: { Outfit }?, -- what they can be called in; the first is what they wear anyway
    hidden: boolean?, -- not ready yet: left out of the crew entirely
    line: boolean?, -- reached only on the secure line: in the list, never called over
}

local SCREEN_FADED_OUT = "0x20D007B80AB8D37F" -- CAMERA::IS_SCREEN_FADED_OUT, ->b
local LOADING_SCREEN = "0x6F9A64F38E2B40A7" -- DLC::GET_IS_LOADING_SCREEN_ACTIVE, ->b
local COMPANION_GROUP = ViseHelpers.RELATIONSHIP_GROUPS.COMPANION
L.COMPANION_GROUP = COMPANION_GROUP

local function log(message: string)
    vise.log(PREFIX .. message)
end
L.log = log

local function call(name: string, sig: string, ...: any): (boolean, any, any, any)
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    return ok, a, b, c
end
L.call = call

local function player_ped(): string?
    local ok, ped = call("PLAYER::PLAYER_PED_ID", "->h")
    if ok and vise.native.handle_valid(ped) then
        return ped
    end
    return nil
end
L.player_ped = player_ped

local function exists(ent: string): boolean
    local ok, v = call("ENTITY::DOES_ENTITY_EXIST", "h->b", ent)
    return ok and v == true
end
L.exists = exists

local function is_dead(ent: string): boolean
    local ok, v = call("ENTITY::IS_ENTITY_DEAD", "h->b", ent)
    return ok and v == true
end
L.is_dead = is_dead

local function on_screen(ent: string): boolean
    local ok, v = call("ENTITY::IS_ENTITY_ON_SCREEN", "h->b", ent)
    return not ok or v == true -- unsure counts as seen: never vanish in view
end
L.on_screen = on_screen

export type Pos = { x: number, y: number, z: number }

local function pos_of(ent: string): Pos?
    local ok, x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ent, true)
    if ok and type(x) == "number" then
        return { x = x, y = y, z = z }
    end
    return nil
end
L.pos_of = pos_of

-- Which way they face, in radians: 0 is north (+y), counter-clockwise.
local function heading_of(ent: string): number?
    local ok, h = call("ENTITY::GET_ENTITY_HEADING", "h->f32", ent)
    return if ok and type(h) == "number" then h else nil
end
L.heading_of = heading_of

local function distance(a: Pos, b: Pos): number
    return WorldNav.dist3d(a.x, a.y, a.z, b.x, b.y, b.z)
end
L.distance = distance

local function native_bool(hash: string): boolean
    local ok, v = call(hash, "->b")
    return ok and v == true
end

local function on_mission(): boolean
    local g = vise.gameui
    if type(g) == "table" and g.available() and type(g.mission_flag) == "function" then
        local ok, flag = pcall(g.mission_flag)
        return ok and flag == true
    end
    return false
end
L.on_mission = on_mission

local function screen_busy(): boolean
    return native_bool(SCREEN_FADED_OUT) or native_bool(LOADING_SCREEN)
end
L.screen_busy = screen_busy

local function now_s(): number
    -- Unix time, so a hospital stay survives a restart.
    local ok, t = pcall(vise.time.now)
    if ok and type(t) == "number" then
        return t
    end
    return vise.perf.now_ms() / 1000
end

-- Saved per member ---------------------------------------------------------------------
L.now_s = now_s

-- outfit: its hash. role: their job in a robbery (leonida_cover; nil is backup). unlocked: their ability bought outright; ability_at: when it's ready again (Unix time).
-- owed: robbery money they're holding till you send them home. fence: your part of it once
-- they've gone to fence it; fence_at: when that's done (Unix time).
export type Saved = { calls: number, hospital_until: number, outfit: number?, bond: number, unlocked: boolean?,
    ability_at: number?, role: string?, owed: number?, fence: number?, fence_at: number? }

-- Where a relationship starts. Brian and Cal are Jason's friends already
-- ("Friend" is 120 points).
local START_BOND: { [string]: number } = { brian = 120, cal = 120, lori = 120 }

local function load_saved(m: Member): Saved
    local ok, v = pcall(vise.storage.get, "member." .. m.id)
    if ok and type(v) == "table" then
        local t = v :: any
        local calls = if type(t.calls) == "number" then t.calls else 0
        return {
            calls = calls,
            hospital_until = if type(t.hospital_until) == "number" then t.hospital_until else 0,
            outfit = if type(t.outfit) == "number" and t.outfit > 0xFFFF then t.outfit else nil, -- not an old index
            -- Saves from before relationships start from how often you've called them.
            bond = if type(t.bond) == "number" then t.bond
                else math.max(math.min(calls * 3, 150), START_BOND[m.id] or 0),
            unlocked = if t.unlocked == true then true else nil,
            ability_at = if type(t.ability_at) == "number" then t.ability_at else nil,
            role = if type(t.role) == "string" then t.role else nil,
            owed = if type(t.owed) == "number" and t.owed > 0 then math.floor(t.owed) else nil,
            fence = if type(t.fence) == "number" and t.fence > 0 then math.floor(t.fence) else nil,
            fence_at = if type(t.fence_at) == "number" then t.fence_at else nil,
        }
    end
    return { calls = 0, hospital_until = 0, bond = START_BOND[m.id] or 0 }
end
L.load_saved = load_saved

local function store(m: Member, s: Saved)
    local ok, err = pcall(vise.storage.set, "member." .. m.id, { calls = s.calls, hospital_until = s.hospital_until,
        outfit = s.outfit, bond = s.bond, unlocked = s.unlocked, ability_at = s.ability_at,
        role = s.role, owed = s.owed, fence = s.fence, fence_at = s.fence_at })
    if not ok then
        log("could not save " .. m.id .. ": " .. tostring(err))
    end
end

-- One member's live state ----------------------------------------------------------------
L.store = store

export type Phase = "home" | "called" | "spawning" | "coming" | "with_you" | "leaving" | "hospital"
    | "waiting" -- somewhere for you to pick them up (leonida_pickup)

export type Live = {
    job: string?, peer: string?, step: number?, jobCheck: number?,
    greeted: boolean?, confirmed: boolean?, jobFrom: Pos?, jobStart: number?, returning: boolean?,
    worldSite: string?,
    hqPending: boolean?,
    hqSlot: number?,
    hqResume: number?,
    hqTravel: number?,
    hqLast: Pos?,
    hqStart: Pos?,
    hqUntil: number?,
    hqRetry: number?,
    hqCheck: number?,
    m: Member,
    saved: Saved,
    phase: Phase,
    wait_s: number, -- "called": time before they show up
    stopped_s: number, -- "called": how long your car has been stopped
    ped: string?,
    blip: number?,
    blip_moves: boolean, -- a map-point blip we move with them (entity blips refused)
    blip_s: number,
    follow: boolean, -- not in a group: kept on a follow task instead
    diag_s: number, -- while coming: seconds to the next status line in vise.log
    model_hash: string?, -- requested at call time so he streams in during the wait
    model_ready: boolean?,
    partner_follow: boolean?, -- on the follow-and-converse task (Lucia's)
    follow_check_s: number?,
    enter_retry_s: number?, -- before sending them to your car again
    climbing_s: number?, -- how long they've been making for a seat of the game's choosing
    boat_s: number?, -- how long you've been in a boat they aren't in
    apart_s: number?, still_s: number?, -- one of you on a boat's deck, the other not; standing still meanwhile
    brought: number?, brought_at: number?, -- times put beside you for that, and when last
    seat: number?, seat_veh: string?, -- the seat they have in the car you're in
    seated: boolean?, reseat_tries: number?, held_out: boolean?, -- sat down in it (seat locked); stopped at the door
    stays_in: boolean?, -- leave-vehicle combat setting turned off while seated
    covering: string?, cover_warned: boolean?, -- who they hold at gunpoint while you aim (leonida_cover)
    engaged_until: number?, -- sent after your target: their follow waits till then (leonida_cover)
    looting_until: number?, -- emptying a register or handing a bag over: not covering anyone till then
    take: number?, take_ped: string?, -- what they've put in their bag, and which ped of theirs did
    leave_wait_s: number?, -- before telling them to get out after you
    weapons: { main: string, side: string, main_hash: number? }?, -- what they were given this time
    outfit_req: string?, -- an outfit request waiting to load, then put on them
    outfit_req_hash: number?,
    outfit_req_s: number?,
    bond_s: number?, -- time with you not yet counted towards the relationship
    paid: number?, -- what this call cost, refunded if you cancel it
    talked_at: number?, -- last in-person chat that counted
    hp_seen: number?, hurt_at: number?, heal_s: number?, heal_acc: number?, -- healing between fights
    low_hp: number?, -- lowest health this outing, logged when they leave you
    place_fails: number?, -- spawns refused in a row on this call
    tough_at: number?, -- last re-toughen, so a refused health change can't repeat every tick
}

-- Notices: the game's objective line along the bottom of the screen, which
-- doesn't stop you moving. Never the hint box (VISE::_SHOW_HINT): it holds the
-- player in place while it's up. One notice at a time; a new one replaces it.
local Notice = { id = 0, until_s = 0.0 }
L.Notice = Notice

function Notice.clear()
    if Notice.id ~= 0 then
        pcall(vise.native.call, "VISE::_CLEAR_OBJECTIVE", "u32->b", Notice.id)
        Notice.id = 0
    end
end
function Notice.show(text: string, seconds: number?)
    if not vise.native.available() then return end
    Notice.clear()
    local buf = buffer.create(#text + 1)
    buffer.writestring(buf, 0, text)
    local ok, id = pcall(vise.native.call, "VISE::_SHOW_OBJECTIVE", "buf,i32->u32", buf, 0)
    if ok and type(id) == "number" and id > 0 then
        Notice.id = id
        Notice.until_s = vise.perf.now_ms() / 1000 + (seconds or 4)
    end
end
function Notice.update()
    if Notice.id ~= 0 and vise.perf.now_ms() / 1000 >= Notice.until_s then Notice.clear() end
end

local NO_ENTITY_HANDLE = string.rep("\0", 16)
L.NO_ENTITY_HANDLE = NO_ENTITY_HANDLE

local director = NpcDirector.Director.new({ default_cleanup_mode = "delete" })
L.director = director

local crew: { Live } = {}
L.crew = crew

L.page = nil
local function refresh_page()
    if L.page ~= nil and UI.is_open(L.page) then
        L.page:refresh()
    end
end
L.refresh_page = refresh_page

-- Shared tables the feature files fill in (made here so any file can use them).
L.Ability = {}
L.BOND_LEVELS = {}
L.Brian = {}
L.C = {}
L.CREW = {}
L.Chatter = {}
L.Jobs = {}
L.Secure = {}
L.Tough = {}
L.app = {}
L.bank_read = {}
L.scr = {}
L.talk = {}

return L
