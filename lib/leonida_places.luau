--!strict
-- Living Leonida: where residents live and what they do there.
--
--   * Hideout regulars (Raul, Andrea, Karim, Felipe, Nicole): hqSpots and stops,
--     a walking routine by the game clock, visits and the game's placed points.
--   * Everyone else (Brian at home and at the marina, Pete, Dre, Vicki, Cal at the
--     Rusty Anchor): Hangout. Tune each one in Hangout.sites below (how long each
--     move lasts, how often they walk on, how far they search, their moves).
--   * spawn_home and tick_hq put them in the world when you're there, and take
--     them out when you leave.

local L = require("leonida_core")

local NpcDirector = require("npc_director")
local Prompt = require("prompt_helpers")
local UI = require("ui_kit")
local ViseHelpers = require("vise_helpers")
local WorldNav = require("world_nav")

local COMPANION_GROUP, NO_ENTITY_HANDLE, Notice, call = L.COMPANION_GROUP, L.NO_ENTITY_HANDLE, L.Notice, L.call
local crew, director, distance, exists = L.crew, L.director, L.distance, L.exists
local is_dead, log, now_s, on_mission = L.is_dead, L.log, L.now_s, L.on_mission
local on_screen, player_ped, pos_of, refresh_page = L.on_screen, L.player_ped, L.pos_of, L.refresh_page
local screen_busy, Chatter, Tough, app = L.screen_busy, L.Chatter, L.Tough, L.app

type Live = L.Live
type Pos = L.Pos

-- Coordinates use the ground hit plus 5 cm, not the player capsule centre.
local Brian = L.fill(L.Brian, {
    home={-1899.76538,-5393.71777,3.97779,6.07038},
    marina={-2549.72144,-5826.47266,2.26554,5.89864},
    alternate={-2548.42240,-5825.72266,2.26,5.89864},
    hour=0, spawn=120, unload=180,
})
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
-- Where the residents away from the hideout spend their day.
local Spot={
    delights={-6374.35303,3580.34326,6.73862,2.36227},
    pete={-2750.23022,-4259.73926,1.32830,5.03300},
    dre={-691.25018,1203.95813,5.68473,2.52705},
    cal={-2256.35059,-5270.11963,3.98867,0.03875}, -- the Rusty Anchor
    lori={-1913.30493,-5378.70654,3.62088,3.84913}, -- Brian's house
    mandy={-2217.91016,-5452.53271,2.70067,5.98913}, -- her place in Key Lento
}
local function away_from_hq(l: Live): boolean
    return l.m.id=="brian" or l.m.id=="vicki" or l.m.id=="pete" or l.m.id=="drequan" or l.m.id=="cal"
        or l.m.id=="lori" or l.m.id=="mandy"
end
L.away_from_hq = away_from_hq

local function mark_resident(l: Live)
    local spot=if l.m.id=="vicki" then Spot.delights elseif l.m.id=="pete" then Spot.pete
        elseif l.m.id=="drequan" then Spot.dre elseif l.m.id=="cal" then Spot.cal
        elseif l.m.id=="lori" then Spot.lori
        elseif l.m.id=="mandy" then Spot.mandy
        else Brian.spot(Brian.location(l))
    local ok=WorldNav.set_waypoint(spot[1],spot[2],spot[3])
    Notice.show(if ok then "Waypoint set for "..l.m.name.."." else "Waypoint unavailable.",2)
    log(l.m.name.." waypoint".." "..tostring(ok))
end
L.mark_resident = mark_resident

-- The TALK prompt on the resident nearest you, and who it's on.
local talk: {id:number?, owner:Live?, wait:number} = L.fill(L.talk, {id=nil,owner=nil,wait=0})
local function remove_talk()
    if talk.id and not Prompt.remove(talk.id) and Prompt.exists(talk.id) then return end
    talk.id,talk.owner=nil,nil
end
L.remove_talk = remove_talk

-- Measured resident spawn points. A ground
-- lookup here can place upstairs residents on the wrong storey.
local hqSpots: {[string]: {number}} = {
    raul = {-329.08585,1670.30737,2.17851,3.27484},
    andrea = {-336.53247,1680.48279,5.25141,2.39596},
    karim = {-340.12613,1674.98999,5.25228,2.59175},
    pete = Spot.pete,
    drequan = Spot.dre,
    cal = Spot.cal,
    lori = Spot.lori,
    mandy = Spot.mandy,
    vicki = Spot.delights,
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
    cal    = {-2256.35059,-5270.11963, -2256.35059,-5270.11963, 7}, -- stays at the bar
    lori   = {-1913.30493,-5378.70654, -1913.30493,-5378.70654, 14}, -- stays at the house
    mandy  = {-2217.91016,-5452.53271, -2217.91016,-5452.53271, 28}, -- stays at her place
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
    l.hqUntil,l.hqStart,l.hqLast,l.returning=nil,nil,nil,nil
    l.hqResume=now+pause
end

-- TEMPORARY: the crew member the scenario explorer holds; their routine pauses.
L.exploring = nil
local activities={}
-- How far every crew member looks for the game's own placed scenario points
-- (a bar lean, a wall to smoke against...). They walk there on the navmesh.
local SEARCH_RADIUS=45 -- metres to look for the game's placed points (hideout and hangout spots)
local SEARCH_WALK_S=60 -- how long the walk to a found point may take before it counts as none
function activities.still(ped: string): boolean
    local ok,speed=call("ENTITY::GET_ENTITY_SPEED","h->f32",ped)
    return ok and type(speed)=="number" and speed<0.15
end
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
    l.job,l.peer,l.hqUntil,l.jobCheck,l.jobFrom,l.jobStart=nil,nil,nil,nil,nil,nil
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
            -- IS_PED_USING_ANY_SCENARIO is always false in this build, so judge by
            -- the walk: still on the way, arrived somewhere, or never set off.
            local ok,active=call("PED::IS_PED_USING_ANY_SCENARIO","h->b",ped)
            local from=l.jobFrom or at
            local moved=math.sqrt((at.x-from.x)^2+(at.y-from.y)^2)
            local still=activities.still(ped)
            if l.confirmed then
                l.jobCheck=now+2
            elseif (ok and active) or (moved>0.7 and still) then
                log(string.format("HQ activity started %s, %.1f m away at %.2f, %.2f",l.m.id,moved,at.x,at.y))
                l.confirmed=true
                l.hqUntil=now+25+math.random()*25
                l.jobCheck=now+2
            elseif not still and now-(l.jobStart or now)<SEARCH_WALK_S then
                l.jobCheck=now+1
            else
                activities.finish(l,now)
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
    -- Placed points twice per cycle of six: they look for new spots often.
    if action==1 or action==5 or (site and action==4) then
        -- Non-warping task. Verify a point was actually available after approach.
        local ok=call("TASK::TASK_USE_NEAREST_SCENARIO_TO_COORD","h,v3,f32,i32,b,b,b,b->",
            ped,at.x,at.y,at.z-0.9,SEARCH_RADIUS,60000,false,false,false,false)
        if ok then
            l.job,l.jobCheck,l.hqUntil,l.confirmed="scenario",now+4,now+60,false
            l.jobFrom,l.jobStart=at,now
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
    local area=if l.job=="scenario" then SEARCH_RADIUS+2 elseif upstairs then 2.8 else 4.6
    -- Any floor is fine: they take the stairs to a placed point and back.
    local outside=(at.x-home[1])^2+(at.y-home[2])^2>area^2
    if activities.tick(l,ped,at,here,minute,now,outside or inRack) then return end
    if l.hqUntil then
        if l.hqLast then
            local d=distance(l.hqLast,at)
            if d>0.055 then
                l.hqTravel=(l.hqTravel or 0)+d
                l.hqLast=at
            end
        end
        local back=l.returning and not outside and not inRack
        if back or (not l.returning and (outside or inRack)) or now>=l.hqUntil then
            stop_walk(l,now,(if night then 8 else 2)+seed%4)
        end
        return
    end
    if now<(l.hqResume or 0) then return end
    if outside or inRack then
        -- Out of their area (after a placed point further off): walk back in
        -- view, or quietly put back out of view.
        if not on_screen(ped) then
            L.despawn(l) l.hqRetry=now_s()+1
        elseif activities.walkTo(ped,home[1],home[2],home[3]) then
            l.returning,l.hqStart,l.hqLast,l.hqTravel,l.hqUntil=true,at,at,0,now+20
        else
            l.hqResume=now+3
        end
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

-- Cal's evening at the Rusty Anchor: he moves between a few places at the bar
-- and settles into the game's own ambient scenarios there (this game's names,
-- not GTA V's). Front leans only where marked at the counter; sitting and
-- leaning back don't work here. He walks, turns to face the bar, then settles.
local HANG_STAND = { "stand_smoke", "stand_smoke_drunk", "stand_drink_drunk", "stand_cellphone",
    "stand_armscrossed", "stand_wait", "stand_generic", "stand_cheer_drink" }
local HANG_BAR = { "lean_bar_front", "lean_bar_front_drink_drunk" }
type HangPlace = { x: number, y: number, h: number, lean: { string }?,
    stand: { string }?, -- on the first place: their own standing set ...
    search: number?, -- ... how far they look for the game's placed points (m, 0: never) ...
    stay: { number }?, move: number?, -- ... seconds per move {min, max}, chance to walk on after one
    skip: boolean? } -- couldn't be reached: left out from then on
local HANG_PLACES: { [string]: { HangPlace } } = {
    cal = {
        { x = -2256.35, y = -5270.12, h = 0.03875 }, -- his spot
        { x = -2257.78, y = -5270.13, h = 0.4, lean = HANG_BAR }, -- the bar
        { x = -2255.54, y = -5266.44, h = 1.3, lean = HANG_BAR }, -- the bar, far end
        { x = -2260.74, y = -5266.44, h = 5.9, lean = { "lean_counter" } }, -- the counter
    },
}
type HangState = { ped: string, place: number, state: string, till: number, act: string?, started: number,
    from: Pos?, tries: number?, stand: { string }?, search: number?, stay: { number }?, move: number? }
local hang: { [Live]: HangState } = {}
local HANG_SEARCH = SEARCH_RADIUS -- metres around a spot to look for the game's placed points
-- The script host starts every load on the same random sequence: seed it.
math.randomseed(math.floor(vise.perf.now_ms()) % 2147483647)
local Hangout = {}

-- Walk over to the spot (TASK_FOLLOW_NAV_MESH_TO_COORD faults in this build: don't).
local function hang_walk(s: HangState, ped: string, p: HangPlace, z: number, now: number)
    activities.walkTo(ped, p.x, p.y, z)
    s.state, s.started = "walk", now
end

function Hangout.reset(l: Live)
    hang[l] = nil
end

local function hang_still(ped: string): boolean
    local ok, speed = call("ENTITY::GET_ENTITY_SPEED", "h->f32", ped)
    return ok and type(speed) == "number" and speed < 0.15
end

local function hang_pick(list: { string }, not_this: string?): string
    local pick = list[math.random(#list)]
    if pick == not_this and #list > 1 then
        pick = list[math.random(#list)]
    end
    return pick
end

-- Next place: any other one the player isn't standing on.
local function hang_next(places: { HangPlace }, from: number, here: Pos): number
    local options = {}
    for i, p in places do
        if i ~= from and not p.skip and (p.x - here.x) ^ 2 + (p.y - here.y) ^ 2 > 1.1 ^ 2 then
            table.insert(options, i)
        end
    end
    return if #options > 0 then options[math.random(#options)] else from
end

local function hang_settle(s: HangState, ped: string, at: Pos, p: HangPlace?, now: number)
    local name: string
    if p ~= nil then
        -- The last few centimetres and the facing, under the scenario's own blend in.
        -- Same height he stands at now: lower drops him through the floor.
        ViseHelpers.teleport_entity(ped, p.x, p.y, at.z, p.h)
        name = if p.lean ~= nil and math.random() < 0.7 then hang_pick(p.lean :: { string }, s.act)
            else hang_pick(s.stand or HANG_STAND, s.act)
    else
        name = hang_pick(s.stand or HANG_STAND, s.act)
    end
    NpcDirector.set_scenario(ped, bit32.band(vise.joaat(name), 0xFFFFFFFF), { keep_blocking = true })
    -- Residents with their own spots keep it shorter, so they move around more.
    s.state, s.act, s.started = "act", name, now
    local stay = s.stay or (if s.stand then { 15, 30 } else { 25, 55 })
    s.till = now + stay[1] + math.random() * (stay[2] - stay[1])
    log(string.format("hangout: %s %s%s", s.act or "?", if p ~= nil then "at place " .. s.place else "where he stands",
        ""))
end

function Hangout.tick(l: Live, at: Pos, here: Pos, now: number, key: string?)
    local ped = l.ped
    local places = HANG_PLACES[key or l.m.id]
    if ped == nil or places == nil or l.hqCheck then
        return
    end
    local s = hang[l]
    if s == nil or s.ped ~= ped then
        local near, best = 1, math.huge
        for i, p in places do
            local d = (p.x - at.x) ^ 2 + (p.y - at.y) ^ 2
            if d < best then
                near, best = i, d
            end
        end
        local first = places[1]
        local own = first.stand
        local radius = first.search or (if own then 0 else HANG_SEARCH)
        s = { ped = ped, place = near, state = "turn", till = now + 0.5, started = now, stand = own,
            search = radius, stay = first.stay, move = first.move,
            tries = if radius <= 0 then 5 elseif own then 3 else nil } -- own spots: 2 searches at most
        hang[l] = s
    end
    local place = places[s.place]
    -- Never let him wander off: out of sight he's put back, in sight he walks back.
    local home = places[1]
    -- As far as a placed point may take him: searches start from any of his spots, up to 8 m out.
    local leash = (if (s.search or 0) > 0 then s.search :: number else HANG_SEARCH) + 10
    if (at.x - home.x) ^ 2 + (at.y - home.y) ^ 2 > leash ^ 2 then
        if s.state ~= "return" then
            log(string.format("hangout: %s strayed to %.1f, %.1f, %.1f", l.m.id, at.x, at.y, at.z))
        end
        if not on_screen(ped) then
            hang[l] = nil
            L.despawn(l)
            l.hqRetry = now_s() + 1
        elseif s.state ~= "return" then
            s.place = 1
            hang_walk(s, ped, home, here.z, now)
            s.state = "return"
        end
        return
    end
    if s.state == "return" then
        s.state = "walk"
    end
    local d = distance(at, here)
    local talking = talk.owner == l and talk.wait > 0
    if s.state == "walk" and (d < 1.8 or talking) then
        -- Someone came up to him on his way across: stop and look at them.
        NpcDirector.clear_tasks(ped, false)
        activities.face(ped, here)
        s.state, s.till = "greet", now + 6
        return
    end
    if s.state == "greet" then
        if d < 3 or talking then
            s.till = math.max(s.till, now + 1.5)
        end
        if now >= s.till then
            hang_walk(s, ped, place, at.z, now)
        end
        return
    end
    if s.state == "walk" then
        local left = (place.x - at.x) ^ 2 + (place.y - at.y) ^ 2
        if left < 0.3 ^ 2 or (left < 0.8 ^ 2 and now - s.started > 4 and hang_still(ped)) then
            NpcDirector.clear_tasks(ped, false)
            local a = place.h
            activities.face(ped, { x = at.x - math.sin(a) * 5, y = at.y + math.cos(a) * 5, z = at.z })
            s.state, s.till = "turn", now + 1.3
        elseif now - s.started > 20 then
            -- Couldn't get there: do something where he is.
            log(string.format("hangout: couldn't reach place %d, %.1f m short", s.place, math.sqrt(left)))
            if s.place ~= 1 then
                place.skip = true
            end
            NpcDirector.clear_tasks(ped, false)
            hang_settle(s, ped, at, nil, now)
        end
        return
    end
    if s.state == "turn" then
        if now >= s.till then
            local blocked = (place.x - here.x) ^ 2 + (place.y - here.y) ^ 2 < 0.8 ^ 2
            local close = (place.x - at.x) ^ 2 + (place.y - at.y) ^ 2 < 0.6 ^ 2
            hang_settle(s, ped, at, if close and not blocked then place else nil, now)
        end
        return
    end
    if s.state == "point" then
        -- The game's own placed point (as Raul's routine uses at the hideout).
        local from = s.from :: Pos
        local moved = math.sqrt((at.x - from.x) ^ 2 + (at.y - from.y) ^ 2)
        if s.act == nil and now - s.started > 9 then
            if moved > 0.7 and hang_still(ped) then
                s.act = "placed point"
                s.till = now + 30 + math.random() * 30
                log(string.format("hangout: found a placed point, walked %.1f m to %.2f, %.2f, %.2f",
                    moved, at.x, at.y, at.z))
            elseif now - s.started > SEARCH_WALK_S or (moved <= 0.2 and hang_still(ped)) then
                log(string.format("hangout: no placed point found (moved %.1f m, at %.2f, %.2f)", moved, at.x, at.y))
                s.tries = (s.tries or 0) + 1
                NpcDirector.clear_tasks(ped, false)
                s.state, s.till = "exit", now + 0.5
            end
        elseif s.act ~= nil and now >= s.till then
            NpcDirector.clear_tasks(ped, false)
            s.state, s.till = "exit", now + 3
        end
        return
    end
    if s.state == "act" and now >= s.till then
        -- Let the scenario play its own way out before the next thing.
        NpcDirector.clear_tasks(ped, false)
        s.state, s.till = "exit", now + 2.5
        return
    end
    if s.state == "exit" and now >= s.till then
        local own = s.stand ~= nil -- own spots: rarely search, mostly move on
        local radius = s.search or HANG_SEARCH
        if (s.tries or 0) < 5 and s.act ~= "placed point" and (s.tries == nil or math.random() < (if own then 0.2 else 0.6)) then
            -- Search around a different one of his spots each time, so it isn't
            -- always the same nearest point.
            local c = places[math.random(#places)]
            call("TASK::TASK_USE_NEAREST_SCENARIO_TO_COORD", "h,v3,f32,i32,b,b,b,b->",
                ped, c.x, c.y, at.z - 0.9, radius, 60000, false, false, false, false)
            s.state, s.started, s.from, s.act = "point", now, at, nil
            s.tries = s.tries or 0
            log(string.format("hangout: looking for a placed point within %d m of %.1f, %.1f", radius, c.x, c.y))
        elseif math.random() >= (s.move or (if own then 0.8 else 0.65)) then
            local close = (place.x - at.x) ^ 2 + (place.y - at.y) ^ 2 < 0.6 ^ 2
            hang_settle(s, ped, at, if close then place else nil, now)
        else
            s.place = hang_next(places, s.place, here)
            hang_walk(s, ped, places[s.place], at.z, now)
        end
    end
end

local function near_pete(me: string,here: Pos?,loaded: boolean): boolean
    if not here or Brian.range(here,Spot.pete)>(if loaded then Brian.unload else Brian.spawn) then return false end
    if on_mission() or screen_busy() or is_dead(me) then return false end
    -- Indoors is fine once he is out, or close by (the hangar beside his spot):
    -- he stays on the pier while you look around in there.
    if loaded or Brian.range(here,Spot.pete)<40 then return true end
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
    return inside_location(me,here,Spot.delights,0x4711DF48,0xCB58FA30,-6373.508,3575.684)
end

-- Lori and Mandy: at home, at the same distances Brian loads and unloads.
local function near_home(me: string,here: Pos?,spot: {number},loaded: boolean): boolean
    if not here or on_mission() or screen_busy() or is_dead(me) then return false end
    return Brian.range(here,spot)<=(if loaded then Brian.unload else Brian.spawn)
end
local function at_dre(me: string,here: Pos?): boolean
    return inside_location(me,here,Spot.dre,0x777C722A,0xCE36ABD4,-688.680,1209.730)
end

local function at_anchor(me: string,here: Pos?): boolean
    return inside_location(me,here,Spot.cal,0x94E5651A,0xD201E42A,-2255.133,-5267.830)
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

-- Residents away from the hideout: the game placed few or no activity points where
-- they spend their time, so they move between a few open spots of their own and do
-- the standing things that work anywhere (this game's names; stand_drink and
-- stand_drink_cellphone don't start). The spots are found the first time they are
-- there: level ground (same floor: no water, pool or steps) with a clear line from
-- their marked place at knee and chest height (no wall, fence, bush or furniture
-- between), apart from each other. PATH::_FIND_CLOSEST_NAVMESH_POINT returns nothing
-- at Brian's yard, so it isn't used. Rings are metres out from the marked place.
-- Per person and place, all optional except spot and acts:
--   rings  metres out from the marked place where open spots are tried (up to 4 found)
--   stay   seconds each move lasts, {min, max}             (default {15, 30})
--   move   chance to walk to another spot after each move  (default 0.8; else another move in place)
--   search metres to look for the game's own placed points (0: never; up to 2 tries a visit)
--   acts   the standing moves they pick from (sit and lean need a marked spot, so not here)
Hangout.sites={
    brian_home={spot=Brian.home,rings={3,4.5},stay={15,30},move=0.8,search=45,
        acts={"stand_drink_drunk","stand_smoke","stand_cellphone","stand_armscrossed","stand_wait","stand_generic"}},
    brian_marina={spot=Brian.marina,rings={3,5,8},stay={12,25},move=0.85,search=45, -- at work: no drinking
        acts={"stand_cellphone","stand_armscrossed","stand_wait","stand_generic","stand_smoke"}},
    pete={spot=Spot.pete,rings={3,5},stay={15,30},move=0.8,search=45, -- none within 20 m of the pier
        acts={"stand_smoke","stand_cellphone","stand_armscrossed","stand_wait","stand_generic","stand_drink_drunk"}},
    drequan={spot=Spot.dre,rings={2,3,4.5},stay={15,30},move=0.75,search=45,
        acts={"stand_smoke","stand_cellphone","stand_armscrossed","stand_generic","stand_wait"}},
    lori={spot=Spot.lori,rings={2,3,4.5},stay={15,30},move=0.75,search=45,
        acts={"stand_cellphone","stand_armscrossed","stand_wait","stand_generic","stand_smoke"}},
    mandy={spot=Spot.mandy,rings={2,3,4.5},stay={15,30},move=0.75,search=20, -- close to home
        acts={"stand_cellphone","stand_smoke","stand_armscrossed","stand_generic","stand_wait"}},
    vicki={spot=Spot.delights,rings={2,3,4.5},stay={15,30},move=0.75,search=45,
        acts={"stand_drink_drunk","stand_cheer_drink","stand_cellphone","stand_smoke","stand_generic"}},
}
-- Which set of places someone uses right now (nil: their own routine).
function Hangout.key(l: Live): string?
    local id=l.m.id
    if id=="brian" then return "brian_"..Brian.location(l) end
    return if HANG_PLACES[id] or Hangout.sites[id] then id else nil
end
function Hangout.ground(x: number,y: number,z: number): number?
    local out,norm=buffer.create(4),buffer.create(16)
    local ok,hit=call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD","v3,buf,buf->b",x,y,z+1.5,out,norm)
    return if ok and hit==true then buffer.readf32(out,0) else nil
end
function Hangout.clear(x1: number,y1: number,x2: number,y2: number,z: number): boolean
    local ok,shape=call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE","v3,v3,i32,h,i32->i32",
        x1,y1,z,x2,y2,z,1+16+256,NO_ENTITY_HANDLE,4) -- map, objects, foliage
    if not ok or type(shape)~="number" or shape==0 then return false end
    local hit=buffer.create(16)
    local okr,status=call("SHAPETEST::GET_SHAPE_TEST_RESULT","i32,buf,buf,buf,buf,b->i32",
        shape,hit,buffer.create(16),buffer.create(16),buffer.create(16),false)
    return okr and status==2 and buffer.readi32(hit,0)==0
end
-- Finds the places for a site once (true when there is a set to use).
function Hangout.ready(key: string): boolean
    if HANG_PLACES[key] then return true end
    local site=Hangout.sites[key]
    if not site then return false end
    local spot=site.spot
    local hx,hy,hh=spot[1],spot[2],spot[4]
    local hz=spot[3]-0.05 -- marked heights are the ground plus 5 cm
    local places: {HangPlace}={{x=hx,y=hy,h=hh,stand=site.acts,search=site.search or 0,stay=site.stay,move=site.move}}
    local turn=math.random()*math.pi/4
    for _,d in site.rings do
        for k=0,7 do
            local a=hh+turn+k*math.pi/4
            local sx,sy=-math.sin(a),math.cos(a)
            local nx,ny=hx+sx*d,hy+sy*d
            local apart=#places<5
            for _,q in places do
                if (q.x-nx)^2+(q.y-ny)^2<1.8^2 then apart=false break end
            end
            if not apart then continue end
            local gz=Hangout.ground(nx,ny,hz)
            -- Rays run half a metre past the spot: room to stand there.
            local ex,ey=nx+sx*0.5,ny+sy*0.5
            if gz~=nil and math.abs(gz-hz)<0.4 and Hangout.clear(hx,hy,ex,ey,hz+0.45)
                and Hangout.clear(hx,hy,ex,ey,hz+1.2) then
                table.insert(places,{x=nx,y=ny,h=hh+(math.random()-0.5)})
            end
        end
    end
    log(string.format("hangout: %s has %d places",key,#places))
    HANG_PLACES[key]=places
    return true
end

function Brian.walk(l: Live,at: Pos,here: Pos,now: number)
    local ped=l.ped
    if not ped or l.hqCheck then return end
    local site=Brian.location(l)
    local spot=Brian.spot(site)
    local dock=site=="marina"
    local drift=Brian.range(at,spot)
    local unsafe=drift>(if l.job=="scenario" then SEARCH_RADIUS+2 elseif dock then 14 else 6)
    if activities.tick(l,ped,at,here,Brian.hour*60,now,unsafe) then return end
    if l.hqUntil then
        if l.hqLast and distance(l.hqLast,at)>0.08 then
            l.hqTravel=(l.hqTravel or 0)+distance(l.hqLast,at)
            l.hqLast=at
        end
        local back=l.returning and not unsafe
        if back or (unsafe and not l.returning) or now>=l.hqUntil or (now>=l.hqUntil-5 and (l.hqTravel or 0)<0.4) then
            log(string.format("Brian %s offset %.1f m",site,drift))
            stop_walk(l,now,1)
        end
        return
    end
    if now<(l.hqResume or 0) then return end
    if unsafe then
        if not on_screen(ped) then
            L.despawn(l) l.hqRetry=now_s()+2
        elseif activities.walkTo(ped,spot[1],spot[2],spot[3]) then
            l.returning,l.hqStart,l.hqLast,l.hqTravel,l.hqUntil=true,at,at,0,now+20
        else
            l.hqResume=now+2
        end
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
            elseif l.m.id=="cal" then at_anchor(me,pos_of(me))
            elseif l.m.id=="lori" or l.m.id=="mandy" then near_home(me,pos_of(me),Spot[l.m.id],false)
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
        Tough.apply(ped,l.m.id)
        l.hp_seen,l.hurt_at,l.heal_acc=nil,nil,nil
        local list=l.m.outfits
        local pick=L.outfit_index(l)
        if list and list[pick] then L.dress(l,list[pick].hash) end
        l.hqSlot,l.hqUntil=nil,nil
        l.hqResume,l.hqLast,l.hqTravel=nil,nil,0
        log("HQ placed "..l.m.id..(if site then " at "..site else ""))
        refresh_page()
    end)
end

local function tick_hq(dt: number)
    talk.wait=math.max(0,talk.wait-dt)
    local pressed=talk.id~=nil and Prompt.pressed(talk.id)
    if talk.id and (app.open or UI.is_open(L.page) or L.phone_out() or L.outfit_viewing) then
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
            elseif l.m.id=="cal" then me and at_anchor(me,world)
            elseif l.m.id=="lori" or l.m.id=="mandy" then me and near_home(me,world,Spot[l.m.id],l.ped~=nil)
            elseif l.m.id=="pete" then me and near_pete(me,world,l.ped~=nil)
            else indoors or isBrian
        local here=if present then world else nil
        if not here then
            if l.ped then L.despawn(l) end
            continue
        end
        local site=if isBrian then Brian.site(Brian.hour) else nil
        local spot=if site then Brian.spot(site) else hqSpots[l.m.id]
        if not spot then continue end
        local ped=l.ped
        if site then
            if ped and exists(ped) then
                local old=Brian.spot(Brian.location(l))
                if is_dead(ped) then L.to_hospital(l) continue end
                if Brian.range(here,old)>Brian.unload or
                    (site~=l.worldSite and Brian.range(here,old)>3 and not on_screen(ped)) then
                    L.despawn(l)
                    continue
                end
            else
                if not minute or Brian.range(here,spot)>Brian.spawn then continue end
                if site=="marina" and Brian.range(here,spot)<1.1 then spot=Brian.alternate end
            end
        end
        if ped and exists(ped) then
            if is_dead(ped) then L.to_hospital(l) continue end
            Tough.heal(l,ped,dt)
            local at=pos_of(ped)
            if at then
                if l.hqCheck and now>=l.hqCheck then
                    log(string.format("HQ %s settled %.2f %.2f %.2f",l.m.id,at.x,at.y,at.z))
                    l.hqCheck=nil
                end
                local d=distance(here,at)
                local score=d-(if talk.owner==l then 0.22 else 0)
                if score<best and math.abs(here.z-at.z)<1.15 then best=score closest=l end
                if l==L.exploring then Hangout.reset(l) -- held by the scenario explorer
                else
                    local key=Hangout.key(l)
                    if key and Hangout.ready(key) then Hangout.tick(l,at,here,vise.perf.now_ms()/1000,key)
                    elseif isBrian then Brian.walk(l,at,here,vise.perf.now_ms()/1000)
                    elseif minute then routine(l,at,minute,vise.perf.now_ms()/1000,here) end
                end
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
    local quiet=talk.wait>0 or app.open or UI.is_open(L.page) or L.phone_out()
    Chatter.tick(if world and not quiet and not pressed then world else nil,vise.perf.now_ms()/1000)
    if quiet then closest=nil end
    if pressed then
        local selected=talk.owner
        remove_talk()
        if selected and selected==closest and L.pay_fee(selected) then
            if L.take_resident(selected) then
                local t=vise.perf.now_ms()/1000
                if t-(selected.talked_at or -L.CHAT_EVERY_S)>=L.CHAT_EVERY_S then
                    selected.talked_at=t
                    L.add_bond(selected,L.BOND_CHAT,"talk")
                end
            else
                L.refund_fee(selected)
            end
        end
        return
    end
    if talk.id and (talk.owner~=closest or not Prompt.exists(talk.id)) then remove_talk() end
    if not talk.id and closest and closest.ped and not L.outfit_viewing then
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
L.tick_hq = tick_hq

return L
