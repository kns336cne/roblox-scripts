-- MobileAssistV6.lua
-- Roblox Luau: reference-style sidebar UI with bounded camera aiming.
-- Client-only controls. No weapon remotes or server-side rewards are modified.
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
    rainbowSpeed=8, espDistance=800, showFov=true, fov=100,
    aim=false, useFov=true, wallCheck=true, teamCheck=true,
    instant=false, smooth=90, aimDistance=350, aimPart=1,
    sticky=true, lockGrace=100, priority=1, showTarget=true,
    turnRate=70, deadZone=2,
    prediction=false, leadMs=100,
    targetMode=1, manual=false, floatingAim=true, profile=2,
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
local activeFill=Color3.fromRGB(190,22,101)
local white=Color3.fromRGB(236,240,246)
local muted=Color3.fromRGB(158,167,184)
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
    Position=UDim2.fromScale(.5,.5),BackgroundColor3=Color3.fromRGB(10,6,14),
    BorderSizePixel=0,Active=true,ZIndex=20,ClipsDescendants=true,
},gui)
corner(window,12)
make("UIStroke",{Color=accent,Thickness=2},window)
-- Static, procedural pink clouds: no remote images or per-frame animation required.
do
    local backdrop=make("Frame",{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ClipsDescendants=true},window)
    for i=1,18 do
        local cloud=make("Frame",{
            AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5+.48*math.sin(i*2.7),.5+.48*math.cos(i*1.9)),
            Size=UDim2.fromScale(.24+(i%3)*.10,.35+(i%4)*.1),
            BackgroundColor3=i%2==0 and accent or Color3.fromRGB(135,0,85),
            BackgroundTransparency=.3+(i%3)*.12,BorderSizePixel=0,Rotation=i*31,
        },backdrop)
        corner(cloud,1000)
        make("UIGradient",{Rotation=i*47,Transparency=NumberSequence.new(.35,1)},cloud)
    end
end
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
local subtitle=text(window,"V6  /  "..me.DisplayName,UDim2.fromOffset(18,34),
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
toast.BackgroundColor3=Color3.fromRGB(32,23,37); toast.BackgroundTransparency=.05
toast.ZIndex=100; toast.Visible=false; corner(toast,10)
local floating=button(gui,"Aim: OFF",UDim2.new(1,-156,0,90),UDim2.fromOffset(144,48))
floating.ZIndex=40
local modal=make("Frame",{Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.new(0,0,0),
    BackgroundTransparency=.3,Visible=false,Active=true,ZIndex=150},gui)
local dialog=make("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),
    Size=UDim2.new(.9,0,0,210),BackgroundColor3=Color3.fromRGB(32,23,37),BorderSizePixel=0},modal)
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
        nav[key].BackgroundColor3=key==name and activeFill or Color3.fromRGB(27,18,31)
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
local function row(tab,height)
    local page=pages[tab]
    local r=make("Frame",{
        Size=UDim2.new(1,0,0,height or 50),BorderSizePixel=0,
        BackgroundColor3=Color3.fromRGB(30,21,34),LayoutOrder=#page:GetChildren(),
    },page)
    corner(r,7)
    return r
end
local function note(tab,message)
    local r=row(tab,78)
    local label=text(r,message,UDim2.fromOffset(12,5),UDim2.new(1,-24,1,-10),12,muted)
    label.TextWrapped=true
    local function refresh() r.Visible=cfg.showHelp end
    table.insert(refreshers,refresh); refresh()
end
local function registerKey(tab,key)
    tabKeys[tab]=tabKeys[tab] or {}; tabKeys[tab][key]=true
end
local function toggle(tab,label,key)
    registerKey(tab,key)
    local r=row(tab)
    text(r,label,UDim2.fromOffset(12,0),UDim2.new(1,-118,1,0))
    local b=button(r,"",UDim2.new(1,-100,0,8),UDim2.fromOffset(90,34))
    local function refresh()
        b.Text=cfg[key] and "ON" or "OFF"
        b.BackgroundColor3=cfg[key] and activeFill or Color3.fromRGB(34,38,49)
        b.TextColor3=cfg[key] and Color3.fromRGB(255,172,209) or muted
    end
    table.insert(refreshers,refresh)
    refresh()
    on(b.Activated,function()
        cfg[key]=not cfg[key]; markCustom()
        for _,update in ipairs(refreshers) do update() end
    end)
end
local activeSlider=nil
local function slider(tab,label,key,minimum,maximum)
    registerKey(tab,key)
    local r=row(tab,72)
    local labelObject=text(r,"",UDim2.fromOffset(12,2),UDim2.new(1,-24,0,26),13)
    local track=make("Frame",{
        Position=UDim2.fromOffset(57,48),Size=UDim2.new(1,-114,0,7),
        BackgroundColor3=Color3.fromRGB(49,33,53),BorderSizePixel=0,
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
        Text="",BackgroundTransparency=1,Position=UDim2.fromOffset(50,29),
        Size=UDim2.new(1,-100,0,38),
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
    local minus=button(r,"−",UDim2.fromOffset(10,30),UDim2.fromOffset(36,36))
    local plus=button(r,"+",UDim2.new(1,-46,0,30),UDim2.fromOffset(36,36))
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
    local r=row(tab)
    text(r,label,UDim2.fromOffset(12,0),UDim2.new(1,-152,1,0))
    local b=button(r,"",UDim2.new(1,-138,0,6),UDim2.fromOffset(128,32),accent)
    local function refresh() b.Text=options[cfg[key]] end
    table.insert(refreshers,refresh)
    refresh()
    on(b.Activated,function() cfg[key]=cfg[key]%#options+1; markCustom(); refresh() end)
end
local function action(tab,label,callback,color)
    local r=row(tab,42)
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
toggle("Combat","Use FOV","useFov")
toggle("Combat","Wall Check","wallCheck")
toggle("Combat","Team Check","teamCheck")
toggle("Combat","Instant","instant")
slider("Combat","Smooth (100 = plus lent)","smooth",0,100)
slider("Combat","Max Turn Rate (deg/s)","turnRate",20,360)
slider("Combat","Dead Zone (px)","deadZone",0,12)
slider("Combat","Max Distance","aimDistance",50,2000)
choice("Combat","Aim Part","aimPart",{"Head","Torso","Closest"})
toggle("Combat","Conserver la cible (Sticky Lock)","sticky")
slider("Combat","Tolerance perte de cible (ms)","lockGrace",0,500)
choice("Combat","Priorite de cible","priority",{"Screen Center","Distance","Lowest Health"})
toggle("Combat","Afficher cible verrouillee","showTarget")
toggle("Combat","Motion Prediction","prediction")
slider("Combat","Avance de visee (ms)","leadMs",0,300)
note("Combat","Targets are acquired automatically in the FOV. Sticky Lock keeps the current target.")
note("Combat","Grace briefly reserves a lost target. Prediction estimates movement; it does not change hit validation.")
note("Combat","Silent Aim / Magic Bullet require a verified weapon integration. Not available in this build.")
note("Combat","Camera aim moves the view. Server-side hit validation remains unchanged.")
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
local function applySmoothPreset(enable)
    cfg.aim=enable; cfg.targetMode=1; cfg.manual=false; manualTargetId=nil
    cfg.sticky=true; cfg.useFov=true; cfg.wallCheck=true; cfg.teamCheck=true
    cfg.instant=false; cfg.smooth=90; cfg.turnRate=70; cfg.deadZone=2
    cfg.fov=100; cfg.aimDistance=350; cfg.aimPart=1; cfg.lockGrace=100
    cfg.prediction=false; cfg.profile=2
    refreshAll(); notify("Smooth preset applied. Camera aim enabled.")
end
action("Combat","APPLY SMOOTH PRESET",function() applySmoothPreset(true) end,accent)
do
    local unsupported=row("Combat",54)
    text(unsupported,"Silent Aim / Magic Bullet",UDim2.fromOffset(12,0),UDim2.new(1,-158,1,0),14)
    local state=text(unsupported,"UNAVAILABLE",UDim2.new(1,-148,0,0),UDim2.fromOffset(138,54),12,muted)
    state.TextXAlignment=Enum.TextXAlignment.Center
end
on(floating.Activated,function()
    cfg.aim=not cfg.aim
    markCustom()
    refreshAll(); notify(cfg.aim and "Aimbot enabled." or "Aimbot disabled.")
end)
toggle("Combat","Floating Aim Button","floatingAim")
choice("Combat","Target Type","targetMode",{"Players","NPC","Players + NPCs"})
toggle("Combat","Manual Target Only","manual")
local playerRows=row("Combat",0)
playerRows.AutomaticSize=Enum.AutomaticSize.Y
playerRows.BackgroundTransparency=1
make("UIListLayout",{Padding=UDim.new(0,8)},playerRows)
local function rebuildPlayers()
    for _,connection in ipairs(playerConnections) do connection:Disconnect() end
    table.clear(playerConnections)
    local function listOn(signal,callback)
        table.insert(playerConnections,signal:Connect(function()
            local ok,err=xpcall(callback,debug.traceback)
            if not ok then reportError(err) end
        end))
    end
    for _,child in ipairs(playerRows:GetChildren()) do
        if child:IsA("GuiObject") then child:Destroy() end
    end
    local list=Players:GetPlayers()
    table.sort(list,function(a,b) return a.Name<b.Name end)
    for _,other in ipairs(list) do
        if other~=me then
            local r=make("Frame",{Size=UDim2.new(1,0,0,108),BackgroundColor3=Color3.fromRGB(30,21,34),BorderSizePixel=0},playerRows)
            corner(r,8)
            text(r,other.DisplayName.." (@"..other.Name..")",UDim2.fromOffset(12,3),UDim2.new(1,-24,0,42),15)
            local ignore=button(r,ignored[tostring(other.UserId)] and "Ignored" or "Ignore",
                UDim2.new(0,12,0,54),UDim2.new(.5,-18,0,44))
            local choose=button(r,"Select Target",UDim2.new(.5,6,0,54),UDim2.new(.5,-18,0,44),accent)
            listOn(ignore.Activated,function()
                local key=tostring(other.UserId)
                ignored[key]=not ignored[key] or nil
                ignore.Text=ignored[key] and "Ignored" or "Ignore"
                notify(ignored[key] and (other.DisplayName.." ignored.") or (other.DisplayName.." allowed."))
            end)
            listOn(choose.Activated,function()
                ignored[tostring(other.UserId)]=nil
                manualTargetId=other.UserId; cfg.manual=true; cfg.aim=true; cfg.targetMode=1
                refreshAll(); notify("Manual target: "..other.DisplayName)
            end)
        end
    end
end
action("Combat","Refresh Player List",rebuildPlayers)
action("Combat","Clear Manual Target",function()
    cfg.manual=false; manualTargetId=nil; refreshAll(); notify("Automatic target selection restored.")
end)
on(Players.PlayerAdded,rebuildPlayers)
on(Players.PlayerRemoving,function(other)
    if manualTargetId==other.UserId then
        manualTargetId=nil; notify("Manual target left the server.")
    end
    -- Removing fires before GetPlayers loses the departing player; use deferred refresh.
    task.defer(function() if not stopped then rebuildPlayers() end end)
end)
rebuildPlayers()
toggle("Visual","Show Allies","showAllies")
choice("Visual","Ally Color","allyColor",colorNames)
slider("Visual","ESP Text Size","espTextSize",12,24)
slider("Visual","Line Thickness","lineWidth",1,4)
slider("Visual","Highlight Transparency (%)","espTransparency",0,100)
toggle("Misc","Performance Mode","performance")
slider("Misc","Visual Update Rate (Hz)","visualFps",10,60)
note("Misc","Performance mode limits visual updates. Camera aiming runs every frame.")
local profileRow=row("Misc")
text(profileRow,"Preset",UDim2.fromOffset(12,0),UDim2.new(1,-152,1,0))
local profileButton=button(profileRow,"Custom",UDim2.new(1,-138,0,6),UDim2.fromOffset(128,32),accent)
local profileNames={"Visual","Smooth Aim","Custom"}
profileRefresh=function() profileButton.Text=profileNames[cfg.profile] end
table.insert(refreshers,profileRefresh)
registerKey("Misc","profile")
profileRefresh()
on(profileButton.Activated,function()
    cfg.profile=cfg.profile%3+1
    if cfg.profile==1 then
        cfg.aim=false; cfg.lockNpc=false; cfg.esp=true; cfg.highlight=true
        cfg.name=true; cfg.distance=true; cfg.healthBar=true
    elseif cfg.profile==2 then
        cfg.aim=true; cfg.targetMode=1; cfg.manual=false; cfg.sticky=true; cfg.useFov=true
        cfg.wallCheck=true; cfg.teamCheck=true; cfg.instant=false
        cfg.fov=100; cfg.aimDistance=350; cfg.aimPart=1; cfg.prediction=false
        cfg.smooth=90; cfg.turnRate=70; cfg.deadZone=2; cfg.lockGrace=100
    end
    refreshAll(); notify("Preset: "..profileNames[cfg.profile])
end)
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
    rebuildPlayers(); refreshAll(); notify("Config loaded.")
end,Color3.fromRGB(55,110,190))
action("Misc","REINITIALISER CONFIG",function()
    for key,value in pairs(defaults) do cfg[key]=value end
    table.clear(ignored); manualTargetId=nil
    rebuildPlayers(); refreshAll(); notify("Settings reset. Saved file kept.")
end,Color3.fromRGB(160,55,65))
action("Misc","SUPPRIMER CONFIG FICHIER",function()
    if type(delfile)~="function" then notify("File deletion is unavailable."); return end
    local ok,err=pcall(function() delfile(configFile) end)
    notify(ok and "Saved config deleted." or ("Delete failed: "..tostring(err)))
end)
note("Misc","Saving requires file read/write support in this environment.")
action("Misc","FERMER ET TOUT RESTAURER",function() gui:Destroy() end)
for _,tab in ipairs(tabOrder) do
    action(tab,"Reset This Tab",function()
        confirm("Reset tab: "..tabNames[tab].."?",function()
            for key in pairs(tabKeys[tab] or {}) do cfg[key]=defaults[key] end
            if tab=="Combat" then table.clear(ignored); manualTargetId=nil; rebuildPlayers() end
            refreshAll(); notify("Tab reset: "..tabNames[tab])
        end)
    end)
end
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
    local export="MobileAssist V6\n"..table.concat(diagnostics,"\n\n")
    if type(setclipboard)=="function" then
        local ok,err=pcall(function() setclipboard(export) end)
        notify(ok and "Diagnostics copied." or ("Copy failed: "..tostring(err)))
    else
        diagnosticBox.Text=export; diagnosticBox.TextEditable=true; diagnosticBox:CaptureFocus()
        diagnosticBox.SelectionStart=1; diagnosticBox.CursorPosition=#export+1
        status.Text="Select and copy the diagnostic text."
    end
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

-- TEMPORARY BYTECODE EXPORT: explicit user action; results stay on this device.
do
    local busy=false
    local statusText="Press CHECK EXPORT SUPPORT. Results will appear here."
    local statusRow=row("Misc",210)
    statusRow.LayoutOrder=-40
    local statusScroll=make("ScrollingFrame",{Position=UDim2.fromOffset(0,0),Size=UDim2.fromScale(1,1),
        BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=3,
        AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.new(),
        ScrollingDirection=Enum.ScrollingDirection.Y},statusRow)
    local statusLabel=text(statusScroll,statusText,UDim2.fromOffset(12,10),UDim2.new(1,-28,0,0),14)
    statusLabel.AutomaticSize=Enum.AutomaticSize.Y
    statusLabel.TextYAlignment=Enum.TextYAlignment.Top
    local function show(message)
        statusText=message
        if not stopped then statusLabel.Text=message end
    end
    local function supportReport()
        return "CLIENT BYTECODE EXPORT\n\ngetscriptbytecode: "
            ..(type(getscriptbytecode)=="function" and "available" or "MISSING")
            .."\nwritefile: "..(type(writefile)=="function" and "available" or "MISSING")
            .."\nreadfile: "..(type(readfile)=="function" and "available" or "not available")
            .."\nclipboard: "..(type(setclipboard)=="function" and "available" or "not available")
    end
    local check=action("Misc","CHECK EXPORT SUPPORT",function()
        if busy then return end
        show(supportReport())
    end)
    check.LayoutOrder=-50
    local export=action("Misc","EXPORT WEAPON BYTECODE (TEMP)",function()
        if busy then show("An export is already running. Please wait."); return end
        if type(getscriptbytecode)~="function" or type(writefile)~="function" then
            show(supportReport().."\n\nExport cannot run: the required functions are missing.")
            return
        end
        busy=true
        show("Starting export...\nThe script does not upload data automatically.")
        task.spawn(function()
            -- Yield once so the running status can render before an executor API call.
            task.wait()
            local ok,err=xpcall(function()
                local playerScripts=me:FindFirstChild("PlayerScripts")
                local weapons=game:GetService("ReplicatedStorage"):FindFirstChild("Weapons")
                local targets={
                    {name="ArmesClient",object=playerScripts and playerScripts:FindFirstChild("ArmesClient")},
                    {name="WeaponData",object=weapons and weapons:FindFirstChild("WeaponData")},
                    {name="Config",object=weapons and weapons:FindFirstChild("Config")},
                    {name="AideVisee",object=weapons and weapons:FindFirstChild("AideVisee")},
                }
                local manifest={format="mobileassist-client-bytecode",version=1,entries={}}
                local lines={"CLIENT BYTECODE EXPORT"}
                local savedCount=0
                for _,target in ipairs(targets) do
                    if stopped then return end
                    show(table.concat(lines,"\n").."\nReading "..target.name.."...")
                    task.wait()
                    local entry={name=target.name,status="not-found"}
                    if target.object then
                        entry.path=target.object:GetFullName()
                        local read,bytes=pcall(getscriptbytecode,target.object)
                        if not read then
                            entry.status="read-failed"; entry.error=tostring(bytes)
                        elseif type(bytes)~="string" or #bytes==0 then
                            entry.status="no-bytecode"
                        elseif #bytes>2097152 then
                            entry.status="size-limit"; entry.bytes=#bytes
                        else
                            entry.bytes=#bytes; entry.firstByte=string.byte(bytes,1)
                            local filename="client_"..target.name..".bin"
                            local written,writeError=pcall(writefile,filename,bytes)
                            if written then
                                entry.file=filename; entry.status="saved-unverified"
                                if type(readfile)=="function" then
                                    local verified,content=pcall(readfile,filename)
                                    entry.status=(verified and content==bytes) and "saved-verified" or "write-verification-failed"
                                end
                                if entry.status~="write-verification-failed" then savedCount=savedCount+1 end
                            else
                                entry.status="save-failed"; entry.error=tostring(writeError)
                            end
                        end
                    end
                    table.insert(manifest.entries,entry)
                    table.insert(lines,target.name..": "..entry.status
                        ..(entry.bytes and (" ("..entry.bytes.." bytes)") or ""))
                    if entry.error then table.insert(lines,"  "..entry.error) end
                end
                if stopped then return end
                local manifestOk,manifestError=pcall(function()
                    writefile("client_bytecode_manifest.json",Http:JSONEncode(manifest))
                end)
                table.insert(lines,manifestOk and "Manifest: client_bytecode_manifest.json"
                    or ("Manifest failed: "..tostring(manifestError)))
                table.insert(lines,savedCount>0 and "Attach the .bin files and manifest in the chat."
                    or "No usable files saved. Copy this status and send it in the chat.")
                show(table.concat(lines,"\n"))
                notify(savedCount>0 and "Bytecode export finished. Check the Misc status panel."
                    or "Bytecode export failed. Check the Misc status panel.")
            end,debug.traceback)
            busy=false
            if not ok and not stopped then show("EXPORT ERROR\n"..tostring(err)) end
        end)
    end,accent)
    export.LayoutOrder=-30
    -- Store-only ZIP + Base64 keep binary bytes intact without an upload service.
    local function zipAndEncode(files)
        local function le16(n) return string.char(n%256,math.floor(n/256)%256) end
        local function le32(n)
            return string.char(n%256,math.floor(n/256)%256,math.floor(n/65536)%256,math.floor(n/16777216)%256)
        end
        local crcTable={}
        for i=0,255 do
            local value=i
            for _=1,8 do
                value=value%2==1 and bit32.bxor(bit32.rshift(value,1),3988292384) or bit32.rshift(value,1)
            end
            crcTable[i]=value
        end
        local function crc32(data)
            local value=4294967295
            for i=1,#data do
                value=bit32.bxor(bit32.rshift(value,8),crcTable[bit32.bxor(value,string.byte(data,i))%256])
                if i%32768==0 then
                    if stopped then error("Export cancelled.") end
                    task.wait()
                end
            end
            return bit32.bxor(value,4294967295)
        end
        local localParts,centralParts={},{}
        local offset=0
        for i,file in ipairs(files) do
            local name,data=file.name,file.data
            local checksum=crc32(data)
            local header="PK\003\004"..le16(20)..le16(0)..le16(0)..le16(0)..le16(33)
                ..le32(checksum)..le32(#data)..le32(#data)..le16(#name)..le16(0)..name
            localParts[i]=header..data
            centralParts[i]="PK\001\002"..le16(20)..le16(20)..le16(0)..le16(0)..le16(0)..le16(33)
                ..le32(checksum)..le32(#data)..le32(#data)..le16(#name)..le16(0)..le16(0)
                ..le16(0)..le16(0)..le32(0)..le32(offset)..name
            offset=offset+#header+#data
        end
        local central=table.concat(centralParts)
        local archive=table.concat(localParts)..central.."PK\005\006"..le16(0)..le16(0)
            ..le16(#files)..le16(#files)..le32(#central)..le32(offset)..le16(0)
        local alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
        local codes={}
        for i=1,64 do codes[i]=string.byte(alphabet,i) end
        local encoded={}
        for i=1,#archive,3 do
            local a,b,c=string.byte(archive,i,i+2)
            local hasB,hasC=b~=nil,c~=nil
            b=b or 0; c=c or 0
            local packed=a*65536+b*256+c
            encoded[#encoded+1]=string.char(
                codes[math.floor(packed/262144)%64+1],codes[math.floor(packed/4096)%64+1],
                hasB and codes[math.floor(packed/64)%64+1] or 61,hasC and codes[packed%64+1] or 61)
            if i%24576==1 then
                if stopped then error("Export cancelled.") end
                task.wait()
            end
        end
        return table.concat(encoded)
    end
    local copyZip=action("Misc","COPY ZIP FOR IPHONE",function()
        if busy then show("An export is already running. Please wait."); return end
        if type(readfile)~="function" or type(setclipboard)~="function" or type(bit32)~="table" then
            show("ZIP export requires readfile, clipboard and bit32 support."); return
        end
        busy=true
        show("Preparing ZIP for the iPhone clipboard...")
        task.spawn(function()
            task.wait()
            local ok,err=xpcall(function()
                local names={"client_ArmesClient.bin","client_WeaponData.bin","client_Config.bin","client_AideVisee.bin"}
                local manifestText=readfile("client_bytecode_manifest.json")
                local manifest=Http:JSONDecode(manifestText)
                if type(manifest)~="table" or manifest.format~="mobileassist-client-bytecode" or type(manifest.entries)~="table" then
                    error("Valid export manifest missing. Run EXPORT WEAPON BYTECODE again.")
                end
                local expected={}
                for _,entry in ipairs(manifest.entries) do
                    if type(entry)=="table" and type(entry.file)=="string" and type(entry.bytes)=="number"
                        and entry.bytes>0 and (entry.status=="saved-verified" or entry.status=="saved-unverified") then
                        expected[entry.file]=entry.bytes
                    end
                end
                local files,total,binaries={},0,0
                for _,name in ipairs(names) do
                    local read,data=pcall(readfile,name)
                    if expected[name] and read and type(data)=="string" and #data>0 and #data==expected[name] then
                        total=total+#data
                        if total>1048576 then error("Archive exceeds the 1 MB clipboard export limit.") end
                        files[#files+1]={name=name,data=data}
                        binaries=binaries+1
                    end
                end
                if binaries==0 then error("No bytecode files found. Run EXPORT WEAPON BYTECODE first.") end
                if total+#manifestText>1048576 then error("Archive exceeds the 1 MB clipboard export limit.") end
                files[#files+1]={name="client_bytecode_manifest.json",data=manifestText}
                local encoded=zipAndEncode(files)
                if stopped then return end
                setclipboard(encoded)
                show("ZIP COPIED: "..binaries.." bytecode file(s), "..#files.." total file(s).\n\n"
                    .."Open your iPhone shortcut:\nGet Clipboard > Base64 Decode > Set Name: ClientExport.zip > Save File.\n\n"
                    .."Enable Ask Where to Save. Then attach ClientExport.zip in the chat.\n"
                    .."Do not copy other text before running the shortcut.")
                notify("ZIP copied as Base64. Open your iPhone shortcut to save it.")
            end,debug.traceback)
            busy=false
            if not ok and not stopped then show("ZIP EXPORT ERROR\n"..tostring(err)) end
        end)
    end,accent)
    copyZip.LayoutOrder=-25
    local copy=action("Misc","COPY EXPORT STATUS",function()
        if type(setclipboard)~="function" then
            show(statusText.."\nClipboard unavailable. Send a screenshot of this panel."); return
        end
        local ok,err=pcall(setclipboard,statusText)
        if ok then notify("Export status copied.") else show(statusText.."\nCopy failed: "..tostring(err)) end
    end)
    copy.LayoutOrder=-20
end
-- END TEMPORARY BYTECODE EXPORT.
selectTab("Visual")
local function layout(viewport)
    local inset=Vector2.new(0,0)
    local ok,result=pcall(function() return GuiService:GetGuiInset() end)
    if ok then inset=result end
    safeTop=math.max(80,inset.Y+12)
    -- Match the reference in landscape while keeping a readable mobile portrait fallback.
    local sizes={{720,430},{960,540},{1100,620}}
    local preference=sizes[cfg.uiSize]
    local portrait=viewport.X<viewport.Y
    local preferredWidth=portrait and (350+(cfg.uiSize-1)*10) or preference[1]
    local preferredHeight=portrait and (460+(cfg.uiSize-1)*60) or preference[2]
    uiWidth=math.max(240,math.min(preferredWidth,viewport.X-24))
    uiHeight=math.max(160,math.min(preferredHeight,viewport.Y-safeTop-16))
    window.Size=UDim2.fromOffset(uiWidth,uiHeight)
    local x=window.Position.X.Scale*viewport.X+window.Position.X.Offset
    local y=window.Position.Y.Scale*viewport.Y+window.Position.Y.Offset
    local minX,maxX=uiWidth/2+12,viewport.X-uiWidth/2-12
    local minY,maxY=safeTop+uiHeight/2,viewport.Y-uiHeight/2-12
    window.Position=UDim2.fromOffset(math.clamp(x,minX,math.max(minX,maxX)),
        math.clamp(y,minY,math.max(minY,maxY)))
    title.Size=UDim2.fromOffset(uiWidth-116,26); title.TextSize=portrait and 16 or 22
    subtitle.Size=UDim2.fromOffset(uiWidth-40,18)
    subtitle.TextWrapped=false; subtitle.TextTruncate=Enum.TextTruncate.AtEnd
    minimize.Position=UDim2.new(1,-84,0,10); minimize.Size=UDim2.fromOffset(32,32)
    close.Position=UDim2.new(1,-44,0,10); close.Size=UDim2.fromOffset(32,32)
    local sidebar=not portrait
    navigation.Position=UDim2.fromOffset(14,sidebar and 76 or 62)
    navigation.Size=sidebar and UDim2.fromOffset(158,uiHeight-116) or UDim2.fromOffset(uiWidth-28,36)
    navigation.ScrollingDirection=sidebar and Enum.ScrollingDirection.Y or Enum.ScrollingDirection.X
    navigation.CanvasSize=sidebar and UDim2.fromOffset(0,6*62) or UDim2.new()
    navigation.ScrollBarThickness=sidebar and 2 or 0
    local tabWidth=(uiWidth-24)/6
    for i,tab in ipairs(tabOrder) do
        nav[tab].Position=sidebar and UDim2.fromOffset(0,(i-1)*62) or UDim2.fromOffset((i-1)*tabWidth,0)
        nav[tab].Size=sidebar and UDim2.fromOffset(150,54) or UDim2.fromOffset(tabWidth-2,34)
        nav[tab].TextSize=sidebar and 15 or 11
        pages[tab].Position=UDim2.fromOffset(sidebar and 184 or 12,sidebar and 76 or 106)
        pages[tab].Size=UDim2.fromOffset(sidebar and uiWidth-200 or uiWidth-24,
            math.max(30,uiHeight-(sidebar and 116 or 142)))
    end
    status.Position=UDim2.fromOffset(14,uiHeight-30)
    status.Size=UDim2.fromOffset(uiWidth-28,22); status.TextSize=12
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
local function validEnemy(other)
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
    if not cfg.wallCheck then return true end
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
on(me.CharacterAdded,trackCharacter)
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
targetStatus=text(overlay,"",UDim2.new(.5,0,0,100),UDim2.fromOffset(480,26),14)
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
    if distance>cfg.aimDistance then return end
    aliveTargets[character]=true
    local p,onScreen=ctx.camera:WorldToViewportPoint(part.Position)
    local dx,dy=p.X-ctx.center.X,p.Y-ctx.center.Y
    local separation=math.sqrt(dx*dx+dy*dy)
    if not onScreen or (cfg.useFov and separation>cfg.fov)
        or not visible(ctx.camera,character,part) then return end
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
                if cfg.aim and cfg.targetMode~=2 and validEnemy(other)
                    and (not cfg.manual or manualTargetId==other.UserId) then
                    consider(character,humanoid,other.DisplayName,aimContext)
                end
            elseif records[other] then eraseRecord(other) end
        end
    end
    local npcEnabled=not cfg.manual and (cfg.lockNpc or (cfg.aim and cfg.targetMode~=1))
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
    if not cfg.aim and not npcEnabled then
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
    targetStatus.Visible=cfg.showTarget and (cfg.aim or npcEnabled)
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
    if selected and (cfg.instant or selected.separation>cfg.deadZone) then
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
