--!strict
-- Living Leonida: residents talking to each other when you're around.

local L = require("leonida_core")

local call, crew, distance, exists = L.call, L.crew, L.distance, L.exists
local is_dead, log, pos_of = L.is_dead, L.log, L.pos_of

type Live = L.Live
type Pos = L.Pos

-- Everyone near you on your floor takes part, wherever they are: residents at
-- their spots and whoever is with you. One shared timer, a line every 20 to
-- 32 s while someone's around, answered half the time when someone else is there.
-- Someone whose voice has none of these lines (three tries in a row with
-- nothing playing) sits it out so they don't use up turns. Voiced only.
-- Whoever is with you speaks far less: one line every 3 to 5 minutes at most
-- (companion_at), so a ride or a walk isn't a stream of "Hey".
local Chatter=L.fill(L.Chatter, {
    deadline=0, last="", used={} :: {[string]:number}, companion_at=0,
    misses={} :: {[string]:number}, works={} :: {[string]:boolean},
})
type Exchange={speaker:Live, listener:Live?, cue:number, due:number, stage:string}
local pending: Exchange?=nil

local SPEECH_STANDARD, SPEECH_FORCE = 0x3CA9FB81, 0xF85DD899 -- SPEECH_PARAMS_STANDARD / _FORCE

local function speak(l:Live,cue:number,params:number):boolean
    local request=buffer.create(96)
    buffer.writeu32(request,16,cue)
    buffer.writeu32(request,28,params)
    local ok,accepted=call("AUDIO::PLAY_PED_AMBIENT_SPEECH_NATIVE","h,sbuf->b",l.ped,request)
    return ok and accepted==true
end

function Chatter.voice(l:Live,cue:number):boolean
    -- Build 1.0.2.1 speech request, hash-only, default voice. Standard priority
    -- first; someone busy in a scenario (smoking, leaning, drinking) turns that
    -- down, so they're asked again with the forced one.
    if speak(l,cue,SPEECH_STANDARD) then return true end
    return speak(l,cue,SPEECH_FORCE)
end

function Chatter.present(l:Live,here:Pos):boolean
    local p=l.ped
    if (l.phase~="home" and l.phase~="with_you") or l.hqCheck or not p or not exists(p) or is_dead(p) then return false end
    if not Chatter.works[l.m.id] and (Chatter.misses[l.m.id] or 0)>=3 then return false end
    local at=pos_of(p)
    return at~=nil and math.abs(here.z-at.z)<3 and distance(here,at)<20
end

function Chatter.tick(here:Pos?,now:number)
    local e=pending
    if not here then
        pending=nil
        Chatter.deadline=math.max(Chatter.deadline,now+3)
        return
    end
    if not e and now<Chatter.deadline then return end
    if e and (not Chatter.present(e.speaker,here) or (e.listener and not Chatter.present(e.listener,here))) then
        pending=nil
        return
    end
    if e and now<e.due then return end
    local _,busy=call("AUDIO::_IS_ANY_SCRIPTED_CONVERSATION_PLAYING","b->b",true)
    if busy then
        pending=nil
        Chatter.deadline=math.max(Chatter.deadline,now+6)
        return
    end
    if e and e.stage=="check" then
        local _,playing=call("AUDIO::IS_ANY_SPEECH_PLAYING","h->b",e.speaker.ped)
        local sid=e.speaker.m.id
        if playing then
            if not Chatter.works[sid] then log("chatter: "..sid.." has lines") end
            Chatter.works[sid],Chatter.misses[sid]=true,0
            if e.listener and (e.cue==0x9C023ECA or e.cue==0x9123729A) and math.random()<0.5 then
                e.stage="waitVoice"
                e.due=now+1.7
            else
                pending=nil
            end
            return
        end
        if not Chatter.works[sid] then
            Chatter.misses[sid]=(Chatter.misses[sid] or 0)+1
            if Chatter.misses[sid]==3 then log("chatter: "..sid.." has no lines for these cues; sitting out") end
            -- Not heard from yet: try someone else soon. Someone already heard is
            -- left to the usual wait (the check can miss a line that did play).
            Chatter.deadline=math.min(Chatter.deadline,now+1)
        end
        pending=nil
        return
    end
    if e and e.stage=="checkReply" and e.listener then
        local _,playing=call("AUDIO::IS_ANY_SPEECH_PLAYING","h->b",e.listener.ped)
        local lid=e.listener.m.id
        if playing then Chatter.works[lid]=true end
        pending=nil
        return
    end
    if e and e.stage=="done" then pending=nil return end
    local list:{Live}={}
    for _,l in crew do
        if Chatter.present(l,here) and (l.phase~="with_you" or now>=Chatter.companion_at) then
            local _,talking=call("AUDIO::IS_ANY_SPEECH_PLAYING","h->b",l.ped)
            if talking then
                pending=nil
                Chatter.deadline=math.max(Chatter.deadline,now+4)
                return
            end
            table.insert(list,l)
        end
    end
    if e and e.stage=="waitVoice" and e.listener then
        if Chatter.voice(e.listener,if e.cue==0x9C023ECA then 0x9123729A else 0x9C023ECA) then
            if e.listener.phase=="with_you" then Chatter.companion_at=now+math.random(180,300) end
            e.stage="checkReply"
            e.due=now+0.45
            Chatter.last=e.listener.m.id
        else
            pending=nil
        end
        return
    end
    if not e then
        Chatter.deadline=math.max(Chatter.deadline,now+2)
        if #list==0 then return end
        local index=math.random(#list)
        if #list>1 and list[index].m.id==Chatter.last then index=index%#list+1 end
        local speaker=table.remove(list,index)
        local listener=if #list>0 then list[math.random(#list)] else nil
        local id=speaker.m.id
        if speaker.phase=="with_you" then Chatter.companion_at=now+math.random(180,300) end
        -- Each speaker works through their lines in turn, so none comes round
        -- again until the others have had theirs.
        local n=((Chatter.used[id] or math.random(4)) % 4)+1
        Chatter.used[id],Chatter.last=n,id
        Chatter.deadline=now+math.random(20,32)
        local cues={0x9C023ECA,0x9123729A,0x697B520F,0x8A9AE125}
        local first=if speaker.job=="greet" then 2 else n
        -- A line the game won't play again so soon is swapped for another.
        for k=0,#cues-1 do
            local cue=cues[(first-1+k)%#cues+1]
            if Chatter.voice(speaker,cue) then
                pending={speaker=speaker,listener=listener,cue=cue,due=now+0.45,stage="check"}
                return
            end
        end
        return
    end
end

return L
