-- MagicBulletProbe.lua
-- Mobile-first adaptive interface, explicit feature states and weapon diagnostics.
-- Weapon integration fingerprinted from ClientExport: tirerUneBalle (1003).
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local Http = game:GetService("HttpService")
local GuiService = game:GetService("GuiService")
local me = Players.LocalPlayer
local playerGui = me:WaitForChild("PlayerGui")
local old = playerGui:FindFirstChild("MobileAssist")
if old then old:Destroy() end

local defaults = {
    esp=false, highlight=false, box=false, name=false, distance=false,
    healthBar=false, healthText=false, tracer=false, skeleton=false,
    skeletonColor=1, tracerColor=1, boxColor=1, fovColor=1,
    rainbowSkeleton=false, rainbowTracer=false, rainbowBox=false,
    rainbowSpeed=8, espDistance=800, showFov=true, fov=200,
    magicVariant=1, silent=false, magic=true, aim=false, useFov=true, wallCheck=false, teamCheck=true,
    instant=false, smooth=55, aimDistance=250, aimPart=1,
    sticky=true, lockGrace=100, priority=1, showTarget=true,
    turnRate=240, deadZone=1,
    prediction=false, leadMs=100,
    targetMode=1, manual=false, floatingAim=false, profile=2,
    uiSize=2, showHelp=false, showDiagnostics=false,
    showAllies=false, allyColor=3, espTextSize=14, lineWidth=2,
    espTransparency=72, performance=true, visualFps=20,
    speed=false, walkSpeed=50, noclip=false, fly=false, flySpeed=60,
    vehicleFly=false, vehicleSpeed=80, invisible=false, void=false,
    rainbowOutfit=false, outfitSpeed=5, hideAccessories=false,
    lockNpc=false, zone=false, zoneRadius=25,
}
local cfg = {}
for k,v in pairs(defaults) do cfg[k]=v end
local limits = {
    magicVariant={1,2},
    rainbowSpeed={1,20}, espDistance={100,3000}, fov={30,500},
    smooth={0,100}, aimDistance={50,2000}, walkSpeed={16,150},
    flySpeed={5,150}, vehicleSpeed={5,200}, outfitSpeed={1,20},
    zoneRadius={5,100}, skeletonColor={1,6}, tracerColor={1,6},
    boxColor={1,6}, fovColor={1,6}, aimPart={1,3},
    lockGrace={0,500}, priority={1,3}, leadMs={0,300},
    targetMode={1,3}, profile={1,3}, allyColor={1,6},
    espTextSize={12,24}, lineWidth={1,4}, espTransparency={0,100}, visualFps={10,60},
    uiSize={1,3},
    turnRate={20,360}, deadZone={0,12},
}
local palette = {
    {"Pink",Color3.fromRGB(255,45,145)},
    {"Blue",Color3.fromRGB(60,160,255)},
    {"Green",Color3.fromRGB(75,230,145)},
    {"Red",Color3.fromRGB(255,80,85)},
    {"Purple",Color3.fromRGB(180,100,255)},
    {"White",Color3.fromRGB(240,240,250)},
}
local accent=Color3.fromRGB(255,45,145)
local activeFill=Color3.fromRGB(171,28,102)
local white=Color3.fromRGB(236,240,246)
local muted=Color3.fromRGB(174,184,204)
local connections, refreshers, records = {}, {}, {}
local restores = {}
local ignored={}
local manualTargetId=nil
local tabKeys={}
local runtimeFailed=false
local diagnostics={}
local playerConnections={}
local profileRefresh=nil
local targetStatus=nil
local validEnemy
local weaponStatus=nil
local integrateWeapon
local acquisition={seen=0,allies=0,range=0,screen=0,wall=0}
local weapon={target=nil, updated=0, fn=nil, original=nil, shots=0, message="OFF", attempted=false}
local function markCustom()
    cfg.profile=3
    if profileRefresh then profileRefresh() end
end
local reportError=function(err) warn(err) end
local stopped=false
local renderName="MobileAssistCamera"
local configFile="mobileassist_v2_config.json"
local function on(signal,fn)
    local c=signal:Connect(function(...)
        local args=table.pack(...)
        local ok,err=xpcall(function() fn(table.unpack(args,1,args.n)) end,debug.traceback)
        if not ok then reportError(err) end
    end)
    table.insert(connections,c)
    return c
end
local function make(class,props,parent)
    local o=Instance.new(class)
    for k,v in pairs(props) do o[k]=v end
    if o:IsA("GuiBase2d") then o.AutoLocalize=false end
    if o:IsA("GuiObject") then
        o.ZIndex=props.ZIndex or ((parent and parent:IsA("GuiObject")) and parent.ZIndex+1 or 1)
    end
    if o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox") then
        o.TextTransparency=0
        o.RichText=false
    end
    o.Parent=parent
    return o
end
local function corner(o,r)
    make("UICorner",{CornerRadius=UDim.new(0,r or 8)},o)
end
local function remember(o,key,value)
    local properties=restores[o]
    if not properties then properties={}; restores[o]=properties end
    if properties[key]==nil then properties[key]={value=o[key]} end
    o[key]=value
end
local function restore(o,key)
    local properties=restores[o]
    if not properties or not properties[key] then return end
    local value=properties[key].value
    properties[key]=nil
    if o.Parent then pcall(function() o[key]=value end) end
    if next(properties)==nil then restores[o]=nil end
end
local function restoreEverything()
    for o,properties in pairs(restores) do
        if o.Parent then
            for key,entry in pairs(properties) do
                pcall(function() o[key]=entry.value end)
            end
        end
    end
    table.clear(restores)
end
local gui=make("ScreenGui",{
    Name="MobileAssist",ResetOnSpawn=false,IgnoreGuiInset=true,
    DisplayOrder=100,AutoLocalize=false,ZIndexBehavior=Enum.ZIndexBehavior.Sibling,
},playerGui)
local overlay=make("Frame",{
    Size=UDim2.fromScale(1,1),BackgroundTransparency=1,BorderSizePixel=0,
},gui)
local fov=make("Frame",{
    AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),
    BackgroundTransparency=1,Size=UDim2.fromOffset(260,260),
},overlay)
corner(fov,10000)
local fovStroke=make("UIStroke",{Color=accent,Thickness=1},fov)
local window=make("Frame",{
    Size=UDim2.fromOffset(900,540),AnchorPoint=Vector2.new(.5,.5),
    Position=UDim2.fromScale(.5,.5),BackgroundColor3=Color3.fromRGB(17,12,22),
    BorderSizePixel=0,Active=true,ZIndex=20,ClipsDescendants=true,
},gui)
corner(window,12)
make("UIStroke",{Color=Color3.fromRGB(193,44,121),Thickness=1},window)
-- Keep decorative layers behind text and controls.
make("Frame",{Name="HeaderDivider",Position=UDim2.fromOffset(0,66),Size=UDim2.new(1,0,0,1),
    BackgroundColor3=Color3.fromRGB(47,58,79),BorderSizePixel=0},window)
local uiWidth,uiHeight=900,540
local safeTop=84
local lastViewport=nil
local lastUiSize=nil
local tabAccents={}
local navigation=nil
local diagnosticBox=nil
local toast=nil
local toastUntil=0
local labels={
    ["ESP Enabled"]="ESP Enabled", ["Highlight"]="Highlight",
    ["Box"]="Box",["Name"]="Name",["Health Bar"]="Health Bar",
    ["Health Text"]="Health Text",["Tracer"]="Tracer",["Skeleton"]="Skeleton",
    ["Couleur Skeleton"]="Skeleton Color",["Rainbow Skeleton"]="Rainbow Skeleton",
    ["Vitesse rainbow"]="Rainbow Speed",["Couleur Tracer"]="Tracer Color",
    ["Couleur Box"]="Box Color",["Rainbow Tracer"]="Rainbow Tracer",
    ["Rainbow Box"]="Rainbow Box",["ESP Distance"]="ESP Distance",
    ["Show FOV"]="Show FOV",["FOV Size (rayon pixels)"]="FOV Size",
    ["FOV Color"]="FOV Color",["Aimbot camera"]="Aimbot",
    ["Use FOV"]="Use FOV",["Wall Check"]="Wall Check",
    ["Team Check"]="Team Check",["Instant"]="Instant",
    ["Smooth (100 = plus lent)"]="Smoothness",["Max Distance"]="Max Distance",
    ["Aim Part"]="Aim Part",["Conserver la cible (Sticky Lock)"]="Sticky Lock",
    ["Tolerance perte de cible (ms)"]="Lost Target Grace (ms)",
    ["Priorite de cible"]="Target Priority",["Afficher cible verrouillee"]="Show Target",
    ["Avance de visee (ms)"]="Prediction Lead (ms)",
    ["Lock NPC (camera uniquement)"]="Include NPC Targets",["Zone sol (repere local)"]="Show Ground Zone",
    ["Speed Boost"]="Speed Boost",["WalkSpeed"]="WalkSpeed",
    ["Noclip"]="Noclip",["Fly (camera + joystick)"]="Fly (Camera + Joystick)",
    ["FlySpeed"]="FlySpeed",["Vehicle Fly"]="Vehicle Fly",
    ["Vehicle Fly Speed"]="Vehicle Fly Speed",["Skin Void (vue locale)"]="Void Skin (Local)",
    ["Rainbow Outfit (vue locale)"]="Rainbow Skin (Local)",
    ["Outfit Rainbow Speed"]="Rainbow Speed",
    ["Masquer accessoires 3D (local)"]="Hide Accessories (Local)",
    ["SAUVEGARDER CONFIG"]="Save Config",["CHARGER CONFIG"]="Load Config",
    ["REINITIALISER CONFIG"]="Reset All Settings",
    ["SUPPRIMER CONFIG FICHIER"]="Delete Saved Config",
    ["FERMER ET TOUT RESTAURER"]="Unload and Restore",
}
local function translate(label) return labels[label] or label end
local function text(parent,label,pos,size,fontSize,color)
    return make("TextLabel",{
        Text=translate(label),Position=pos,Size=size,BackgroundTransparency=1,TextWrapped=true,
        TextColor3=color or white,Font=Enum.Font.Gotham,
        TextSize=fontSize or 14,TextXAlignment=Enum.TextXAlignment.Left,
    },parent)
end
local title=text(window,"ASSIST / GUILD WARS",UDim2.fromOffset(18,8),
    UDim2.fromOffset(240,26),18)
title.Font=Enum.Font.GothamBold
title.Active=true
local subtitle=text(window,"V9 / "..me.DisplayName,UDim2.fromOffset(18,34),
    UDim2.fromOffset(240,18),12,muted)
local status=text(window,"Client controls ready",UDim2.fromOffset(190,508),
    UDim2.fromOffset(690,24),12,muted)
local function updateDiagnostics()
    if diagnosticBox then diagnosticBox.Text=table.concat(diagnostics,"\n\n") end
end
local function notify(message)
    status.Text=message
    table.insert(diagnostics,string.format("[%.1fs] %s",os.clock(),message))
    if #diagnostics>30 then table.remove(diagnostics,1) end
    updateDiagnostics()
    if toast then toast.Text=message; toast.Visible=true; toastUntil=os.clock()+4 end
end
reportError=function(err)
    notify("Error: "..tostring(err))
    warn("MobileAssist : "..tostring(err))
end
local function button(parent,label,pos,size,color)
    local b=make("TextButton",{
        Text=translate(label),Position=pos,Size=size,BackgroundColor3=color==accent and activeFill or color or Color3.fromRGB(31,35,45),
        TextColor3=white,Font=Enum.Font.GothamMedium,TextSize=13,TextWrapped=true,BorderSizePixel=0,
    },parent)
    corner(b,6)
    return b
end
local minimize=button(window,"-",UDim2.fromOffset(804,14),UDim2.fromOffset(34,30))
local close=button(window,"X",UDim2.fromOffset(846,14),UDim2.fromOffset(34,30))
local reopen=button(gui,"ASSIST",UDim2.fromOffset(12,75),UDim2.fromOffset(90,40),accent)
reopen.Visible=false
on(minimize.Activated,function() window.Visible=false; reopen.Visible=true end)
on(reopen.Activated,function() window.Visible=true; reopen.Visible=false end)
on(close.Activated,function() gui:Destroy() end)
toast=text(gui,"",UDim2.new(.5,0,1,-85),UDim2.new(1,-32,0,65),16)
toast.AnchorPoint=Vector2.new(.5,0); toast.TextXAlignment=Enum.TextXAlignment.Center
toast.BackgroundColor3=Color3.fromRGB(25,32,46); toast.BackgroundTransparency=.05
toast.ZIndex=100; toast.Visible=false; corner(toast,10)
local floating=button(gui,"Aim: OFF",UDim2.new(1,-156,0,90),UDim2.fromOffset(144,48))
floating.ZIndex=40
local modal=make("Frame",{Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.new(0,0,0),
    BackgroundTransparency=.3,Visible=false,Active=true,ZIndex=150},gui)
local dialog=make("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),
    Size=UDim2.new(.9,0,0,210),BackgroundColor3=Color3.fromRGB(25,32,46),BorderSizePixel=0},modal)
make("UISizeConstraint",{MaxSize=Vector2.new(480,210)},dialog)
corner(dialog,12)
local prompt=text(dialog,"",UDim2.fromOffset(16,12),UDim2.new(1,-32,0,105),17)
local yes=button(dialog,"Confirm",UDim2.new(.5,5,1,-70),UDim2.new(.5,-21,0,48),Color3.fromRGB(155,35,85))
local no=button(dialog,"Cancel",UDim2.new(0,16,1,-70),UDim2.new(.5,-21,0,48))
local pendingConfirmation=nil
local function confirm(message,fn)
    prompt.Text=message; pendingConfirmation=fn; modal.Visible=true
end
on(no.Activated,function() modal.Visible=false; pendingConfirmation=nil end)
on(yes.Activated,function()
    local fn=pendingConfirmation; pendingConfirmation=nil; modal.Visible=false
    if fn then fn() end
end)
local pages, nav={},{}
local tabNames={Visual="Visual",Combat="Combat",Farms="Farms",Player="Player",Skin="Skin",Misc="Misc"}
local tabOrder={"Visual","Combat","Farms","Player","Skin","Misc"}
local currentTab="Visual"
navigation=make("ScrollingFrame",{Position=UDim2.fromOffset(12,80),Size=UDim2.fromOffset(160,400),
    BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=3,CanvasSize=UDim2.new(),
    ScrollBarImageColor3=accent},window)
local function selectTab(name)
    currentTab=name
    subtitle.Text=tabNames[name].."  /  "..me.DisplayName
    for key,page in pairs(pages) do
        page.Visible=key==name
        nav[key].BackgroundColor3=key==name and activeFill or Color3.fromRGB(24,18,30)
        nav[key].TextColor3=key==name and white or muted
        if tabAccents[key] then tabAccents[key].Visible=key==name end
    end
end
for i,name in ipairs(tabOrder) do
    local b=button(navigation,tabNames[name],UDim2.fromOffset(14,80+(i-1)*65),UDim2.fromOffset(156,54))
    nav[name]=b
    b.TextSize=14
    tabAccents[name]=make("Frame",{Position=UDim2.new(.18,0,1,-2),Size=UDim2.new(.64,0,0,2),
        BorderSizePixel=0,BackgroundColor3=accent,Visible=false},b)
    local page=make("ScrollingFrame",{
        Position=UDim2.fromOffset(188,80),Size=UDim2.fromOffset(694,420),
        BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=4,
        ScrollBarImageColor3=accent,AutomaticCanvasSize=Enum.AutomaticSize.Y,
        CanvasSize=UDim2.new(),ScrollingDirection=Enum.ScrollingDirection.Y,
        Visible=false,
    },window)
    make("UIListLayout",{Padding=UDim.new(0,5),SortOrder=Enum.SortOrder.LayoutOrder},page)
    make("UIPadding",{PaddingRight=UDim.new(0,8),PaddingBottom=UDim.new(0,10)},page)
    pages[name]=page
    on(b.Activated,function() selectTab(name) end)
end
local rowOrders={}
local function row(tab,height)
    local page=pages[tab]
    rowOrders[tab]=(rowOrders[tab] or 0)+1
    local r=make("Frame",{
        Size=UDim2.new(1,0,0,height or 52),BorderSizePixel=0,
        BackgroundColor3=Color3.fromRGB(30,23,36),LayoutOrder=rowOrders[tab],
    },page)
    corner(r,9)
    return r
end
local function note(tab,message)
    local r=row(tab,0)
    r.AutomaticSize=Enum.AutomaticSize.Y
    local label=text(r,message,UDim2.fromOffset(14,12),UDim2.new(1,-28,0,0),13,muted)
    label.AutomaticSize=Enum.AutomaticSize.Y
    make("UIPadding",{PaddingBottom=UDim.new(0,24)},r)
    label.TextWrapped=true
    local function refresh() r.Visible=cfg.showHelp end
    table.insert(refreshers,refresh); refresh()
end
local function section(tab,label)
    local r=row(tab,30)
    r.BackgroundTransparency=1
    local heading=text(r,label,UDim2.fromOffset(2,8),UDim2.new(1,-4,0,26),13,muted)
    heading.Font=Enum.Font.GothamBold
end
local function registerKey(tab,key)
    tabKeys[tab]=tabKeys[tab] or {}; tabKeys[tab][key]=true
end
local function toggle(tab,label,key)
    registerKey(tab,key)
    local r=row(tab)
    local caption=text(r,label,UDim2.fromOffset(14,4),UDim2.new(1,-104,1,-8),14)
    local b=button(r,"",UDim2.new(1,-80,0,4),UDim2.fromOffset(66,44))
    local function refresh()
        b.Text=cfg[key] and "ON" or "OFF"
        b.BackgroundColor3=cfg[key] and activeFill or Color3.fromRGB(34,38,49)
        b.TextColor3=cfg[key] and Color3.fromRGB(255,220,238) or muted
    end
    table.insert(refreshers,refresh)
    refresh()
    on(b.Activated,function()
        cfg[key]=not cfg[key]
        if tab=="Visual" and cfg[key] then
            if key=="esp" then
                if not (cfg.highlight or cfg.box or cfg.name or cfg.distance or cfg.healthBar
                    or cfg.healthText or cfg.tracer or cfg.skeleton) then
                    cfg.box=true; cfg.name=true; cfg.highlight=true
                end
            elseif key=="highlight" or key=="box" or key=="name" or key=="distance"
                or key=="healthBar" or key=="healthText" or key=="tracer" or key=="skeleton" then
                cfg.esp=true
            end
        end
        if (key=="silent" or key=="magic") and cfg[key] and integrateWeapon then
            if not integrateWeapon() then
                cfg[key]=false
                notify("Weapon control unavailable: "..weapon.message)
            end
        end
        markCustom()
        for _,update in ipairs(refreshers) do update() end
    end)
end
local activeSlider=nil
local function slider(tab,label,key,minimum,maximum)
    registerKey(tab,key)
    local r=row(tab,86)
    local labelObject=text(r,"",UDim2.fromOffset(14,3),UDim2.new(1,-28,0,30),14)
    local track=make("Frame",{
        Position=UDim2.fromOffset(62,60),Size=UDim2.new(1,-124,0,6),
        BackgroundColor3=Color3.fromRGB(50,62,84),BorderSizePixel=0,
    },r)
    corner(track,6)
    local fill=make("Frame",{Size=UDim2.fromScale(0,1),BackgroundColor3=accent,BorderSizePixel=0},track)
    corner(fill,6)
    local knob=make("Frame",{
        AnchorPoint=Vector2.new(.5,.5),Size=UDim2.fromOffset(16,16),
        Position=UDim2.fromScale(0,.5),BackgroundColor3=white,BorderSizePixel=0,
    },track)
    corner(knob,12)
    local hit=make("TextButton",{
        Text="",BackgroundTransparency=1,Position=UDim2.fromOffset(58,34),
        Size=UDim2.new(1,-116,0,48),
    },r)
    local function refresh()
        local ratio=(cfg[key]-minimum)/(maximum-minimum)
        labelObject.Text=translate(label).." : "..tostring(cfg[key])
        fill.Size=UDim2.fromScale(ratio,1)
        knob.Position=UDim2.fromScale(ratio,.5)
    end
    local function update(x)
        local width=track.AbsoluteSize.X
        if width<=0 then return end
        local ratio=math.clamp((x-track.AbsolutePosition.X)/width,0,1)
        cfg[key]=math.floor(minimum+(maximum-minimum)*ratio+.5)
        markCustom()
        refresh()
    end
    local minus=button(r,"−",UDim2.fromOffset(8,36),UDim2.fromOffset(44,44))
    local plus=button(r,"+",UDim2.new(1,-52,0,36),UDim2.fromOffset(44,44))
    local step=math.max(1,math.floor((maximum-minimum)/100))
    on(minus.Activated,function() cfg[key]=math.clamp(cfg[key]-step,minimum,maximum); markCustom(); refresh() end)
    on(plus.Activated,function() cfg[key]=math.clamp(cfg[key]+step,minimum,maximum); markCustom(); refresh() end)
    table.insert(refreshers,refresh)
    refresh()
    on(hit.InputBegan,function(input)
        if input.UserInputType==Enum.UserInputType.Touch
            or input.UserInputType==Enum.UserInputType.MouseButton1 then
            if activeSlider then activeSlider.page.ScrollingEnabled=true end
            activeSlider={input=input,page=pages[tab],update=update}
            pages[tab].ScrollingEnabled=false
            update(input.Position.X)
        end
    end)
end
local function choice(tab,label,key,options)
    registerKey(tab,key)
    local r=row(tab,56)
    text(r,label,UDim2.fromOffset(14,4),UDim2.new(.54,-22,1,-8),14)
    local b=button(r,"",UDim2.new(.54,0,0,6),UDim2.new(.46,-14,0,44),accent)
    local function refresh() b.Text=options[cfg[key]] end
    table.insert(refreshers,refresh)
    refresh()
    on(b.Activated,function() cfg[key]=cfg[key]%#options+1; markCustom(); refresh() end)
end
local function action(tab,label,callback,color)
    local r=row(tab,50)
    local b=button(r,label,UDim2.fromOffset(0,0),UDim2.fromScale(1,1),color)
    on(b.Activated,function()
        if label=="SUPPRIMER CONFIG FICHIER" then
            confirm("Delete the saved config file?",callback)
        elseif label=="REINITIALISER CONFIG" then
            confirm("Reset all settings?",callback)
        else callback() end
    end)
    return r
end
toggle("Visual","ESP Enabled","esp")
for _,entry in ipairs({
    {"Highlight","highlight"},{"Box","box"},{"Name","name"},
    {"Distance","distance"},{"Health Bar","healthBar"},
    {"Health Text","healthText"},{"Tracer","tracer"},{"Skeleton","skeleton"},
}) do toggle("Visual",entry[1],entry[2]) end
local colorNames={}
for i,entry in ipairs(palette) do colorNames[i]=entry[1] end
choice("Visual","Couleur Skeleton","skeletonColor",colorNames)
toggle("Visual","Rainbow Skeleton","rainbowSkeleton")
slider("Visual","Vitesse rainbow","rainbowSpeed",1,20)
choice("Visual","Couleur Tracer","tracerColor",colorNames)
choice("Visual","Couleur Box","boxColor",colorNames)
toggle("Visual","Rainbow Tracer","rainbowTracer")
toggle("Visual","Rainbow Box","rainbowBox")
slider("Visual","ESP Distance","espDistance",100,3000)
toggle("Combat","Show FOV","showFov")
slider("Combat","FOV Size (rayon pixels)","fov",30,500)
choice("Combat","FOV Color","fovColor",colorNames)
toggle("Combat","Aimbot camera","aim")
toggle("Combat","Silent Aim","silent")
toggle("Combat","Magic Bullet (experimental)","magic")
toggle("Combat","Use FOV","useFov")
toggle("Combat","Wall Check","wallCheck")
toggle("Combat","Team Check","teamCheck")
toggle("Combat","Instant","instant")
slider("Combat","Smooth (100 = plus lent)","smooth",0,100)
slider("Combat","Max Distance","aimDistance",50,2000)
choice("Combat","Aim Part","aimPart",{"Head","Torso","Closest"})
slider("Farms","Ground Zone Radius","zoneRadius",5,100)
toggle("Farms","Lock NPC (camera uniquement)","lockNpc")
toggle("Farms","Zone sol (repere local)","zone")
note("Farms","Auto Farm is unavailable without the game objective and reward logic.")
toggle("Player","Speed Boost","speed")
slider("Player","WalkSpeed","walkSpeed",16,150)
toggle("Player","Noclip","noclip")
toggle("Player","Fly (camera + joystick)","fly")
slider("Player","FlySpeed","flySpeed",5,150)
toggle("Player","Vehicle Fly","vehicleFly")
slider("Player","Vehicle Fly Speed","vehicleSpeed",5,200)
note("Player","Fly: use + / - to ascend or descend. Vehicles use their joystick. Server corrections may apply.")
toggle("Skin","Invisible (Local)","invisible")
toggle("Skin","Skin Void (vue locale)","void")
toggle("Skin","Rainbow Outfit (vue locale)","rainbowOutfit")
slider("Skin","Outfit Rainbow Speed","outfitSpeed",1,20)
toggle("Skin","Masquer accessoires 3D (local)","hideAccessories")
note("Skin","Named outfits need the corresponding clothing asset IDs.")
note("Skin","Local appearance effects do not change what other players see.")
local function refreshAll() for _,fn in ipairs(refreshers) do fn() end end
-- MOBILEASSIST WEAPON INTEGRATION BEGIN
local weaponApi={
    gc=getgc,
    constants=getconstants or (debug and debug.getconstants),
    hook=hookfunction,
    upvalue=getupvalue or (debug and debug.getupvalue),
    upvalues=getupvalues or (debug and debug.getupvalues),
}
local function weaponState(message)
    local changed=weapon.message~=message
    weapon.message=message
    if changed then notify("Weapon: "..message) end
    if weaponStatus then
        weaponStatus.Text="SHOT CONTROLS / "..message.."\nRedirected calls: "..weapon.shots.." (not confirmed hits)"
    end
end
local function weaponUpvalue(fn,index)
    if type(weaponApi.upvalue)~="function" then return nil end
    local result=table.pack(pcall(weaponApi.upvalue,fn,index))
    if not result[1] then return nil end
    -- Lua debug.getupvalue returns name,value; executor variants return value.
    if result.n>=3 and type(result[2])=="string" then return result[3] end
    return result[2]
end
-- Bounded observations of the game's own raycast results; no extra shots.
local probe={status="Not installed",traces={},pending={},sequence=0,errors=0,
    helper=nil,original=nil,hitboxes=nil,scopes=setmetatable({},{__mode="k"})}
local function probeFunctionInfo(fn)
    local info={}
    if debug and type(debug.info)=="function" then
        local ok,source,line,name=pcall(debug.info,fn,"sln")
        if ok then
            info.source=type(source)=="string" and source:sub(1,180) or false
            info.line=type(line)=="number" and line or false
            info.name=type(name)=="string" and name:sub(1,80) or false
        end
    end
    local ok,values=pcall(weaponApi.constants,fn)
    local present={}
    if ok and type(values)=="table" then
        local count=0
        for _,value in pairs(values) do
            count=count+1
            if type(value)=="string" then present[value]=true end
        end
        info.constantCount=count
    else info.constantsUnavailable=true end
    local terms={"FilterDescendantsInstances","Armor_","couvre","lancerRayon","Raycast",
        "FireServer","sortie","pieces","Bloque","Origin","Direction","rayon","rayonCamera"}
    info.terms={}
    for _,term in ipairs(terms) do if present[term] then table.insert(info.terms,term) end end
    return info,present
end
local function probeRayMatch(info,constants,rootSource)
    if constants.Armor_ and constants.couvre and constants.lancerRayon then return "constants" end
    if info.name=="rayonVisible" and info.line==868 and type(rootSource)=="string"
        and info.source==rootSource then return "verified_debug_identity" end
    return nil
end
local function discoverProbe(root)
    probe.rayMatchMethod=nil
    probe.generation=(probe.generation or 0)+1
    local rootInfo=probeFunctionInfo(root)
    local report={method="bounded live upvalue graph",generation=probe.generation,time=os.clock(),
        rootSource=rootInfo.source,rayMatchMethods={},functions={},rootSlots={},
        rayCandidates={},dispatchCandidates={},remoteCandidates={},truncated=false,
        batchApi=type(weaponApi.upvalues)=="function"}
    local queue={{fn=root,path="projectile",depth=0}}
    local seen={[root]=true}
    local rays,dispatches,remotes,maps={},{},{},{}
    local rayPaths,dispatchPaths,remotePaths,mapDepths={},{},{},{}
    local function enqueue(fn,path,depth)
        if type(fn)~="function" or seen[fn] then return end
        if #queue>=24 then report.truncated=true;return end
        seen[fn]=true;table.insert(queue,{fn=fn,path=path,depth=depth})
    end
    local function valueAt(t,key)
        local value=rawget(t,key)
        if value~=nil then return value end
        local ok,result=pcall(function()return t[key]end)
        return ok and result or nil
    end
    local function addRemote(value,path)
        if typeof(value)~="Instance" then return end
        local ok,isRemote=pcall(function()return value:IsA("RemoteEvent") or value:IsA("UnreliableRemoteEvent")end)
        if ok and isRemote and not remotePaths[value] then
            remotePaths[value]=path;table.insert(remotes,value)
            table.insert(report.remoteCandidates,{path=path,name=value.Name,class=value.ClassName})
        end
    end
    local index=1
    while index<=#queue and index<=24 do
        local node=queue[index];index=index+1
        local info,constants=probeFunctionInfo(node.fn)
        info.path=node.path;info.depth=node.depth;table.insert(report.functions,info)
        local rayMatch=probeRayMatch(info,constants,report.rootSource)
        if rayMatch and not rayPaths[node.fn] then
            report.rayMatchMethods[node.path]=rayMatch
            rayPaths[node.fn]=node.path;table.insert(rays,node.fn)
            table.insert(report.rayCandidates,node.path)
        end
        if node.depth<2 then
            local slots={}
            local batchOk,batch=false,nil
            if type(weaponApi.upvalues)=="function" then batchOk,batch=pcall(weaponApi.upvalues,node.fn) end
            if batchOk and type(batch)=="table" then
                for slot,value in pairs(batch) do
                    if type(slot)=="number" and slot>=1 and slot<=32 and slot%1==0 then slots[slot]=value end
                end
            end
            if next(slots)==nil then
                for slot=1,32 do slots[slot]=weaponUpvalue(node.fn,slot) end
            end
            for slot=1,32 do
                local value=slots[slot]
                if value~=nil then
                    local path=node.path..".upvalue["..slot.."]"
                    local summary={index=slot,type=typeof(value)}
                    if type(value)=="function" then
                        local description=probeFunctionInfo(value)
                        summary.fn=description
                        enqueue(value,path,node.depth+1)
                    elseif type(value)=="table" and typeof(value)~="Instance" then
                        summary.knownFields={}
                        for _,key in ipairs({"sortie","Fire","pieces","fiche","modele"}) do
                            local field=valueAt(value,key)
                            if field~=nil then summary.knownFields[key]=typeof(field) end
                            if key=="sortie" and type(field)=="function" and not dispatchPaths[field] then
                                dispatchPaths[field]=path..".sortie";table.insert(dispatches,field)
                                table.insert(report.dispatchCandidates,path..".sortie")
                            elseif key=="Fire" then addRemote(field,path..".Fire")
                            elseif key=="pieces" and type(field)=="table" and not mapDepths[value] then
                                mapDepths[value]=node.depth;table.insert(maps,value)
                            end
                        end
                    elseif typeof(value)=="Instance" then
                        if value.Name=="Fire" then addRemote(value,path) end
                        summary.class=value.ClassName
                        if value:IsA("Folder") then
                            local ok,child=pcall(function()return value:FindFirstChild("Fire")end)
                            if ok and child then
                                summary.fireChildClass=child.ClassName
                                addRemote(child,path..".Fire")
                            end
                        end
                    end
                    if node.depth==0 then table.insert(report.rootSlots,summary) end
                end
            end
        end
    end
    local hitboxes=nil
    local lowest=math.huge
    for _,value in ipairs(maps)do
        if mapDepths[value]<lowest then hitboxes=value;lowest=mapDepths[value]
        elseif mapDepths[value]==lowest then hitboxes=nil end
    end
    report.hitboxMapFound=hitboxes~=nil
    report.rayStatus=#rays==1 and "unique" or (#rays==0 and "not_found" or "ambiguous")
    report.dispatchStatus=#dispatches==1 and "unique" or (#dispatches==0 and "not_found" or "ambiguous")
    report.remoteStatus=#remotes==1 and "unique" or (#remotes==0 and "not_found" or "ambiguous")
    probe.discovery=report
    return #rays==1 and rays[1] or nil,hitboxes,
        #dispatches==1 and dispatches[1] or nil,#remotes==1 and remotes[1] or nil
end
local function probeVector(v)
    if typeof(v)~="Vector3" then return false end
    return {x=v.X,y=v.Y,z=v.Z}
end
local function probeFailure(err)
    probe.errors=probe.errors+1
    if probe.errors<=3 then notify("Probe: "..tostring(err)) end
end
local function probeRecordRay(trace,origin,direction,hit)
    if #trace.rays>=6 then trace.raysTruncated=true; return end
    local ray={origin=probeVector(origin),direction=probeVector(direction),hit=false,targetHit=false}
    if hit then
        local instance=hit.Instance
        ray.hit=instance~=nil
        ray.position=probeVector(hit.Position)
        if instance then
            ray.part=instance.Name
            ray.path=instance:GetFullName()
            local target=trace.targetCharacter
            ray.targetHit=target~=nil and instance:IsDescendantOf(target)
            local pieces=probe.hitboxes and probe.hitboxes.pieces
            local entry=type(pieces)=="table" and pieces[instance]
            if type(entry)=="table" then
                ray.proxy=true
                ray.proxyPart=entry.name
                ray.targetHit=ray.targetHit or entry.char==target
            end
        end
    end
    table.insert(trace.rays,ray)
    if ray.targetHit then trace.targetHitObserved=true end
    trace.lastTargetPosition=ray.targetHit and hit.Position or nil
end
local function probeRecordDispatch(trace,...)
    local args=table.pack(...)
    local target=args[3]
    local expected=trace.targetCharacter
    local identifier=expected and expected:GetAttribute("BrouillardId")
    trace.dispatch={observed=true,argumentCount=args.n,
        origin=probeVector(args[1]),direction=probeVector(args[2]),
        targetIdentifierType=typeof(target),targetMatched=expected~=nil and
            (target==expected or (identifier~=nil and target==identifier)),
        hitPart=type(args[4])=="string" and args[4] or false,
        impact=probeVector(args[5]),
        pelletIndex=type(args[9])=="number" and args[9] or false,
        shotNumber=type(args[10])=="number" and args[10] or false,
        cameraOrigin=probeVector(args[11]),cameraDirection=probeVector(args[12]),
        referencePosition=probeVector(args[13])}
end
local function installDispatchObserver(dispatch,remote)
    if type(dispatch)~="function" or typeof(remote)~="Instance" or not (remote:IsA("RemoteEvent") or remote:IsA("UnreliableRemoteEvent")) then
        probe.dispatchStatus="Native dispatch observer unavailable"; return
    end
    local original
    local function replacement(callback,receiver,...)
        local scope=not stopped and probe.scopes[coroutine.running() or weapon]
        if scope and receiver==remote then
            local ok,err=pcall(probeRecordDispatch,scope,...)
            if not ok then probeFailure(err) end
        end
        return original(callback,receiver,...)
    end
    local ok,result=pcall(weaponApi.hook,dispatch,replacement)
    if not ok or type(result)~="function" then probe.dispatchStatus="Native dispatch observer failed"; return end
    original=result
    probe.dispatchHelper=dispatch;probe.dispatchOriginal=original
    probe.dispatchStatus="Observing native Fire dispatch arguments"
end
local function installProbe(helper,hitboxes)
    if probe.helper then return end
    if type(helper)~="function" then probe.status="Native raycast helper unavailable"; return end
    local info,constants=probeFunctionInfo(helper)
    local match=probeRayMatch(info,constants,probe.discovery and probe.discovery.rootSource)
    if not match then probe.status="Native helper signature mismatch"; return end
    probe.rayMatchMethod=match
    local original
    local function replacement(origin,direction,...)
        local scope=not stopped and probe.scopes[coroutine.running() or weapon]
        if not scope then return original(origin,direction,...) end
        local results=table.pack(original(origin,direction,...))
        local success,err=pcall(probeRecordRay,scope,origin,direction,results[1])
        if not success then probeFailure(err) end
        return table.unpack(results,1,results.n)
    end
    local success,result=pcall(weaponApi.hook,helper,replacement)
    if not success or type(result)~="function" then probe.status="Native helper observation failed"; return end
    original=result
    probe.helper=helper; probe.original=original; probe.hitboxes=hitboxes
    probe.status="Observing native raycast results"
end
local function installOcclusionCorrection(root)
    local candidates={}
    for slot=1,32 do
        local value=weaponUpvalue(root,slot)
        if type(value)=="table" then
            local ok,fn=pcall(function()return value.Bloque end)
            if ok and type(fn)=="function" then candidates[fn]=true end
        end
    end
    local candidate,count=nil,0
    for fn in pairs(candidates)do candidate=fn;count=count+1 end
    probe.occlusionStatus=count==0 and "not_found" or "ambiguous"
    if count~=1 then return end
    local original
    local function replacement(character,position,...)
        local results=table.pack(original(character,position,...))
        local scope=not stopped and probe.scopes[coroutine.running() or weapon]
        if scope and scope.magicCorrection and character==me.Character
            and typeof(position)=="Vector3" and scope.lastTargetPosition
            and (position-scope.lastTargetPosition).Magnitude<.05 then
            scope.occlusion={observed=true,blocked=results[1]~=nil and results[1]~=false,
                corrected=false,position=probeVector(position)}
            if results[1] then
                scope.occlusion.obstaclePosition=probeVector(results[1].Position)
                scope.occlusion.corrected=true
                results[1]=nil
            end
        end
        return table.unpack(results,1,results.n)
    end
    local ok,result=pcall(weaponApi.hook,candidate,replacement)
    if not ok or type(result)~="function" then probe.occlusionStatus="hook_failed";return end
    original=result;probe.occlusionHelper=candidate;probe.occlusionOriginal=original
    probe.occlusionStatus="scoped_correction_installed"
end
local function restoreProbe()
    if probe.occlusionHelper and probe.occlusionOriginal then
        local ok,err=pcall(weaponApi.hook,probe.occlusionHelper,probe.occlusionOriginal)
        if not ok then probeFailure(err) end
    end
    probe.occlusionHelper=nil;probe.occlusionOriginal=nil
    if probe.dispatchHelper and probe.dispatchOriginal then
        local ok,err=pcall(weaponApi.hook,probe.dispatchHelper,probe.dispatchOriginal)
        if not ok then probeFailure(err) end
    end
    probe.dispatchHelper=nil;probe.dispatchOriginal=nil
    if probe.helper and probe.original then
        local ok,err=pcall(weaponApi.hook,probe.helper,probe.original)
        if not ok then probeFailure(err) end
    end
    probe.helper=nil;probe.original=nil;probe.hitboxes=nil
    for _,item in ipairs(probe.pending)do item.trace.sampleStatus="probe_reset" end
    table.clear(probe.scopes);table.clear(probe.pending)
end
local function probeAttributes(object)
    local result={present=object~=nil}
    if not object then return result end
    for _,key in ipairs({"InSafeZone","PvPSafe","GarageSafe","EnEssai","EnTuto","Downed",
        "InFarmZone","CibleEssai","Downable","SansKO"})do
        local ok,value=pcall(function()return object:GetAttribute(key)end)
        if ok and type(value)=="boolean" then result[key]=value end
    end
    local ok,owner=pcall(function()return object:GetAttribute("TutoOwner")end)
    if ok and owner~=nil then
        result.tutorialOwnerPresent=true;result.tutorialOwnerMatchesLocal=owner==me.UserId
    end
    return result
end
local function probeProtections(character,humanoid)
    local player=character and Players:GetPlayerFromCharacter(character)
    return {shooterCharacter=probeAttributes(me.Character),shooterPlayer=probeAttributes(me),
        targetCharacter=probeAttributes(character),targetPlayer=probeAttributes(player),
        targetSeated=humanoid~=nil and humanoid.SeatPart~=nil}
end
local function beginProbe(context,copy,direction)
    probe.sequence=probe.sequence+1
    local target=weapon.target
    local character=target and target.character
    local humanoid=character and character:FindFirstChildOfClass("Humanoid")
    local fire=weapon.state and weapon.state.fiche and weapon.state.fiche.Fire
    local trace={magicCorrection=cfg.magic,id=probe.sequence,time=os.clock(),generation=probe.generation,
        observers={rays=probe.status,dispatch=probe.dispatchStatus},
        clientProtectionAttributes=probeProtections(character,humanoid),
        variant=cfg.magicVariant==2 and "relocated_camera" or "preserved_camera",
        target=target and target.label or false,targetCharacter=character,
        targetDistance=target and target.distance or false,
        originalOrigin=probeVector(context.rayon.Origin),origin=probeVector(copy.rayon.Origin),
        originalCameraOrigin=probeVector(context.rayonCamera and context.rayonCamera.Origin),
        cameraOrigin=probeVector(copy.rayonCamera and copy.rayonCamera.Origin),
        cameraDirection=probeVector(copy.rayonCamera and copy.rayonCamera.Direction),
        direction=probeVector(direction),rays={},targetHitObserved=false,
        weaponMode=fire and fire.Mode or false,pellets=fire and fire.Pellets or false,
        healthBefore=humanoid and humanoid.Health or false,healthAfter=false,
        healthDropObserved=false,sampleStatus="pending",shotReturned=false,dispatch={observed=false}}
    -- Runtime objects remain private and are stripped from JSON snapshots.
    table.insert(probe.pending,{trace=trace,humanoid=humanoid,due=os.clock()+1.5})
    if #probe.pending>24 then
        probe.pending[1].trace.sampleStatus="queue_limit"
        table.remove(probe.pending,1)
    end
    table.insert(probe.traces,trace)
    if #probe.traces>12 then table.remove(probe.traces,1) end
    return trace
end
local function sampleProbe()
    local now=os.clock()
    for i=#probe.pending,1,-1 do
        local item=probe.pending[i]
        if now>=item.due then
            local h=item.humanoid
            if h and h.Parent then
                item.trace.healthAfter=h.Health
                item.trace.healthDropObserved=type(item.trace.healthBefore)=="number" and h.Health<item.trace.healthBefore
                item.trace.sampleStatus="sampled"
            else item.trace.sampleStatus="target_removed" end
            table.remove(probe.pending,i)
        end
    end
end
local function probeSnapshot()
    local traces={}
    for _,trace in ipairs(probe.traces) do
        local copy={}
        for key,value in pairs(trace) do if key~="targetCharacter" and key~="lastTargetPosition" then copy[key]=value end end
        table.insert(traces,copy)
    end
    return {status=probe.status,dispatchStatus=probe.dispatchStatus,generation=probe.generation,
        occlusionStatus=probe.occlusionStatus,installations=probe.installations,discovery=probe.discovery,errors=probe.errors,traces=traces,
        healthObservation="Observed client Humanoid.Health; server authority and damage attribution are not established.",
        expectedNativeRays="Two or more per projectile; includes camera and muzzle collision checks."}
end
local function weaponTransform(context,direction)
    if stopped or runtimeFailed or not (cfg.silent or cfg.magic) then return nil end
    local target=weapon.target
    if not target or os.clock()-weapon.updated>.25 then return nil end
    local part,character=target.part,target.character
    if not part or not part.Parent or not character or not character.Parent then return nil end
    local humanoid=character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health<=0 then return nil end
    local owner=Players:GetPlayerFromCharacter(character)
    if owner==me or (owner and (not validEnemy(owner)
        or (cfg.manual and manualTargetId~=owner.UserId))) then return nil end
    if cfg.manual and not owner then return nil end
    if type(context)~="table" or typeof(context.rayon)~="Ray"
        or typeof(context.depart)~="Vector3" or typeof(context.tete)~="Vector3"
        or typeof(direction)~="Vector3" then return nil end
    -- hookfunction can replace the target closure's own upvalues. Keep the
    -- verified game state captured before installing the replacement.
    local state=weapon.state
    if type(state)~="table" or type(state.fiche)~="table" then return nil end
    if not weapon.characterState or weapon.characterState.modele~=me.Character then return nil end
    local fire,damage=state.fiche.Fire,state.fiche.Damage
    if type(fire)~="table" or fire.Mode=="Rocket" then return nil end
    local destination=part.Position
    if cfg.prediction then destination=destination+part.AssemblyLinearVelocity*(cfg.leadMs/1000) end
    local origin=context.rayon.Origin
    local delta=destination-origin
    if delta.Magnitude<.01 then return nil end
    if type(damage)~="table" or type(damage.Range)~="number" then return nil end
    -- Preserve the weapon range even when the experimental origin is moved.
    if delta.Magnitude>math.min(cfg.aimDistance,damage.Range) then return nil end
    local unit=delta.Unit
    local copy=table.clone(context)
    if cfg.magic then
        local size=part.Size
        local clearance=math.max(size.X,size.Y,size.Z)*.5+.25
        origin=destination-unit*clearance
        copy.depart=origin
        copy.tete=origin
        if cfg.magicVariant==2 then copy.rayonCamera=Ray.new(origin,unit) end
    end
    copy.rayon=Ray.new(origin,unit)
    return copy,unit
end
integrateWeapon=function()
    weapon.attempted=true
    if weapon.fn then
        if not probe.helper and not probe.dispatchHelper then
            weaponState("Probe not ready; copy the verification report without firing")
            return false
        end
        return true
    end
    if type(weaponApi.gc)~="function" or type(weaponApi.constants)~="function"
        or type(weaponApi.hook)~="function" or type(weaponApi.upvalue)~="function" then
        weaponState("Missing getgc / getconstants / hookfunction / getupvalue")
        return false
    end
    local ok,objects=pcall(weaponApi.gc,true)
    if not ok or type(objects)~="table" then weaponState("Function scan failed"); return false end
    local required={"fiche","outil","rayon","depart","tete","rayonCamera",
        "numeroTir","surVitre","BrouillardId","impactSurVoiture","tirQuartier"}
    local found=nil
    for _,candidate in pairs(objects) do
        if type(candidate)=="function" then
            local success,constants=pcall(weaponApi.constants,candidate)
            if success and type(constants)=="table" then
                local present={}
                for _,value in pairs(constants) do
                    if type(value)=="string" then present[value]=true end
                end
                local matches=true
                for _,value in ipairs(required) do if not present[value] then matches=false; break end end
                if matches then
                    local state=weaponUpvalue(candidate,1)
                    local characterState=weaponUpvalue(candidate,2)
                    if type(state)=="table" and type(characterState)=="table"
                        and characterState.modele==me.Character and me.Character~=nil then
                        if found and found~=candidate then
                            weaponState("Ambiguous weapon functions; integration stopped"); return false
                        end
                        found=candidate
                    end
                end
            end
        end
    end
    if not found then weaponState("Weapon not found: equip a gun, then enable the shot control again"); return false end
    local verifiedState=weaponUpvalue(found,1)
    local verifiedCharacter=weaponUpvalue(found,2)
    local raycastHelper,hitboxState,dispatchHelper,fireRemote=discoverProbe(found)
    installOcclusionCorrection(found)
    local original
    local function replacement(context,direction,...)
        if original==nil then error("Weapon hook installed without original function") end
        local success,copy,unit=pcall(weaponTransform,context,direction)
        if not success then
            cfg.silent=false; cfg.magic=false
            weapon.target=nil
            weaponState("Integration error; shot controls disabled")
            warn("MobileAssist weapon: "..tostring(copy))
        elseif copy then
            weapon.shots=weapon.shots+1
            local traced,trace=pcall(beginProbe,context,copy,unit)
            if not traced then probeFailure(trace); return original(copy,unit,...) end
            local key=coroutine.running() or weapon
            local previous=probe.scopes[key]
            probe.scopes[key]=trace
            local results=table.pack(pcall(original,copy,unit,...))
            probe.scopes[key]=previous
            trace.shotReturned=results[1]
            if not results[1] then error(results[2],0) end
            return table.unpack(results,2,results.n)
        end
        return original(context,direction,...)
    end
    local success,result=pcall(weaponApi.hook,found,replacement)
    if not success or type(result)~="function" then weaponState("Weapon hook failed"); return false end
    original=result
    weapon.fn=found; weapon.original=original
    weapon.state=verifiedState; weapon.characterState=verifiedCharacter
    installProbe(raycastHelper,hitboxState)
    installDispatchObserver(dispatchHelper,fireRemote)
    probe.installations=probe.installations or {}
    table.insert(probe.installations,{generation=probe.generation,time=os.clock(),rayStatus=probe.status,
        dispatchStatus=probe.dispatchStatus,rayMatchMethod=probe.rayMatchMethod,
        fireClass=fireRemote and fireRemote.ClassName or false})
    if #probe.installations>4 then table.remove(probe.installations,1)end
    if not probe.helper and not probe.dispatchHelper then
        cfg.magic=false;cfg.silent=false
        for _,refresh in ipairs(refreshers)do refresh()end
        notify("No native observer found. Copy Verification Report in Misc; firing is not needed.")
    end
    weaponState("Hook installed; server impacts unverified")
    return true
end
local function restoreWeapon()
    restoreProbe()
    weapon.target=nil
    cfg.silent=false; cfg.magic=false
    if weapon.fn and weapon.original then
        local ok,err=pcall(weaponApi.hook,weapon.fn,weapon.original)
        if not ok then warn("MobileAssist weapon restore: "..tostring(err)) end
    end
    weapon.fn=nil; weapon.original=nil
    weapon.state=nil; weapon.characterState=nil
end
local scanRow=action("Misc","Retry Weapon Detection",function()
    local silent,magic=cfg.silent,cfg.magic
    restoreWeapon()
    weapon.attempted=false
    if integrateWeapon() then cfg.silent=silent; cfg.magic=magic end
    for _,refresh in ipairs(refreshers) do refresh() end
end,accent)
choice("Misc","Magic Test Variant","magicVariant",{"Keep real camera ray","Relocate camera ray"})
-- MOBILEASSIST WEAPON INTEGRATION END
on(floating.Activated,function()
    cfg.aim=not cfg.aim
    markCustom()
    refreshAll(); notify(cfg.aim and "Aimbot enabled." or "Aimbot disabled.")
end)
toggle("Misc","Floating Aim Button","floatingAim")
choice("Farms","Target Type","targetMode",{"Players","NPC","Players + NPCs"})
toggle("Visual","Show Allies","showAllies")
choice("Visual","Ally Color","allyColor",colorNames)
slider("Visual","ESP Text Size","espTextSize",12,24)
slider("Visual","Line Thickness","lineWidth",1,4)
slider("Visual","Highlight Transparency (%)","espTransparency",0,100)
toggle("Misc","Performance Mode","performance")
slider("Misc","Visual Update Rate (Hz)","visualFps",10,60)
note("Misc","Performance mode limits visual updates. Camera aiming runs every frame.")
action("Misc","SAUVEGARDER CONFIG",function()
    if type(writefile)~="function" then notify("File saving is unavailable in this environment."); return end
    local ok,err=pcall(function() writefile(configFile,Http:JSONEncode({version=3,settings=cfg,ignored=ignored})) end)
    notify(ok and "Config saved." or ("Save error: "..tostring(err)))
end,Color3.fromRGB(50,155,90))
action("Misc","CHARGER CONFIG",function()
    if type(readfile)~="function" then notify("File reading is unavailable in this environment."); return end
    local ok,data=pcall(function() return Http:JSONDecode(readfile(configFile)) end)
    if not ok or type(data)~="table" or (data.version~=2 and data.version~=3) or type(data.settings)~="table" then
        notify("Config is missing, invalid or incompatible."); return
    end
    for key,default in pairs(defaults) do
        local value=data.settings[key]
        if type(value)==type(default) then
            if type(value)=="boolean" then cfg[key]=value
            elseif value==value and value~=math.huge and value~=-math.huge then
                local bound=limits[key]
                cfg[key]=bound and math.clamp(math.floor(value+.5),bound[1],bound[2]) or default
            end
        end
    end
    table.clear(ignored)
    if type(data.ignored)=="table" then
        for id,value in pairs(data.ignored) do
            if type(id)=="string" and id:match("^%d+$") and value==true then ignored[id]=true end
        end
    end
    cfg.manual=false; manualTargetId=nil
    refreshAll(); notify("Config loaded.")
end,Color3.fromRGB(55,110,190))
action("Misc","REINITIALISER CONFIG",function()
    for key,value in pairs(defaults) do cfg[key]=value end
    table.clear(ignored); manualTargetId=nil
    refreshAll(); notify("Settings reset. Saved file kept.")
end,Color3.fromRGB(160,55,65))
action("Misc","SUPPRIMER CONFIG FICHIER",function()
    if type(delfile)~="function" then notify("File deletion is unavailable."); return end
    local ok,err=pcall(function() delfile(configFile) end)
    notify(ok and "Saved config deleted." or ("Delete failed: "..tostring(err)))
end)
note("Misc","Saving requires file read/write support in this environment.")
action("Misc","FERMER ET TOUT RESTAURER",function() gui:Destroy() end)
choice("Misc","Menu Size","uiSize",{"Compact","Reference","Large"})
toggle("Misc","Show Detailed Help","showHelp")
toggle("Misc","Show Diagnostics","showDiagnostics")
local diagnosticRow=row("Misc",210)
diagnosticBox=make("TextBox",{Position=UDim2.fromOffset(8,8),Size=UDim2.new(1,-16,1,-16),
    BackgroundColor3=Color3.fromRGB(18,16,22),TextColor3=white,TextSize=14,
    Font=Enum.Font.Code,Text="No errors recorded.",ClearTextOnFocus=false,
    TextEditable=false,MultiLine=true,TextWrapped=true,
    TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top},diagnosticRow)
local copyDiagnostic=action("Misc","Copy Diagnostics",function()
    local export="MobileAssist V9\n"..table.concat(diagnostics,"\n\n")
    if type(setclipboard)=="function" then
        local ok,err=pcall(function() setclipboard(export) end)
        notify(ok and "Diagnostics copied." or ("Copy failed: "..tostring(err)))
    else
        diagnosticBox.Text=export; diagnosticBox.TextEditable=true; diagnosticBox:CaptureFocus()
        diagnosticBox.SelectionStart=1; diagnosticBox.CursorPosition=#export+1
        status.Text="Select and copy the diagnostic text."
    end
end)
action("Misc","Copy Verification Report",function()
    local character=me.Character
    local humanoid=character and character:FindFirstChildOfClass("Humanoid")
    local root=character and character:FindFirstChild("HumanoidRootPart")
    local camera=workspace.CurrentCamera
    local capabilityNames={"getgc","getconstants","hookfunction","getupvalue","getupvalues","writefile","readfile","setclipboard"}
    local capabilities={}
    local env=getfenv()
    for _,name in ipairs(capabilityNames) do capabilities[name]=type(env[name])=="function" end
    capabilities.getconstants=capabilities.getconstants or (debug and type(debug.getconstants)=="function") or false
    capabilities.getupvalue=capabilities.getupvalue or (debug and type(debug.getupvalue)=="function") or false
    capabilities.getupvalues=capabilities.getupvalues or (debug and type(debug.getupvalues)=="function") or false
    local enabled={}
    for key,value in pairs(cfg) do if type(value)=="boolean" and value then table.insert(enabled,key) end end
    table.sort(enabled)
    local target=weapon.target
    local report={version=13,testPreset="magic_probe_live_discovery",shotProbe=probeSnapshot(),placeId=game.PlaceId,placeVersion=game.PlaceVersion,
        universeId=game.GameId,expectedPlaceId=85144937817055,expectedUniverseId=10773075885,
        gameMatches=game.GameId==10773075885 or game.PlaceId==85144937817055,
        runtimeFailed=runtimeFailed,capabilities=capabilities,enabled=enabled,
        weapon={status=weapon.message,hookInstalled=weapon.fn~=nil,redirectedCalls=weapon.shots,
            serverHitsVerified=false},
        target=target and {name=target.label,part=target.part.Name,distance=target.distance} or false,
        filters={useFov=cfg.useFov,fov=cfg.fov,wallCheck=cfg.wallCheck,teamCheck=cfg.teamCheck,
            distance=cfg.aimDistance,seen=acquisition.seen,allies=acquisition.allies,
            outsideRange=acquisition.range,outsideFov=acquisition.screen,obstructed=acquisition.wall},
        character={present=character~=nil,alive=humanoid~=nil and humanoid.Health>0,
            walkSpeed=humanoid and humanoid.WalkSpeed or false,
            rootCanCollide=root and root.CanCollide,
            localTransparency=root and root.LocalTransparencyModifier or false},
        viewport=camera and {x=camera.ViewportSize.X,y=camera.ViewportSize.Y} or false,
        errorsAndEvents=table.clone(diagnostics)}
    local ok,encoded=pcall(function() return Http:JSONEncode(report) end)
    if not ok then notify("Report error: "..tostring(encoded)); return end
    if type(setclipboard)=="function" then
        local copied=pcall(setclipboard,encoded)
        if copied then notify("Verification report copied."); return end
    end
    cfg.showDiagnostics=true; refreshAll()
    diagnosticBox.Text=encoded; diagnosticBox.TextEditable=true; diagnosticBox:CaptureFocus()
    diagnosticBox.SelectionStart=1; diagnosticBox.CursorPosition=#encoded+1
    status.Text="Select and copy the report in Misc."
end)
local clearDiagnostic=action("Misc","Clear Diagnostics",function() table.clear(diagnostics); updateDiagnostics() end)
local resumeDiagnostic=action("Misc","Resume After Error",function()
    runtimeFailed=false; notify("Resumed. Features remain disabled.")
end)
local function refreshDiagnosticVisibility()
    diagnosticRow.Visible=cfg.showDiagnostics
    copyDiagnostic.Visible=cfg.showDiagnostics
    clearDiagnostic.Visible=cfg.showDiagnostics
    resumeDiagnostic.Visible=cfg.showDiagnostics
end
table.insert(refreshers,refreshDiagnosticVisibility)
refreshDiagnosticVisibility()


selectTab("Visual")
local function layout(viewport)
    local inset=Vector2.new(0,0)
    local ok,result=pcall(function() return GuiService:GetGuiInset() end)
    if ok then inset=result end
    safeTop=math.max(12,inset.Y+8)
    local sizes={{760,460},{960,540},{1080,620}}
    local preference=sizes[cfg.uiSize]
    local compact=viewport.X<700
    uiWidth=math.max(220,math.min(compact and 440 or preference[1],viewport.X-24))
    uiHeight=math.max(180,math.min(preference[2],viewport.Y-safeTop-16))
    window.Size=UDim2.fromOffset(uiWidth,uiHeight)
    local x=window.Position.X.Scale*viewport.X+window.Position.X.Offset
    local y=window.Position.Y.Scale*viewport.Y+window.Position.Y.Offset
    local minX,maxX=uiWidth/2+12,viewport.X-uiWidth/2-12
    local minY,maxY=safeTop+uiHeight/2,viewport.Y-uiHeight/2-8
    window.Position=UDim2.fromOffset(math.clamp(x,minX,math.max(minX,maxX)),
        math.clamp(y,minY,math.max(minY,maxY)))
    title.Position=UDim2.fromOffset(18,10)
    title.Size=UDim2.fromOffset(uiWidth-132,26); title.TextSize=uiWidth<500 and 15 or 20
    subtitle.Position=UDim2.fromOffset(18,38)
    subtitle.Size=UDim2.fromOffset(uiWidth-36,18)
    subtitle.TextWrapped=false; subtitle.TextTruncate=Enum.TextTruncate.AtEnd
    minimize.Position=UDim2.new(1,-108,0,10); minimize.Size=UDim2.fromOffset(44,44)
    close.Position=UDim2.new(1,-58,0,10); close.Size=UDim2.fromOffset(44,44)
    local sidebar=not compact
    navigation.Position=UDim2.fromOffset(12,sidebar and 80 or 78)
    navigation.Size=sidebar and UDim2.fromOffset(150,uiHeight-124) or UDim2.fromOffset(uiWidth-24,52)
    navigation.ScrollingDirection=sidebar and Enum.ScrollingDirection.Y or Enum.ScrollingDirection.X
    navigation.CanvasSize=sidebar and UDim2.fromOffset(0,#tabOrder*58) or UDim2.fromOffset(#tabOrder*108,0)
    navigation.ScrollBarThickness=3
    for i,tab in ipairs(tabOrder) do
        nav[tab].Position=sidebar and UDim2.fromOffset(0,(i-1)*58) or UDim2.fromOffset((i-1)*108,0)
        nav[tab].Size=sidebar and UDim2.fromOffset(144,48) or UDim2.fromOffset(100,44)
        nav[tab].TextSize=14
        pages[tab].Position=UDim2.fromOffset(sidebar and 178 or 12,sidebar and 78 or 142)
        pages[tab].Size=UDim2.fromOffset(sidebar and uiWidth-190 or uiWidth-24,
            math.max(30,uiHeight-(sidebar and 122 or 186)))
    end
    status.Position=UDim2.fromOffset(14,uiHeight-34)
    status.Size=UDim2.fromOffset(uiWidth-28,26); status.TextSize=12
    status.TextWrapped=false; status.TextTruncate=Enum.TextTruncate.AtEnd
    reopen.Position=UDim2.fromOffset(12,safeTop)
    floating.Position=UDim2.new(1,-156,0,safeTop)
    if targetStatus then targetStatus.Position=UDim2.new(.5,0,0,safeTop+54) end
    lastViewport=viewport
    lastUiSize=cfg.uiSize
end

local up,down=false,false
local upButton=button(gui,"+",UDim2.new(1,-78,1,-210),UDim2.fromOffset(58,52),accent)
local downButton=button(gui,"-",UDim2.new(1,-78,1,-150),UDim2.fromOffset(58,52),accent)
upButton.Visible=false; downButton.Visible=false
local upInput,downInput=nil,nil
local function verticalButton(b,isUp)
    on(b.InputBegan,function(input)
        if input.UserInputType==Enum.UserInputType.Touch
            or input.UserInputType==Enum.UserInputType.MouseButton1 then
            if isUp then up=true; upInput=input else down=true; downInput=input end
        end
    end)
end
verticalButton(upButton,true); verticalButton(downButton,false)
local drag=nil
on(title.InputBegan,function(input)
    if input.UserInputType==Enum.UserInputType.Touch
        or input.UserInputType==Enum.UserInputType.MouseButton1 then
        drag={input=input,start=Vector2.new(input.Position.X,input.Position.Y),position=window.Position}
    end
end)
on(Input.InputChanged,function(input)
    if activeSlider then
        local initial=activeSlider.input
        if input==initial or (initial.UserInputType==Enum.UserInputType.MouseButton1
            and input.UserInputType==Enum.UserInputType.MouseMovement) then
            activeSlider.update(input.Position.X)
        end
    end
    if drag and (input==drag.input or (drag.input.UserInputType==Enum.UserInputType.MouseButton1
        and input.UserInputType==Enum.UserInputType.MouseMovement)) then
        local delta=Vector2.new(input.Position.X,input.Position.Y)-drag.start
        local camera=workspace.CurrentCamera
        if camera then
            local viewport=camera.ViewportSize
            local width,height=uiWidth,uiHeight
            local x=drag.position.X.Scale*viewport.X+drag.position.X.Offset+delta.X
            local y=drag.position.Y.Scale*viewport.Y+drag.position.Y.Offset+delta.Y
            window.Position=UDim2.fromOffset(math.clamp(x,width/2+12,math.max(width/2+12,viewport.X-width/2-12)),
                math.clamp(y,safeTop+height/2,math.max(safeTop+height/2,viewport.Y-height/2-12)))
        end
    end
end)
on(Input.InputEnded,function(input)
    if activeSlider and input==activeSlider.input then
        activeSlider.page.ScrollingEnabled=true; activeSlider=nil
    end
    if drag and input==drag.input then drag=nil end
    if input==upInput then up=false; upInput=nil end
    if input==downInput then down=false; downInput=nil end
end)
on(Input.WindowFocusReleased,function()
    up=false; down=false; drag=nil
    if activeSlider then activeSlider.page.ScrollingEnabled=true; activeSlider=nil end
end)
local function line(parent)
    return make("Frame",{AnchorPoint=Vector2.new(.5,.5),BorderSizePixel=0,
        BackgroundColor3=accent,Visible=false},parent)
end
local function drawLine(object,a,b,color,width)
    local delta=b-a
    object.Position=UDim2.fromOffset((a.X+b.X)/2,(a.Y+b.Y)/2)
    object.Size=UDim2.fromOffset(delta.Magnitude,width or 1)
    object.Rotation=math.deg(math.atan2(delta.Y,delta.X))
    object.BackgroundColor3=color; object.Visible=true
end
local function eraseRecord(other)
    local record=records[other]
    if record then
        record.frame:Destroy(); record.highlight:Destroy(); records[other]=nil
    end
end
local function recordFor(other,character)
    local r=records[other]
    if r and r.character~=character then eraseRecord(other); r=nil end
    if r then return r end
    local frame=make("Frame",{Size=UDim2.fromScale(1,1),BackgroundTransparency=1},overlay)
    local box=make("Frame",{BackgroundTransparency=1,BorderSizePixel=0,Visible=false},frame)
    local stroke=make("UIStroke",{Color=accent,Thickness=1.5},box)
    local label=text(frame,"",UDim2.new(),UDim2.fromOffset(340,60),cfg.espTextSize)
    label.AnchorPoint=Vector2.new(.5,1); label.TextXAlignment=Enum.TextXAlignment.Center
    label.TextStrokeTransparency=.25
    local bar=make("Frame",{BackgroundColor3=Color3.fromRGB(30,30,30),BorderSizePixel=0,Visible=false},frame)
    local fill=make("Frame",{AnchorPoint=Vector2.new(0,1),Position=UDim2.fromScale(0,1),
        Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.fromRGB(60,230,100),BorderSizePixel=0},bar)
    r={character=character,frame=frame,box=box,stroke=stroke,label=label,bar=bar,fill=fill,
        tracer=line(frame),bones={},motors={},nextMotorScan=0,
        highlight=make("Highlight",{Adornee=character,Enabled=false,
            DepthMode=Enum.HighlightDepthMode.AlwaysOnTop,FillTransparency=.72,
            OutlineTransparency=.1,FillColor=accent,OutlineColor=white},gui)}
    records[other]=r
    return r
end
on(Players.PlayerRemoving,eraseRecord)
local function allied(other)
    return not me.Neutral and not other.Neutral and me.Team==other.Team
end
validEnemy=function(other)
    return other~=me and not ignored[tostring(other.UserId)] and not (cfg.teamCheck and allied(other))
end
local function rainbow(enabled,index,now)
    return enabled and Color3.fromHSV((now*cfg.rainbowSpeed/40)%1,1,1) or palette[index][2]
end
local visibilityParams=RaycastParams.new()
visibilityParams.FilterType=Enum.RaycastFilterType.Exclude
visibilityParams.IgnoreWater=true
local visibilityExclusions={}
local visibilityCharacter=false
local function visible(camera,character,part)
    if not cfg.wallCheck or cfg.magic then return true end
    if visibilityCharacter~=me.Character then
        visibilityCharacter=me.Character
        visibilityExclusions[1]=me.Character
        visibilityParams.FilterDescendantsInstances=visibilityExclusions
    end
    local origin=camera.CFrame.Position
    local hit=workspace:Raycast(origin,part.Position-origin,visibilityParams)
    return not hit or hit.Instance:IsDescendantOf(character)
end
local bodyPartCache={}
local function aimPart(character,camera,center,now)
    if cfg.aimPart==1 then return character:FindFirstChild("Head") end
    if cfg.aimPart==2 then
        return character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
            or character:FindFirstChild("HumanoidRootPart")
    end
    local cached=bodyPartCache[character]
    if not cached then cached={parts={},refreshAt=0}; bodyPartCache[character]=cached end
    if now>=cached.refreshAt then
        table.clear(cached.parts)
        for _,part in ipairs(character:GetChildren()) do
            if part:IsA("BasePart") and part.Name~="HumanoidRootPart" then
                table.insert(cached.parts,part)
            end
        end
        cached.refreshAt=now+1
    end
    local best,result=math.huge,nil
    for _,part in ipairs(cached.parts) do
        if part.Parent==character then
            local p,onScreen=camera:WorldToViewportPoint(part.Position)
            if onScreen then
                local dx,dy=p.X-center.X,p.Y-center.Y
                local distance=dx*dx+dy*dy
                if distance<best then best=distance; result=part end
            end
        end
    end
    return result
end
local cornerSigns={-1,1}
local function bounds(character,camera)
    local cf,size=character:GetBoundingBox()
    local minX,minY,maxX,maxY=math.huge,math.huge,-math.huge,-math.huge
    for _,x in ipairs(cornerSigns) do for _,y in ipairs(cornerSigns) do for _,z in ipairs(cornerSigns) do
        local world=cf:PointToWorldSpace(Vector3.new(size.X*x/2,size.Y*y/2,size.Z*z/2))
        local p=camera:WorldToViewportPoint(world)
        if p.Z<=.1 then return nil end
        minX=math.min(minX,p.X); minY=math.min(minY,p.Y)
        maxX=math.max(maxX,p.X); maxY=math.max(maxY,p.Y)
    end end end
    local viewport=camera.ViewportSize
    if maxX<0 or maxY<0 or minX>viewport.X or minY>viewport.Y then return nil end
    return minX,minY,maxX,maxY
end
local function drawRecord(r,humanoid,camera,distance,now)
    r.frame.Visible=true
    r.highlight.Enabled=cfg.highlight
    r.highlight.FillTransparency=cfg.espTransparency/100
    r.highlight.FillColor=r.ally and palette[cfg.allyColor][2] or accent
    r.highlight.OutlineColor=r.highlight.FillColor
    r.stroke.Thickness=cfg.lineWidth; r.label.TextSize=cfg.espTextSize
    r.box.Visible=false; r.label.Visible=false; r.bar.Visible=false; r.tracer.Visible=false
    for _,bone in ipairs(r.bones) do bone.Visible=false end
    if not (cfg.box or cfg.name or cfg.distance or cfg.healthText or cfg.healthBar or cfg.tracer or cfg.skeleton) then return end
    local x,y,x2,y2=bounds(r.character,camera)
    if not x then return end
    local boxColor=r.ally and palette[cfg.allyColor][2] or rainbow(cfg.rainbowBox,cfg.boxColor,now)
    r.box.Position=UDim2.fromOffset(x,y); r.box.Size=UDim2.fromOffset(x2-x,y2-y)
    r.box.Visible=cfg.box; r.stroke.Color=boxColor
    r.pieces=r.pieces or {}
    local pieces=r.pieces
    table.clear(pieces)
    if cfg.name then table.insert(pieces,r.displayName) end
    if cfg.distance then table.insert(pieces,tostring(math.floor(distance)).." studs") end
    if cfg.healthText then table.insert(pieces,string.format("HP %d / %d",math.ceil(humanoid.Health),math.ceil(humanoid.MaxHealth))) end
    r.label.Text=table.concat(pieces," | "); r.label.Visible=#pieces>0
    r.label.Position=UDim2.fromOffset((x+x2)/2,y-3)
    r.bar.Visible=cfg.healthBar; r.bar.Position=UDim2.fromOffset(x-7,y)
    r.bar.Size=UDim2.fromOffset(3,y2-y)
    local health=math.clamp(humanoid.Health/math.max(1,humanoid.MaxHealth),0,1)
    r.fill.Size=UDim2.fromScale(1,health); r.fill.BackgroundColor3=Color3.fromHSV(health/3,1,1)
    if cfg.tracer then
        drawLine(r.tracer,Vector2.new(camera.ViewportSize.X/2,camera.ViewportSize.Y),
            Vector2.new((x+x2)/2,y2),r.ally and palette[cfg.allyColor][2] or rainbow(cfg.rainbowTracer,cfg.tracerColor,now),cfg.lineWidth)
    end
    if cfg.skeleton then
        if now>=r.nextMotorScan then
            table.clear(r.motors)
            for _,object in ipairs(r.character:GetDescendants()) do
                if object:IsA("Motor6D") and object.Part0 and object.Part1
                    and object.Part0.Parent==r.character and object.Part1.Parent==r.character then
                    table.insert(r.motors,object)
                end
            end
            r.nextMotorScan=now+1
        end
        for i,motor in ipairs(r.motors) do
            if not r.bones[i] then r.bones[i]=line(r.frame) end
            if motor.Parent and motor.Part0 and motor.Part1 then
                local a,aVisible=camera:WorldToViewportPoint(motor.Part0.Position)
                local b,bVisible=camera:WorldToViewportPoint(motor.Part1.Position)
                if aVisible and bVisible then
                    drawLine(r.bones[i],Vector2.new(a.X,a.Y),Vector2.new(b.X,b.Y),
                        r.ally and palette[cfg.allyColor][2] or rainbow(cfg.rainbowSkeleton,cfg.skeletonColor,now),cfg.lineWidth)
                end
            end
        end
    end
end

local flight=nil
local function stopFlight()
    if not flight then return end
    flight.velocity:Destroy(); flight.orientation:Destroy(); flight.attachment:Destroy()
    if flight.root.Parent then flight.root.AssemblyLinearVelocity=Vector3.zero end
    restore(flight.humanoid,"AutoRotate")
    flight=nil
end
local function startFlight(root,humanoid)
    if flight and flight.root==root and flight.humanoid==humanoid then return end
    stopFlight()
    local attachment=make("Attachment",{Name="MobileAssistFlight"},root)
    local velocity=make("LinearVelocity",{
        Attachment0=attachment,RelativeTo=Enum.ActuatorRelativeTo.World,
        VelocityConstraintMode=Enum.VelocityConstraintMode.Vector,
        ForceLimitsEnabled=false,VectorVelocity=Vector3.zero,
    },root)
    local orientation=make("AlignOrientation",{
        Attachment0=attachment,Mode=Enum.OrientationAlignmentMode.OneAttachment,
        MaxTorque=1000000000,Responsiveness=20,
    },root)
    remember(humanoid,"AutoRotate",false)
    flight={root=root,humanoid=humanoid,attachment=attachment,velocity=velocity,orientation=orientation}
end
local zonePart=nil
local trackedCharacter=nil
local characterParts={}
local appearanceTimer=0
local partConnection=nil
local function trackCharacter(character)
    stopFlight(); restoreEverything(); table.clear(characterParts)
    if partConnection then partConnection:Disconnect(); partConnection=nil end
    trackedCharacter=character
    if not character then return end
    for _,object in ipairs(character:GetDescendants()) do
        if object:IsA("BasePart") then table.insert(characterParts,object) end
    end
    partConnection=character.DescendantAdded:Connect(function(object)
        if object:IsA("BasePart") then table.insert(characterParts,object) end
    end)
end
on(me.CharacterAdded,function(character)
    local silent,magic=cfg.silent,cfg.magic
    restoreWeapon()
    cfg.silent=silent; cfg.magic=magic
    weapon.attempted=false
    trackCharacter(character)
end)
on(me.CharacterRemoving,function() trackCharacter(nil) end)
trackCharacter(me.Character)
local npcCache={}
local nextNpcScan=0
local function scanNpcs(now)
    if now<nextNpcScan then return end
    nextNpcScan=now+2
    table.clear(npcCache)
    for _,object in ipairs(workspace:GetDescendants()) do
        if object:IsA("Humanoid") and object.Parent and object.Parent:IsA("Model")
            and not Players:GetPlayerFromCharacter(object.Parent) then
            table.insert(npcCache,object)
        end
    end
end
local function updateCharacter(dt,camera)
    local character=trackedCharacter
    local humanoid=character and character:FindFirstChildOfClass("Humanoid")
    local root=character and character:FindFirstChild("HumanoidRootPart")
    if not humanoid or not root or humanoid.Health<=0 then
        stopFlight(); upButton.Visible=false; downButton.Visible=false
        if zonePart then zonePart:Destroy(); zonePart=nil end
        return
    end
    if cfg.speed then remember(humanoid,"WalkSpeed",cfg.walkSpeed) else restore(humanoid,"WalkSpeed") end
    local seat=humanoid.SeatPart
    local flightRoot=nil
    if cfg.vehicleFly and seat and seat:IsA("VehicleSeat") then
        flightRoot=seat.AssemblyRootPart or seat
    elseif cfg.fly and not seat then flightRoot=root end
    upButton.Visible=flightRoot~=nil; downButton.Visible=flightRoot~=nil
    if flightRoot then
        startFlight(flightRoot,humanoid)
        local forward=camera.CFrame.LookVector
        local right=camera.CFrame.RightVector
        local move=humanoid.MoveDirection
        local direction
        local speed=cfg.flySpeed
        if seat then
            direction=forward*seat.ThrottleFloat+right*seat.SteerFloat
            speed=cfg.vehicleSpeed
        else
            local horizontal=Vector3.new(forward.X,0,forward.Z)
            horizontal=horizontal.Magnitude>.01 and horizontal.Unit or Vector3.new(0,0,-1)
            local horizontalRight=Vector3.new(right.X,0,right.Z)
            horizontalRight=horizontalRight.Magnitude>.01 and horizontalRight.Unit or Vector3.xAxis
            direction=forward*move:Dot(horizontal)+right*move:Dot(horizontalRight)
        end
        local vertical=(up and 1 or 0)-(down and 1 or 0)
        if not Input:GetFocusedTextBox() then
            if Input:IsKeyDown(Enum.KeyCode.Space) then vertical=vertical+1 end
            if Input:IsKeyDown(Enum.KeyCode.LeftControl) then vertical=vertical-1 end
        end
        direction=direction+Vector3.new(0,vertical,0)
        if direction.Magnitude>1 then direction=direction.Unit end
        flight.velocity.VectorVelocity=direction*speed
        flight.orientation.CFrame=camera.CFrame.Rotation
    else stopFlight() end
    appearanceTimer=appearanceTimer+dt
    local appearance=appearanceTimer>=.08
    if appearance then appearanceTimer=0 end
    local now=os.clock()
    for i=#characterParts,1,-1 do
        local part=characterParts[i]
        if not part:IsDescendantOf(character) then
            local saved=restores[part]
            if saved then
                for key in pairs(saved) do restore(part,key) end
            end
            table.remove(characterParts,i)
        else
            if cfg.noclip then remember(part,"CanCollide",false) else restore(part,"CanCollide") end
            local accessory=part:FindFirstAncestorOfClass("Accessory")
            if cfg.invisible or (cfg.hideAccessories and accessory) then
                remember(part,"LocalTransparencyModifier",1)
            else restore(part,"LocalTransparencyModifier") end
            if appearance then
                if cfg.void or cfg.rainbowOutfit then
                    local color=cfg.void and Color3.new(0,0,0)
                        or Color3.fromHSV((now*cfg.outfitSpeed/40)%1,1,1)
                    remember(part,"Color",color)
                    remember(part,"Material",Enum.Material.SmoothPlastic)
                else restore(part,"Color"); restore(part,"Material") end
            end
        end
    end
    if cfg.zone then
        if not zonePart then
            zonePart=make("Part",{
                Name="MobileAssistZone",Shape=Enum.PartType.Cylinder,Anchored=true,
                CanCollide=false,CanTouch=false,CanQuery=false,Transparency=.7,
                Material=Enum.Material.Neon,Color=accent,
            },workspace)
        end
        zonePart.Size=Vector3.new(.08,cfg.zoneRadius*2,cfg.zoneRadius*2)
        zonePart.CFrame=CFrame.new(root.Position-Vector3.new(0,humanoid.HipHeight+root.Size.Y/2,0))
            *CFrame.Angles(0,0,math.pi/2)
    elseif zonePart then zonePart:Destroy(); zonePart=nil end
end
local function cleanup()
    if stopped then return end
    stopped=true
    restoreWeapon()
    Run:UnbindFromRenderStep(renderName)
    for _,connection in ipairs(connections) do connection:Disconnect() end
    for _,connection in ipairs(playerConnections) do connection:Disconnect() end
    if partConnection then partConnection:Disconnect() end
    stopFlight(); restoreEverything()
    if zonePart then zonePart:Destroy(); zonePart=nil end
    for _,r in pairs(records) do r.highlight:Destroy(); r.frame:Destroy() end
    table.clear(records)
end
on(gui.Destroying,cleanup)
local targetMarker=make("Frame",{
    AnchorPoint=Vector2.new(.5,.5),Size=UDim2.fromOffset(16,16),
    BackgroundTransparency=1,Visible=false,
},overlay)
corner(targetMarker,10)
make("UIStroke",{Color=Color3.fromRGB(100,255,170),Thickness=2},targetMarker)
targetStatus=text(overlay,"",UDim2.new(.5,0,0,100),UDim2.new(1,-32,0,42),14)
targetStatus.AnchorPoint=Vector2.new(.5,0)
targetStatus.TextXAlignment=Enum.TextXAlignment.Center
targetStatus.TextStrokeTransparency=.2
local lockedCharacter=nil
local lostAt=nil
local visualElapsed=0
-- Reuse target records and membership maps; only new characters allocate cache entries.
local candidates,aliveTargets,targetCache,knownCharacters={},{},{},{}
local playerCache=Players:GetPlayers()
local aimContext={}
local nextPrune=0
local lastFloatingAim=nil
on(Players.PlayerAdded,function(other)
    for _,cached in ipairs(playerCache) do if cached==other then return end end
    table.insert(playerCache,other)
end)
on(Players.PlayerRemoving,function(other)
    for i=#playerCache,1,-1 do if playerCache[i]==other then table.remove(playerCache,i) end end
    local character=knownCharacters[other]
    if character then targetCache[character]=nil; bodyPartCache[character]=nil end
    knownCharacters[other]=nil
end)
local function consider(character,humanoid,label,ctx)
    local part=aimPart(character,ctx.camera,ctx.center,ctx.now)
    if not part or not part:IsA("BasePart") then return end
    local distance=(part.Position-ctx.rangeOrigin).Magnitude
    acquisition.seen=acquisition.seen+1
    if distance>cfg.aimDistance then acquisition.range=acquisition.range+1; return end
    aliveTargets[character]=true
    local p,onScreen=ctx.camera:WorldToViewportPoint(part.Position)
    local dx,dy=p.X-ctx.center.X,p.Y-ctx.center.Y
    local separation=math.sqrt(dx*dx+dy*dy)
    if not onScreen or (cfg.useFov and separation>cfg.fov) then
        acquisition.screen=acquisition.screen+1; return
    end
    if not visible(ctx.camera,character,part) then acquisition.wall=acquisition.wall+1; return end
    local score=separation
    if cfg.priority==2 then score=distance end
    if cfg.priority==3 then score=humanoid.Health end
    local candidate=targetCache[character]
    if not candidate then candidate={character=character}; targetCache[character]=candidate end
    candidate.part=part; candidate.label=label; candidate.distance=distance
    candidate.separation=separation; candidate.score=score; candidate.px=p.X; candidate.py=p.Y
    candidates[character]=candidate
    local best=ctx.best
    if not best or score<best.score or (score==best.score and separation<best.separation) then ctx.best=candidate end
end
local function frame(dt)
    sampleProbe()
    weapon.target=nil
    local weaponEnabled=cfg.silent or cfg.magic
    if weaponEnabled and not weapon.attempted then
        if not integrateWeapon() then
            cfg.magic=false; refreshAll()
            notify("Test unavailable: "..weapon.message..". Equip a gun and run the test command again.")
        end
    end
    if not weaponEnabled then weapon.attempted=false end
    if weaponStatus then
        weaponStatus.Text="SHOT CONTROLS / "..weapon.message.."\nRedirected calls: "..weapon.shots.." (not confirmed hits)"
    end
    local camera=workspace.CurrentCamera
    if not camera then return end
    local viewport=camera.ViewportSize
    if not lastViewport or viewport~=lastViewport or lastUiSize~=cfg.uiSize then layout(viewport) end
    floating.Visible=cfg.floatingAim and not window.Visible
    if lastFloatingAim~=cfg.aim then
        floating.Text=cfg.aim and "Aim: ON" or "Aim: OFF"
        floating.BackgroundColor3=cfg.aim and activeFill or Color3.fromRGB(31,35,45)
        lastFloatingAim=cfg.aim
    end
    if toast and os.clock()>toastUntil then toast.Visible=false end
    if runtimeFailed then return end
    visualElapsed=visualElapsed+dt
    local updateVisuals=not cfg.performance or visualElapsed>=1/cfg.visualFps
    if updateVisuals then visualElapsed=0 end
    fov.Visible=cfg.showFov
    fov.Size=UDim2.fromOffset(cfg.fov*2,cfg.fov*2)
    fovStroke.Color=palette[cfg.fovColor][2]
    local now=os.clock()
    local center=viewport/2
    local origin=camera.CFrame.Position
    local root=me.Character and me.Character:FindFirstChild("HumanoidRootPart")
    local rangeOrigin=root and root.Position or origin
    acquisition.seen=0; acquisition.allies=0; acquisition.range=0; acquisition.screen=0; acquisition.wall=0
    table.clear(candidates); table.clear(aliveTargets)
    aimContext.camera=camera; aimContext.center=center; aimContext.rangeOrigin=rangeOrigin
    aimContext.now=now; aimContext.best=nil
    if now>=nextPrune then
        for character in pairs(targetCache) do if not character.Parent then targetCache[character]=nil end end
        for character in pairs(bodyPartCache) do if not character.Parent then bodyPartCache[character]=nil end end
        nextPrune=now+2
    end
    for _,other in ipairs(playerCache) do
        if other~=me then
            local character=other.Character
            local previousCharacter=knownCharacters[other]
            if character~=previousCharacter then
                if previousCharacter then targetCache[previousCharacter]=nil; bodyPartCache[previousCharacter]=nil end
                knownCharacters[other]=character
            end
            local humanoid=character and character:FindFirstChildOfClass("Humanoid")
            local otherRoot=character and character:FindFirstChild("HumanoidRootPart")
            if humanoid and humanoid.Health>0 and otherRoot then
                local distance=(otherRoot.Position-rangeOrigin).Magnitude
                if cfg.esp and distance<=cfg.espDistance and not ignored[tostring(other.UserId)]
                    and (not allied(other) or cfg.showAllies) then
                    if updateVisuals then
                        local r=recordFor(other,character); r.displayName=other.DisplayName; r.ally=allied(other)
                        drawRecord(r,humanoid,camera,distance,now)
                    end
                elseif records[other] then
                    records[other].frame.Visible=false; records[other].highlight.Enabled=false
                end
                if (cfg.aim or weaponEnabled) and cfg.teamCheck and allied(other) then
                    acquisition.allies=acquisition.allies+1
                end
                if (cfg.aim or weaponEnabled) and cfg.targetMode~=2 and validEnemy(other)
                    and (not cfg.manual or manualTargetId==other.UserId) then
                    consider(character,humanoid,other.DisplayName,aimContext)
                end
            elseif records[other] then eraseRecord(other) end
        end
    end
    local npcEnabled=not cfg.manual and (cfg.lockNpc or ((cfg.aim or weaponEnabled) and cfg.targetMode~=1))
    if npcEnabled then
        scanNpcs(now)
        for _,humanoid in ipairs(npcCache) do
            local character=humanoid.Parent
            if character and humanoid.Health>0
                and not Players:GetPlayerFromCharacter(character) then
                consider(character,humanoid,character.Name,aimContext)
            end
        end
    end
    local selected=aimContext.best
    local holding=false
    if not cfg.aim and not weaponEnabled and not npcEnabled then
        lockedCharacter=nil; lostAt=nil; selected=nil
    elseif cfg.sticky and lockedCharacter then
        if candidates[lockedCharacter] then
            selected=candidates[lockedCharacter]; lostAt=nil
        elseif aliveTargets[lockedCharacter] then
            lostAt=lostAt or now
            if now-lostAt<cfg.lockGrace/1000 then selected=nil; holding=true end
        else lockedCharacter=nil; lostAt=nil end
    end
    if selected then
        lockedCharacter=selected.character; lostAt=nil
    elseif not holding then lockedCharacter=nil; lostAt=nil end
    targetMarker.Visible=selected~=nil and cfg.showTarget
    targetStatus.Visible=cfg.showTarget and (cfg.aim or weaponEnabled or npcEnabled)
    if selected then
        targetMarker.Position=UDim2.fromOffset(selected.px,selected.py)
        local partName=selected.part.Name=="Head" and "Head" or
            ((selected.part.Name=="UpperTorso" or selected.part.Name=="Torso") and "Torso" or selected.part.Name)
        targetStatus.Text=string.format("LOCK: %s | %s | %d studs",selected.label,
            partName,math.floor(selected.distance))
    else
        targetStatus.Text=holding and "Target temporarily out of view"
            or "Waiting for a target in FOV"
    end
    weapon.target=selected
    weapon.updated=now
    if selected and (cfg.aim or cfg.lockNpc) and (cfg.instant or selected.separation>cfg.deadZone) then
        local destination=selected.part.Position
        if cfg.prediction then
            destination=destination+selected.part.AssemblyLinearVelocity*(cfg.leadMs/1000)
        end
        local delta=destination-origin
        if delta.Magnitude>.01 then
            -- Bound angular motion and ignore long resume frames to avoid sudden snaps.
            local stepDt=math.min(dt,.1)
            local alpha=1
            if not cfg.instant then
                alpha=1-math.exp(-(2+(100-cfg.smooth)*.28)*stepDt)
                local dot=math.clamp(camera.CFrame.LookVector:Dot(delta.Unit),-1,1)
                local angle=math.acos(dot)
                if angle>.00001 then alpha=math.min(alpha,math.rad(cfg.turnRate)*stepDt/angle) end
            end
            camera.CFrame=camera.CFrame:Lerp(CFrame.lookAt(origin,destination),alpha)
        end
    end
    updateCharacter(dt,camera)
end
local frameDelta=0
local function protectedFrame() frame(frameDelta) end
Run:BindToRenderStep(renderName,Enum.RenderPriority.Camera.Value+1,function(dt)
    if stopped then return end
    frameDelta=dt
    local ok,err=xpcall(protectedFrame,debug.traceback)
    if not ok then
        runtimeFailed=true
        cfg.silent=false; cfg.magic=false; weapon.target=nil
        cfg.aim=false; cfg.lockNpc=false; cfg.fly=false; cfg.vehicleFly=false
        cfg.speed=false; cfg.noclip=false; cfg.invisible=false; cfg.void=false; cfg.rainbowOutfit=false
        cfg.hideAccessories=false; cfg.zone=false; cfg.esp=false
        cfg.showDiagnostics=true
        stopFlight(); restoreEverything(); refreshAll()
        upButton.Visible=false; downButton.Visible=false; targetMarker.Visible=false; targetStatus.Visible=false
        for _,r in pairs(records) do r.frame.Visible=false; r.highlight.Enabled=false end
        if zonePart then zonePart:Destroy(); zonePart=nil end
        reportError(err)
        selectTab("Misc"); window.Visible=true; reopen.Visible=false
    end
end)

selectTab("Combat")
subtitle.Text="MAGIC PROBE / real camera ray"
notify("MAGIC PROBE: equip a gun. Live observer discovery runs first. If the test switches OFF, copy the report without firing.")
