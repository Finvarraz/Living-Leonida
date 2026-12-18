-- Living Leonida: restores the Stockport planning room (the interior's
-- set_default layout) the first time you walk in, and hides the old table it
-- replaces. Crew places its Stockport residents only while this room is active.
-- Hold GRAVE (`) and tap 7 inside to switch it off or on again.
local call = vise.native.call
local set = vise.joaat("set_default")
local owned, delay, first, verify = nil, 0.4, true, false
local function matches(id)
    if id <= 0 or not call("INTERIOR::IS_INTERIOR_READY","i32->b",id) then return false end
    local pos,hash = buffer.create(32),buffer.create(16)
    call("INTERIOR::GET_INTERIOR_LOCATION_AND_NAMEHASH","i32,buf,buf->",id,pos,hash)
    return buffer.readu32(hash,4)==0xE9D3BC94 and buffer.readu32(hash,0)==0x16A9A48B
        and math.abs(buffer.readf32(pos,0)+332.823)<1 and math.abs(buffer.readf32(pos,4)-1669.831)<1
        and call("INTERIOR::_IS_INTERIOR_ENTITY_SET_VALID","i32,u32->b",id,set)
end
local function active(id)
    return call("INTERIOR::IS_INTERIOR_ENTITY_SET_ACTIVE","i32,u32->b",id,set)
end
local hidden=false
local function hideOld(enable)
    if hidden==enable then return end
    local model="0xACBC11B445EE49A5" -- vise-validate: model-hash (the old table)
    if enable then
        call("ENTITY::CREATE_MODEL_HIDE","v3,f32,u64,b,b->",-335.93,1672.10,5.54,0.08,model,true,false)
    else
        call("ENTITY::REMOVE_MODEL_HIDE","v3,f32,u64,b->",-335.93,1672.10,5.54,0.08,model,true)
    end
    hidden=enable
    vise.log("stockport: table hide requested "..tostring(enable))
end
local function undo()
    hideOld(false)
    if owned and matches(owned) and active(owned) then
        call("INTERIOR::DEACTIVATE_INTERIOR_ENTITY_SET","i32,u32,b->",owned,set,false)
        vise.log("stockport: undo requested")
    end
    owned=nil
end
local function step(toggle)
    local ped=call("PLAYER::PLAYER_PED_ID","->h")
    if not vise.native.handle_valid(ped) then return end
    local id=call("INTERIOR::GET_INTERIOR_FROM_ENTITY","h->i32",ped)
    if not matches(id) then return end
    if verify then
        vise.log("stockport: set_default active="..tostring(active(id)))
        hideOld(owned==id and active(id))
        verify=false
    end
    if not toggle and not first then return end
    first=false
    if active(id) then
        if toggle and owned==id then undo() else vise.log("stockport: already active") end
    else
        call("INTERIOR::ACTIVATE_INTERIOR_ENTITY_SET","i32,u32,i32,b->",id,set,0,false)
        owned=id
        vise.log("stockport: enabled set_default on "..tostring(id))
    end
    verify=true
end
vise.on_unload(function() pcall(undo) end)
vise.on_tick(function(dt)
    local toggle=vise.input.just_pressed("7") and vise.input.is_down("GRAVE")
    delay-=dt
    if not toggle and (delay>0 or (not first and not verify)) then return end
    delay=1
    local ok,err=pcall(step,toggle)
    if not ok then first=false verify=false vise.log("stockport: "..tostring(err)) end
end)
vise.log("stockport: room script loaded")



