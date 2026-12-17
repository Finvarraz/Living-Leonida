--!strict
-- Crew 0.4.0: Walk up to a resident and use the native TALK interaction.
--
-- A "Crew" tile on the phone opens Crew on the phone's own screen (drawn by
-- the game's renderer while the phone stays in your hand). It lists your crew
-- with where each one is. Pick someone to call them over or send them home.
-- (The full-screen Crew page from lib/ui_kit is kept as a fallback for when
-- the phone isn't out.)
--
-- When called, they make their own way to you: they show up out of sight
-- (never popping in on screen) a short walk away and come to you. If you're
-- driving, they wait until you stop, then come and get in. While with you
-- they're in your group, the game's own companion system: they follow you,
-- ride along, and fight whoever you fight. The game's companion dot shows
-- where they are. They can't be hurt by you (or killed at all).
--
-- They leave on their own when:
--   * a mission starts (crew can't be called during missions either);
--   * you leave them far behind;
--   * they go down (they can't be killed, but if the game kills them anyway):
--     they're in hospital for HOSPITAL_MINUTES, then available.
-- Sent home, they walk off and are gone once out of sight.
--
-- On the phone: D-pad or arrows to move, A / Enter / Shift to select, B /
-- Backspace / R to go back. The phone's own controls are off while it shows.
--
-- Event bus:
--   Sends: "crew.arrived" { id }, "crew.left" { id, why }

local UI = require("ui_kit")
local GameUI = require("game_ui")
local NpcDirector = require("npc_director")
local WorldNav = require("world_nav")
local VehicleHelpers = require("vehicle_helpers")
local ViseHelpers = require("vise_helpers")
local Prompt = require("prompt_helpers")

local PREFIX = "crew: "
local APP_ID = "crew"
local APP_TITLE = "Crew"
local ICON_PATH = "examples/ui_kit_examples/contact.png"

-- Tuning ------------------------------------------------------------------------

local ARRIVE_DELAY_S = 6.0 -- from the call to them showing up
local SPAWN_DISTANCES = { 45.0, 55.0, 38.0, 65.0 } -- metres behind you
local SPAWN_ANGLES = { 0, 30, -30, 60, -60, 90, -90 } -- degrees off straight behind
local STOPPED_SPEED = 1.5 -- m/s: under this, a car counts as stopped
local STOPPED_FOR_S = 1.5
local WITH_YOU_M = 10.0 -- closer than this and they're "With you"
local LEFT_BEHIND_M = 220.0
local GONE_M = 60.0 -- a leaving member is removed past this, once out of sight
local GONE_ALWAYS_M = 150.0 -- ...and past this even if on screen (far too small to see)
local HOSPITAL_MINUTES = 10

-- Crew -------------------------------------------------------------------------------

type Outfit = { hash: number, name: string, pic: string? } -- pic: under scripts/

type Member = {
    id: string,
    name: string,
    model: string,
    him: string, -- "him" / "her", for the page's wording
    role: string,
    bio: string,
    face: string?, -- round picture for the app (under scripts/)
    outfits: { Outfit }?, -- what they can be called in; the first is what they wear anyway
}

-- Raul's outfits. The game lists 45 for cs_raul (its model outfit table: the map
-- at 0x1478A9640 keyed by joaat of the model name, found from
-- MISC::_REQUEST_OUTFIT_FROM_MODEL; outfit_probe.luau.disabled reads it). It keeps
-- only hashes; these are the distinct, clean ones, named from screenshots (the rest
-- repeat them with or without glasses, or are mission states: dirty, bloodied).
-- Pictures were cropped from in-game screenshots.
local RAUL_OUTFITS: { Outfit } = {
    { hash = 0x31979DC0, name = "Linen Shirt", pic = "crew_assets/outfits/raul_01.png" },
    { hash = 0x37FAF206, name = "Leather Jacket & Scarf", pic = "crew_assets/outfits/raul_02.png" },
    { hash = 0xD01C8E41, name = "Leather Jacket", pic = "crew_assets/outfits/raul_09.png" },
    { hash = 0x6A448F6A, name = "Plum Shirt", pic = "crew_assets/outfits/raul_04.png" },
    { hash = 0x8BD55F99, name = "Charcoal Shirt", pic = "crew_assets/outfits/raul_15.png" },
    { hash = 0x1496FEE4, name = "Brown Knit Shirt", pic = "crew_assets/outfits/raul_17.png" },
    { hash = 0xA89A206C, name = "Mint Shirt", pic = "crew_assets/outfits/raul_16.png" },
    { hash = 0x5C366E8A, name = "Olive Shirt", pic = "crew_assets/outfits/raul_23.png" },
    { hash = 0xB17B08A9, name = "Denim Shirt", pic = "crew_assets/outfits/raul_42.png" },
    { hash = 0xE74C097B, name = "Palm Print & Cap", pic = "crew_assets/outfits/raul_12.png" },
    { hash = 0xD0E42614, name = "Black Tee", pic = "crew_assets/outfits/raul_06.png" },
    { hash = 0x68B6B759, name = "White Tee", pic = "crew_assets/outfits/raul_07.png" },
    { hash = 0x94CFE480, name = "Cream Suit", pic = "crew_assets/outfits/raul_05.png" },
    { hash = 0x8C7CCD5A, name = "Cream Suit, Black Shirt", pic = "crew_assets/outfits/raul_27.png" },
    { hash = 0x8D1537B7, name = "Grey Blazer", pic = "crew_assets/outfits/raul_25.png" },
    { hash = 0x1FD3E559, name = "Polo & Apron", pic = "crew_assets/outfits/raul_20.png" },
    { hash = 0x27D7439E, name = "Hi-Vis Vest", pic = "crew_assets/outfits/raul_22.png" },
    { hash = 0x0E1841E2, name = "Hi-Vis, Masked", pic = "crew_assets/outfits/raul_21.png" },
    { hash = 0x2DF996D5, name = "Body Armor", pic = "crew_assets/outfits/raul_10.png" },
    { hash = 0xA388764E, name = "Body Armor, Skull Mask", pic = "crew_assets/outfits/raul_37.png" },
    { hash = 0x33C4226A, name = "Cream Suit, Skull Mask", pic = "crew_assets/outfits/raul_11.png" },
}

-- Brian's outfits. The game lists 20 for cs_brian_heder; these are the distinct
-- ones, named from in-game screenshots (the rest repeat them with other glasses).
-- The first is what he wears anyway.
local BRIAN_OUTFITS: { Outfit } = {
    { hash = 0x31979DC0, name = "Fish Print Shirt", pic = "crew_assets/outfits/brian_01.png" },
    { hash = 0xD1465E14, name = "Palm Print Shirt", pic = "crew_assets/outfits/brian_03.png" },
    { hash = 0x69CFE2C7, name = "Navy Palm Shirt", pic = "crew_assets/outfits/brian_10.png" },
    { hash = 0x51E9128A, name = "Red Leaf Shirt", pic = "crew_assets/outfits/brian_12.png" },
    { hash = 0x37172290, name = "Light Blue Shirt", pic = "crew_assets/outfits/brian_15.png" },
    { hash = 0x6A91A1AC, name = "Navy Shirt", pic = "crew_assets/outfits/brian_14.png" },
    { hash = 0x8DF66F6A, name = "Khaki Shirt", pic = "crew_assets/outfits/brian_04.png" },
    { hash = 0x5507DE71, name = "White Tank Top", pic = "crew_assets/outfits/brian_17.png" },
    { hash = 0x63EBB769, name = "Bandana & Tank", pic = "crew_assets/outfits/brian_06.png" },
    { hash = 0x7257E0F5, name = "Cap & Tank", pic = "crew_assets/outfits/brian_11.png" },
    { hash = 0x67D73E66, name = "Swim Trunks", pic = "crew_assets/outfits/brian_13.png" },
}

-- Andrea's outfits. The game lists 35 for cs_andrea; these are the distinct,
-- clean ones, named from in-game screenshots (the rest repeat them with other
-- hair or glasses, or are mission states). The first is what she wears anyway.
local ANDREA_OUTFITS: { Outfit } = {
    { hash = 0x31979DC0, name = "Green Bomber", pic = "crew_assets/outfits/andrea_01.png" },
    { hash = 0xF02A0836, name = "Leather Jacket", pic = "crew_assets/outfits/andrea_02.png" },
    { hash = 0xCED00127, name = "Plaid Overshirt", pic = "crew_assets/outfits/andrea_08.png" },
    { hash = 0xBCC6904F, name = "Crop Top & Flannel", pic = "crew_assets/outfits/andrea_32.png" },
    { hash = 0x6A448F6A, name = "White Crop Tee", pic = "crew_assets/outfits/andrea_04.png" },
    { hash = 0xF82D26C9, name = "Striped Tank", pic = "crew_assets/outfits/andrea_13.png" },
    { hash = 0xDF1F7557, name = "Black Sweater & Shorts", pic = "crew_assets/outfits/andrea_14.png" },
    { hash = 0x8D1537B7, name = "Snakeskin Halter", pic = "crew_assets/outfits/andrea_21.png" },
    { hash = 0x9FA68323, name = "Hoodie & Cap", pic = "crew_assets/outfits/andrea_20.png" },
    { hash = 0x8BD55F99, name = "Beige Blazer", pic = "crew_assets/outfits/andrea_11.png" },
    { hash = 0x03538305, name = "Black Blazer", pic = "crew_assets/outfits/andrea_12.png" },
    { hash = 0x85FE46DD, name = "Cream Suit", pic = "crew_assets/outfits/andrea_05.png" },
    { hash = 0xD01C8E41, name = "Red Jumpsuit", pic = "crew_assets/outfits/andrea_07.png" },
    { hash = 0xC341AC36, name = "White Polo", pic = "crew_assets/outfits/andrea_19.png" },
    { hash = 0x1FD3E559, name = "Polo & Apron", pic = "crew_assets/outfits/andrea_17.png" },
    { hash = 0x0E1841E2, name = "Hi-Vis Vest", pic = "crew_assets/outfits/andrea_18.png" },
    { hash = 0x5BCA7276, name = "Body Armor", pic = "crew_assets/outfits/andrea_29.png" },
    { hash = 0x2DF996D5, name = "Body Armor, Skull Mask", pic = "crew_assets/outfits/andrea_28.png" },
    { hash = 0x33C4226A, name = "Cream Suit, Skull Mask", pic = "crew_assets/outfits/andrea_25.png" },
    { hash = 0x4C2C865F, name = "Red Jumpsuit, Ski Mask", pic = "crew_assets/outfits/andrea_22.png" },
    { hash = 0x5A6622D2, name = "Red Jumpsuit, Armor", pic = "crew_assets/outfits/andrea_23.png" },
}

local CREW: { Member } = {
    {
        id = "raul",
        name = "Raul",
        model = "cs_raul", -- joaat df66ba2a, the game's own Raul
        him = "him",
        role = "Old-school professional",
        bio = "Has seen every kind of job go right and wrong. Calm under fire, "
            .. "never in a hurry, always armed.",
        face = "crew_assets/raul_face.png",
        outfits = RAUL_OUTFITS,
    },
    {
        id = "brian",
        name = "Brian",
        model = "cs_brian_heder", -- the game's own Brian Heder
        him = "him",
        role = "Keys old-timer",
        bio = "Has been moving things through the Keys since before you were born. "
            .. "Pays in favours, collects in full.",
        face = "crew_assets/brian_face.png",
        outfits = BRIAN_OUTFITS,
    },
    { id="andrea", name="Andrea", model="cs_andrea", him="her", role="Comms and disguises",
      bio="Keeps everyone on the same channel. Find her upstairs near the planning table.",
      face="crew_assets/andrea_face.png", outfits=ANDREA_OUTFITS },
    { id="karim", name="Karim", model="cs_karim", him="him", role="Tech specialist",
      bio="Usually upstairs, keeping an eye on the crew's equipment." },
    { id="pete", name="Pilot Pete", model="cs_pilot_pete", him="him", role="Pilot",
      bio="An old friend of Brian's. Use the waypoint to find him." },
    { id="vicki", name="Vicki", model="cs_vicki", him="her", role="Port Gellhorn contact",
      bio="Knows Port Gellhorn inside out. Meet her at Delights." },
    { id="felipe", name="Felipe", model="cs_felipe", him="him", role="Driver",
      bio="The crew's regular driver. Find him on the ground floor." },
    { id="nicole", name="Nicole", model="cs_nicole", him="her", role="Safe specialist",
      bio="A steady hand under pressure. Meet her upstairs." },
    { id="drequan", name="Dre'Quan", model="cs_drequan", him="him", role="Record producer",
      bio="Runs a record label. Use the waypoint to find him." },
}

-- Natives (signatures as used by VISE's libs, or from ragetools/vi-natives) -----

local SCREEN_FADED_OUT = "0x20D007B80AB8D37F" -- CAMERA::IS_SCREEN_FADED_OUT, ->b
local LOADING_SCREEN = "0x6F9A64F38E2B40A7" -- DLC::GET_IS_LOADING_SCREEN_ACTIVE, ->b
local COMPANION_GROUP = ViseHelpers.RELATIONSHIP_GROUPS.COMPANION

local function log(message: string)
    vise.log(PREFIX .. message)
end

local function call(name: string, sig: string, ...: any): (boolean, any, any, any)
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    return ok, a, b, c
end

local function player_ped(): string?
    local ok, ped = call("PLAYER::PLAYER_PED_ID", "->h")
    if ok and vise.native.handle_valid(ped) then
        return ped
    end
    return nil
end

local function exists(ent: string): boolean
    local ok, v = call("ENTITY::DOES_ENTITY_EXIST", "h->b", ent)
    return ok and v == true
end

local function is_dead(ent: string): boolean
    local ok, v = call("ENTITY::IS_ENTITY_DEAD", "h->b", ent)
    return ok and v == true
end

local function on_screen(ent: string): boolean
    local ok, v = call("ENTITY::IS_ENTITY_ON_SCREEN", "h->b", ent)
    return not ok or v == true -- unsure counts as seen: never vanish in view
end

type Pos = { x: number, y: number, z: number }

local function pos_of(ent: string): Pos?
    local ok, x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ent, true)
    if ok and type(x) == "number" then
        return { x = x, y = y, z = z }
    end
    return nil
end

local function heading_of(ent: string): number?
    local ok, h = call("ENTITY::GET_ENTITY_HEADING", "h->f32", ent)
    return if ok and type(h) == "number" then h else nil
end

local function distance(a: Pos, b: Pos): number
    return WorldNav.dist3d(a.x, a.y, a.z, b.x, b.y, b.z)
end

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

local function screen_busy(): boolean
    return native_bool(SCREEN_FADED_OUT) or native_bool(LOADING_SCREEN)
end

local function now_s(): number
    -- Unix time, so a hospital stay survives a restart.
    local ok, t = pcall(vise.time.now)
    if ok and type(t) == "number" then
        return t
    end
    return vise.perf.now_ms() / 1000
end

-- Saved per member ---------------------------------------------------------------------

type Saved = { calls: number, hospital_until: number, outfit: number? } -- outfit: its hash

local function load_saved(m: Member): Saved
    local ok, v = pcall(vise.storage.get, "member." .. m.id)
    if ok and type(v) == "table" then
        local t = v :: any
        return {
            calls = if type(t.calls) == "number" then t.calls else 0,
            hospital_until = if type(t.hospital_until) == "number" then t.hospital_until else 0,
            outfit = if type(t.outfit) == "number" and t.outfit > 0xFFFF then t.outfit else nil, -- not an old index
        }
    end
    return { calls = 0, hospital_until = 0 }
end

local function store(m: Member, s: Saved)
    local ok, err = pcall(vise.storage.set, "member." .. m.id, { calls = s.calls, hospital_until = s.hospital_until,
        outfit = s.outfit })
    if not ok then
        log("could not save " .. m.id .. ": " .. tostring(err))
    end
end

-- One member's live state ----------------------------------------------------------------

type Phase = "home" | "called" | "spawning" | "coming" | "with_you" | "leaving" | "hospital"

type Live = {
    job: string?, peer: string?, step: number?, jobCheck: number?,
    greeted: boolean?, confirmed: boolean?,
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
    leave_wait_s: number?, -- before telling them to get out after you
    weapons: { main: string, side: string }?, -- what they were given this time
    outfit_req: string?, -- an outfit request waiting to load, then put on them
    outfit_req_hash: number?,
    outfit_req_s: number?,
}

local join_group: (ped: string, me: string) -> string
local start_follow: (ped: string, me: string) -> ()
local make_blip: (l: any, ped: string) -> (number?, boolean)
local leave_buddy: (ped: string, me: string?) -> ()
local clear_talk_target: (why: string) -> ()
local watch_frames: (dt: number) -> ()
local mark: (name: string) -> ()
local start_partner_follow: (ped: string, me: string) -> boolean
local dress: (l: any, hash: number) -> boolean
local NO_ENTITY_HANDLE = string.rep("\0", 16)

local director = NpcDirector.Director.new({ default_cleanup_mode = "delete" })
local crew: { Live } = {}
for _, m in CREW do
    local saved = load_saved(m)
    table.insert(crew, {
        m = m,
        saved = saved,
        phase = if saved.hospital_until > now_s() then "hospital" else "home",
        wait_s = 0,
        stopped_s = 0,
        ped = nil,
        blip = nil,
        blip_moves = false,
        blip_s = 0,
        follow = false,
        diag_s = 0,
    })
end

local page: any = nil
local function refresh_page()
    if page ~= nil and UI.is_open(page) then
        page:refresh()
    end
end

-- Coordinates use the ground hit plus 5 cm, not the player capsule centre.
local Brian = {
    home={-1899.76538,-5393.71777,3.97779,6.07038},
    marina={-2549.72144,-5826.47266,2.26554,5.89864},
    alternate={-2548.42240,-5825.72266,2.26,5.89864},
    hour=0, spawn=120, unload=180,
}
function Brian.site(hour: number): string
    return if hour>=9 and hour<18 then "marina" else "home"
end
function Brian.spot(site: string): {number}
    return if site=="marina" then Brian.marina else Brian.home
end
function Brian.location(l: Live): string
    return if l.ped and l.worldSite then l.worldSite else Brian.site(Brian.hour)
end
function Brian.range(here: Pos,spot: {number}): number
    return distance(here,{x=spot[1],y=spot[2],z=spot[3]+1})
end
local delightsSpot={-6374.35303,3580.34326,6.73862,2.36227}
local peteSpot={-2750.23022,-4259.73926,1.32830,5.03300}
local dreSpot={-691.25018,1203.95813,5.68473,2.52705}
local function away_from_hq(l: Live): boolean
    return l.m.id=="brian" or l.m.id=="vicki" or l.m.id=="pete" or l.m.id=="drequan"
end
local function mark_resident(l: Live)
    local spot=if l.m.id=="vicki" then delightsSpot elseif l.m.id=="pete" then peteSpot
        elseif l.m.id=="drequan" then dreSpot else Brian.spot(Brian.location(l))
    local ok=WorldNav.set_waypoint(spot[1],spot[2],spot[3])
    GameUI.hint("Crew",if ok then "Waypoint set for "..l.m.name.."." else "Waypoint unavailable.",2)
    log(l.m.name.." waypoint".." "..tostring(ok))
end

local function set_phase(l: Live, phase: Phase)
    if l.phase ~= phase then
        l.phase = phase
        refresh_page()
    end
end

local function remove_blip(l: Live)
    if l.blip ~= nil then
        GameUI.remove_blip(l.blip)
        l.blip = nil
    end
end

-- Takes them out of the world for good (only ever out of sight).
local talk: {id:number?, owner:Live?, wait:number} = {id=nil,owner=nil,wait=0}
local function remove_talk()
    if talk.id and not Prompt.remove(talk.id) and Prompt.exists(talk.id) then return end
    talk.id,talk.owner=nil,nil
end

local function despawn(l: Live)
    if talk.owner == l then remove_talk() end
    remove_blip(l)
    if l.ped ~= nil then
        director:delete(l.ped)
        l.ped = nil
    end
end

-- Leaves the group and walks off; `despawn` follows once out of sight.
local function send_off(l: Live, why: string)
    remove_blip(l)
    if l.ped ~= nil and exists(l.ped) and not is_dead(l.ped) then
        l.partner_follow = false
        leave_buddy(l.ped, player_ped())
        ViseHelpers.set_ped_never_leaves_group(l.ped, false)
        call("PED::REMOVE_PED_FROM_GROUP", "h->", l.ped)
        call("TASK::TASK_WANDER_STANDARD", "h,f32,i32->", l.ped, 10.0, 0)
        set_phase(l, "leaving")
    else
        despawn(l)
        set_phase(l, "home")
    end
    vise.events.emit("crew.left", { id = l.m.id, why = why })
    log(l.m.id .. " leaving: " .. why)
end

local function to_hospital(l: Live)
    if talk.owner == l then remove_talk() end
    l.saved.hospital_until = now_s() + HOSPITAL_MINUTES * 60
    store(l.m, l.saved)
    remove_blip(l)
    -- The body stays where it fell; the game cleans it up like any other.
    if l.ped ~= nil then
        director:release(l.ped)
        l.ped = nil
    end
    set_phase(l, "hospital")
    vise.events.emit("crew.left", { id = l.m.id, why = "down" })
    log(l.m.id .. " went down; in hospital for " .. HOSPITAL_MINUTES .. " min")
end

-- Your group, tried in turn until they're really in it (each step logged):
-- your current group, then that group with you made its leader. Returns how
-- they joined, or "follow task" when no group took them. (A new group of our
-- own didn't take them either, 2026-12-15, so it isn't tried.)
local function is_member(ped: string, group: string): boolean
    local ok, v = call("PED::IS_PED_GROUP_MEMBER", "h,h,b->b", ped, group, false)
    return ok and v == true
end

-- GTA VI's own companion system (how Lucia follows): the "buddy" natives.
-- Shapes from the game binary via ragetools/vi-natives (arg cells: a ped
-- handle is 2, a bool 1). _SET_BLOCK_EVENTS_FOR_BUDDY_PEDS (alias
-- _SET_AS_COMPANION_OF_PED) joins a ped to the player's buddy component and
-- companion group; the game calls it as (player, character, 1/0, 1/0).
-- _BUDDY_ADD_PED (alias _BLOCK_PED_REACTIONS_TO_PED) stops a ped reacting to
-- another: the companion to you, so a stray hit never turns them on you.
local function buddy_state(a: string, b: string): (boolean?, boolean?)
    local ok1, has = call("PED::_HAS_BUDDY_GROUP", "h->b", b)
    local ok2, same = call("PED::_ARE_BOTH_PEDS_IN_SAME_BUDDY_GROUP", "h,h->b", a, b)
    return if ok1 then has == true else nil, if ok2 then same == true else nil
end

-- What Lucia (the game's partner ped) looks like, for comparison in the log.
local function log_partner(me: string)
    local ok, partner = call("PLAYER::_GET_PARTNER_PED", "->h")
    if not ok or not vise.native.handle_valid(partner) or not exists(partner) then
        log("partner (Lucia/Jason) not in the world to compare with")
        return
    end
    local has, same = buddy_state(me, partner)
    local group = ViseHelpers.get_ped_group_index(me)
    local member = if group ~= nil then call("PED::IS_PED_GROUP_MEMBER", "h,h,b->b", partner, group, false) else nil
    local okst, st = call("TASK::GET_SCRIPT_TASK_STATUS", "h,u32,b->i32", partner, 0x3C, false)
    local okidle, idle = call("TASK::_IS_IDLE_IN_FOLLOW_TASK", "h->b", partner)
    log(string.format("partner: has buddy group %s, same buddy group as you %s, in your group %s, follow-and-converse status %s, idle in it %s",
        tostring(has), tostring(same), tostring(member), if okst then tostring(st) else "?",
        if okidle then tostring(idle) else "?"))
end

local function join_buddy(ped: string, me: string): boolean
    call("PED::_SET_ENABLE_BUDDY_MODE", "h,b->", ped, true)
    local ok, err = call("PED::_SET_BLOCK_EVENTS_FOR_BUDDY_PEDS", "h,h,b,b->", me, ped, true, true)
    if not ok then
        log("buddy join refused: " .. tostring(err))
    end
    call("PED::_BUDDY_ADD_PED", "h,h->", ped, me)
    local has, same = buddy_state(me, ped)
    log(string.format("buddy: has buddy group %s, same buddy group as you %s", tostring(has), tostring(same)))
    return has == true or same == true
end

-- The player's walk-and-talk target (the player side of follow-and-converse).
-- Left pointing at a companion who's gone, it can keep you from starting
-- conversations with anyone else.
clear_talk_target = function(why: string)
    local okp, player = call("PLAYER::PLAYER_ID", "->u64")
    if not okp then
        return
    end
    local ok, err = call("PLAYER::_CLEAR_PLAYER_WALK_AND_TALK_TARGET", "u64->", player)
    log("cleared your walk-and-talk target (" .. why .. ")" .. (if ok then "" else ": refused " .. tostring(err)))
end

leave_buddy = function(ped: string, me: string?)
    if me ~= nil then
        call("PED::_BUDDY_REMOVE_PED", "h,h->", ped, me)
        -- The inverse of the join (_REMOVE_COMPANION_FROM_PED), called as the
        -- game's scripts do: (player, ped, 1, 1). The join itself only ever
        -- adds; calling it with false pairs them again.
        local ok, err = call("PED::_REMOVE_FOLLOWER_FROM_PED", "h,h,b,b->", me, ped, true, true)
        if not ok then
            log("companion removal refused: " .. tostring(err))
        end
        clear_talk_target("sent home")
    end
    call("PED::_SET_ENABLE_BUDDY_MODE", "h,b->", ped, false)
end

-- How Lucia keeps pace: GTA VI's follow-and-converse task (task type 0xDD,
-- script task 0x3C), which walks beside you and starts when you do. Worked
-- out from the game's code (the native, its helper and the task's defaults):
--   ped, target, [2 unread slots], p4 -1 (default), p5 -1 (default),
--   flags (the native adds bit 2 itself; 0x10..0x40 switch on an x,y offset),
--   offset x, offset y, p9 1.5 (default), p10 2.0 (default), int 0, entity.
-- The defaults are the ones the task's constructor writes itself.
local FOLLOW_TASK_NO = 0x3C
local NO_ENTITY = string.rep("\0", 16)

local function follow_status(ped: string): number?
    local ok, st = call("TASK::GET_SCRIPT_TASK_STATUS", "h,u32,b->i32", ped, FOLLOW_TASK_NO, false)
    return if ok and type(st) == "number" then st else nil
end

start_partner_follow = function(ped: string, me: string): boolean
    local ok, err = call("TASK::TASK_FOLLOW_AND_CONVERSE_WITH_PED",
        "h,h,b,b,f32,f32,u64,f32,f32,f32,f32,i32,h->",
        ped, me, false, false, -1.0, -1.0, 0, 0.0, 0.0, 1.5, 2.0, 0, NO_ENTITY)
    if not ok then
        log("follow-and-converse refused: " .. tostring(err))
        return false
    end
    return true
end

join_group = function(ped: string, me: string): string
    log_partner(me)
    local buddy = join_buddy(ped, me)
    local group = ViseHelpers.get_ped_group_index(me)
    if buddy then
        -- Lucia is in both your buddy group and your group; the group is what
        -- keeps her close (formation following). Try the same for them.
        if group ~= nil then
            ViseHelpers.set_ped_as_group_member(ped, group)
            if is_member(ped, group) then
                ViseHelpers.set_ped_never_leaves_group(ped, true)
                return "the game's buddy system and your group"
            end
            log("buddy joined, but your group still won't take " .. ped)
        end
        return "the game's buddy system"
    end
    if group ~= nil then
        ViseHelpers.set_ped_as_group_member(ped, group)
        if is_member(ped, group) then
            ViseHelpers.set_ped_never_leaves_group(ped, true)
            return "your group"
        end
        log("not taken by your group; making you its leader and trying again")
        ViseHelpers.set_ped_as_group_leader(me, group, false)
        ViseHelpers.set_ped_as_group_member(ped, group)
        if is_member(ped, group) then
            ViseHelpers.set_ped_never_leaves_group(ped, true)
            return "your group (you as leader)"
        end
    else
        log("you have no group")
    end
    return "follow task"
end

-- TASK_FOLLOW_TO_OFFSET_OF_ENTITY, binary-verified signature (vise.d.luau):
-- ped, target, offset, speed (2 = run), timeout (-1 none), stop range,
-- persist, then four more flags.
start_follow = function(ped: string, me: string)
    local ok, err = call("TASK::TASK_FOLLOW_TO_OFFSET_OF_ENTITY", "h,h,v3,f32,i32,f32,b,b,b,b,b->",
        ped, me, 0.8, -1.2, 0.0, 2.0, -1, 2.5, true, false, false, false, false)
    if not ok then
        log("follow task refused: " .. tostring(err))
    end
end

-- Their blip: the game's own companion dot (BLIP_STYLE_BUDDY, Lucia's),
-- found in the game's style table (parent BLIP_STYLE_COMPANION). On them if
-- the game takes it; else a map point we move along with them.
local BLIP_STYLE_BUDDY = 0x811F9939

make_blip = function(l: Live, ped: string): (number?, boolean)
    local id, why = GameUI.blip({ entity = ped, style = BLIP_STYLE_BUDDY, text = l.m.name })
    if id ~= nil then
        return id, false
    end
    log("blip on " .. l.m.id .. " refused (" .. tostring(why) .. "); using a moving map point")
    local p = pos_of(ped)
    if p == nil then
        return nil, false
    end
    local pid, pwhy = GameUI.blip({ coords = { p.x, p.y, p.z }, style = BLIP_STYLE_BUDDY, text = l.m.name })
    if pid == nil then
        log("no map point either: " .. tostring(pwhy))
        return nil, false
    end
    return pid, true
end

-- Weapons --------------------------------------------------------------------------------
-- Semi-random loadouts: each time they join you they carry a sidearm and one
-- main gun, its kind picked by ARMS_ODDS, the gun itself at random within it.
-- Groups as the game reports them (WEAPON::GET_WEAPONTYPE_GROUP); names from
-- config/names.json. Snipers, launchers and explosives are left out: no good up
-- close, and they'd hurt you. Given with VISE::_GIVE_ITEM_TO_PED (ped, weapon,
-- ammo; ready per vise.log, though tools/validate-luau-scripts.py does not list
-- it yet), and they never run dry, like the game's own companions.
type Gun = { hash: number, name: string }
local SIDEARMS: { Gun } = {
    { hash = 0x7F0243FE, name = "Pistol" }, { hash = 0x362C337E, name = "Girardi ES9" },
    { hash = 0xB46F4EFE, name = "Girardi ES18" }, { hash = 0x5875B5DC, name = "Klose K17" },
    { hash = 0x58A6DAA2, name = "Klose K17 MCD" }, { hash = 0x63701876, name = "Duke 1922" },
    { hash = 0x9FCAD864, name = "Schlamm DRX" }, { hash = 0x29EB8AE0, name = "Fairview Kalinga .50" },
    { hash = 0xA0F6D6A7, name = "Scorpio Nipper .38" }, { hash = 0xCECD88AB, name = "Arras Flasher" },
    { hash = 0x40C2BFB8, name = "Wortham WCR1" }, { hash = 0x63900E61, name = "Duke Mustang .357" },
    { hash = 0x796A1F2A, name = "Hawk & Little Morgan" }, { hash = 0xA96D4140, name = "Scorpio Akulus" },
    { hash = 0xB0942FB7, name = "Hawk & Little .38" },
}
local MAIN_GUNS: { [string]: { Gun } } = {
    rifle = {
        { hash = 0xA13BCF8E, name = "Assault Rifle" }, { hash = 0x01B42DD9, name = "Kozlov Hind" },
        { hash = 0x1CDD313E, name = "Hillinger Heathen" }, { hash = 0x298D4E30, name = "Duke 556" },
        { hash = 0x5694B416, name = "Wortham W-22" }, { hash = 0x5DD5E66D, name = "Kozlov KZ-59" },
        { hash = 0x77080F3E, name = "Wortham W-14" }, { hash = 0xACBF3E81, name = "Hillinger M306" },
        { hash = 0xB371B958, name = "Vom Feuer VF-G1" }, { hash = 0xCF339C0D, name = "Hillinger M306 TMR" },
        { hash = 0xD20C3144, name = "AdB FRA" }, { hash = 0xE685E32F, name = "Hawk & Little Mediator" },
    },
    smg = {
        { hash = 0x241C85A2, name = "Wortham W-10" }, { hash = 0x3B209582, name = "Deever Tech DSG" },
        { hash = 0x42A2194A, name = "Schlamm DW-9" }, { hash = 0x5EA6E528, name = "BZI Vatra" },
        { hash = 0x78F78BAD, name = "AdB PD-90" }, { hash = 0x817F229B, name = "Zhang Wu Type 9" },
        { hash = 0x9B877501, name = "Vom Feuer VF5" }, { hash = 0xEDDA1BF8, name = "Vom Feuer VF5C" },
    },
    shotgun = {
        { hash = 0xE33BF980, name = "Shotgun" }, { hash = 0x218CBD7D, name = "Girardi Verro" },
        { hash = 0x2E40179C, name = "Girardi AZ1200" }, { hash = 0x3A7F4DE1, name = "Shrewsbury Drifter" },
        { hash = 0x62315124, name = "Kozlov KVGA-12" }, { hash = 0x6EE185AC, name = "Mason & Keen Longshot" },
        { hash = 0x73C0E6BD, name = "Fortune & Son Gorse 425" }, { hash = 0x8A47693C, name = "Goodwin Comshot 12" },
        { hash = 0xA4C51AAE, name = "Girardi Super400" }, { hash = 0xDD26FA33, name = "Mason & Keen Shortstraw" },
        { hash = 0xF238661C, name = "Fortune & Son Moreland 850" }, { hash = 0xF6A49C8C, name = "Shrewsbury Hobo" },
    },
    lmg = {
        { hash = 0xF2FB85F4, name = "Goodwin LMG 6" }, { hash = 0xD1882243, name = "AdB M350" },
    },
}
local ARMS_ODDS: { { kind: string, weight: number } } = {
    { kind = "rifle", weight = 35 }, { kind = "smg", weight = 25 },
    { kind = "shotgun", weight = 25 }, { kind = "lmg", weight = 15 },
}
local MAIN_AMMO, SIDEARM_AMMO = 300, 90

local function pick_main_kind(): string
    local total = 0
    for _, o in ARMS_ODDS do
        total += o.weight
    end
    local r = math.random() * total
    for _, o in ARMS_ODDS do
        r -= o.weight
        if r <= 0 then
            return o.kind
        end
    end
    return ARMS_ODDS[1].kind
end

local function give_gun(ped: string, gun: Gun, ammo: number): boolean
    local ok, given = call("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32->b", ped, gun.hash, ammo)
    if ok and given == true then
        call("WEAPON::SET_PED_INFINITE_AMMO", "h,b,u32->", ped, true, gun.hash)
        return true
    end
    return false
end

-- Gives them a sidearm and a main gun and puts the main gun in their hands.
local function arm(l: Live, ped: string)
    local side = SIDEARMS[math.random(1, #SIDEARMS)]
    local kind = pick_main_kind()
    local list = MAIN_GUNS[kind]
    local main = list[math.random(1, #list)]
    local side_ok = give_gun(ped, side, SIDEARM_AMMO)
    local main_ok = give_gun(ped, main, MAIN_AMMO)
    local equipped = false
    if main_ok then
        local ok = call("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", ped, main.hash, true, 0, false, false, 0)
        equipped = ok
    end
    l.weapons = { main = main.name, side = side.name }
    log(string.format("%s armed: %s (%s, given %s, in hand %s), %s (given %s)", l.m.id, main.name, kind,
        tostring(main_ok), tostring(equipped), side.name, tostring(side_ok)))
end

-- The position of their saved outfit in their list (1 when it isn't there).
local function outfit_index(l: Live): number
    local list = l.m.outfits
    if list ~= nil and l.saved.outfit ~= nil then
        for i, o in list do
            if o.hash == l.saved.outfit then
                return i
            end
        end
    end
    return 1
end

-- Joining you: your group, the game's companion relationship group, kit, blip.
local function join(l: Live, ped: string)
    local t0 = vise.perf.now_ms()
    local me = player_ped()
    l.ped = ped
    local pick = outfit_index(l)
    if pick > 1 and l.m.outfits ~= nil then
        dress(l, l.m.outfits[pick].hash)
    end
    ViseHelpers.set_ped_relationship_group_hash(ped, COMPANION_GROUP)
    ViseHelpers.set_ped_config_flag(ped, ViseHelpers.PedConfigFlag.KeepRelationshipGroupAfterCleanUp, true)
    ViseHelpers.set_ped_config_flag(ped, ViseHelpers.PedConfigFlag.DisableExitThroughWindscreen, true)
    ViseHelpers.set_ped_config_flag(ped, ViseHelpers.PedConfigFlag.DrownsInWater, false)
    -- No friendly fire: they can't be killed, you can't lock on to them, and
    -- running into them doesn't knock them down.
    call("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", ped, true)
    ViseHelpers.set_ped_config_flag(ped, ViseHelpers.PedConfigFlag.DisablePlayerLockon, true)
    call("PED::SET_PED_CAN_RAGDOLL_FROM_PLAYER_IMPACT", "h,b->", ped, false)
    local t1 = vise.perf.now_ms()
    NpcDirector.give_loadout(ped, NpcDirector.LOADOUTS.POLICE_OFFICER)
    arm(l, ped)
    local t2 = vise.perf.now_ms()
    local how = if me ~= nil then join_group(ped, me) else "no player"
    if me ~= nil and string.find(how, "group", 1, true) ~= nil then
        if start_partner_follow(ped, me) then
            l.partner_follow = true
            how ..= ", walking with you"
        end
    end
    local t3 = vise.perf.now_ms()
    l.follow = how == "follow task"
    if l.follow and me ~= nil then
        start_follow(ped, me)
    end
    -- A buddy gets the game's own companion marker (on their head and the
    -- map), as Lucia does; a second one of ours would double it.
    local game_blip = nil
    local okb, b = call("MAP::GET_BLIP_FROM_ENTITY", "h->i32", ped)
    if okb then game_blip = b end
    log("game's own blip on " .. l.m.id .. ": " .. tostring(game_blip))
    if string.find(how, "buddy", 1, true) ~= nil then
        l.blip, l.blip_moves = nil, false
    else
        l.blip, l.blip_moves = make_blip(l, ped)
    end
    local t4 = vise.perf.now_ms()
    log(string.format("join took %.1f ms (setup %.1f, weapons %.1f, joining %.1f, blip %.1f)",
        t4 - t0, t1 - t0, t2 - t1, t3 - t2, t4 - t3))
    l.blip_s = 0
    l.diag_s = 0
    set_phase(l, "coming")
    log(string.format("%s joined: %s; blip %s", l.m.id, how,
        if l.blip == nil then "the game's own" elseif l.blip_moves then "on the map (moved by the script)" else "on " .. l.m.him))
end

-- A spot behind you, out of the camera's view, preferring roads and pavements.
local function arrival_spot(): (Pos?, number)
    local me = player_ped()
    if me == nil then
        return nil, 0
    end
    local at = pos_of(me)
    local heading = heading_of(me)
    if at == nil or heading == nil then
        return nil, 0
    end
    local fallback: Pos? = nil
    for _, dist in SPAWN_DISTANCES do
        for _, deg in SPAWN_ANGLES do
            -- Headings are degrees, 0 = north (+y), counter-clockwise.
            local behind = math.rad(heading + 180 + deg)
            local x = at.x - math.sin(behind) * dist
            local y = at.y + math.cos(behind) * dist
            local ok_h, gz = call("PATH::GET_APPROX_HEIGHT_FOR_POINT", "f32,f32->f32", x, y)
            local z = if ok_h and type(gz) == "number" and gz > -100 and gz < 2000 then gz else at.z
            if math.abs(z - at.z) < 12 then
                local ok_r, road = call("PATH::IS_POINT_ON_ROAD", "v3->b", x, y, z)
                local p = { x = x, y = y, z = z + 0.5 }
                if ok_r and road == true then
                    return p, math.rad(heading)
                end
                fallback = fallback or p
            end
        end
    end
    return fallback, math.rad(heading)
end

local function arrive(l: Live)
    local spot, facing = arrival_spot()
    if spot == nil then
        l.wait_s = 3.0 -- nowhere sensible yet; try again shortly
        return
    end
    set_phase(l, "spawning")
    mark("spawn requested")
    director:spawn_async({
        model = l.m.model,
        x = spot.x,
        y = spot.y,
        z = spot.z,
        heading = facing,
        snap_ground = true,
        mission_entity = true,
        block_non_temp_events = false,
        behavior = "none",
        tag = l.m.id,
        timeout_ms = 10000, -- the game can take a few seconds; a retry too soon makes a second one
    }, function(ped: string?, err: string?)
        if l.phase ~= "spawning" then
            if ped ~= nil then
                director:delete(ped) -- cancelled meanwhile
            end
            return
        end
        if ped == nil then
            log(l.m.id .. " couldn't be placed: " .. tostring(err) .. "; trying again")
            set_phase(l, "called")
            l.wait_s = 3.0
            return
        end
        mark("ped placed")
        join(l, ped)
        mark("joined")
        log(string.format("%s on the way from (%.0f, %.0f, %.0f)", l.m.id, spot.x, spot.y, spot.z))
    end)
end

-- Crew's sounds: our own short files in crew_assets/, played by VISE (the
-- game's own UI sound names aren't known for this build). A new sound replaces
-- the one playing, which suits quick clicks.
local SOUNDS = {
    call = "crew_assets/call.wav", -- a call goes out
    move = "crew_assets/move.wav", -- the selection moves
    select = "crew_assets/select.wav", -- open a card, press its button
    back = "crew_assets/back.wav", -- go back
}

local function play_sound(name: string)
    local a = (vise :: any).audio
    local path = SOUNDS[name]
    if type(a) ~= "table" or type(a.play) ~= "function" or path == nil then
        return
    end
    local ok, played = pcall(a.play, path)
    if not ok or played ~= true then
        log(name .. " sound not played: " .. tostring(played))
    end
end

-- Home NPCs belong to the same director as phone companions. Transfer the
-- existing handle on recruitment so the phone and room cannot create twins.
local function take_resident(l: Live): boolean
    local ped = l.ped
    if l.phase ~= "home" or ped == nil or not exists(ped) or is_dead(ped) then return false end
    call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", ped, false)
    call("TASK::CLEAR_PED_TASKS", "h,b->", ped, true)
    if talk.owner == l then remove_talk() end
    talk.wait=1.1
    l.hqCheck,l.hqSlot,l.hqUntil=nil,nil,nil
    l.job,l.peer,l.step,l.jobCheck,l.greeted,l.hqStart=nil,nil,nil,nil,nil,nil
    join(l, ped)
    log("HQ recruited " .. l.m.id)
    return true
end

local function call_over(l: Live)
    if l.phase ~= "home" then
        return
    end
    play_sound("call")
    l.saved.calls += 1
    store(l.m, l.saved)
    -- A distant resident cannot reliably walk across town to the caller.
    if away_from_hq(l) and l.ped and exists(l.ped) then
        local me=player_ped()
        local here=if me then pos_of(me) else nil
        local at=pos_of(l.ped)
        if here and at and distance(here,at)>40 and not on_screen(l.ped) then despawn(l) end
    end
    if take_resident(l) then return end
    if l.ped ~= nil then despawn(l) end
    l.wait_s = ARRIVE_DELAY_S
    l.stopped_s = 0
    set_phase(l, "called")
    log(l.m.id .. " called")
    -- Stream him in during the wait, not the moment he's placed.
    local hash = NpcDirector.resolve_model_hash(l.m.model)
    if hash ~= nil then
        call("STREAMING::REQUEST_MODEL", "u64->", hash)
    end
    l.model_hash = hash
    l.model_ready = false
    mark("model requested")
end

-- Riding along. The walk-with-you task keeps them on foot, so the game's own
-- "climb in after the leader" never happens: when you get into a car they're
-- sent to a free passenger seat, and when you get out they follow you out.
local PASSENGER_SEATS = { 0, 1, 2 } -- front passenger, then the back (-1 is the driver)
local ENTER_TIMEOUT_MS = 20000
local ENTER_RUN = 2.0
local ENTER_RESUME_IF_INTERRUPTED = 1

local function same_entity(a: string?, b: string?): boolean
    return a ~= nil and b ~= nil and a == b
end

local function free_passenger_seat(veh: string, me: string): number?
    local ok_t, my_seat = call("PED::GET_SEAT_PED_IS_TRYING_TO_ENTER", "h->i32", me)
    for _, seat in PASSENGER_SEATS do
        if not (ok_t and my_seat == seat) then
            local ok, free = call("VEHICLE::IS_VEHICLE_SEAT_FREE", "h,i32->b", veh, seat)
            if ok and free == true then
                return seat
            end
        end
    end
    return nil
end

-- Returns true while a car ride is being handled (so walking isn't given back).
local function ride_with_you(l: Live, ped: string, me: string): boolean
    local mine = VehicleHelpers.current_vehicle(me) -- the car you're in or getting into
    local theirs = VehicleHelpers.current_vehicle(ped)
    if mine ~= nil then
        l.leave_wait_s = nil
        if same_entity(mine, theirs) then
            return true -- in it with you, or on the way in
        end
        if theirs ~= nil then
            return true -- still getting out of another car; next check
        end
        if (l.enter_retry_s or 0) > 0 then
            return true
        end
        local seat = free_passenger_seat(mine, me)
        if seat == nil then
            return false -- no room: they stay on foot with you
        end
        call("TASK::TASK_ENTER_VEHICLE", "h,h,i32,i32,f32,i32->", ped, mine, ENTER_TIMEOUT_MS, seat,
            ENTER_RUN, ENTER_RESUME_IF_INTERRUPTED)
        l.enter_retry_s = 3.0
        log(string.format("%s getting in with you (seat %d)", l.m.id, seat))
        return true
    end
    if theirs ~= nil then
        -- You're out; give the game a moment to bring them out itself.
        l.leave_wait_s = (l.leave_wait_s or 1.5) - 0.5
        if l.leave_wait_s <= 0 then
            l.leave_wait_s = 3.0
            call("TASK::TASK_LEAVE_VEHICLE", "h,h,i32,h,u64,i32->", ped, theirs, 0, NO_ENTITY, 0, 0)
            log(l.m.id .. " getting out with you")
        end
        return true
    end
    l.leave_wait_s = nil
    return false
end

-- The task ends when a fight or a car ride takes over; once it's over and
-- you're both on foot again, it's given back (checked twice a second).
local function keep_walking_with_you(l: Live, ped: string, me: string, dt: number)
    if not l.partner_follow then
        return
    end
    l.enter_retry_s = (l.enter_retry_s or 0) - dt
    l.follow_check_s = (l.follow_check_s or 0) - dt
    if l.follow_check_s > 0 then
        return
    end
    l.follow_check_s = 0.5
    if l.phase == "with_you" and ride_with_you(l, ped, me) then
        return
    end
    local st = follow_status(ped)
    if st == nil or st == 0 or st == 1 then
        return -- still walking with you (or the status can't be read)
    end
    if VehicleHelpers.current_vehicle(me) ~= nil or VehicleHelpers.current_vehicle(ped) ~= nil then
        return
    end
    local okc, fighting = call("PED::IS_PED_IN_COMBAT", "h,h->b", ped, NO_ENTITY_HANDLE)
    if okc and fighting == true then
        return
    end
    if start_partner_follow(ped, me) then
        log(string.format("%s walking with you again (task status was %d)", l.m.id, st))
    end
end

local function tick_member(l: Live, dt: number)
    local phase = l.phase
    if phase == "hospital" then
        if now_s() >= l.saved.hospital_until then
            set_phase(l, "home")
        end
        return
    end
    if phase == "home" or phase == "spawning" then
        return
    end

    local me = player_ped()
    local my_pos = if me ~= nil then pos_of(me) else nil
    if me == nil or my_pos == nil then
        return
    end

    if phase == "called" then
        if l.model_hash ~= nil and not l.model_ready then
            local ok, loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", l.model_hash)
            if ok and loaded == true then
                l.model_ready = true
                mark("model loaded")
            end
        end
        if on_mission() then
            set_phase(l, "home") -- the page says why; nothing was spent
            return
        end
        if screen_busy() then
            return
        end
        -- In a car: wait for it to stop, so they can walk up and get in.
        local car = VehicleHelpers.current_vehicle(me)
        if car ~= nil then
            local ok_s, speed = VehicleHelpers.get_speed_mps(car)
            if ok_s and speed < STOPPED_SPEED then
                l.stopped_s += dt
            else
                l.stopped_s = 0
            end
            if l.stopped_s < STOPPED_FOR_S then
                return
            end
        end
        l.wait_s -= dt
        if l.wait_s <= 0 then
            arrive(l)
        end
        return
    end

    -- From here on they're in the world.
    local ped = l.ped
    if ped == nil or not exists(ped) then
        despawn(l)
        set_phase(l, "home")
        return
    end
    if is_dead(ped) then
        to_hospital(l)
        return
    end
    local their_pos = pos_of(ped)
    if their_pos == nil then
        return
    end
    local d = distance(my_pos, their_pos)

    if l.blip ~= nil and l.blip_moves then
        l.blip_s -= dt
        if l.blip_s <= 0 then
            l.blip_s = 0.2
            call("MAP::SET_BLIP_COORDS", "i32,v3->b", l.blip, their_pos.x, their_pos.y, their_pos.z)
        end
    end

    if phase == "leaving" then
        if (d > 5 and not on_screen(ped) and (away_from_hq(l) or distance(their_pos,{x=-339,y=1672,z=4}) < 24))
            or d > GONE_ALWAYS_M or (d > GONE_M and not on_screen(ped)) then
            despawn(l)
            set_phase(l, "home")
        end
        return
    end

    -- "coming" or "with_you"
    if phase == "coming" then
        l.diag_s -= dt
        if l.diag_s <= 0 then
            l.diag_s = 3.0
            local ok_v, visible = call("ENTITY::IS_ENTITY_VISIBLE", "h->b", ped)
            log(string.format("%s coming: %.0f m away at (%.0f, %.0f, %.0f), you at (%.0f, %.0f, %.0f), on screen %s, visible %s",
                l.m.id, d, their_pos.x, their_pos.y, their_pos.z, my_pos.x, my_pos.y, my_pos.z,
                tostring(on_screen(ped)), if ok_v then tostring(visible) else "?"))
        end
    end
    if on_mission() then
        send_off(l, "mission")
        return
    end
    if d > LEFT_BEHIND_M then
        send_off(l, "left behind")
        return
    end
    if phase == "coming" and d < WITH_YOU_M then
        set_phase(l, "with_you")
        vise.events.emit("crew.arrived", { id = l.m.id })
        log(l.m.id .. " is with you")
    end
    keep_walking_with_you(l, ped, me, dt)
end

-- The Crew page ---------------------------------------------------------------------------

local function riding_with_you(l: Live): boolean
    return l.ped ~= nil and VehicleHelpers.current_vehicle(l.ped) ~= nil
end

local function status_text(l: Live): string
    local p = l.phase
    if p == "hospital" then
        local mins = math.max(1, math.ceil((l.saved.hospital_until - now_s()) / 60))
        return string.format("In hospital (%d min)", mins)
    elseif p == "called" or p == "spawning" or p == "coming" then
        return "On the way"
    elseif p == "with_you" then
        return if riding_with_you(l) then "Riding with you" else "With you"
    elseif p == "leaving" then
        return "Heading home"
    elseif on_mission() then
        return "Busy"
    end
    if l.m.id=="brian" then
        return if Brian.location(l)=="marina" then "At the marina" else "In the backyard"
    end
    if l.m.id=="pete" or l.m.id=="drequan" then return "At his usual spot" end
    if l.m.id=="vicki" then return "At Delights" end
    return if l.ped ~= nil then "At the hideout" else "Available"
end

local function detail_body(l: Live): string
    local lines = { l.m.role, "", l.m.bio, "" }
    local p = l.phase
    if p == "home" and on_mission() then
        table.insert(lines, "Can't be reached during a mission.")
    elseif p == "home" then
        table.insert(lines, "Select to call " .. l.m.him .. " over.")
    elseif p == "with_you" or p == "coming" or p == "called" or p == "spawning" then
        table.insert(lines, "Select to send " .. l.m.him .. " home.")
    elseif p == "hospital" then
        table.insert(lines, "Recovering. Back soon.")
    end
    table.insert(lines, "")
    table.insert(lines, string.format("Called %d time%s", l.saved.calls, if l.saved.calls == 1 then "" else "s"))
    return table.concat(lines, "\n")
end

local function select_member(l: Live)
    local p = l.phase
    if p == "home" and not on_mission() then
        UI.choose(l.m.name, "Call " .. l.m.him .. " over?", { "Call" }, function(i: number?)
            if i == 1 then
                call_over(l)
                UI.close_all()
            end
        end)
    elseif p == "called" or p == "spawning" then
        UI.choose(l.m.name, "Tell " .. l.m.him .. " not to come?", { "Cancel call" }, function(i: number?)
            if i == 1 then
                set_phase(l, "home")
            end
        end)
    elseif p == "coming" or p == "with_you" then
        if riding_with_you(l) then
            UI.choose(l.m.name, "Stop and get out first; " .. l.m.name .. " will get out with you.",
                { "OK" }, function(_i: number?) end)
            return
        end
        UI.choose(l.m.name, "Send " .. l.m.him .. " home?", { "Send home" }, function(i: number?)
            if i == 1 then
                send_off(l, "sent home")
                UI.close_all()
            end
        end)
    end
end

local crew_list: any = nil

local function rows(): { any }
    local out: { any } = { UI.header("Your crew") }
    for _, l in crew do
        local p = l.phase
        local selectable = (p == "home" and not on_mission()) or p == "called" or p == "spawning"
            or p == "coming" or p == "with_you"
        table.insert(out, UI.action(l.m.name, function()
            select_member(l)
        end, {
            id = l.m.id,
            badge = status_text(l),
            disabled = not selectable,
            detail = { title = l.m.name, body = detail_body(l) },
        }))
    end
    return out
end

page = UI.page({
    title = APP_TITLE,
    on_open = function(_p: any)
        crew_list:set_rows(rows())
    end,
})
page.refresh = function(_self: any)
    crew_list:set_rows(rows())
end
crew_list = page:add_tab({ name = "Crew", rows = {} })

-- The Crew app on the phone ----------------------------------------------------------------
-- Tapping the tile puts Crew on the phone's own screen while the phone stays in
-- your hand. Crew draws into a render target of its own with the game's
-- renderer (script sprites, the game's fonts) and swaps it onto the handset in
-- place of the phone's screen; closing gives the phone its screen back. This is
-- the swap phone-kit uses (github.com/dazacode/phone-kit, worked out by
-- vise-trailer and Palmshift): the game takes it only after a home-screen tile
-- was tapped, not from the lock or home screen itself.
--
-- While Crew is on screen the phone's own controls are off, so the home screen
-- underneath doesn't move. Up/Down (D-pad, arrows) pick a member; A, Enter or
-- Shift opens their card and presses its button; B, Backspace or R goes back,
-- and from the list returns to the home screen. Putting the phone away closes
-- it. If the phone's screen can't be taken, the tile opens the full Crew page.

local Draw = require("ui_kit_draw")

local RT_W, RT_H, RT_FORMAT = 690, 1206, 28 -- what phone-kit, Palmshift and vise-trailer use
local WARM_DRAWS = 3 -- draws into our target before it goes on the handset
local FIND_S = 1.5 -- the handset can take a moment to reach the hand after the tap
local SWAP_S = 3.0 -- how long the phone's own screen id may read invalid before giving up
local SETTLE_S = 0.5 -- the game draws a frame or two behind: keep ours alive this long after giving back
local BLOCK_AFTER_S = 0.3 -- keep the phone's controls off this long after closing

-- Controls the phone's screens and the player react to, off while Crew is up:
-- phone-kit's list (from Palmshift) plus the INPUT_CELLPHONE_* actions (joaat of
-- the names; CANCEL 0xDD833287 and INPUT_PHONE 0x4CF871D0 are known to match).
local BLOCK: { number } = {
    0x911CB09E, 0x0DC15ADD, 0x6319DB71, 0x4403F97F, 0xB1DA5574, 0x05CA7C52,
    0xAD7FCC5B, 0x1AF81D9E, 0xA65EBAB4, 0x65F9EC5B, 0x82A9B758, 0xDEB34313,
    0x43DBF61F, 0x37933367, 0xC7B5340A, 0x308588E6, 0x22A3B800, 0x156F7119,
    0xD596CFB0, 0x771D6E13, 0x7C0162C0, 0x4CF871D0,
    0xD2EE3B1E, 0x82196002, 0x3ABBE990, 0xD25EFDCD, 0xDC264018, 0xDD833287,
    0xD2C28BB4, 0xBE354011, 0xCB4E1798, 0x47CD0F3B,
}

-- Keyboard keys and pad buttons for each action. The phone's own hints use
-- Shift for Select and R for Exit, so those work here too.
local KEYS = {
    up = { keys = { "UP" }, pad = { "DPAD_UP" } },
    down = { keys = { "DOWN" }, pad = { "DPAD_DOWN" } },
    accept = { keys = { "ENTER", "LSHIFT", "RSHIFT" }, pad = { "A" } },
    back = { keys = { "BACKSPACE", "R" }, pad = { "B" } },
}
local REPEAT_DELAY, REPEAT_EVERY = 0.35, 0.07 -- a held Up/Down repeats, like a menu list

local C = {
    bg = { 12, 12, 16, 1 },
    text = { 249, 249, 249, 1 },
    muted = { 160, 158, 168, 1 },
    faint = { 255, 255, 255, 0.08 },
    line = { 255, 255, 255, 0.10 },
    select = { 255, 255, 255, 0.14 },
    accent = { 253, 138, 180, 1 }, -- the game's pink
    ink = { 20, 20, 26, 1 },
    green = { 96, 214, 120, 1 },
    amber = { 246, 190, 70, 1 },
    red = { 236, 86, 86, 1 },
    grey = { 130, 128, 136, 1 },
}

local app = {
    open = false,
    view = "list" :: "list" | "card" | "outfits",
    osel = 1, -- the outfit picked in the outfit list
    oscroll = 0, -- outfit list: rows scrolled past the top
    sel = 1,
    member = nil :: Live?,
    opened_at = 0.0,
    block_until = 0.0,
    hold_back = false, -- keep the phone's controls off until Back is let go
    held = {} :: { [string]: number }, -- action -> time of its next repeat
}

-- Our render target and the swap. `phase`: "off", "attaching", "on", "giving_back".
local scr = {
    phase = "off",
    id = nil :: number?,
    phone = nil :: string?,
    original = nil :: number?,
    draws = 0,
    settle_at = 0.0,
    said_draw_error = false,
}

local function phone_out(): boolean
    local g = vise.gameui
    if type(g) ~= "table" or type(g.phone) ~= "table" or type(g.phone.is_open) ~= "function" then
        return false
    end
    local ok, v = pcall(g.phone.is_open)
    return ok and v == true
end

local function open_page()
    if not UI.is_open(page) then
        page:open()
    end
end

-- The phone in the player's hand (its model matches the ped's phone model).
local function hand_phone(): string?
    local me = player_ped()
    if me == nil then
        return nil
    end
    local okm, model = call("MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED", "h->u64", me)
    if not okm or model == nil then
        return nil
    end
    for _, side in { "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND", "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND" } do
        local ok, e = call(side, "h->h", me)
        if ok and vise.native.handle_valid(e) then
            local oke, em = call("ENTITY::GET_ENTITY_MODEL", "h->u64", e)
            if oke and em == model then
                return e
            end
        end
    end
    return nil
end

local function screen_of(e: string): number?
    local ok, id = call("HUD::_GET_ENTITY_RENDER_TARGET_ID", "h,i32->i32", e, 0)
    return if ok and type(id) == "number" then id else nil
end

local function set_screen(e: string, id: number)
    call("GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY", "h,i32,i32->i32", e, 0, id)
end

local function free_target()
    if scr.id ~= nil then
        call("GRAPHICS::_DEALLOCATE_RENDER_TARGET", "i32->", scr.id)
    end
    scr.phase, scr.id, scr.phone, scr.original, scr.draws = "off", nil, nil, nil, 0
end

-- Starts giving the phone its own screen back (then frees ours after SETTLE_S).
local function give_back()
    if scr.phase == "off" or scr.phase == "giving_back" then
        return
    end
    if scr.phase == "on" and scr.phone ~= nil and scr.original ~= nil and vise.native.handle_valid(scr.phone) then
        set_screen(scr.phone, scr.original)
    end
    scr.phase, scr.settle_at = "giving_back", vise.time.clock() + SETTLE_S
end

local function selectable(l: Live): boolean
    local p = l.phase
    return (p == "home" and not on_mission()) or p == "called" or p == "spawning" or p == "coming" or p == "with_you"
end

local function status_color(l: Live): { number }
    local p = l.phase
    if p == "with_you" then
        return C.green
    elseif p == "called" or p == "spawning" or p == "coming" or p == "leaving" then
        return C.amber
    elseif p == "hospital" then
        return C.red
    elseif on_mission() then
        return C.grey
    end
    return C.green
end

-- The one thing the card's button does now, or nil (with why) when nothing can be done.
local function card_action(l: Live): (string?, string?)
    local p = l.phase
    if p == "home" then
        if on_mission() then
            return nil, "Can't be reached during a mission."
        end
        return "Call", nil
    elseif p == "called" or p == "spawning" then
        return "Cancel call", nil
    elseif p == "coming" or p == "with_you" then
        if riding_with_you(l) then
            return nil, "Stop and get out first; " .. l.m.name .. " will get out with you."
        end
        return "Send home", nil
    elseif p == "hospital" then
        return nil, "Recovering. Back soon."
    elseif p == "leaving" then
        return nil, "Heading home."
    end
    return nil, nil
end

local function do_action(l: Live)
    local label = card_action(l)
    if label == "Call" then
        local list = l.m.outfits
        if list ~= nil and #list > 1 then
            -- Pick what they wear first; the call goes out from the outfit list.
            play_sound("select")
            app.view = "outfits"
            app.osel = outfit_index(l)
            app.oscroll = math.max(0, app.osel - 2)
            return
        end
        call_over(l) -- plays the call chime
    elseif label == "Cancel call" then
        play_sound("select")
        set_phase(l, "home")
    elseif label == "Send home" then
        play_sound("select")
        send_off(l, "sent home")
    else
        return
    end
    app.view = "list"
end

local function cap(c: number, face: string?): number
    return Draw.cap_size(c, face or "plain")
end

local function avatar(l: Live, cx: number, cy: number, d: number)
    local face = if l.m.face ~= nil then Draw.picture(l.m.face) else nil
    if face ~= nil then
        Draw.shape("circle", cx - d / 2, cy - d / 2, d, d, C.line)
        Draw.image(face, cx - d / 2, cy - d / 2, d, d)
        return
    end
    Draw.shape("circle", cx - d / 2, cy - d / 2, d, d, C.accent)
    local s = cap(d * 0.42, "condensed")
    UI.text(string.upper(string.sub(l.m.name, 1, 1)), cx, cy - d * 0.21, {
        size = s, face = "condensed", color = C.ink, align = "center", capline = true,
    })
end

local function draw_list(x: number, y: number, w: number, h: number, pad: number)
    local title_cap = h * 0.042
    UI.text(APP_TITLE, x + pad, y + h * 0.075, { size = cap(title_cap, "condensed"), face = "condensed",
        color = C.text, capline = true })
    local with_you = 0
    for _, l in crew do
        if l.phase == "with_you" then
            with_you += 1
        end
    end
    local sub = if with_you > 0 then string.format("%d with you", with_you)
        else string.format("%d in your crew", #crew)
    UI.text(sub, x + pad, y + h * 0.075 + title_cap + h * 0.022, { size = cap(h * 0.022), color = C.muted,
        capline = true })
    local top = y + h * 0.19
    Draw.rect(x + pad, top - 1, w - pad * 2, 1, C.line)
    local row_h = h * 0.115
    local d = row_h * 0.62
    local visible = math.max(1, math.floor((y + h - pad - top) / row_h))
    local first = math.clamp(app.sel - math.floor(visible/2), 1, math.max(1, #crew-visible+1))
    for i = first, math.min(#crew, first+visible-1) do
        local l = crew[i]
        local ry = top + (i - first) * row_h
        if ry + row_h > y + h - pad then
            break
        end
        if i == app.sel then
            Draw.round_rect(x + pad * 0.5, ry + 2, w - pad, row_h - 4, row_h * 0.18, C.select)
        end
        avatar(l, x + pad + d / 2, ry + row_h / 2, d)
        local tx = x + pad + d + pad * 0.8
        local maxw = x + w - pad - tx
        local name_cap = row_h * 0.17
        UI.text(l.m.name, tx, ry + row_h * 0.27, { size = cap(name_cap, "bold"), face = "bold", color = C.text,
            capline = true, max_width = maxw })
        local dot = row_h * 0.11
        local sy = ry + row_h * 0.27 + name_cap + row_h * 0.14
        local stat_cap = row_h * 0.13
        Draw.shape("circle", tx, sy + (stat_cap - dot) / 2, dot, dot, status_color(l))
        UI.text(status_text(l), tx + dot + pad * 0.35, sy, { size = cap(stat_cap),
            color = if selectable(l) then C.muted else C.grey, capline = true, max_width = maxw - dot - pad * 0.35 })
        if i < #crew then
            Draw.rect(tx, ry + row_h - 1, x + w - pad - tx, 1, C.line)
        end
    end
end

local function draw_card(l: Live, x: number, y: number, w: number, h: number, pad: number)
    local d = w * 0.30
    local cy = y + h * 0.17
    avatar(l, x + w / 2, cy, d)
    local name_cap = h * 0.036
    local ny = cy + d / 2 + h * 0.035
    UI.text(l.m.name, x + w / 2, ny, { size = cap(name_cap, "condensed"), face = "condensed", color = C.text,
        align = "center", capline = true, max_width = w - pad * 2 })
    local small = h * 0.021
    local ry = ny + name_cap + h * 0.022
    UI.text(l.m.role, x + w / 2, ry, { size = cap(small), color = C.muted, align = "center", capline = true,
        max_width = w - pad * 2 })
    -- status pill
    local st = status_text(l)
    local sy = ry + small + h * 0.03
    local s_size = cap(small)
    local tw = Draw.measure(st, s_size, "plain")
    local dot = small * 0.9
    local pw = tw + dot + pad * 1.3
    local ph = small * 2.3
    local px = x + (w - pw) / 2
    Draw.round_rect(px, sy, pw, ph, ph / 2, C.faint)
    Draw.shape("circle", px + pad * 0.5, sy + (ph - dot) / 2, dot, dot, status_color(l))
    UI.text(st, px + pad * 0.5 + dot + pad * 0.3, sy + (ph - small) / 2, { size = s_size, color = C.text,
        capline = true })
    -- bio
    local by = sy + ph + h * 0.04
    local bio=l.m.bio
    if away_from_hq(l) and l.phase=="home" and not on_mission() then
        if l.m.id=="brian" then bio="9 AM to 6 PM at the marina. Back home in the yard after his shift." end
        UI.text("Down  /  Set waypoint",x+w/2,by+h*0.135,{size=cap(small),color=C.text,align="center",capline=true})
    end
    UI.text(bio, x + pad, by, { size = cap(small), color = C.muted, wrap = w - pad * 2, capline = true,
        line_gap = small * 0.5 })
    -- the button (or why there's none)
    local label, why = card_action(l)
    local bh = h * 0.085
    local bx, bw = x + pad, w - pad * 2
    local bty = y + h - pad - bh
    if label ~= nil then
        Draw.round_rect(bx, bty, bw, bh, bh / 2, C.text)
        local bcap = bh * 0.3
        UI.text(label, x + w / 2, bty + (bh - bcap) / 2, { size = cap(bcap, "bold"), face = "bold", color = C.ink,
            align = "center", capline = true })
    elseif why ~= nil then
        UI.text(why, x + w / 2, bty + bh * 0.2, { size = cap(small), color = C.muted, align = "center",
            wrap = bw, capline = true })
    end
    local calls = string.format("Called %d time%s", l.saved.calls, if l.saved.calls == 1 then "" else "s")
    UI.text(calls, x + w / 2, bty - h * 0.045, { size = cap(small * 0.9), color = C.grey, align = "center",
        capline = true })
end

-- The status bar: the game's clock, as the phone's own screens show it.
local function draw_status_bar(w: number, bar: number, pad: number)
    local okh, hh = call("CLOCK::GET_CLOCK_HOURS", "->i32")
    local okm, mm = call("CLOCK::GET_CLOCK_MINUTES", "->i32")
    if okh and okm and type(hh) == "number" and type(mm) == "number" then
        local c = bar * 0.34
        UI.text(string.format("%d:%02d", hh, mm), pad, (bar - c) / 2, { size = cap(c, "bold"), face = "bold",
            color = C.text, capline = true })
    end
    local _ = w
end

-- Outfit pictures. VISE holds about 16 MB of pictures in all and the kit's font
-- atlas takes 8 of it, so only the picked outfit's picture and its neighbours'
-- are kept (675 KB each), loaded one a frame; the rest are let go once unused.
local PREVIEW_KEEP_S = 0.5
type Preview = { key: string, name: string, used: number }
local previews: { [string]: Preview } = {}
local preview_failed: { [string]: boolean } = {}

local function release_preview(path: string)
    local p = previews[path]
    if p == nil then
        return
    end
    previews[path] = nil
    local g = (vise :: any).gameui
    if type(g) == "table" and type(g.picture_release) == "function" then
        pcall(g.picture_release, p.key)
    end
end

local function release_previews()
    for path in previews do
        release_preview(path)
    end
    table.clear(preview_failed) -- tried again next time
end

-- Loads (when it may) and returns the picture at `path`.
local function preview(path: string, may_load: boolean): Preview?
    local p = previews[path]
    if p == nil and may_load and not preview_failed[path] then
        local g = (vise :: any).gameui
        local name = "crew_" .. string.gsub(path, "[^%w]", "_")
        local ok, key, why = pcall(g.picture_load, path, name)
        if ok and type(key) == "string" then
            p = { key = key, name = name, used = 0 }
            previews[path] = p
        else
            preview_failed[path] = true
            log("picture " .. path .. " not loaded: " .. tostring(if ok then why else key))
        end
    end
    return p
end

-- Keeps the pictures around the picked outfit and lets the others go.
local function tend_previews(list: { Outfit }, sel: number)
    local now = vise.time.clock()
    local loaded_one = false
    local n = #list
    for _, d in { 0, 1, -1 } do
        local o = list[((sel - 1 + d) % n) + 1]
        if o ~= nil and o.pic ~= nil then
            local pic = o.pic :: string
            local had = previews[pic] ~= nil
            local p = preview(pic, not loaded_one)
            if p ~= nil then
                p.used = now
                if not had then
                    loaded_one = true
                end
            end
        end
    end
    for path, p in previews do
        if now - p.used > PREVIEW_KEEP_S then
            release_preview(path)
        end
    end
end

local function draw_outfits(l: Live, x: number, y: number, w: number, h: number, pad: number)
    local list = l.m.outfits or {}
    local title_cap = h * 0.042
    UI.text("Outfit", x + pad, y + h * 0.075, { size = cap(title_cap, "condensed"), face = "condensed",
        color = C.text, capline = true })
    UI.text(string.format("%d of %d", app.osel, #list), x + w - pad, y + h * 0.075 + title_cap * 0.3,
        { size = cap(h * 0.022), color = C.muted, align = "right", capline = true })
    UI.text("What " .. l.m.name .. " wears", x + pad, y + h * 0.075 + title_cap + h * 0.022,
        { size = cap(h * 0.022), color = C.muted, capline = true })
    local chosen = list[app.osel]
    -- the picture of the outfit picked
    local ph = h * 0.42
    local pw = ph * 0.75
    local px, py = x + (w - pw) / 2, y + h * 0.17
    Draw.round_rect(px - 3, py - 3, pw + 6, ph + 6, 6, C.line)
    if #list > 0 then
        tend_previews(list, app.osel)
    end
    local pic = if chosen ~= nil and chosen.pic ~= nil then previews[chosen.pic :: string] else nil
    if pic ~= nil then
        Draw.image({ key = pic.key, name = pic.name }, px, py, pw, ph)
    else
        Draw.rect(px, py, pw, ph, C.select)
    end
    -- the list under it
    local bh = h * 0.075
    local bty = y + h - pad - bh
    local top = py + ph + h * 0.03
    local row_h = h * 0.06
    local rows = math.max(1, math.floor((bty - h * 0.02 - top) / row_h))
    if app.osel - app.oscroll > rows then
        app.oscroll = app.osel - rows
    elseif app.osel - app.oscroll < 1 then
        app.oscroll = app.osel - 1
    end
    local current = outfit_index(l)
    for r = 1, rows do
        local i = app.oscroll + r
        local o = list[i]
        if o == nil then
            break
        end
        local ry = top + (r - 1) * row_h
        if i == app.osel then
            Draw.round_rect(x + pad * 0.5, ry + 2, w - pad, row_h - 4, row_h * 0.25, C.select)
        end
        local name_cap = row_h * 0.27
        UI.text(o.name, x + pad, ry + (row_h - name_cap) / 2, { size = cap(name_cap, "bold"), face = "bold",
            color = if i == app.osel then C.text else C.muted, capline = true, max_width = w - pad * 3 })
        if i == current then
            local dot = row_h * 0.2
            Draw.shape("circle", x + w - pad - dot, ry + (row_h - dot) / 2, dot, dot, C.accent)
        end
    end
    -- where in the list you are
    if #list > rows then
        local track_h = row_h * rows
        local bar_h = math.max(track_h * rows / #list, h * 0.02)
        local by = top + (track_h - bar_h) * (app.oscroll / (#list - rows))
        Draw.round_rect(x + w - pad * 0.35, by, 3, bar_h, 1.5, C.line)
    end
    -- the call button
    Draw.round_rect(x + pad, bty, w - pad * 2, bh, bh / 2, C.text)
    local bcap = bh * 0.32
    UI.text("Call in this outfit", x + w / 2, bty + (bh - bcap) / 2, { size = cap(bcap, "bold"), face = "bold",
        color = C.ink, align = "center", capline = true })
end

-- One frame of Crew, in the render target's own UI units (1080 high).
local function draw_app()
    local w, h = Draw.width(), Draw.height()
    local pad = w * 0.07
    local bar = h * 0.055
    Draw.rect(0, 0, w, h, C.bg)
    draw_status_bar(w, bar, pad)
    if app.view == "outfits" and app.member ~= nil then
        draw_outfits(app.member, 0, bar, w, h - bar, pad)
    elseif app.view == "card" and app.member ~= nil then
        draw_card(app.member, 0, bar, w, h - bar, pad)
    else
        draw_list(0, bar, w, h - bar, pad)
    end
end

-- The game's screen size in pixels, to put back after drawing at the phone's size.
-- Draw.screen is ours and a ui_kit update can drop it, so ask the kit's game hook
-- next, and only then fall back to the current width at 1080 tall.
local function game_screen(): (number, number)
    local D: any = Draw
    if type(D.screen) == "function" then
        local ok, w, h = pcall(D.screen)
        if ok and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
            return w, h
        end
    end
    local hooks: any = (UI :: any).hooks
    if type(hooks) == "table" and type(hooks.screen) == "function" then
        local ok, w, h = pcall(hooks.screen)
        if ok and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
            return w, h
        end
    end
    return Draw.width(), Draw.height()
end

-- Draws into our target as part of the kit's frame (UI.tick runs it inside on_tick).
UI.hud(function(_dt: number)
    if not app.open or scr.id == nil or (scr.phase ~= "attaching" and scr.phase ~= "on") then
        return
    end
    local sw, sh = game_screen()
    Draw.set_screen(RT_W, RT_H)
    call("HUD::SET_TEXT_RENDER_ID", "i32->", scr.id)
    local ok, err = pcall(draw_app)
    call("HUD::SET_TEXT_RENDER_ID", "i32->", 0) -- the game's default (GET_DEFAULT_SCRIPT_RENDERTARGET_RENDER_ID is 0 here)
    Draw.set_screen(sw, sh)
    if ok then
        scr.draws += 1
    elseif not scr.said_draw_error then
        scr.said_draw_error = true
        log("phone app draw failed: " .. tostring(err))
    end
end)

local function block_phone()
    for _, hsh in BLOCK do
        call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, hsh, false)
    end
end

local function action_down(name: string): boolean
    local a = KEYS[name]
    for _, k in a.keys do
        local ok, v = pcall(vise.input.is_down, k)
        if ok and v then
            return true
        end
    end
    for _, b in a.pad do
        local ok, v = pcall(vise.input.pad_is_down, b)
        if ok and v then
            return true
        end
    end
    return false
end

local function action_pressed(name: string): boolean
    local a = KEYS[name]
    local hit = false
    -- Read every key and button, so a press isn't left over for a later tick.
    for _, k in a.keys do
        local ok, v = pcall(vise.input.just_pressed, k)
        hit = hit or (ok and v == true)
    end
    for _, b in a.pad do
        local ok, v = pcall(vise.input.pad_just_pressed, b)
        hit = hit or (ok and v == true)
    end
    local now = vise.time.clock()
    if name == "up" or name == "down" then
        if hit then
            app.held[name] = now + REPEAT_DELAY
        elseif app.held[name] ~= nil then
            if not action_down(name) then
                app.held[name] = nil
            elseif now >= app.held[name] then
                app.held[name] = now + REPEAT_EVERY
                hit = true
            end
        end
    end
    return hit
end

local function close_app(why: string)
    if not app.open then
        return
    end
    app.open = false
    app.block_until = vise.time.clock() + BLOCK_AFTER_S
    give_back()
    release_previews()
    log("phone app closed (" .. why .. ")")
end

-- The phone's screen couldn't be taken: close and open the full page instead.
local function fall_back(why: string)
    log("phone screen unavailable (" .. why .. "); opening the Crew page")
    close_app(why)
    open_page()
end

local function open_app()
    if scr.phase == "giving_back" then
        free_target() -- reopened inside the settle time: start again cleanly
    end
    app.open, app.view, app.member = true, "list", nil
    app.sel = math.clamp(app.sel, 1, math.max(1, #crew))
    app.opened_at = vise.time.clock()
    table.clear(app.held)
    -- The tap that opened it isn't a press in here.
    for _, name in { "up", "down", "accept", "back" } do
        action_pressed(name)
    end
    scr.phase, scr.draws, scr.said_draw_error = "attaching", 0, false
    log("phone app open")
end

-- Finds the phone, makes our target, and swaps it on once it has a few frames.
local function attach_tick()
    local since = vise.time.clock() - app.opened_at
    if scr.id == nil then
        local e = hand_phone()
        if e == nil then
            if since > FIND_S then
                fall_back("no phone in hand")
            end
            return
        end
        local ok, id = call("GRAPHICS::_ALLOCATE_RENDER_TARGET", "i32,i32,i32,b->i32", RT_W, RT_H, RT_FORMAT, false)
        if not ok or type(id) ~= "number" or id <= 0 then
            fall_back("no render target: " .. tostring(id))
            return
        end
        scr.id, scr.phone = id, e
        return
    end
    if scr.draws < WARM_DRAWS then
        return
    end
    -- The phone's own screen id reads -1 for a moment after it appears.
    local orig = if scr.phone ~= nil then screen_of(scr.phone) else nil
    if orig ~= nil and orig > 0 and orig ~= scr.id then
        scr.original = orig
        set_screen(scr.phone :: string, scr.id)
        scr.phase = "on"
    elseif since > SWAP_S then
        fall_back("the phone has no screen to swap (" .. tostring(orig) .. ")")
    end
end

-- Every tick: the swap, input while open, and the controls just after closing.
local function tick_app(dt: number)
    local _ = dt
    if scr.phase == "giving_back" and vise.time.clock() >= scr.settle_at then
        free_target()
    end
    if not app.open then
        if vise.time.clock() < app.block_until then
            block_phone()
        end
        if app.hold_back then
            block_phone()
            if not action_down("back") then
                app.hold_back = false
            end
        end
        return
    end
    if not phone_out() then
        close_app("phone put away")
        return
    end
    if scr.phone ~= nil and not vise.native.handle_valid(scr.phone) then
        close_app("the phone changed")
        return
    end
    block_phone()
    if scr.phase == "attaching" then
        attach_tick()
    end
    if not app.open then
        return
    end
    if app.view == "list" then
        local before = app.sel
        if action_pressed("up") then
            app.sel = if app.sel <= 1 then #crew else app.sel - 1
        elseif action_pressed("down") then
            app.sel = if app.sel >= #crew then 1 else app.sel + 1
        elseif action_pressed("accept") then
            local l = crew[app.sel]
            if l ~= nil then
                play_sound("select")
                app.view, app.member = "card", l
            end
        elseif action_pressed("back") then
            play_sound("back")
            close_app("back")
            app.hold_back = true
        end
        if app.sel ~= before then
            play_sound("move")
        end
    elseif app.view == "outfits" then
        local l = app.member
        local list = if l ~= nil then l.m.outfits else nil
        if l == nil or list == nil or #list == 0 or l.phase ~= "home" then
            app.view = if l ~= nil then "card" else "list"
            return
        end
        local before = app.osel
        if action_pressed("up") then
            app.osel = if app.osel <= 1 then #list else app.osel - 1
        elseif action_pressed("down") then
            app.osel = if app.osel >= #list then 1 else app.osel + 1
        elseif action_pressed("accept") then
            l.saved.outfit = list[app.osel].hash
            store(l.m, l.saved)
            call_over(l) -- plays the call chime
            app.view, app.member = "list", nil
            return
        elseif action_pressed("back") then
            play_sound("back")
            app.view = "card"
            return
        end
        if app.osel ~= before then
            play_sound("move")
        end
    else
        local l = app.member
        if action_pressed("accept") and l ~= nil then
            do_action(l)
        elseif action_pressed("back") or l == nil then
            if l ~= nil then
                play_sound("back")
            end
            app.view, app.member = "list", nil
        end
        action_pressed("up")
        if action_pressed("down") and app.view=="card" and l and away_from_hq(l) and l.phase=="home" and not on_mission() then
            mark_resident(l)
        end
    end
end

local tile_tried = false
local tile_id: number? = nil

local function try_tile()
    if tile_tried or type(vise.gameui) ~= "table" or not vise.gameui.available() then
        return
    end
    tile_tried = true
    local id, err = GameUI.phone.app({
        id = APP_ID,
        label = APP_TITLE,
        icon_path = ICON_PATH,
        on_open = function(_id: number)
            if phone_out() then
                open_app()
            else
                open_page()
            end
        end,
    })
    if type(id) == "number" then
        tile_id = id
        log("phone tile added")
    else
        log("phone tile not added: " .. tostring(err))
    end
end

-- Wiring ------------------------------------------------------------------------------------

if not vise.native.available() then
    log("natives are not available here (offline host); nothing to do")
    return
end

local function restore(reason: string)
    remove_talk()
    app.open, app.hold_back = false, false
    release_previews()
    -- Give the phone its own screen back now: there is no later tick to settle in.
    if scr.phase == "on" and scr.phone ~= nil and scr.original ~= nil and vise.native.handle_valid(scr.phone) then
        set_screen(scr.phone, scr.original)
    end
    free_target()
    if UI.is_open(page) then
        UI.close_all()
    end
    for _, l in crew do
        l.hqPending=false
        if l.phase ~= "hospital" then
            despawn(l)
            l.phase = "home"
        end
    end
    director:cleanup("delete")
    if reason ~= "restore_all" and tile_id ~= nil then
        pcall(GameUI.phone.remove, "app", tile_id)
        tile_id = nil
    end
end

vise.events.on("vise.mods.restore_all", function()
    restore("restore_all")
    log("restore_all: crew sent away")
end)

local lockon_test_end: () -> ()
vise.on_unload(function(reason: string)
    lockon_test_end()
    if reason ~= "shutdown" then
        restore(reason)
    end
end)

local refresh_s = 0.0

-- Hitch watch (temporary): real time between frames (the game's own dt is
-- capped, so it can't show a stall). From a call until 20 s after arrival,
-- a gap over 150 ms is logged with the last arrival step and how long ago.
local watch_s = 0.0
local last_work_ms = 0.0
local last_dir_ms = 0.0
local last_frame_ms: number? = nil
local mark_name = "none"
local mark_ms = 0.0
mark = function(name: string)
    mark_name = name
    mark_ms = vise.perf.now_ms()
    local wall = now_s()
    log(string.format("step: %s at %.0f ms (UTC %02d:%02d:%02d)", name, mark_ms,
        math.floor(wall / 3600) % 24, math.floor(wall / 60) % 60, math.floor(wall) % 60))
end
watch_frames = function(_dt: number)
    local now = vise.perf.now_ms()
    local gap = if last_frame_ms ~= nil then now - last_frame_ms else 0
    last_frame_ms = now
    local busy_phase: string? = nil
    for _, l in crew do
        if l.phase == "called" or l.phase == "spawning" or l.phase == "coming" then
            busy_phase = l.phase
            watch_s = 20.0
        end
    end
    if watch_s <= 0 then
        return
    end
    watch_s -= gap / 1000
    if gap > 150 then
        log(string.format("STALL %.0f ms (phase %s; %.0f ms after '%s'; crew work %.2f ms, spawner %.2f ms)",
            gap, busy_phase or "with you", now - mark_ms, mark_name, last_work_ms, last_dir_ms))
    end
end

-- Lock-on test (temporary): what the lock-on calls report for the crew member
-- with you, whether an interaction group on them joins their lock-on menu
-- ("DRIVE (group)"), and the game's own prompt shown while you're locked on
-- to them ("DRIVE (prompt)").
local PLAIN_DEFINITION = -2042207417 -- 0x86466347 as i32
local GROUP_DEFS: { number } = {
    0x03AF42CA, 0x044DECA3, 0x074C3E53, 0x0C51E826, 0x125D3A62, 0x1E746A1C, 0x2D9DE40C,
    0x375AE56D, 0x40D33625, 0x54E757F4, 0x61FC3952, 0x797C52B2, 0x7D2E843C, 0xA56AF926,
    0xAF7C55A7, 0xB45525E9, 0xC0DF1040, 0xDC033AC1, 0xE9046CE3, 0xFDFA9A08,
}
local lt = { ped = nil :: string?, groups = {} :: { any }, group = 0, option = 0, prompt = nil :: number?,
    last = "", poll_s = 0 }

local function words(text: string): buffer
    local b = buffer.create(#text + 1)
    buffer.writestring(b, 0, text)
    return b
end

local function my_player(): any
    local ok, id = call("PLAYER::PLAYER_ID", "->u64")
    return if ok then id else nil
end

local function interaction_target(pid: any, a: boolean, b: boolean): string?
    local out = buffer.create(0x30)
    local ok, got = call("PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY", "u64,sbuf,b,b->b", pid, out, a, b)
    if not ok or got ~= true then return nil end
    return buffer.readstring(out, 8, 16)
end

lockon_test_end = function()
    for _, g in lt.groups do
        call("PLAYER::_UNREGISTER_INTERACTION_GROUP", "i32->", g.gid)
    end
    lt.groups = {}
    if lt.prompt ~= nil then Prompt.remove(lt.prompt) end
    lt.ped, lt.group, lt.option, lt.prompt = nil, 0, 0, nil
end

local function lockon_test(dt: number)
    local who: Live? = nil
    for _, l in crew do
        if l.phase == "with_you" and l.ped ~= nil then who = l end
    end
    if who == nil then
        if lt.ped ~= nil then lockon_test_end() end
        return
    end
    local ped = who.ped :: string
    if lt.ped ~= ped then
        lockon_test_end()
        lt.ped = ped
        log("lock-on test: watching for you locking on to " .. who.m.id)
    end
    for _, g in lt.groups do
        if g.opt ~= 0 then
            local okc, done = call("PLAYER::_GET_HAS_INTERACTION_BEEN_COMPLETED", "i32->b", g.opt)
            if okc and done == true then log("lock-on test: DRIVE g" .. g.n .. " PRESSED") end
        end
    end
    if lt.prompt ~= nil and Prompt.pressed(lt.prompt) then
        log("lock-on test: DRIVE PRESSED")
    end
    lt.poll_s -= dt
    if lt.poll_s > 0 then return end
    lt.poll_s = 0.2
    local pid = my_player()
    if pid == nil then return end
    local t_ff = interaction_target(pid, false, false)
    local t_tf = interaction_target(pid, true, false)
    local t_ft = interaction_target(pid, false, true)
    local okt, aimed = call("PLAYER::IS_PLAYER_TARGETTING_ENTITY", "u64,h,b->b", pid, ped, false)
    local function tag(t: string?): string
        if t == nil then return "none" end
        return if t == ped then "THEM" else "someone"
    end
    local state = string.format("ff %s, tf %s, ft %s, targetting %s", tag(t_ff), tag(t_tf), tag(t_ft),
        if okt then tostring(aimed) else "?")
    if state ~= lt.last then
        lt.last = state
        log("lock-on test: " .. state)
    end
    local on_them = okt and aimed == true
    if on_them and lt.prompt == nil then
        local id, why = Prompt.on(ped, "DRIVE", 0, 0, 0)
        lt.prompt = id
        if id == nil then log("lock-on test: prompt failed: " .. tostring(why)) end
    elseif not on_them and lt.prompt ~= nil then
        Prompt.remove(lt.prompt)
        lt.prompt = nil
    end
end

-- Outfits ------------------------------------------------------------------------------------
-- VISE::_REQUEST_MODEL_OUTFIT asks the game to load one of the model's own
-- outfits (16 zero bytes when it isn't one); once MISC::_HAS_OUTFIT_REQUEST_LOADED
-- says so, INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED puts it on the ped, and the
-- request is released (the ped keeps the clothes). From VISE's cookbook.

local OUTFIT_TIMEOUT_S = 6.0

local function release_outfit_req(l: Live)
    if l.outfit_req ~= nil then
        call("MISC::_RELEASE_OUTFIT_REQUEST", "h->", l.outfit_req)
    end
    l.outfit_req, l.outfit_req_hash, l.outfit_req_s = nil, nil, nil
end

-- Starts loading an outfit for them; tick_outfit puts it on once it's in.
dress = function(l: Live, hash: number): boolean
    if l.ped == nil or not exists(l.ped) then
        return false
    end
    release_outfit_req(l)
    local okm, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", l.ped)
    if not okm or model == nil then
        return false
    end
    local ok, req = call("VISE::_REQUEST_MODEL_OUTFIT", "u64,u32->h", model, hash)
    if not ok or type(req) ~= "string" or req == NO_ENTITY_HANDLE then
        log(string.format("outfit 0x%08X refused for %s: %s", hash, l.m.id, tostring(req)))
        return false
    end
    l.outfit_req, l.outfit_req_hash, l.outfit_req_s = req, hash, 0
    return true
end

local function tick_outfit(l: Live, dt: number)
    if l.outfit_req == nil then
        return
    end
    if l.ped == nil or not exists(l.ped) then
        release_outfit_req(l)
        return
    end
    l.outfit_req_s = (l.outfit_req_s or 0) + dt
    local ok, loaded = call("MISC::_HAS_OUTFIT_REQUEST_LOADED", "h->b", l.outfit_req)
    if ok and loaded == true then
        local oka, applied = call("INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED", "h,h,b->b", l.ped, l.outfit_req, false)
        log(string.format("outfit 0x%08X on %s after %.1f s: %s %s", l.outfit_req_hash or 0, l.m.id,
            l.outfit_req_s or 0, tostring(oka), tostring(applied)))
        release_outfit_req(l)
    elseif (l.outfit_req_s or 0) > OUTFIT_TIMEOUT_S then
        log(string.format("outfit 0x%08X for %s didn't load in %.0f s", l.outfit_req_hash or 0, l.m.id, OUTFIT_TIMEOUT_S))
        release_outfit_req(l)
    end
end

-- Measured resident spawn points. A ground
-- lookup here can place upstairs residents on the wrong storey.
local hqSpots: {[string]: {number}} = {
    raul = {-329.08585,1670.30737,2.17851,3.27484},
    andrea = {-336.53247,1680.48279,5.25141,2.39596},
    karim = {-340.12613,1674.98999,5.25228,2.59175},
    pete = peteSpot,
    drequan = dreSpot,
    vicki = delightsSpot,
    felipe = {-341.34958,1683.16943,2.17851,2.41258},
    nicole = {-335.0,1674.35,5.25,1.65},
}
local hqDelay, hqNext = 0, 0
-- Two alternate stops per resident. Keep both legs on the original floor.
-- The lead-in is staggered in game minutes. Each two-hour cycle returns home.
local stops: {[string]: {number}} = {
    raul   = {-331.33585,1670.30737, -329.08585,1673.30737, 0},
    andrea = {-335.03247,1680.48279, -335.40747,1678.53423, 9},
    karim  = {-340.12613,1677.08999, -338.87613,1674.98999, 16},
    drequan = {-689.00018,1203.95813, -691.25018,1201.70813, 21},
    pete   = {-2746.23022,-4259.73926, -2754.23022,-4259.73926, 12},
    vicki  = {-6372.10303,3580.34326, -6374.35303,3582.59326, 19},
    felipe = {-343.29814,1682.04443, -341.34958,1680.16943, 26},
    nicole = {-335.25,1675.3, -334.7,1674.9, 23},
}
local function destination(id: string,minute: number): (number,number,number)
    local home,route=hqSpots[id],stops[id]
    local t=(minute+1440-route[5])%1440
    local slot=math.floor(t/30)
    -- Longer pauses overnight. Swap the order of stops after midday.
    local leg=slot%4
    if leg%2==1 or (t<360 and leg==2) then return slot,home[1],home[2] end
    local i=if (leg==0)==(t<720) then 1 else 3
    return slot,route[i],route[i+1]
end

-- Activity runs on elapsed play time. The clock chooses the area, not
-- whether someone who finished a task can start another one.
local function stop_walk(l: Live,now: number,pause: number)
    if l.hqUntil and l.ped and exists(l.ped) then NpcDirector.clear_tasks(l.ped,false) end
    if l.hqStart then
        log(string.format("HQ %s travel %.2f m",l.m.id,l.hqTravel or 0))
    end
    l.hqUntil,l.hqStart,l.hqLast=nil,nil,nil
    l.hqResume=now+pause
end

local activities={}
function activities.walkTo(ped: string,x: number,y: number,z: number): boolean
    local ok=call("TASK::TASK_GO_TO_COORD_ANY_MEANS","h,v3,f32,h,b,u32,f32->",
        ped,x,y,z,1.0,string.rep("\0",16),false,0,0.0)
    return ok
end
function activities.face(ped: string,p: Pos)
    call("TASK::TASK_TURN_PED_TO_FACE_COORD","h,v3,i32->",ped,p.x,p.y,p.z,2200)
end
function activities.finish(l: Live,now: number)
    if l.ped then NpcDirector.clear_tasks(l.ped,false) end
    l.job,l.peer,l.hqUntil,l.jobCheck=nil,nil,nil,nil
    l.hqResume=now+0.5
end
function activities.visit(l: Live,ped: string,at: Pos,now: number): boolean
    local home=hqSpots[l.m.id]
    local limit=if home[3]>4 then 2.7 else 4.4
    for _,other in crew do
        local q=other.ped
        if other==l or not q or other.phase~="home" or other.hqCheck or (other.hqUntil and other.job~="look")
            or other.worldSite or talk.owner==other or not exists(q) or is_dead(q) then continue end
        local pos=pos_of(q)
        if not pos or math.abs(pos.z-at.z)>0.6 or Brian.range(pos,home)>limit then continue end
        local d=distance(at,pos)
        if d<0.75 or d>limit then continue end
        if d>2 then
            local ok=call("TASK::TASK_FOLLOW_TO_OFFSET_OF_ENTITY","h,h,v3,f32,i32,f32,b,b,b,b,b->",
                ped,q,0,0,0,1.0,5500,1.5,false,false,false,false,false)
            if not ok then return false end
            l.job="approach"
        else
            activities.face(ped,pos)
            l.job="visit"
        end
        activities.face(q,at)
        other.job,other.peer,other.hqUntil="visit",ped,now+9
        l.peer,l.hqUntil=q,now+9
        return true
    end
    return false
end

function activities.tick(l: Live,ped: string,at: Pos,here: Pos,minute: number,now: number,unsafe: boolean): boolean
    local d=distance(at,here)
    if d>3.4 then l.greeted=false end
    if d<2.1 and math.abs(at.z-here.z)<1.15 and
        (not l.greeted or (l.job=="greet" and now<(l.hqUntil or 0))) then
        if l.hqStart then stop_walk(l,now,1) end
        if l.job and l.job~="greet" then activities.finish(l,now) end
        if not l.greeted then
            activities.face(ped,here)
            l.greeted,l.job,l.hqUntil=true,"greet",now+7
        end
        return true
    end
    if l.job then
        if unsafe or l.job=="greet" or now>=(l.hqUntil or 0) then
            activities.finish(l,now)
        elseif l.peer then
            local pos: Pos?=nil
            for _,other in crew do
                if other.ped==l.peer and other.peer==ped and other.phase=="home" and exists(l.peer) then
                    pos=pos_of(l.peer)
                    break
                end
            end
            if not pos or math.abs(at.z-pos.z)>0.65 or distance(at,pos)>5 then
                activities.finish(l,now)
            elseif l.job=="approach" and (distance(at,pos)<1.95 or now+3.5>=(l.hqUntil or 0)) then
                NpcDirector.clear_tasks(ped,false)
                activities.face(ped,pos)
                l.job="visit"
            end
        elseif l.job=="scenario" and now>=(l.jobCheck or 0) then
            local ok,active=call("PED::IS_PED_USING_ANY_SCENARIO","h->b",ped)
            if not ok or not active then
                activities.finish(l,now)
            else
                if not l.confirmed then log("HQ activity started "..l.m.id) l.confirmed=true end
                l.jobCheck=now+2
            end
        end
        return true
    end
    if unsafe or l.hqUntil or now<(l.hqResume or 0) then return false end
    local site=l.worldSite
    local seed=if site then 0 else stops[l.m.id][5]
    local n=l.step or seed%6
    l.step=n+1
    local action=n%6
    if action==0 or action==3 then return false end
    if action==1 or (site and action==4) then
        -- Non-warping task. Verify a point was actually available after approach.
        local ok=call("TASK::TASK_USE_NEAREST_SCENARIO_TO_COORD","h,v3,f32,i32,b,b,b,b->",
            ped,at.x,at.y,at.z-0.9,if site=="marina" then 5 elseif site then 3 else 1.7,
            18000,false,false,false,false)
        if ok then
            l.job,l.jobCheck,l.hqUntil,l.confirmed="scenario",now+(if site then 6 else 4),now+20,false
            return true
        end
    elseif not site and action==4 and activities.visit(l,ped,at,now) then
        return true
    end
    local spot=if site then Brian.spot(site) else hqSpots[l.m.id]
    local a=spot[4]+(if action==2 then -1.1 else 1.25)
    local focus={x=at.x-math.sin(a)*5,y=at.y+math.cos(a)*5,z=at.z}
    if not site then
        local _,x,y=destination(l.m.id,minute+(if action==2 then 30 else 60))
        if (x-at.x)^2+(y-at.y)^2>0.6 then focus.x,focus.y=x,y end
    end
    activities.face(ped,focus)
    l.job,l.hqUntil="look",now+3+seed%3
    return true
end


local function routine(l: Live,at: Pos,minute: number,now: number,here: Pos)
    local ped=l.ped
    if not ped or l.hqCheck then return end
    local id=l.m.id
    local slot,x,y=destination(id,minute)
    local home=hqSpots[id]
    local night=minute<360
    local upstairs=home[3]>4
    local seed=stops[id][5]
    -- Karim's marked aisle lies inside the old upstairs exclusion zone.
    local inAisle=id=="karim" and at.x>=-340.75 and at.x<=-338.5 and at.y>=1674.55
        and at.y<=1677.55 and (at.x<=-339.45 or at.y<=1675.45)
    local inRack=not away_from_hq(l) and upstairs and at.x < -337.78 and at.y > 1674.47 and not inAisle
    local outside=math.abs(at.z-home[3]-1)>0.85 or
        (at.x-home[1])^2+(at.y-home[2])^2>(if upstairs then 2.8 else 4.6)^2
    if activities.tick(l,ped,at,here,minute,now,outside or inRack) then return end
    if l.hqUntil then
        if l.hqLast then
            local d=distance(l.hqLast,at)
            if d>0.055 then
                l.hqTravel=(l.hqTravel or 0)+d
                l.hqLast=at
            end
        end
        if outside or inRack or now>=l.hqUntil then
            stop_walk(l,now,(if night then 8 else 2)+seed%4)
        end
        return
    end
    if now<(l.hqResume or 0) then return end
    if outside or inRack then
        if not on_screen(ped) then despawn(l) l.hqRetry=now_s()+1 end
        return
    end
    -- Use the scheduled stop, or the farther marked stop if already there.
    if (x-at.x)^2+(y-at.y)^2<0.85^2 then
        local route=stops[id]
        local i=if (route[1]-at.x)^2+(route[2]-at.y)^2>(route[3]-at.x)^2+(route[4]-at.y)^2 then 1 else 3
        x,y=route[i],route[i+1]
    end
    local ok=activities.walkTo(ped,x,y,home[3])
    if ok then
        l.hqSlot,l.hqStart,l.hqLast,l.hqTravel=slot,at,at,0
        l.hqUntil=now+5+seed%3
    else
        l.hqResume=now+6
    end
end

local function near_pete(me: string,here: Pos?,loaded: boolean): boolean
    if not here or Brian.range(here,peteSpot)>(if loaded then Brian.unload else Brian.spawn) then return false end
    if on_mission() or screen_busy() or is_dead(me) then return false end
    local ok,id=call("INTERIOR::GET_INTERIOR_FROM_ENTITY","h->i32",me)
    return ok and id==0
end

local function inside_location(me: string,here: Pos?,spot: {number},lo: number,hi: number,x: number,y: number): boolean
    if not here or Brian.range(here,spot)>60 or on_mission() or screen_busy() or is_dead(me) then return false end
    local ok,id=call("INTERIOR::GET_INTERIOR_FROM_ENTITY","h->i32",me)
    if not ok or not id or id<=0 then return false end
    local pos,hash=buffer.create(32),buffer.create(16)
    local valid=call("INTERIOR::GET_INTERIOR_LOCATION_AND_NAMEHASH","i32,buf,buf->",id,pos,hash)
    return valid and buffer.readu32(hash,0)==lo and buffer.readu32(hash,4)==hi
        and math.abs(buffer.readf32(pos,0)-x)<1 and math.abs(buffer.readf32(pos,4)-y)<1
end

local function in_delights(me: string,here: Pos?): boolean
    return inside_location(me,here,delightsSpot,0x4711DF48,0xCB58FA30,-6373.508,3575.684)
end

local function at_dre(me: string,here: Pos?): boolean
    return inside_location(me,here,dreSpot,0x777C722A,0xCE36ABD4,-688.680,1209.730)
end

local function in_hq(me: string): boolean
    local ok,id=call("INTERIOR::GET_INTERIOR_FROM_ENTITY","h->i32",me)
    if not ok or not id or id<=0 then return false end
    local pos,hash=buffer.create(32),buffer.create(16)
    local valid=call("INTERIOR::GET_INTERIOR_LOCATION_AND_NAMEHASH","i32,buf,buf->",id,pos,hash)
    if not valid or buffer.readu32(hash,4)~=0xE9D3BC94 or buffer.readu32(hash,0)~=0x16A9A48B
        or math.abs(buffer.readf32(pos,0)+332.823)>1 or math.abs(buffer.readf32(pos,4)-1669.831)>1 then return false end
    local checked,active=call("INTERIOR::IS_INTERIOR_ENTITY_SET_ACTIVE","i32,u32->b",id,vise.joaat("set_default"))
    return checked and active==true and not on_mission() and not screen_busy()
end

function Brian.allowed(me: string,site: string): boolean
    if on_mission() or screen_busy() or is_dead(me) or site~=Brian.site(Brian.hour) then return false end
    local here=pos_of(me)
    return here~=nil and Brian.range(here,Brian.spot(site))<=Brian.spawn
end

function Brian.walk(l: Live,at: Pos,here: Pos,now: number)
    local ped=l.ped
    if not ped or l.hqCheck then return end
    local site=Brian.location(l)
    local spot=Brian.spot(site)
    local dock=site=="marina"
    local drift=Brian.range(at,spot)
    local unsafe=drift>(if dock then 14 else 6) or math.abs(at.z-spot[3]-1)>0.85
    if activities.tick(l,ped,at,here,Brian.hour*60,now,unsafe) then return end
    if l.hqUntil then
        if l.hqLast and distance(l.hqLast,at)>0.08 then
            l.hqTravel=(l.hqTravel or 0)+distance(l.hqLast,at)
            l.hqLast=at
        end
        if unsafe or now>=l.hqUntil or (now>=l.hqUntil-5 and (l.hqTravel or 0)<0.4) then
            log(string.format("Brian %s offset %.1f m",site,drift))
            stop_walk(l,now,1)
        end
        return
    end
    if now<(l.hqResume or 0) then return end
    if unsafe then
        if not on_screen(ped) then despawn(l) l.hqRetry=now_s()+2 end
        return
    end
    -- Alternate the open side of the dock and the marked starting point.
    local outbound=dock and (l.step or 0)%6==1 and drift<6
    local ok=false
    if dock then
        local second=(l.step or 0)%12==7
        local x=spot[1]+(if not outbound then 0 elseif second then 5 else 8)
        local y=spot[2]+(if not outbound then 0 elseif second then -8 else 5)
        ok=activities.walkTo(ped,x,y,spot[3])
    elseif drift>2.5 then
        ok=activities.walkTo(ped,spot[1],spot[2],spot[3])
    end
    if not ok then
        ok=NpcDirector.set_ambient_wander(ped,{
            x=spot[1],y=spot[2],z=spot[3],radius=4,
            min_length=2.2,time_between_walks=2,keep_blocking=true,
        })
    end
    if ok then
        l.hqStart,l.hqLast,l.hqTravel,l.hqUntil=at,at,0,now+12
    else
        l.hqResume=now+2
    end
end

local function spawn_home(l: Live,spot: {number},site: string?)
    l.hqPending=true
    director:spawn_async({
        model=l.m.model, x=spot[1], y=spot[2], z=spot[3], heading=spot[4],
        snap_ground=false, mission_entity=true, block_non_temp_events=true,
        behavior="none", tag=l.m.id, timeout_ms=10000, search_radius=3,
    }, function(ped: string?,err: string?)
        l.hqPending=false
        if not ped then
            log("HQ "..l.m.id.." unavailable: "..tostring(err))
            l.hqRetry=now_s()+45
            return
        end
        local me=player_ped()
        local allowed=me and (if site then Brian.allowed(me,site)
            elseif l.m.id=="pete" then near_pete(me,pos_of(me),false)
            elseif l.m.id=="drequan" then at_dre(me,pos_of(me))
            elseif l.m.id=="vicki" then in_delights(me,pos_of(me)) else in_hq(me))
        if l.phase~="home" or l.ped~=nil or not allowed then
            director:delete(ped)
            return
        end
        l.ped=ped
        l.job,l.peer,l.step,l.jobCheck,l.greeted,l.hqStart=nil,nil,nil,nil,nil,nil
        l.worldSite=site
        l.hqCheck=now_s()+2
        ViseHelpers.set_ped_relationship_group_hash(ped,COMPANION_GROUP)
        local list=l.m.outfits
        local pick=outfit_index(l)
        if pick>1 and list then dress(l,list[pick].hash) end
        l.hqSlot,l.hqUntil=nil,nil
        l.hqResume,l.hqLast,l.hqTravel=nil,nil,0
        log("HQ placed "..l.m.id..(if site then " at "..site else ""))
        refresh_page()
    end)
end

-- Only nearby residents with dialogue on the player's floor participate. One shared timer per room.
local Chatter={
    lines={
        raul={
            {"Who moved my chair?","You did. You said it squeaked."},
            {"Everybody got the new time?","Depends. Which new time?"},
            {"Someone get the lights when we leave.","You said that last time. We were still in here."},
            {"Ten minutes. Then we go over it again.","I could draw that map in my sleep."},
        },
        nicole={
            {"Can we get a little quiet? I'm counting.","I'll tell the fan."},
            {"Anybody seen my little blue case?","Under the map. Left side."},
            {"I put my name on that coffee.","Yeah. In very small letters."},
            {"This table's got a wobble.","Fold up one of Raul's old maps."},
        },
        andrea={
            {"Radio check. Anybody hear me?","You're standing right next to me."},
            {"Who's breathing into their mic?","Hang on. That might be the fan."},
            {"I found three earpieces in the wash.","Do they still work?"},
            {"I'm getting a cab company on channel six.","Ask how long to the airport."},
        },
        karim={
            {"Don't unplug the black cable.","They're all black, Karim."},
            {"That buzzing stopped. Hear that?","I was just getting used to it."},
            {"Who changed the Wi-Fi password?","You did. Tuesday."},
            {"We need another outlet.","We need another building."},
        },
    } :: {[string]: {{string}}},
    captions=UI.subtitles({bottom=105,max_width=920}),
    deadline=0, last="", used={} :: {[string]:number},
}
type Exchange={speaker:Live, listener:Live?, line:{string}, cue:number, due:number, stage:string}
local pending: Exchange?=nil

function Chatter.voice(l:Live,cue:number):boolean
    -- Build 1.0.2.1 speech request, hash-only, default voice, standard priority.
    -- Contexts and standard parameter from the installed Menyoo speech table.
    local request=buffer.create(96)
    buffer.writeu32(request,16,cue)
    buffer.writeu32(request,28,0x3CA9FB81)
    local ok,accepted=call("AUDIO::PLAY_PED_AMBIENT_SPEECH_NATIVE","h,sbuf->b",l.ped,request)
    return ok and accepted==true
end

function Chatter.present(l:Live,here:Pos):boolean
    local p=l.ped
    if not Chatter.lines[l.m.id] or l.phase~="home" or l.hqCheck or not p or not exists(p) or is_dead(p) then return false end
    local at=pos_of(p)
    return at~=nil and math.abs(here.z-at.z)<1.4 and distance(here,at)<9
end

function Chatter.tick(here:Pos?,now:number)
    local e=pending
    if not here then
        if e then Chatter.captions:clear() pending=nil end
        Chatter.deadline=math.max(Chatter.deadline,now+5)
        return
    end
    if not e and now<Chatter.deadline then return end
    if e and (not Chatter.present(e.speaker,here) or (e.listener and not Chatter.present(e.listener,here))) then
        Chatter.captions:clear()
        pending=nil
        return
    end
    if e and now<e.due then return end
    local _,busy=call("AUDIO::_IS_ANY_SCRIPTED_CONVERSATION_PLAYING","b->b",true)
    if busy then
        Chatter.captions:clear()
        pending=nil
        Chatter.deadline=math.max(Chatter.deadline,now+6)
        return
    end
    if e and e.stage=="check" then
        local _,playing=call("AUDIO::IS_ANY_SPEECH_PLAYING","h->b",e.speaker.ped)
        if playing then
            log("HQ voice playing "..e.speaker.m.id)
            if e.listener and (e.cue==0x9C023ECA or e.cue==0x9123729A) and math.random()<0.65 then
                e.stage="waitVoice"
                e.due=now+1.7
            else
                pending=nil
            end
            return
        end
        e.stage="caption"
    end
    if e and e.stage=="checkReply" and e.listener then
        local _,playing=call("AUDIO::IS_ANY_SPEECH_PLAYING","h->b",e.listener.ped)
        if playing then log("HQ voice reply "..e.listener.m.id) end
        pending=nil
        return
    end
    if e and e.stage=="done" then pending=nil return end
    local list:{Live}={}
    for _,l in crew do
        if Chatter.present(l,here) then
            local _,talking=call("AUDIO::IS_ANY_SPEECH_PLAYING","h->b",l.ped)
            if talking then
                pending=nil
                Chatter.deadline=math.max(Chatter.deadline,now+8)
                return
            end
            table.insert(list,l)
        end
    end
    if e and e.stage=="waitVoice" and e.listener then
        if Chatter.voice(e.listener,if e.cue==0x9C023ECA then 0x9123729A else 0x9C023ECA) then
            e.stage="checkReply"
            e.due=now+0.45
            Chatter.last=e.listener.m.id
        else
            pending=nil
        end
        return
    end
    if not e then
        Chatter.deadline=math.max(Chatter.deadline,now+6)
        if #list==0 or (#list>1 and math.random()>0.70) then return end
        local index=math.random(#list)
        if #list>1 and list[index].m.id==Chatter.last then index=index%#list+1 end
        local speaker=table.remove(list,index)
        local listener=if #list>0 then list[math.random(#list)] else nil
        local id=speaker.m.id
        local pool=Chatter.lines[id]
        local n=math.random(#pool)
        if n==Chatter.used[id] then n=n%#pool+1 end
        Chatter.used[id],Chatter.last=n,id
        Chatter.deadline=now+math.random(19,33)
        local cues={0x9C023ECA,0x9123729A,0x697B520F,0x8A9AE125}
        local cue=if speaker.job=="greet" then cues[2] else cues[n]
        e={speaker=speaker,listener=listener,line=pool[n],cue=cue,due=now+0.45,stage="caption"}
        pending=e
        if Chatter.voice(speaker,cue) then e.stage="check" return end
    end
    if e.stage=="caption" then
        Chatter.captions:say(e.speaker.m.name,e.line[1],3.4)
        log("HQ dialogue "..e.speaker.m.id.." #"..tostring(Chatter.used[e.speaker.m.id]))
        e.stage=if e.listener then "reply" else "done"
        e.due=now+3.8
    elseif e.stage=="reply" and e.listener then
        Chatter.captions:say(e.listener.m.name,e.line[2],3.4)
        log("HQ reply "..e.listener.m.id)
        e.stage="done"
        e.due=now+3.8
    end
end



local function tick_hq(dt: number)
    talk.wait=math.max(0,talk.wait-dt)
    local pressed=talk.id~=nil and Prompt.pressed(talk.id)
    if talk.id and (app.open or UI.is_open(page) or phone_out()) then
        remove_talk()
        pressed=false
    end
    hqDelay-=dt
    hqNext-=dt
    if not pressed and hqDelay>0 then return end
    hqDelay=if talk.id then 0.12 else 0.28
    local me=player_ped()
    local world=if me and not on_mission() and not screen_busy() and not is_dead(me) then pos_of(me) else nil
    local indoors=if me and world then in_hq(me) else false
    local delights=if me and world and not indoors then in_delights(me,world) else false
    local closest: Live?=nil
    local best=1.95
    local minute=nil
    if world then
        local ok,h=call("CLOCK::GET_CLOCK_HOURS","->i32")
        local got,m=call("CLOCK::GET_CLOCK_MINUTES","->i32")
        if ok and got and type(h)=="number" and type(m)=="number" then minute=h*60+m Brian.hour=h end
    end
    local now=now_s()
    for _,l in crew do
        if l.phase~="home" then continue end
        local isBrian=l.m.id=="brian"
        local present=if l.m.id=="vicki" then delights
            elseif l.m.id=="drequan" then me and at_dre(me,world)
            elseif l.m.id=="pete" then me and near_pete(me,world,l.ped~=nil)
            else indoors or isBrian
        local here=if present then world else nil
        if not here then
            if l.ped then despawn(l) end
            continue
        end
        local site=if isBrian then Brian.site(Brian.hour) else nil
        local spot=if site then Brian.spot(site) else hqSpots[l.m.id]
        if not spot then continue end
        local ped=l.ped
        if site then
            if ped and exists(ped) then
                local old=Brian.spot(Brian.location(l))
                if is_dead(ped) then to_hospital(l) continue end
                if Brian.range(here,old)>Brian.unload or
                    (site~=l.worldSite and Brian.range(here,old)>3 and not on_screen(ped)) then
                    despawn(l)
                    continue
                end
            else
                if not minute or Brian.range(here,spot)>Brian.spawn then continue end
                if site=="marina" and Brian.range(here,spot)<1.1 then spot=Brian.alternate end
            end
        end
        if ped and exists(ped) then
            if is_dead(ped) then to_hospital(l) continue end
            local at=pos_of(ped)
            if at then
                if l.hqCheck and now>=l.hqCheck then
                    log(string.format("HQ %s settled %.2f %.2f %.2f",l.m.id,at.x,at.y,at.z))
                    l.hqCheck=nil
                end
                local d=distance(here,at)
                local score=d-(if talk.owner==l then 0.22 else 0)
                if score<best and math.abs(here.z-at.z)<1.15 then best=score closest=l end
                if isBrian then Brian.walk(l,at,here,vise.perf.now_ms()/1000)
                elseif minute then routine(l,at,minute,vise.perf.now_ms()/1000,here) end
            end
        else
            l.ped=nil
            if not l.hqPending and hqNext<=0 and now>=(l.hqRetry or 0)
                and distance(here,{x=spot[1],y=spot[2],z=spot[3]+1})>0.85 then
                hqNext=0.65
                spawn_home(l,spot,site)
            end
        end
    end
    local quiet=talk.wait>0 or app.open or UI.is_open(page) or phone_out()
    Chatter.tick(if indoors and not quiet and not pressed then world else nil,vise.perf.now_ms()/1000)
    if quiet then closest=nil end
    if pressed then
        local selected=talk.owner
        remove_talk()
        if selected and selected==closest then take_resident(selected) end
        return
    end
    if talk.id and (talk.owner~=closest or not Prompt.exists(talk.id)) then remove_talk() end
    if not talk.id and closest and closest.ped then
        local id,why=Prompt.on(closest.ped,"TALK",0,0,0)
        if id then
            talk.id,talk.owner=id,closest
            log("HQ TALK "..closest.m.id..(if why then " "..why else ""))
        else
            log("Talk prompt unavailable: "..tostring(why))
            talk.wait=3
        end
    end
end

local repaired = false

vise.on_tick(function(dt: number)
    local work_t0 = vise.perf.now_ms()
    -- Once per load, with nobody from the crew around: clear a walk-and-talk
    -- target an earlier version could leave on you.
    if not repaired then
        repaired = true
        local anyone = false
        for _, l in crew do
            if l.ped ~= nil then anyone = true end
        end
        if not anyone then
            clear_talk_target("tidying up on load")
        end
    end
    UI.tick(dt)
    GameUI.update()
    local dir_t0 = vise.perf.now_ms()
    director:tick(dt)
    last_dir_ms = vise.perf.now_ms() - dir_t0
    try_tile()
    tick_app(dt)
    tick_hq(dt)
    for _, l in crew do
        tick_member(l, dt)
        tick_outfit(l, dt)
    end
    lockon_test(dt)
    last_work_ms = vise.perf.now_ms() - work_t0
    watch_frames(dt)
    -- Live statuses while the page is up (riding along, hospital minutes).
    refresh_s -= dt
    if refresh_s <= 0 then
        refresh_s = 1.0
        refresh_page()
    end
end)

log(string.format("loaded: %d in the crew", #crew))
