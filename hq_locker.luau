-- Ground floor locker. Only switch owned selections, never grant or remove inventory.
local catalogue={
    [0xd20c3144]="AdB FRA",
    [0xd1882243]="AdB M350",
    [0x78f78bad]="AdB PD-90",
    [0x7ce5574e]="Alligator Bite",
    [0xa856495a]="Aluminum Bat",
    [0x49d27b05]="Animal Attack",
    [0x9c7767fe]="Arras Bullhead",
    [0xcecd88ab]="Arras Flasher",
    [0xa13bcf8e]="Assault Rifle",
    [0x29e48687]="Baseball Bat",
    [0x665a20b5]="Basketball",
    [0x304358ed]="Baton",
    [0xe7a06ce9]="Bear Maul",
    [0x9b1c613c]="Binoculars",
    [0xe9578d10]="Brass Knuckles",
    [0x8d6185fc]="Bushcraft Knife",
    [0x5ea6e528]="BZI Vatra",
    [0xa6023444]="Camera",
    [0x98e79c22]="Chef's Knife",
    [0x3bb4edf6]="Claw Hammer",
    [0x573fe73a]="Claw Hammer #2",
    [0xf59f9d17]="Claw Hammer #3",
    [0xd5b28de0]="Cleaver",
    [0x92b24a47]="Club Hammer",
    [0xf591e1d5]="Coil Shocker",
    [0x4969611c]="Combat Knife",
    [0xed1cdff9]="Cougar Attack",
    [0xf0c8aeda]="Coyote Bite",
    [0xd39bacd9]="Crowbar",
    [0x117c38e9]="Deer Antler",
    [0x3b209582]="Deever Tech DSG",
    [0x7115d13a]="Deever Tech GLR40",
    [0xec26da4a]="Diving Knife",
    [0x63701876]="Duke 1922",
    [0x298d4e30]="Duke 556",
    [0x63900e61]="Duke Mustang .357",
    [0xb77a8708]="Easter Egg",
    [0xbb98e9a9]="EDC Knife",
    [0xf6f083a9]="Fairview FF-50",
    [0x2f824957]="Fairview FF-SR",
    [0x29eb8ae0]="Fairview Kalinga .50",
    [0x1f1a340c]="Fillet Knife",
    [0xccca787d]="Fishing Rod",
    [0x82ace2d4]="Flash Grenade",
    [0xeba4bbde]="Flashlight",
    [0x300aea9f]="Football",
    [0x73c0e6bd]="Fortune & Son Gorse 425",
    [0x13a8dc79]="Fortune & Son Laird 350",
    [0xf238661c]="Fortune & Son Moreland 850",
    [0xca18897a]="Fox Bite",
    [0xc24e18bf]="Frag Grenade",
    [0xa2fb1cae]="Gas Can",
    [0x2e40179c]="Girardi AZ1200",
    [0xb46f4efe]="Girardi ES18",
    [0x362c337e]="Girardi ES9",
    [0xa4c51aae]="Girardi Super400",
    [0x218cbd7d]="Girardi Verro",
    [0x74fbf8d2]="Golf Club (Classic)",
    [0x0208ac5f]="Golf Club (Driver)",
    [0x6b44efe1]="Golf Club (Driver) #2",
    [0x1d1eabbb]="Golf Club (Iron)",
    [0xc85c8ab8]="Golf Club (Iron) #2",
    [0x5b5c4885]="Golf Club (Mini Putter)",
    [0x6d3c24f6]="Golf Club (Mini Putter) #2",
    [0x2874e26d]="Golf Club (Putter)",
    [0x673fe88a]="Golf Club (Putter) #2",
    [0x2b14d923]="Golf Club (Wedge)",
    [0x83b39584]="Golf Club (Wedge) #2",
    [0x8a47693c]="Goodwin Comshot 12",
    [0xf2fb85f4]="Goodwin LMG 6",
    [0xdfd9e0ba]="Hammer",
    [0x1fef3cbd]="Hauners H-AT",
    [0xb0942fb7]="Hawk & Little .38",
    [0xe685e32f]="Hawk & Little Mediator",
    [0x796a1f2a]="Hawk & Little Morgan",
    [0x9a605b86]="Hillinger Boomer",
    [0x1cdd313e]="Hillinger Heathen",
    [0xacbf3e81]="Hillinger M306",
    [0xcf339c0d]="Hillinger M306 TMR",
    [0x05671924]="Horse Kick",
    [0x6b992eee]="Hunting Knife",
    [0x5875b5dc]="Klose K17",
    [0x58a6daa2]="Klose K17 MCD",
    [0x01b42dd9]="Kozlov Hind",
    [0x62315124]="Kozlov KVGA-12",
    [0x5dd5e66d]="Kozlov KZ-59",
    [0xed6e6008]="Machete",
    [0x5aae9333]="Machine Gun",
    [0x72e7b75c]="Mallet",
    [0x85e41350]="Manure Spray",
    [0x6ee185ac]="Mason & Keen Longshot",
    [0xdd26fa33]="Mason & Keen Shortstraw",
    [0xd17e2826]="Metal Detector",
    [0x9bfbea47]="Mini Football",
    [0xb6579b91]="Missile",
    [0x750a50d2]="Missile Turret Jet",
    [0x4e585b87]="Missiles",
    [0x517ab3f0]="Molotov",
    [0xe55c5763]="Muskrat Bite",
    [0x2edafb4b]="Pipe",
    [0x2ada4ba0]="Pipe Wrench",
    [0xdc972f17]="Pipe Wrench #2",
    [0xe107d85a]="Pipe Wrench #3",
    [0x7f0243fe]="Pistol",
    [0x25dcbacc]="Pool Cue",
    [0xb6bbbe49]="Proximity Mine",
    [0x153ca05f]="Rocket Turret Apc",
    [0xcea17e4b]="Rockets",
    [0x9fcad864]="Schlamm DRX",
    [0x42a2194a]="Schlamm DW-9",
    [0xa96d4140]="Scorpio Akulus",
    [0xa0f6d6a7]="Scorpio Nipper .38",
    [0xd09c7b82]="Shark Bite",
    [0xe33bf980]="Shotgun",
    [0xfb1f3128]="Shovel",
    [0x3a7f4de1]="Shrewsbury Drifter",
    [0xf6a49c8c]="Shrewsbury Hobo",
    [0x3db03763]="Shrewsbury SM-69",
    [0xc4e9d4ed]="Shrewsbury SMS-01",
    [0x027df103]="Sledgehammer",
    [0xaa9a07a0]="Snake Venom",
    [0x51f46b13]="Snapping Turtle Bite",
    [0x44b3e022]="Spade",
    [0x59af43d5]="Spray",
    [0x7635efa6]="Spray #2",
    [0x0555971d]="Spray Chemicals",
    [0x25eae03c]="Sticky Bomb",
    [0xa17b7528]="Survival Knife",
    [0x3def9f33]="Switchblade",
    [0xf575ff13]="Switchblade (Alt)",
    [0x163b0df6]="Tank Cannon (Standard)",
    [0x33b3a657]="Tank Cannon (Ridgway)",
    [0x7b806ace]="Tennis Racket",
    [0x7834603f]="Thrown Item",
    [0xc64cc482]="Torque Wrench",
    [0x5595784f]="Unarmed",
    [0x8a545ec9]="Vegetable Knife",
    [0xc35c9bf1]="Volleyball",
    [0xb371b958]="Vom Feuer VF-G1",
    [0x9b877501]="Vom Feuer VF5",
    [0xedda1bf8]="Vom Feuer VF5C",
    [0x8cc22e4a]="Water Cannon",
    [0x48281305]="Wheee Disc",
    [0x36570765]="Wolf Bite",
    [0x241c85a2]="Wortham W-10",
    [0x77080f3e]="Wortham W-14",
    [0x5694b416]="Wortham W-22",
    [0x40c2bfb8]="Wortham WCR1",
    [0x535741a4]="Wrench",
    [0x6531e559]="Wrench #2",
    [0x817f229b]="Zhang Wu Type 9",
}
local c=vise.native.call
local model="0x42A09BDAE086DA20" -- vise-validate: model-hash
local x,y,z=-337.588,1663.664,2.128
local heading=2.526
local phase,elapsed,delay="away",0,0
local obj=nil
local requested=false
local function release()
    if requested then
        requested=false
        c("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",model)
    end
end
local function log(s) vise.log("hqlocker: "..s) end
local function inside()
    local p=c("PLAYER::PLAYER_PED_ID","->h")
    if not vise.native.handle_valid(p) then return false end
    local id=c("INTERIOR::GET_INTERIOR_FROM_ENTITY","h->i32",p)
    if id<=0 or not c("INTERIOR::IS_INTERIOR_READY","i32->b",id) then return false end
    local pos,hash=buffer.create(32),buffer.create(16)
    c("INTERIOR::GET_INTERIOR_LOCATION_AND_NAMEHASH","i32,buf,buf->",id,pos,hash)
    return buffer.readu32(hash,4)==0xE9D3BC94 and buffer.readu32(hash,0)==0x16A9A48B
       and math.abs(buffer.readf32(pos,0)+332.823)<1 and math.abs(buffer.readf32(pos,4)-1669.831)<1
       and c("INTERIOR::IS_INTERIOR_ENTITY_SET_ACTIVE","i32,u32->b",id,vise.joaat("set_default"))
end
local function valid(h)
    if not vise.native.handle_valid(h) or not c("ENTITY::DOES_ENTITY_EXIST","h->b",h) then return false end
    if string.upper(tostring(c("ENTITY::GET_ENTITY_MODEL","h->u64",h)))~=string.upper(model) then return false end
    local a,b,d=c("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
    return math.abs(a-x)<0.45 and math.abs(b-y)<0.45 and math.abs(d-z)<2.0
end
local function find()
    for _,m in {true,false} do
        local h=c("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE","v3,f32,u64,u64,b->h",x,y,z,2.25,model,0,m)
        if valid(h) then return h end
    end
    return nil
end
local Prompt=require("prompt_helpers")
local UI=require("ui_kit")
local GameUI=require("game_ui")
-- Messages go on the game's objective line, which doesn't stop you moving
-- (never the hint box: it holds the player in place while it's up).
local notice={id=0,until_s=0}
local function clear_notice()
    if notice.id~=0 then pcall(vise.native.call,"VISE::_CLEAR_OBJECTIVE","u32->b",notice.id) notice.id=0 end
end
local function show_notice(text,seconds)
    if not vise.native.available() then return end
    clear_notice()
    local buf=buffer.create(#text+1)
    buffer.writestring(buf,0,text)
    local ok,id=pcall(vise.native.call,"VISE::_SHOW_OBJECTIVE","buf,i32->u32",buf,0)
    if ok and type(id)=="number" and id>0 then notice.id,notice.until_s=id,vise.perf.now_ms()/1000+(seconds or 3) end
end
local prompt=nil
local page=nil
local retry=0
local pending=nil
local function unprompt()
    if prompt then
        if Prompt.remove(prompt) or not Prompt.exists(prompt) then prompt=nil end
    end
end
local function player()
    return c("PLAYER::PLAYER_PED_ID","->h")
end
local function nearby(p)
    if not vise.native.handle_valid(p) then return false end
    local a,b,d=c("ENTITY::GET_ENTITY_COORDS","h,b->v3",p,true)
    return math.abs(d-z-1)<1.05 and (a-x)^2+(b-y)^2<2.15^2
end
local function owns(p,h)
    return c("WEAPON::HAS_PED_GOT_WEAPON","h,u32,i32,b->b",p,h,0,false)
end
local function current(p)
    local out=buffer.create(16)
    if c("WEAPON::GET_CURRENT_PED_WEAPON","h,buf,i32,b->b",p,out,0,false) then
        return buffer.readu32(out,0)
    end
    return nil
end
local function select_item(p,h)
    UI.close_all()
    retry=0.7
    if p~=player() or not nearby(p) or not inside() or not owns(p,h) then
        show_notice("Gun locker: selection unavailable.",3)
        return
    end
    if current(p)==h then return end
    c("WEAPON::SET_CURRENT_PED_WEAPON","h,u32,b,i32,b,b,i32->",p,h,true,0,false,false,4)
    pending={ped=p,hash=h,left=1.5}
end
local function open_locker(p)
    local items={}
    local equipped=current(p)
    for hash,name in catalogue do
        if owns(p,hash) then table.insert(items,{hash=hash,name=name}) end
    end
    table.sort(items,function(a,b) return a.name<b.name end)
    local rows={}
    for _,item in items do
        local hash=item.hash
        local chosen=hash==equipped
        table.insert(rows,UI.action(item.name,function() select_item(p,hash) end,{
            id=tostring(hash),badge=if chosen then "Equipped" else "",
            detail={title=item.name,body=if chosen then "Currently equipped." else "Select to equip this item from your inventory."}
        }))
    end
    log("opened with "..#rows.." owned entries")
    if #rows==0 then show_notice("Gun locker: nothing available to switch.",3) retry=2 return end
    page=UI.page({title="Gun Locker"})
    page:add_tab({name="Loadout",rows=rows})
    page:open()
end
local function interact(dt)
    UI.tick(dt)
    GameUI.update()
    retry-=dt
    if pending then
        pending.left-=dt
        if pending.ped~=player() then pending=nil
        elseif current(pending.ped)==pending.hash then
            log("selection confirmed")
            pending=nil
        elseif pending.left<=0 then
            log("selection not confirmed")
            show_notice("Gun locker: the game didn't confirm that change.",3)
            pending=nil
        end
    end
    if phase~="placed" then unprompt() return end
    local p=player()
    if not nearby(p) then
        unprompt()
        if page and UI.is_open(page) then UI.close_all() end
        return
    end
    if UI.busy() or pending or retry>0 then unprompt() return end
    local g=vise.gameui
    if g and g.phone and g.phone.is_open and g.phone.is_open() then unprompt() return end
    if prompt then
        if Prompt.pressed(prompt) then
            unprompt()
            if inside() and valid(obj) then open_locker(p) end
        elseif not Prompt.exists(prompt) then unprompt() retry=0.5 end
    else
        local id,err=Prompt.on(obj,"GUN LOCKER",0,0,1.05)
        prompt=id
        if not id then retry=3 log("prompt "..tostring(err)) else log("prompt granted") end
    end
end
local function cleanup()
    unprompt()
    if page and UI.is_open(page) then UI.close_all() end
    release()
    if obj and valid(obj) then c("OBJECT::DELETE_OBJECT","buf->",buffer.fromstring(obj)) end
    obj=nil
    phase="away"
    elapsed=0
end
local function step()
    local here=inside()
    if phase=="pending" then
        obj=find()
        if obj then
            if not here then cleanup() return end
            c("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",obj,x,y,z,false,false,false,0.0)
            c("ENTITY::SET_ENTITY_HEADING","h,f32->",obj,heading)
            c("ENTITY::FREEZE_ENTITY_POSITION","h,b->",obj,true)
            release()
            phase="placed"
            local a,b,d=c("ENTITY::GET_ENTITY_COORDS","h,b->v3",obj,true)
            log(string.format("placed %.3f %.3f %.3f",a,b,d))
        elseif elapsed>12 then
            release()
            phase="blocked"
            log("unconfirmed spawn, no retry")
        end
        return
    end
    if not here then
        if phase~="away" then cleanup() end
        return
    end
    if phase=="blocked" then return end
    if phase=="placed" then
        if not valid(obj) then phase="blocked" log("object no longer tracked") end
        return
    end
    if phase=="away" then
        log("checking placement")
        local existing=find()
        if existing then
            obj=existing
            phase="placed"
            log("using existing cabinet")
            return
        end
        log("request model")
        c("STREAMING::REQUEST_MODEL","u64->",model)
        requested=true
        elapsed=0
        phase="loading"
    elseif phase=="loading" then
        if c("STREAMING::HAS_MODEL_LOADED","u64->b",model) then
            log("requesting one cabinet")
            local queued=c("VISE::_CREATE_OBJECT","u64,v3,b->i32",model,x,y,z,false)
            phase=if queued==0 then "blocked" else "pending"
            elapsed=0
            if queued==0 then release() end
            log("spawn queue "..tostring(queued))
        elseif elapsed>12 then release() phase="blocked" log("model unavailable") end
    end
end
vise.on_tick(function(dt)
    if notice.id~=0 and vise.perf.now_ms()/1000>=notice.until_s then clear_notice() end
    elapsed+=dt
    if phase=="placed" or prompt or pending or (page and UI.is_open(page)) then interact(dt) end
    delay-=dt
    if delay>0 then return end
    delay=if phase=="pending" then 0.05 else 0.5
    local ok,err=pcall(step)
    if not ok then log(tostring(err)) delay=10 phase="blocked" end
end)
vise.on_unload(function(reason) clear_notice() if reason~="shutdown" then pcall(cleanup) end end)
log("ready")


