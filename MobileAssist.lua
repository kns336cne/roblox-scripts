-- MobileAssistV3.lua
-- Client-only controls. No weapon remotes or server-side rewards are modified.
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local Http = game:GetService("HttpService")
local me = Players.LocalPlayer
local playerGui = me:WaitForChild("PlayerGui")
local old = playerGui:FindFirstChild("MobileAssist")
if old then old:Destroy() end

local defaults = {
    esp=false, highlight=false, box=false, name=false, distance=false,
    healthBar=false, healthText=false, tracer=false, skeleton=false,
    skeletonColor=1, tracerColor=1, boxColor=1, fovColor=1,
    rainbowSkeleton=false, rainbowTracer=false, rainbowBox=false,
    rainbowSpeed=12, espDistance=2500, showFov=true, fov=130,
    aim=false, useFov=true, wallCheck=true, teamCheck=true,
    instant=false, smooth=85, aimDistance=600, aimPart=1,
    sticky=true, lockGrace=150, priority=1, showTarget=true,
    prediction=false, leadMs=100,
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
}
local palette = {
    {"Rose",Color3.fromRGB(255,45,145)},
    {"Bleu",Color3.fromRGB(60,160,255)},
    {"Vert",Color3.fromRGB(75,230,145)},
    {"Rouge",Color3.fromRGB(255,80,85)},
    {"Violet",Color3.fromRGB(180,100,255)},
    {"Blanc",Color3.fromRGB(240,240,250)},
}
local accent=palette[1][2]
local white=Color3.fromRGB(240,232,241)
local muted=Color3.fromRGB(175,160,178)
local connections, refreshers, records = {}, {}, {}
local restores = {}
local stopped=false
local renderName="MobileAssistCamera"
local configFile="mobileassist_v2_config.json"
local function on(signal,fn)
    local c=signal:Connect(fn)
    table.insert(connections,c)
    return c
end
local function make(class,props,parent)
    local o=Instance.new(class)
    for k,v in pairs(props) do o[k]=v end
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
    DisplayOrder=100,ZIndexBehavior=Enum.ZIndexBehavior.Sibling,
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
    Position=UDim2.fromScale(.5,.5),BackgroundColor3=Color3.fromRGB(17,9,22),
    BorderSizePixel=0,Active=true,
},gui)
corner(window,14)
make("UIStroke",{Color=accent,Thickness=2},window)
make("UIGradient",{
    Color=ColorSequence.new(Color3.fromRGB(88,10,57),Color3.fromRGB(15,8,24)),
    Rotation=35,
},window)
local scale=make("UIScale",{Scale=1},window)
local function text(parent,label,pos,size,fontSize,color)
    return make("TextLabel",{
        Text=label,Position=pos,Size=size,BackgroundTransparency=1,
        TextColor3=color or white,Font=Enum.Font.Gotham,
        TextSize=fontSize or 15,TextXAlignment=Enum.TextXAlignment.Left,
    },parent)
end
local title=text(window,"MOBILE ASSIST V3 / GUILD WARS",UDim2.fromOffset(18,8),
    UDim2.fromOffset(650,30),21)
title.Font=Enum.Font.GothamBold
text(window,"JOUEUR : "..me.DisplayName,UDim2.fromOffset(18,39),
    UDim2.fromOffset(650,20),12,muted)
local status=text(window,"Effets et controles locaux",UDim2.fromOffset(190,508),
    UDim2.fromOffset(690,24),12,muted)
local function notify(message) status.Text=message end
local function button(parent,label,pos,size,color)
    local b=make("TextButton",{
        Text=label,Position=pos,Size=size,BackgroundColor3=color or Color3.fromRGB(38,25,42),
        TextColor3=white,Font=Enum.Font.GothamBold,TextSize=14,BorderSizePixel=0,
    },parent)
    corner(b,8)
    return b
end
local minimize=button(window,"-",UDim2.fromOffset(804,14),UDim2.fromOffset(34,30))
local close=button(window,"X",UDim2.fromOffset(846,14),UDim2.fromOffset(34,30))
local reopen=button(gui,"ASSIST",UDim2.fromOffset(12,75),UDim2.fromOffset(90,40),accent)
reopen.Visible=false
on(minimize.Activated,function() window.Visible=false; reopen.Visible=true end)
on(reopen.Activated,function() window.Visible=true; reopen.Visible=false end)
on(close.Activated,function() gui:Destroy() end)
local pages, nav={},{}
local function selectTab(name)
    for key,page in pairs(pages) do
        page.Visible=key==name
        nav[key].BackgroundColor3=key==name and accent or Color3.fromRGB(35,23,39)
    end
end
for i,name in ipairs({"Visual","Combat","Farms","Player","Skin","Misc"}) do
    local b=button(window,name,UDim2.fromOffset(14,80+(i-1)*65),UDim2.fromOffset(156,54))
    nav[name]=b
    local page=make("ScrollingFrame",{
        Position=UDim2.fromOffset(188,80),Size=UDim2.fromOffset(694,420),
        BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=4,
        ScrollBarImageColor3=accent,AutomaticCanvasSize=Enum.AutomaticSize.Y,
        CanvasSize=UDim2.new(),ScrollingDirection=Enum.ScrollingDirection.Y,
        Visible=false,
    },window)
    make("UIListLayout",{Padding=UDim.new(0,8),SortOrder=Enum.SortOrder.LayoutOrder},page)
    make("UIPadding",{PaddingRight=UDim.new(0,8),PaddingBottom=UDim.new(0,10)},page)
    pages[name]=page
    on(b.Activated,function() selectTab(name) end)
end
local function row(tab,height)
    local page=pages[tab]
    local r=make("Frame",{
        Size=UDim2.new(1,0,0,height or 46),BorderSizePixel=0,
        BackgroundColor3=Color3.fromRGB(30,21,34),LayoutOrder=#page:GetChildren(),
    },page)
    corner(r,9)
    return r
end
local function note(tab,message)
    local r=row(tab,60)
    local label=text(r,message,UDim2.fromOffset(12,5),UDim2.new(1,-24,1,-10),13,muted)
    label.TextWrapped=true
end
local function toggle(tab,label,key)
    local r=row(tab)
    text(r,label,UDim2.fromOffset(14,0),UDim2.new(1,-100,1,0))
    local b=button(r,"",UDim2.new(1,-80,0,8),UDim2.fromOffset(68,30))
    local function refresh()
        b.Text=cfg[key] and "ON" or "OFF"
        b.BackgroundColor3=cfg[key] and accent or Color3.fromRGB(48,36,51)
    end
    table.insert(refreshers,refresh)
    refresh()
    on(b.Activated,function() cfg[key]=not cfg[key]; refresh() end)
end
local activeSlider=nil
local function slider(tab,label,key,minimum,maximum)
    local r=row(tab,65)
    local labelObject=text(r,"",UDim2.fromOffset(14,4),UDim2.new(1,-28,0,25),14)
    local track=make("Frame",{
        Position=UDim2.fromOffset(16,45),Size=UDim2.new(1,-32,0,7),
        BackgroundColor3=Color3.fromRGB(51,37,55),BorderSizePixel=0,
    },r)
    corner(track,6)
    local fill=make("Frame",{Size=UDim2.fromScale(0,1),BackgroundColor3=accent,BorderSizePixel=0},track)
    corner(fill,6)
    local knob=make("Frame",{
        AnchorPoint=Vector2.new(.5,.5),Size=UDim2.fromOffset(17,17),
        Position=UDim2.fromScale(0,.5),BackgroundColor3=white,BorderSizePixel=0,
    },track)
    corner(knob,12)
    local hit=make("TextButton",{
        Text="",BackgroundTransparency=1,Position=UDim2.fromOffset(0,30),
        Size=UDim2.new(1,0,0,35),
    },r)
    local function refresh()
        local ratio=(cfg[key]-minimum)/(maximum-minimum)
        labelObject.Text=label.."  "..tostring(cfg[key])
        fill.Size=UDim2.fromScale(ratio,1)
        knob.Position=UDim2.fromScale(ratio,.5)
    end
    local function update(x)
        local width=track.AbsoluteSize.X
        if width<=0 then return end
        local ratio=math.clamp((x-track.AbsolutePosition.X)/width,0,1)
        cfg[key]=math.floor(minimum+(maximum-minimum)*ratio+.5)
        refresh()
    end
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
    local r=row(tab)
    text(r,label,UDim2.fromOffset(14,0),UDim2.new(1,-190,1,0))
    local b=button(r,"",UDim2.new(1,-174,0,8),UDim2.fromOffset(162,30),accent)
    local function refresh() b.Text=options[cfg[key]] end
    table.insert(refreshers,refresh)
    refresh()
    on(b.Activated,function() cfg[key]=cfg[key]%#options+1; refresh() end)
end
local function action(tab,label,callback,color)
    local r=row(tab,50)
    local b=button(r,label,UDim2.fromOffset(0,0),UDim2.fromScale(1,1),color)
    on(b.Activated,callback)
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
slider("Combat","Max Distance","aimDistance",50,2000)
choice("Combat","Aim Part","aimPart",{"Head","Torso","Closest"})
toggle("Combat","Conserver la cible (Sticky Lock)","sticky")
slider("Combat","Tolerance perte de cible (ms)","lockGrace",0,500)
choice("Combat","Priorite de cible","priority",{"Centre du FOV","Distance","Vie restante"})
toggle("Combat","Afficher cible verrouillee","showTarget")
toggle("Combat","Anticipation du mouvement","prediction")
slider("Combat","Avance de visee (ms)","leadMs",0,300)
note("Combat","Activation : verrouillage automatique sur la partie choisie. Sticky Lock garde la cible tant qu'elle reste valide dans le FOV.")
note("Combat","Tolerance : reserve la cible brièvement, sans viser a travers un obstacle. Anticipation : estimation camera, pas un Magic Bullet.")
note("Combat","Silent Aim / Magic Bullet : indisponibles sans le code des armes et leur validation serveur.")
note("Combat","Pas de mode anti-detection garanti. La visee camera ne garantit pas les impacts.")
slider("Farms","Rayon zone","zoneRadius",5,100)
toggle("Farms","Lock NPC (camera uniquement)","lockNpc")
toggle("Farms","Zone sol (repere local)","zone")
note("Farms","Auto-farm : non implemente. Les captures ne donnent ni les objectifs, ni les appels serveur des recompenses.")
toggle("Player","Speed Boost","speed")
slider("Player","WalkSpeed","walkSpeed",16,150)
toggle("Player","Noclip","noclip")
toggle("Player","Fly (camera + joystick)","fly")
slider("Player","FlySpeed","flySpeed",5,150)
toggle("Player","Vehicle Fly","vehicleFly")
slider("Player","Vehicle Fly Speed","vehicleSpeed",5,200)
note("Player","Fly : boutons + / - pour monter ou descendre. Vehicule : joystick du vehicule. Le serveur peut corriger ces deplacements.")
toggle("Skin","Invisible (vue locale)","invisible")
toggle("Skin","Skin Void (vue locale)","void")
toggle("Skin","Rainbow Outfit (vue locale)","rainbowOutfit")
slider("Skin","Outfit Rainbow Speed","outfitSpeed",1,20)
toggle("Skin","Masquer accessoires 3D (local)","hideAccessories")
note("Skin","Tenues Sauvagerie / perso / Reaper / Akatsuki / Hamster / 92i : identifiants des vetements manquants.")
note("Skin","Les effets locaux ne rendent pas le personnage invisible pour les autres joueurs.")
local function refreshAll() for _,fn in ipairs(refreshers) do fn() end end
action("Misc","SAUVEGARDER CONFIG",function()
    if type(writefile)~="function" then notify("Sauvegarde fichier non disponible dans cet environnement."); return end
    local ok,err=pcall(function() writefile(configFile,Http:JSONEncode({version=2,settings=cfg})) end)
    notify(ok and "Configuration enregistree." or ("Erreur sauvegarde : "..tostring(err)))
end,Color3.fromRGB(50,155,90))
action("Misc","CHARGER CONFIG",function()
    if type(readfile)~="function" then notify("Lecture fichier non disponible dans cet environnement."); return end
    local ok,data=pcall(function() return Http:JSONDecode(readfile(configFile)) end)
    if not ok or type(data)~="table" or data.version~=2 or type(data.settings)~="table" then
        notify("Configuration absente, invalide ou incompatible."); return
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
    refreshAll(); notify("Configuration chargee.")
end,Color3.fromRGB(55,110,190))
action("Misc","REINITIALISER CONFIG",function()
    for key,value in pairs(defaults) do cfg[key]=value end
    refreshAll(); notify("Reglages reinitialises. Le fichier sauvegarde reste present.")
end,Color3.fromRGB(160,55,65))
action("Misc","SUPPRIMER CONFIG FICHIER",function()
    if type(delfile)~="function" then notify("Suppression fichier non disponible."); return end
    local ok,err=pcall(function() delfile(configFile) end)
    notify(ok and "Fichier supprime." or ("Suppression impossible : "..tostring(err)))
end)
note("Misc","Fichier : "..configFile..". API fichiers facultative selon l'executeur.")
action("Misc","FERMER ET TOUT RESTAURER",function() gui:Destroy() end)
selectTab("Visual")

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
            local width,height=900*scale.Scale,540*scale.Scale
            local x=drag.position.X.Scale*viewport.X+drag.position.X.Offset+delta.X
            local y=drag.position.Y.Scale*viewport.Y+drag.position.Y.Offset+delta.Y
            window.Position=UDim2.fromOffset(math.clamp(x,width/2,viewport.X-width/2),
                math.clamp(y,height/2,viewport.Y-height/2))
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
    local label=text(frame,"",UDim2.new(),UDim2.fromOffset(220,44),12)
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
local function validEnemy(other)
    return other~=me and not (cfg.teamCheck and not me.Neutral and not other.Neutral and me.Team==other.Team)
end
local function rainbow(enabled,index,now)
    return enabled and Color3.fromHSV((now*cfg.rainbowSpeed/40)%1,1,1) or palette[index][2]
end
local function visible(camera,character,part)
    if not cfg.wallCheck then return true end
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances=me.Character and {me.Character} or {}
    params.IgnoreWater=true
    local origin=camera.CFrame.Position
    local hit=workspace:Raycast(origin,part.Position-origin,params)
    return not hit or hit.Instance:IsDescendantOf(character)
end
local function aimPart(character,camera,center)
    if cfg.aimPart==1 then return character:FindFirstChild("Head") end
    if cfg.aimPart==2 then
        return character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
            or character:FindFirstChild("HumanoidRootPart")
    end
    local best,result=math.huge,nil
    for _,part in ipairs(character:GetChildren()) do
        if part:IsA("BasePart") and part.Name~="HumanoidRootPart" then
            local p,onScreen=camera:WorldToViewportPoint(part.Position)
            if onScreen then
                local distance=(Vector2.new(p.X,p.Y)-center).Magnitude
                if distance<best then best=distance; result=part end
            end
        end
    end
    return result
end
local function bounds(character,camera)
    local cf,size=character:GetBoundingBox()
    local minX,minY,maxX,maxY=math.huge,math.huge,-math.huge,-math.huge
    for _,x in ipairs({-1,1}) do for _,y in ipairs({-1,1}) do for _,z in ipairs({-1,1}) do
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
    r.box.Visible=false; r.label.Visible=false; r.bar.Visible=false; r.tracer.Visible=false
    for _,bone in ipairs(r.bones) do bone.Visible=false end
    if not (cfg.box or cfg.name or cfg.distance or cfg.healthText or cfg.healthBar or cfg.tracer or cfg.skeleton) then return end
    local x,y,x2,y2=bounds(r.character,camera)
    if not x then return end
    local boxColor=rainbow(cfg.rainbowBox,cfg.boxColor,now)
    r.box.Position=UDim2.fromOffset(x,y); r.box.Size=UDim2.fromOffset(x2-x,y2-y)
    r.box.Visible=cfg.box; r.stroke.Color=boxColor
    local pieces={}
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
            Vector2.new((x+x2)/2,y2),rainbow(cfg.rainbowTracer,cfg.tracerColor,now))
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
                        rainbow(cfg.rainbowSkeleton,cfg.skeletonColor,now),1.5)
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
local targetStatus=text(overlay,"",UDim2.new(.5,0,0,44),UDim2.fromOffset(480,26),13)
targetStatus.AnchorPoint=Vector2.new(.5,0)
targetStatus.TextXAlignment=Enum.TextXAlignment.Center
targetStatus.TextStrokeTransparency=.2
local lockedCharacter=nil
local lostAt=nil
local function frame(dt)
    local camera=workspace.CurrentCamera
    if not camera then return end
    local viewport=camera.ViewportSize
    scale.Scale=math.max(.1,math.min(1,(viewport.X-24)/900,(viewport.Y-24)/540))
    fov.Visible=cfg.showFov
    fov.Size=UDim2.fromOffset(cfg.fov*2,cfg.fov*2)
    fovStroke.Color=palette[cfg.fovColor][2]
    local now=os.clock()
    local center=viewport/2
    local origin=camera.CFrame.Position
    local root=me.Character and me.Character:FindFirstChild("HumanoidRootPart")
    local rangeOrigin=root and root.Position or origin
    local candidates,aliveTargets={},{}
    local best=nil
    local function consider(character,humanoid,label)
        local part=aimPart(character,camera,center)
        if not part or not part:IsA("BasePart") then return end
        local distance=(part.Position-rangeOrigin).Magnitude
        if distance>cfg.aimDistance then return end
        aliveTargets[character]=true
        local p,onScreen=camera:WorldToViewportPoint(part.Position)
        local separation=(Vector2.new(p.X,p.Y)-center).Magnitude
        if not onScreen or (cfg.useFov and separation>cfg.fov)
            or not visible(camera,character,part) then return end
        local score=separation
        if cfg.priority==2 then score=distance end
        if cfg.priority==3 then score=humanoid.Health end
        local candidate={character=character,part=part,label=label,distance=distance,
            separation=separation,score=score,point=Vector2.new(p.X,p.Y)}
        candidates[character]=candidate
        if not best or score<best.score or (score==best.score and separation<best.separation) then
            best=candidate
        end
    end
    for _,other in ipairs(Players:GetPlayers()) do
        if other~=me then
            local character=other.Character
            local humanoid=character and character:FindFirstChildOfClass("Humanoid")
            local otherRoot=character and character:FindFirstChild("HumanoidRootPart")
            if validEnemy(other) and humanoid and humanoid.Health>0 and otherRoot then
                local distance=(otherRoot.Position-rangeOrigin).Magnitude
                if cfg.esp and distance<=cfg.espDistance then
                    local r=recordFor(other,character); r.displayName=other.DisplayName
                    drawRecord(r,humanoid,camera,distance,now)
                elseif records[other] then
                    records[other].frame.Visible=false; records[other].highlight.Enabled=false
                end
                if cfg.aim then consider(character,humanoid,other.DisplayName) end
            elseif records[other] then eraseRecord(other) end
        end
    end
    if cfg.lockNpc then
        scanNpcs(now)
        for _,humanoid in ipairs(npcCache) do
            local character=humanoid.Parent
            if character and humanoid.Health>0
                and not Players:GetPlayerFromCharacter(character) then
                consider(character,humanoid,"NPC : "..character.Name)
            end
        end
    end
    local selected=best
    local holding=false
    if not cfg.aim and not cfg.lockNpc then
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
    targetStatus.Visible=cfg.showTarget and (cfg.aim or cfg.lockNpc)
    if selected then
        targetMarker.Position=UDim2.fromOffset(selected.point.X,selected.point.Y)
        targetStatus.Text=string.format("LOCK : %s | %s | %d studs",selected.label,
            selected.part.Name,math.floor(selected.distance))
    else
        targetStatus.Text=holding and "LOCK : cible temporairement hors vue"
            or "LOCK : recherche d'une cible dans le FOV"
    end
    if selected then
        local destination=selected.part.Position
        if cfg.prediction then
            destination=destination+selected.part.AssemblyLinearVelocity*(cfg.leadMs/1000)
        end
        if (destination-origin).Magnitude>.01 then
        local alpha=cfg.instant and 1 or 1-math.exp(-(2+(100-cfg.smooth)*.28)*dt)
        camera.CFrame=camera.CFrame:Lerp(CFrame.lookAt(origin,destination),alpha)
        end
    end
    updateCharacter(dt,camera)
end
Run:BindToRenderStep(renderName,Enum.RenderPriority.Camera.Value+1,function(dt)
    if stopped then return end
    local ok,err=xpcall(function() frame(dt) end,debug.traceback)
    if not ok then
        warn("MobileAssist stopped: "..tostring(err))
        gui:Destroy()
    end
end)
