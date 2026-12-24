--!strict
-- Living Leonida: the crew (main script).
--
-- A "Crew" tile on the phone opens Crew on the phone's own screen. It lists your
-- crew with where each one is. Pick someone to call them over or send them home.
--
-- When called, they make their own way to you: they show up out of sight a short
-- walk away and come to you. If you're driving, they wait until you stop, then
-- come and get in. While with you they're in your group, the game's own
-- companion system: they follow you, ride along, and fight whoever you fight.
-- They're tough (twice a normal person's health, healing between fights), but
-- they can go down. Calling someone costs a fee that drops as your relationship
-- with them grows.
--
-- They leave on their own when a mission starts, when you leave them far behind,
-- or when they go down (hospital for HOSPITAL_MINUTES, and the relationship takes
-- a hit). Sent home, they walk off and are gone once out of sight.
--
-- Files (scripts/lib), loaded in this order:
--   leonida_core       shared helpers, types, saved data, the crew list, the objective line
--   leonida_roster     who's in the crew: models, bios, faces, outfits
--   leonida_bonds      relationship levels, fees, paying from the bank
--   leonida_abilities  each member's ability (Karim, Andrea, Raul...)
--   leonida_places     where residents live and what they do there (routines, spots)
--   leonida_chatter    residents talking to each other
--   leonida_secure     the encrypted line (Niko's messages and offers)
--   leonida_story      story beats: lore texts on the secure line by chapter (Raul's return)
--   leonida_texts      text conversations with the crew, written in leonida_chats
--   leonida_pickup     someone waiting to be picked up (spots: leonida_spots)
--   leonida_cover      backup when you draw on someone: crew cover the people around; robbery roles
--   leonida_reply      followers answering when you lock on and talk to them
--   leonida_give       handing a follower the drink in your hand, or a bag (and taking one back)
--   leonida_dance      followers dancing when you do
--   leonida_jobs       Niko's contracts
--   leonida_app        the Crew app on the phone, notification cards, the fallback page
--   leonida_devtools   temporary test tools (left out of releases)
-- This file: calling, arriving, following, riding, fighting, hospital, the main tick.
--
-- Shared between files: `L` (leonida_core). Something another file defines is
-- reached as L.name (for example L.despawn(l)), so the load order never matters.
--
-- Event bus:
--   Sends: "crew.arrived" { id }, "crew.left" { id, why }

local L = require("leonida_core")

require("leonida_roster")
require("leonida_bonds")
require("leonida_abilities")
require("leonida_places")
require("leonida_chatter")
require("leonida_who")
require("leonida_secure")
require("leonida_story")
require("leonida_texts")
require("leonida_pickup")
require("leonida_cover")
require("leonida_reply")
require("leonida_give")
require("leonida_dance")
require("leonida_jobs")
require("leonida_app")
-- Test tools: not in releases.
local has_dev, Dev = pcall(require, "leonida_devtools")
if not has_dev then
    Dev = nil
end

local GameUI = require("game_ui")
local NpcDirector = require("npc_director")
local UI = require("ui_kit")
local VehicleHelpers = require("vehicle_helpers")
local ViseHelpers = require("vise_helpers")

local COMPANION_GROUP, NO_ENTITY_HANDLE, Notice, call = L.COMPANION_GROUP, L.NO_ENTITY_HANDLE, L.Notice, L.call
local crew, director, distance, exists = L.crew, L.director, L.distance, L.exists
local heading_of, is_dead, load_saved, log = L.heading_of, L.is_dead, L.load_saved, L.log
local now_s, on_mission, on_screen, player_ped = L.now_s, L.on_mission, L.on_screen, L.player_ped
local pos_of, refresh_page, screen_busy, store = L.pos_of, L.refresh_page, L.screen_busy, L.store
local Ability, CREW, Jobs, Secure = L.Ability, L.CREW, L.Jobs, L.Secure
local app, scr, talk = L.app, L.scr, L.talk

type Live = L.Live
type Phase = L.Phase
type Pos = L.Pos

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

local join_group: (ped: string, me: string) -> string
local start_follow: (ped: string, me: string) -> ()
local make_blip: (l: any, ped: string) -> (number?, boolean)
local leave_buddy: (ped: string, me: string?) -> ()
local clear_talk_target: (why: string) -> ()
local watch_frames: (dt: number) -> ()
local mark: (name: string) -> ()
local start_partner_follow: (ped: string, me: string) -> boolean
-- (dress: shared, set later as L.dress)
for _, m in CREW do
    if m.hidden then continue end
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
-- Everywhere the crew is listed, it's by name.
table.sort(crew, function(a: any, b: any)
    return string.lower(a.m.name) < string.lower(b.m.name)
end)

local function set_phase(l: Live, phase: Phase)
    if l.phase ~= phase then
        l.phase = phase
        refresh_page()
    end
end
L.set_phase = set_phase

local function remove_blip(l: Live)
    if l.blip ~= nil then
        GameUI.remove_blip(l.blip)
        l.blip = nil
    end
end

-- Takes them out of the world for good (only ever out of sight).
local function despawn(l: Live)
    if talk.owner == l then L.remove_talk() end
    remove_blip(l)
    if l.ped ~= nil then
        director:delete(l.ped)
        l.ped = nil
    end
end
L.despawn = despawn

-- Leaves the group and walks off; `despawn` follows once out of sight.
local function send_off(l: Live, why: string)
    L.Cover.settle(l)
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
    log(l.m.id .. " leaving: " .. why .. (if l.low_hp then string.format("; lowest health this outing %d", l.low_hp) else ""))
    l.low_hp = nil
end
L.send_off = send_off

-- Tough but mortal. A ped's health here is 0 to 100; ours get Tough.HP, twice
-- times that, and headshots don't kill them outright (PCF_NoCriticalHits). Your
-- own shots and crashes don't hurt them, and they heal up between fights. If
-- they still go down, it's hospital and the relationship takes a hit.
-- (_SET_TOTAL_PED_DAMAGE_MODIFIER didn't hold once they joined you, 2026-12-18.)
local Tough = L.fill(L.Tough, {
    HP = 200,
    HEAL_AFTER_S = 20, HEAL_PER_S = 0.02, -- unhurt this long, then 2% of their health a second
})
function Tough.max_health(ped: string): number?
    local ok, max = call("ENTITY::GET_ENTITY_MAX_HEALTH", "h->i32", ped)
    return if ok and type(max) == "number" then max else nil
end

function Tough.apply(ped: string, who: string)
    call("ENTITY::SET_ENTITY_INVINCIBLE", "h,b->", ped, false)
    ViseHelpers.set_no_critical_hits(ped, true)
    local before = Tough.max_health(ped)
    call("ENTITY::SET_ENTITY_MAX_HEALTH", "h,i32->", ped, Tough.HP)
    if (Tough.max_health(ped) or 0) < Tough.HP then
        call("PED::SET_PED_MAX_HEALTH", "h,i32->", ped, Tough.HP)
    end
    local after = Tough.max_health(ped)
    ViseHelpers.set_entity_health(ped, after or Tough.HP)
    local me = player_ped()
    if me ~= nil then
        local ok, group = call("PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", me)
        if ok and type(group) == "number" then
            call("ENTITY::SET_ENTITY_CAN_BE_DAMAGED_BY_RELATIONSHIP_GROUP", "h,b,u32->", ped, false, group)
        end
    end
    log(string.format("%s toughened: max health %s -> %s", who, tostring(before), tostring(after)))
end

function Tough.heal(l: Live, ped: string, dt: number)
    l.heal_s = (l.heal_s or 0) - dt
    if l.heal_s > 0 then return end
    local step = 0.5 - l.heal_s
    l.heal_s = 0.5
    local max = Tough.max_health(ped)
    if max ~= nil and max > 0 and max < Tough.HP and now_s() - (l.tough_at or 0) >= 10 then
        l.tough_at = now_s()
        Tough.apply(ped, l.m.id) -- something put them back to normal health
        l.hp_seen = nil
        return
    end
    local ok, hp = call("ENTITY::GET_ENTITY_HEALTH", "h->i32", ped)
    if not ok or type(hp) ~= "number" or max == nil or max <= 0 then return end
    local now = now_s()
    if l.hp_seen ~= nil and hp < l.hp_seen then
        l.hurt_at, l.heal_acc = now, 0
        log(string.format("%s hurt: %d / %d", l.m.id, hp, max))
    end
    l.hp_seen = hp
    if hp < (l.low_hp or math.huge) then l.low_hp = hp end
    if hp >= max or now - (l.hurt_at or 0) < Tough.HEAL_AFTER_S then return end
    l.heal_acc = (l.heal_acc or 0) + max * Tough.HEAL_PER_S * step
    local add = math.floor(l.heal_acc :: number)
    if add < 1 then return end
    l.heal_acc = (l.heal_acc :: number) - add
    hp = math.min(max, hp + add)
    ViseHelpers.set_entity_health(ped, hp)
    l.hp_seen = hp
end

local function to_hospital(l: Live)
    if talk.owner == l then L.remove_talk() end
    if l.phase == "with_you" or l.phase == "coming" then
        L.add_bond(l, L.BOND_DOWN, "went down")
        L.Texts.happened(l.m.id, "hurt")
        Notice.show(string.format("%s is down and out of action for %d minutes.", l.m.name, HOSPITAL_MINUTES), 5)
    end
    l.paid = nil
    l.take, l.take_ped = nil, nil -- their bag is where they fell
    l.hp_seen, l.hurt_at, l.heal_acc = nil, nil, nil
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
    l.low_hp = nil
end
L.to_hospital = to_hospital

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

-- Puts the pairing back after a talk (leonida_reply), and their place in your
-- group if the pause cost them it. True once they're paired with you again.
L.pair_again = function(ped: string, me: string): boolean
    if not join_buddy(ped, me) then
        return false
    end
    local group = ViseHelpers.get_ped_group_index(me)
    if group ~= nil and not is_member(ped, group) then
        ViseHelpers.set_ped_as_group_member(ped, group)
        ViseHelpers.set_ped_never_leaves_group(ped, true)
        log("back in your group after a talk: " .. tostring(is_member(ped, group)))
    end
    return true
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
    l.weapons = { main = main.name, side = side.name, main_hash = main.hash }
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
L.outfit_index = outfit_index

-- Joining you: your group, the game's companion relationship group, kit, blip.
local function join(l: Live, ped: string)
    local t0 = vise.perf.now_ms()
    local me = player_ped()
    l.ped = ped
    -- Always the picked outfit, the first one included: a model's own default
    -- look can be anything (Cal's is his underwear).
    local pick = outfit_index(l)
    if l.m.outfits ~= nil and l.m.outfits[pick] ~= nil then
        L.dress(l, l.m.outfits[pick].hash)
    end
    ViseHelpers.set_ped_relationship_group_hash(ped, COMPANION_GROUP)
    ViseHelpers.set_ped_config_flag(ped, ViseHelpers.PedConfigFlag.KeepRelationshipGroupAfterCleanUp, true)
    ViseHelpers.set_ped_config_flag(ped, ViseHelpers.PedConfigFlag.DisableExitThroughWindscreen, true)
    ViseHelpers.set_ped_config_flag(ped, ViseHelpers.PedConfigFlag.DrownsInWater, false)
    -- No friendly fire: you can't lock on to them, and running into them
    -- doesn't knock them down. (Toughened at the end, after joining you.)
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
    Tough.apply(ped, l.m.id)
    l.hp_seen, l.hurt_at, l.heal_acc = nil, nil, nil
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
            local behind = heading + math.rad(180 + deg)
            local x = at.x - math.sin(behind) * dist
            local y = at.y + math.cos(behind) * dist
            local ok_h, gz = call("PATH::GET_APPROX_HEIGHT_FOR_POINT", "f32,f32->f32", x, y)
            local z = if ok_h and type(gz) == "number" and gz > -100 and gz < 2000 then gz else at.z
            if math.abs(z - at.z) < 12 then
                local ok_r, road = call("PATH::IS_POINT_ON_ROAD", "v3->b", x, y, z)
                local p = { x = x, y = y, z = z + 0.5 }
                if ok_r and road == true then
                    return p, heading
                end
                fallback = fallback or p
            end
        end
    end
    return fallback, heading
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
            -- A VISE that can't make people (0.8.0's VISE::_CREATE_PED returns 0 for
            -- everything) would leave them "on the way" for ever: give up after a few
            -- tries, hand the fee back and say so.
            l.place_fails = (l.place_fails or 0) + 1
            if l.place_fails >= 4 then
                log(string.format("%s couldn't be placed %d times (%s); call called off. If VISE::_CREATE_PED "
                    .. "is what refuses, this VISE version can't spawn people (0.8.0 can't; 0.6.2 can)",
                    l.m.id, l.place_fails, tostring(err)))
                l.place_fails = nil
                L.refund_fee(l)
                set_phase(l, "home")
                refresh_page()
                Notice.show(l.m.name .. " can't make it right now.", 4)
                return
            end
            log(l.m.id .. " couldn't be placed: " .. tostring(err) .. "; trying again")
            set_phase(l, "called")
            l.wait_s = 3.0
            return
        end
        l.place_fails = nil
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
    spend = "crew_assets/spend.wav", -- money leaves the bank (a fee, an unlock, an ability)
    earn = "crew_assets/earn.wav", -- money comes in (Raul's cut)
    secure = "crew_assets/secure.wav", -- a secure message lands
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
L.play_sound = play_sound

-- Home NPCs belong to the same director as phone companions. Transfer the
-- existing handle on recruitment so the phone and room cannot create twins.
local function take_resident(l: Live): boolean
    local ped = l.ped
    if l.phase ~= "home" or ped == nil or not exists(ped) or is_dead(ped) then return false end
    call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", ped, false)
    call("TASK::CLEAR_PED_TASKS", "h,b->", ped, true)
    if talk.owner == l then L.remove_talk() end
    talk.wait=1.1
    l.hqCheck,l.hqSlot,l.hqUntil=nil,nil,nil
    l.job,l.peer,l.step,l.jobCheck,l.greeted,l.hqStart=nil,nil,nil,nil,nil,nil
    join(l, ped)
    log("HQ recruited " .. l.m.id)
    return true
end
L.take_resident = take_resident

local function call_over(l: Live)
    if l.phase == "waiting" then
        L.Pickup.called(l)
    end
    if l.phase ~= "home" then
        return
    end
    if not L.pay_fee(l) then
        play_sound("back")
        return
    end
    play_sound("call")
    if l.paid ~= nil and l.paid > 0 then
        -- The fee's sound just after the call's, so the two don't run together.
        pcall(vise.timer.after, 450, function() play_sound("spend") end)
    end
    l.saved.calls += 1
    L.add_bond(l, L.BOND_CALL, "call") -- saves the call count too
    -- A distant resident cannot reliably walk across town to the caller.
    if L.away_from_hq(l) and l.ped and exists(l.ped) then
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
L.call_over = call_over

-- Riding along. The walk-with-you task keeps them on foot, so the game's own
-- "climb in after the leader" never happens: when you get into a car they're
-- sent to a free passenger seat, and when you get out they follow you out.
local ENTER_TIMEOUT_MS = 20000
local ENTER_RUN = 2.0
local ENTER_RESUME_IF_INTERRUPTED = 1

-- Passenger seats per car: 0 is the front passenger, then the back, then any
-- extra ones (a pickup's bed). -1 is the driver. Turret seats are left out.
local car_seats: { [string]: { seats: { number }, warp: { [number]: boolean } } } = {}
local function passenger_seats(veh: string): { number }
    local known = car_seats[veh]
    if known ~= nil then
        return known.seats
    end
    local ok, n = call("VEHICLE::GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS", "h->i32", veh)
    n = if ok and type(n) == "number" and n > 0 then math.min(n, 15) else 3
    local seats, warp, notes = {}, {}, {}
    for seat = 0, n - 1 do
        local okt, turret = call("VEHICLE::IS_TURRET_SEAT", "h,i32->b", veh, seat)
        if not (okt and turret == true) then
            table.insert(seats, seat)
            local okw, only = call("VEHICLE::IS_SEAT_WARP_ONLY", "h,i32->b", veh, seat)
            warp[seat] = okw and only == true
            if warp[seat] then
                table.insert(notes, tostring(seat))
            end
        end
    end
    car_seats[veh] = { seats = seats, warp = warp }
    log(string.format("car: %d passenger seats (%s)%s", #seats, table.concat(seats, ", "),
        if #notes > 0 then "; warp-only " .. table.concat(notes, ", ") else ""))
    return seats
end

-- Sends them to their seat: walking round to the door, or, for a seat with no
-- way in on foot (warp-only, like some truck beds), over to the car first and
-- then straight in once they're beside it (asked again every few seconds).
local function board(ped: string, veh: string, seat: number)
    local known = car_seats[veh]
    if known ~= nil and known.warp[seat] then
        local at, car = pos_of(ped), pos_of(veh)
        if at ~= nil and car ~= nil and distance(at, car) > 4 then
            call("TASK::TASK_GO_TO_COORD_ANY_MEANS", "h,v3,f32,h,b,u32,f32->",
                ped, car.x, car.y, car.z, ENTER_RUN, NO_ENTITY, false, 0, 0.0)
            return
        end
        call("TASK::TASK_WARP_PED_INTO_VEHICLE", "h,h,i32->", ped, veh, seat)
        return
    end
    call("TASK::TASK_ENTER_VEHICLE", "h,h,i32,i32,f32,i32->", ped, veh, ENTER_TIMEOUT_MS, seat,
        ENTER_RUN, ENTER_RESUME_IF_INTERRUPTED)
end

local function same_entity(a: string?, b: string?): boolean
    return a ~= nil and b ~= nil and a == b
end

-- Each rider gets a seat of their own in this car and keeps it: picking "the
-- first free seat" each time sent two of them to the same one, and the loser was
-- re-sent elsewhere, climbing out and shuffling round until everyone settled.
local function free_passenger_seat(l: Live, veh: string, me: string): number?
    local ok_t, my_seat = call("PED::GET_SEAT_PED_IS_TRYING_TO_ENTER", "h->i32", me)
    local function taken(seat: number): boolean
        if ok_t and my_seat == seat then
            return true
        end
        for _, other in crew do
            if other ~= l and other.seat == seat and same_entity(other.seat_veh, veh)
                and other.phase == "with_you" and other.ped ~= nil and exists(other.ped) then
                return true -- someone else's, even while they're still walking to it
            end
        end
        local ok, free = call("VEHICLE::IS_VEHICLE_SEAT_FREE", "h,i32->b", veh, seat)
        return not (ok and free == true)
    end
    if l.seat ~= nil and same_entity(l.seat_veh, veh) and not taken(l.seat) then
        return l.seat
    end
    for _, seat in passenger_seats(veh) do
        if not taken(seat) then
            return seat
        end
    end
    return nil
end

-- In a fight the game's combat puts them in your car itself, in a seat it picks. Sending
-- them to another one then cancels the climb: they get in, get out, and round again. So
-- the seat they're already making for becomes theirs. True: leave them to it.
local CLIMB_S = 20
local function making_for_a_seat(l: Live, ped: string, veh: string): boolean
    local function heading(who: string): number?
        local ok, seat = call("PED::GET_SEAT_PED_IS_TRYING_TO_ENTER", "h->i32", who)
        return if ok and type(seat) == "number" and seat >= 0 then seat else nil -- below 0: none, or the driver's
    end
    local seat = heading(ped)
    if seat == nil or table.find(passenger_seats(veh), seat) == nil then
        l.climbing_s = nil
        return false
    end
    if l.seat == seat and same_entity(l.seat_veh, veh) then
        return true
    end
    local okv, which = call("PED::GET_VEHICLE_PED_IS_ENTERING", "h,b->h", ped, false)
    if okv and type(which) == "string" and exists(which) and not same_entity(which, veh) then
        return false -- some other car
    end
    l.climbing_s = (l.climbing_s or 0) + 0.5
    if (l.climbing_s :: number) > CLIMB_S then
        return false -- stuck: sent again the usual way
    end
    for _, other in crew do
        if other ~= l and other.seat == seat and same_entity(other.seat_veh, veh) and other.ped ~= nil then
            if other.seated then
                return false -- taken: they need a free one
            end
            if heading(other.ped) == seat then
                return true -- both want it: the game sorts that out, better than being pulled back
            end
            other.seat, other.seat_veh = nil, nil -- hasn't started for it: gets another
        end
    end
    log(string.format("%s climbing into seat %d (the game's pick): theirs", l.m.id, seat))
    l.seat, l.seat_veh, l.climbing_s = seat, veh, nil
    return true
end

-- Which passenger seat of `veh` this ped sits in (nil: none of them).
local function seat_of(veh: string, ped: string): number?
    for _, seat in passenger_seats(veh) do
        local ok, who = call("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32,b->h", veh, seat, false)
        if ok and same_entity(who, ped) then
            return seat
        end
    end
    return nil
end

-- While seated, a fight mustn't take them out of your car: the game's combat
-- setting for leaving vehicles is turned off, and back on when they get out
-- with you. GTA V numbers it 3; this game renumbered some ped settings, so the
-- log shows whether it took (read back before and after).
local LEAVE_VEHICLES = 3
local function stay_in_fights(l: Live, ped: string, stay: boolean)
    if (l.stays_in == true) == stay then
        return
    end
    local _, before = call("PED::_GET_PED_COMBAT_ATTRIBUTE", "h,i32->b", ped, LEAVE_VEHICLES)
    call("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", ped, LEAVE_VEHICLES, not stay)
    local _, after = call("PED::_GET_PED_COMBAT_ATTRIBUTE", "h,i32->b", ped, LEAVE_VEHICLES)
    l.stays_in = stay
    log(string.format("%s leave-vehicle combat setting %d: %s -> %s", l.m.id, LEAVE_VEHICLES,
        tostring(before), tostring(after)))
end

-- In a boat, or standing on one.
local function on_boat(ped: string): boolean
    local ok, yes = call("PED::IS_PED_IN_ANY_BOAT", "h->b", ped)
    return ok and yes == true
end

-- Boats: nobody can walk over water, and some have no way in on foot at all. They get
-- this long to climb in themselves (from a dock, say), then they're put in their seat.
local BOAT_WALK_S, BOAT_NO_WAY_S, BOAT_CLIMB_S = 6, 1.5, 14

-- True once they've been put in.
local function into_boat(l: Live, ped: string, me: string, boat: string): boolean
    l.boat_s = (l.boat_s or 0) + 0.5
    local seat = free_passenger_seat(l, boat, me)
    if seat == nil then
        return false
    end
    local known = car_seats[boat]
    local wait = if known ~= nil and known.warp[seat] then BOAT_NO_WAY_S
        elseif making_for_a_seat(l, ped, boat) then BOAT_CLIMB_S else BOAT_WALK_S
    if (l.boat_s :: number) < wait then
        return false
    end
    l.boat_s, l.enter_retry_s = 0, 3.0
    l.seat, l.seat_veh = seat, boat
    local ok, err = call("TASK::TASK_WARP_PED_INTO_VEHICLE", "h,h,i32->", ped, boat, seat)
    log(string.format("%s put in your boat (seat %d)%s", l.m.id, seat, if ok then "" else " refused: " .. tostring(err)))
    return true
end

-- On deck: they can't find their way onto a boat you're standing on, or off it again. When
-- one of you is on a boat and the other isn't, and they've stopped or it's gone on a while,
-- they're put beside you. Only with you steady on your feet (or at the wheel, going slowly).
local BESIDE = { { 0, -1.2 }, { -1.0, -0.8 }, { 1.0, -0.8 }, { -1.0, -1.8 }, { 1.0, -1.8 }, { 0, -2.4 } }
local function beside_you(l: Live, ped: string, me: string): boolean
    local here, there = on_boat(me), on_boat(ped)
    if here == there then
        l.apart_s, l.still_s = nil, nil
        if not here then
            l.brought = nil
        end
        return false
    end
    local function speed(who: string): number
        local ok, v = call("ENTITY::GET_ENTITY_SPEED", "h->f32", who)
        return if ok and type(v) == "number" then v else math.huge
    end
    l.apart_s = (l.apart_s or 0) + 0.5
    l.still_s = if speed(ped) < 0.5 then (l.still_s or 0) + 0.5 else 0
    if (l.still_s :: number) < 2.5 and (l.apart_s :: number) < 8 then
        return false
    end
    local boat = VehicleHelpers.current_vehicle(me)
    local now = vise.time.clock()
    local tries = l.brought or 0
    if boat == nil and tries >= 3 and now - (l.brought_at or 0) > 60 then
        tries = 0
    end
    if tries >= (if boat ~= nil then 2 else 3) or speed(me) > 2 then
        return false -- keeps ending up in the water, or no time for it
    end
    for _, busy in { "ENTITY::IS_ENTITY_IN_WATER", "PED::IS_PED_CLIMBING", "PED::IS_PED_JUMPING", "PED::IS_PED_FALLING" } do
        local ok, yes = call(busy, "h->b", me)
        if boat == nil and ok and yes == true then
            return false
        end
    end
    local place = 0
    for i, other in crew do
        if other == l then
            place = i
        end
    end
    local at = BESIDE[(place + tries) % #BESIDE + 1]
    local ok, x, y, z = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", me, at[1], at[2],
        if boat ~= nil then 0.4 else 0.05)
    if not ok or type(x) ~= "number" then
        return false
    end
    ViseHelpers.teleport_entity(ped, x, y, z)
    if boat ~= nil then
        call("PED::_SET_PED_GROUND_VEHICLE", "h,h->", ped, boat) -- so they move with it
    end
    l.brought, l.brought_at, l.apart_s, l.still_s = tries + 1, now, nil, nil
    log(string.format("%s couldn't get %s the boat: brought to you", l.m.id, if here then "onto" else "off"))
    return true
end

-- Returns true while a car ride is being handled (so walking isn't given back).
-- Once someone sits down in your car the seat is theirs until you get out or send
-- them home: if the game's group logic pushes them out to fit someone else in,
-- they're put straight back, and whoever has no seat of their own is stopped at
-- the door instead of climbing in (more of you than seats: they stay on foot).
local function ride_with_you(l: Live, ped: string, me: string): boolean
    local mine = VehicleHelpers.current_vehicle(me) -- the car you're in or getting into
    local theirs = VehicleHelpers.current_vehicle(ped)
    if mine ~= nil then
        l.leave_wait_s = nil
        local own = l.seat ~= nil and same_entity(l.seat_veh, mine)
        if same_entity(mine, theirs) then
            local ok_in, sitting = call("PED::IS_PED_SITTING_IN_VEHICLE", "h,h->b", ped, mine)
            if ok_in and sitting == true then
                local s = seat_of(mine, ped)
                if s ~= nil and not (own and l.seat == s) then
                    -- Sat down somewhere else: that seat is theirs now, unless it
                    -- belongs to someone who was sitting in it (then out they go).
                    for _, other in crew do
                        if other ~= l and other.seat == s and same_entity(other.seat_veh, mine) then
                            if other.seated then
                                call("TASK::TASK_LEAVE_VEHICLE", "h,h,i32,h,u64,i32->", ped, mine, 16, NO_ENTITY, 0, 0)
                                log(string.format("%s took %s's seat %d: out again", l.m.id, other.m.id, s))
                                l.seat, l.seat_veh, l.seated = nil, nil, false
                                return true
                            end
                            other.seat, other.seat_veh = nil, nil
                        end
                    end
                    l.seat, l.seat_veh = s, mine
                end
                if not l.seated then
                    l.seated = true
                    log(string.format("%s sitting in your car (seat %s)", l.m.id, tostring(l.seat)))
                end
                stay_in_fights(l, ped, true)
                l.reseat_tries, l.climbing_s, l.boat_s = 0, nil, nil
                return true
            end
            if own and l.seated then
                -- Not sitting, but in the car's hands: climbing out. If you're
                -- sitting in it, that's the game taking them out (a fight): back in.
                local ok_me, me_in = call("PED::IS_PED_SITTING_IN_VEHICLE", "h,h->b", me, mine)
                if ok_me and me_in == true and (l.reseat_tries or 0) < 6 then
                    l.reseat_tries = (l.reseat_tries or 0) + 1
                    call("TASK::TASK_WARP_PED_INTO_VEHICLE", "h,h,i32->", ped, mine, l.seat)
                    log(string.format("%s started getting out of seat %d: kept in", l.m.id, l.seat))
                end
                return true
            end
            if own or making_for_a_seat(l, ped, mine) then
                return true -- on the way in to their own seat
            end
            -- Climbing in without a seat of their own (the game sent them): give
            -- them a free one, or stop them at the door.
            local seat = free_passenger_seat(l, mine, me)
            if seat == nil then
                NpcDirector.clear_tasks(ped, false)
                if not l.held_out then
                    l.held_out = true
                    log(l.m.id .. " stopped at the door: no seat left")
                end
                return true
            end
            l.seat, l.seat_veh = seat, mine
            board(ped, mine, seat)
            l.enter_retry_s = 3.0
            log(string.format("%s getting in with you (seat %d, re-sent)", l.m.id, seat))
            return true
        end
        local ok_me, me_in = call("PED::IS_PED_SITTING_IN_VEHICLE", "h,h->b", me, mine)
        if l.seated and own and ok_me and me_in == true then
            -- Pushed out of their seat while you're still in the car: straight back.
            l.reseat_tries = (l.reseat_tries or 0) + 1
            if theirs == nil and l.reseat_tries <= 4 then
                local ok_f, free = call("VEHICLE::IS_VEHICLE_SEAT_FREE", "h,i32->b", mine, l.seat)
                if ok_f and free == true then
                    call("TASK::TASK_WARP_PED_INTO_VEHICLE", "h,h,i32->", ped, mine, l.seat)
                    log(string.format("%s pushed out of seat %d: back in", l.m.id, l.seat))
                end
                return true
            end
            if l.reseat_tries > 4 then
                l.seated = false -- couldn't get them back: they board the usual way
            end
            return true
        end
        if theirs ~= nil then
            return true -- still getting out of another car; next check
        end
        if not (ok_me and me_in == true and on_boat(me)) then
            l.boat_s = nil
        elseif into_boat(l, ped, me, mine) then
            return true
        end
        if making_for_a_seat(l, ped, mine) then
            return true -- already on the way in
        end
        if (l.enter_retry_s or 0) > 0 then
            return true
        end
        local seat = free_passenger_seat(l, mine, me)
        if seat == nil then
            l.seat, l.seat_veh = nil, nil
            return false -- no room: they stay on foot with you
        end
        l.held_out = nil
        l.seat, l.seat_veh = seat, mine
        board(ped, mine, seat)
        l.enter_retry_s = 3.0
        log(string.format("%s getting in with you (seat %d)", l.m.id, seat))
        return true
    end
    l.seated, l.held_out = false, nil -- you're out: seats are given out afresh next time
    stay_in_fights(l, ped, false)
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
    l.leave_wait_s, l.climbing_s, l.boat_s = nil, nil, nil
    l.seat, l.seat_veh = nil, nil
    return false
end

-- The task ends when a fight or a car ride takes over; once it's over and
-- you're both on foot again, it's given back (checked twice a second).
local function keep_walking_with_you(l: Live, ped: string, me: string, dt: number)
    if not l.partner_follow then
        return
    end
    if l.covering ~= nil and L.Cover ~= nil and L.Cover.target ~= nil then
        return -- holding someone at gunpoint while you aim (leonida_cover)
    end
    if (l.engaged_until or 0) > vise.time.clock() then
        return -- just sent into a fight (leonida_cover): let the game's combat take hold
    end
    if L.Reply.holds(l) then
        return -- you're talking (leonida_reply): the game has them facing you
    end
    if L.Dance.holds(l) then
        return -- dancing with you (leonida_dance)
    end
    l.enter_retry_s = (l.enter_retry_s or 0) - dt
    l.follow_check_s = (l.follow_check_s or 0) - dt
    if l.follow_check_s > 0 then
        return
    end
    l.follow_check_s = 0.5
    if l.phase ~= "with_you" then
        l.seated, l.stays_in = false, nil -- a later ped starts with the game's own setting
    elseif ride_with_you(l, ped, me) then
        return
    elseif beside_you(l, ped, me) then
        if VehicleHelpers.current_vehicle(me) == nil then
            start_partner_follow(ped, me)
        end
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
    if phase == "home" or phase == "spawning" or phase == "waiting" then
        return
    end
    if phase == "with_you" then
        l.paid = nil -- they came: no refund now
        l.bond_s = (l.bond_s or 0) + dt
        if l.bond_s >= L.BOND_TIME_S then
            l.bond_s -= L.BOND_TIME_S
            L.add_bond(l, 1, "time together")
        end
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
            L.refund_fee(l)
            set_phase(l, "home") -- the page says why; their fee goes back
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
    Tough.heal(l, ped, dt)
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
        if (d > 5 and not on_screen(ped) and (L.away_from_hq(l) or distance(their_pos,{x=-339,y=1672,z=4}) < 24))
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

local function restore(reason: string)
    L.remove_talk()
    app.open, app.hold_back = false, false
    L.release_previews()
    -- Give the phone its own screen back now: there is no later tick to settle in.
    if scr.phase == "on" and scr.phone ~= nil and scr.original ~= nil and vise.native.handle_valid(scr.phone) then
        L.set_screen(scr.phone, scr.original)
    end
    L.free_target()
    if UI.is_open(L.page) then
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
    if reason ~= "restore_all" and L.tile_id ~= nil then
        pcall(GameUI.phone.remove, "app", L.tile_id)
        L.tile_id = nil
    end
end

vise.events.on("vise.mods.restore_all", function()
    L.Pickup.cancel("restore all")
    restore("restore_all")
    log("restore_all: crew sent away")
end)

vise.on_unload(function(reason: string)
    if Dev then
        Dev.unload()
    end
    Notice.clear()
    -- VISE keeps a picture until it's let go, even past a reload: an outfit
    -- picture still held here would otherwise take up picture memory for good.
    L.release_previews()
    -- A job in progress ends with the script (its blips and target go too).
    Jobs.finish("off")
    L.Pickup.unload()
    -- Niko's Contacts row goes with the script.
    local phone = type(vise.gameui) == "table" and (vise.gameui :: any).phone
    if type(phone) == "table" and type(phone.contact_clear) == "function" then
        pcall(phone.contact_clear)
    end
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

local OUTFIT_TIMEOUT_S = 6.0

local function release_outfit_req(l: Live)
    if l.outfit_req ~= nil then
        call("MISC::_RELEASE_OUTFIT_REQUEST", "h->", l.outfit_req)
    end
    l.outfit_req, l.outfit_req_hash, l.outfit_req_s = nil, nil, nil
end

-- Starts loading an outfit for them; tick_outfit puts it on once it's in.
L.dress = function(l: Live, hash: number): boolean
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
    Notice.update()
    Ability.watch(dt)
    L.Who.tick()
    Secure.tick(dt)
    L.Story.tick(dt)
    L.Texts.tick()
    L.Pickup.tick()
    L.Cover.tick(dt)
    L.Reply.tick()
    L.Give.tick()
    L.Dance.tick()
    Jobs.tick(dt)
    local dir_t0 = vise.perf.now_ms()
    director:tick(dt)
    last_dir_ms = vise.perf.now_ms() - dir_t0
    L.try_tile()
    L.tick_app(dt)
    L.tick_hq(dt)
    for _, l in crew do
        if not l.m.line then
            tick_member(l, dt)
            tick_outfit(l, dt)
        end
    end
    if Dev then
        Dev.tick(dt) -- test tools
    end
    last_work_ms = vise.perf.now_ms() - work_t0
    watch_frames(dt)
    -- Live statuses while the page is up (riding along, hospital minutes).
    refresh_s -= dt
    if refresh_s <= 0 then
        refresh_s = 1.0
        refresh_page()
    end
end)

do
    local names = {} :: { string }
    for _, l in crew do
        table.insert(names, l.m.name)
    end
    L.Pickup.resume()
    log(string.format("loaded: %d in the crew (%s)", #crew, table.concat(names, ", ")))
end
