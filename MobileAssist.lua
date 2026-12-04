-- MobileAssistV5.lua
-- Roblox Luau: compact responsive UI; targeting caches are reused between frames.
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
    rainbowSpeed=12, espDistance=2500, showFov=true, fov=130,
    aim=false, useFov=true, wallCheck=true, teamCheck=true,
    instant=false, smooth=85, aimDistance=600, aimPart=1,
    sticky=true, lockGrace=150, priority=1, showTarget=true,
    prediction=false, leadMs=100,
    targetMode=1, manual=false, floatingAim=true, profile=3,
    uiSize=1, showHelp=false, showDiagnostics=false,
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
}
local palette = {
    {"Rose",Color3.fromRGB(255,45,145)},
    {"Bleu",Color3.fromRGB(60,160,255)},
    {"Vert",Color3.fromRGB(75,230,145)},
    {"Rouge",Color3.fromRGB(255,80,85)},
    {"Violet",Color3.fromRGB(180,100,255)},
    {"Blanc",Color3.fromRGB(240,240,250)},
}
local accent=Color3.fromRGB(236,94,153)
local activeFill=Color3.fromRGB(68,33,51)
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
    Position=UDim2.fromScale(.5,.5),BackgroundColor3=Color3.fromRGB(17,19,25),
    BorderSizePixel=0,Active=true,ZIndex=20,
},gui)
corner(window,12)
make("UIStroke",{Color=Color3.fromRGB(53,58,72),Thickness=1},window)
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
    ["ESP Enabled"]="Activer les visuels", ["Highlight"]="Surbrillance",
    ["Box"]="Cadre",["Name"]="Pseudo",["Health Bar"]="Barre de vie",
    ["Health Text"]="Points de vie",["Tracer"]="Ligne vers le joueur",["Skeleton"]="Squelette",
    ["Couleur Skeleton"]="Couleur du squelette",["Rainbow Skeleton"]="Squelette multicolore",
    ["Vitesse rainbow"]="Vitesse des couleurs",["Couleur Tracer"]="Couleur des lignes",
    ["Couleur Box"]="Couleur des cadres",["Rainbow Tracer"]="Lignes multicolores",
    ["Rainbow Box"]="Cadres multicolores",["ESP Distance"]="Portée des visuels",
    ["Show FOV"]="Afficher le cercle de visée",["FOV Size (rayon pixels)"]="Rayon du cercle (px)",
    ["FOV Color"]="Couleur du cercle",["Aimbot camera"]="Activer la visée",
    ["Use FOV"]="Limiter au cercle",["Wall Check"]="Vérifier les obstacles",
    ["Team Check"]="Ignorer les alliés",["Instant"]="Visée instantanée",
    ["Smooth (100 = plus lent)"]="Lissage (100 = plus lent)",["Max Distance"]="Portée de visée",
    ["Aim Part"]="Partie visée",["Conserver la cible (Sticky Lock)"]="Conserver la cible",
    ["Tolerance perte de cible (ms)"]="Délai de récupération (ms)",
    ["Priorite de cible"]="Priorité de cible",["Afficher cible verrouillee"]="Afficher la cible",
    ["Avance de visee (ms)"]="Anticipation (ms)",
    ["Lock NPC (camera uniquement)"]="Viser aussi les PNJ",["Zone sol (repere local)"]="Afficher la zone au sol",
    ["Speed Boost"]="Modifier la vitesse",["WalkSpeed"]="Vitesse de marche",
    ["Noclip"]="Traverser les obstacles",["Fly (camera + joystick)"]="Vol du personnage",
    ["FlySpeed"]="Vitesse de vol",["Vehicle Fly"]="Vol du véhicule",
    ["Vehicle Fly Speed"]="Vitesse du véhicule",["Skin Void (vue locale)"]="Apparence noire (locale)",
    ["Rainbow Outfit (vue locale)"]="Apparence multicolore (locale)",
    ["Outfit Rainbow Speed"]="Vitesse des couleurs",
    ["Masquer accessoires 3D (local)"]="Masquer les accessoires (local)",
    ["SAUVEGARDER CONFIG"]="Enregistrer les réglages",["CHARGER CONFIG"]="Charger les réglages",
    ["REINITIALISER CONFIG"]="Réinitialiser tous les réglages",
    ["SUPPRIMER CONFIG FICHIER"]="Supprimer la sauvegarde",
    ["FERMER ET TOUT RESTAURER"]="Fermer et restaurer",
}
local function translate(label) return labels[label] or label end
local function text(parent,label,pos,size,fontSize,color)
    return make("TextLabel",{
        Text=translate(label),Position=pos,Size=size,BackgroundTransparency=1,TextWrapped=true,
        TextColor3=color or white,Font=Enum.Font.Gotham,
        TextSize=fontSize or 14,TextXAlignment=Enum.TextXAlignment.Left,
    },parent)
end
local title=text(window,"ASSIST",UDim2.fromOffset(18,8),
    UDim2.fromOffset(240,26),18)
title.Font=Enum.Font.GothamBold
local subtitle=text(window,"V5  /  "..me.DisplayName,UDim2.fromOffset(18,34),
    UDim2.fromOffset(240,18),12,muted)
local status=text(window,"Effets et contrôles locaux",UDim2.fromOffset(190,508),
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
    notify("Erreur : "..tostring(err))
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
local floating=button(gui,"Visée : arrêt",UDim2.new(1,-156,0,90),UDim2.fromOffset(144,48))
floating.ZIndex=40
local modal=make("Frame",{Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.new(0,0,0),
    BackgroundTransparency=.3,Visible=false,Active=true,ZIndex=150},gui)
local dialog=make("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),
    Size=UDim2.new(.9,0,0,210),BackgroundColor3=Color3.fromRGB(32,23,37),BorderSizePixel=0},modal)
make("UISizeConstraint",{MaxSize=Vector2.new(480,210)},dialog)
corner(dialog,12)
local prompt=text(dialog,"",UDim2.fromOffset(16,12),UDim2.new(1,-32,0,105),17)
local yes=button(dialog,"Confirmer",UDim2.new(.5,5,1,-70),UDim2.new(.5,-21,0,48),Color3.fromRGB(155,35,85))
local no=button(dialog,"Annuler",UDim2.new(0,16,1,-70),UDim2.new(.5,-21,0,48))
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
local tabNames={Visual="Visuels",Combat="Visée",Farms="PNJ",Player="Joueur",Skin="Style",Misc="Options"}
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
        nav[key].BackgroundColor3=key==name and Color3.fromRGB(34,38,49) or Color3.fromRGB(22,25,33)
        nav[key].TextColor3=key==name and white or muted
        if tabAccents[key] then tabAccents[key].Visible=key==name end
    end
end
for i,name in ipairs(tabOrder) do
    local b=button(navigation,tabNames[name],UDim2.fromOffset(14,80+(i-1)*65),UDim2.fromOffset(156,54))
    nav[name]=b
    b.TextSize=12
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
        Size=UDim2.new(1,0,0,height or 44),BorderSizePixel=0,
        BackgroundColor3=Color3.fromRGB(24,27,35),LayoutOrder=#page:GetChildren(),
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
    local b=button(r,"",UDim2.new(1,-100,0,6),UDim2.fromOffset(90,32))
    local function refresh()
        b.Text=cfg[key] and "Activé" or "Désactivé"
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
    local r=row(tab,70)
    local labelObject=text(r,"",UDim2.fromOffset(12,2),UDim2.new(1,-24,0,26),13)
    local track=make("Frame",{
        Position=UDim2.fromOffset(57,48),Size=UDim2.new(1,-114,0,4),
        BackgroundColor3=Color3.fromRGB(46,51,65),BorderSizePixel=0,
    },r)
    corner(track,6)
    local fill=make("Frame",{Size=UDim2.fromScale(0,1),BackgroundColor3=accent,BorderSizePixel=0},track)
    corner(fill,6)
    local knob=make("Frame",{
        AnchorPoint=Vector2.new(.5,.5),Size=UDim2.fromOffset(12,12),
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
            confirm("Supprimer le fichier de configuration ?",callback)
        elseif label=="REINITIALISER CONFIG" then
            confirm("Réinitialiser tous les réglages ?",callback)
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
slider("Combat","Max Distance","aimDistance",50,2000)
choice("Combat","Aim Part","aimPart",{"Tête","Torse","La plus proche"})
toggle("Combat","Conserver la cible (Sticky Lock)","sticky")
slider("Combat","Tolerance perte de cible (ms)","lockGrace",0,500)
choice("Combat","Priorite de cible","priority",{"Centre du cercle","Distance","Vie restante"})
toggle("Combat","Afficher cible verrouillee","showTarget")
toggle("Combat","Anticipation du mouvement","prediction")
slider("Combat","Avance de visee (ms)","leadMs",0,300)
note("Combat","La visée choisit automatiquement une cible dans le cercle. Active « Conserver la cible » pour éviter les changements brusques.")
note("Combat","Le délai réserve la cible brièvement sans viser à travers un obstacle. L’anticipation estime sa position future.")
note("Combat","Silent Aim / Magic Bullet : indisponibles sans le code des armes et leur validation serveur.")
note("Combat","La visée déplace la caméra. Elle ne modifie ni les impacts, ni la validation des tirs.")
slider("Farms","Rayon zone","zoneRadius",5,100)
toggle("Farms","Lock NPC (camera uniquement)","lockNpc")
toggle("Farms","Zone sol (repere local)","zone")
note("Farms","Récolte automatique indisponible : la logique des objectifs et des récompenses du jeu n’est pas connue.")
toggle("Player","Speed Boost","speed")
slider("Player","WalkSpeed","walkSpeed",16,150)
toggle("Player","Noclip","noclip")
toggle("Player","Fly (camera + joystick)","fly")
slider("Player","FlySpeed","flySpeed",5,150)
toggle("Player","Vehicle Fly","vehicleFly")
slider("Player","Vehicle Fly Speed","vehicleSpeed",5,200)
note("Player","Vol : utilise + / − pour monter ou descendre. Véhicule : utilise son joystick. Le serveur peut corriger ces déplacements.")
toggle("Skin","Invisible (vue locale)","invisible")
toggle("Skin","Skin Void (vue locale)","void")
toggle("Skin","Rainbow Outfit (vue locale)","rainbowOutfit")
slider("Skin","Outfit Rainbow Speed","outfitSpeed",1,20)
toggle("Skin","Masquer accessoires 3D (local)","hideAccessories")
note("Skin","Tenues nommées indisponibles : les identifiants des vêtements n’ont pas été fournis.")
note("Skin","Les effets locaux ne rendent pas le personnage invisible pour les autres joueurs.")
local function refreshAll() for _,fn in ipairs(refreshers) do fn() end end
on(floating.Activated,function()
    cfg.aim=not cfg.aim
    markCustom()
    refreshAll(); notify(cfg.aim and "Visée activée." or "Visée désactivée.")
end)
toggle("Combat","Afficher le bouton flottant","floatingAim")
choice("Combat","Cibles automatiques","targetMode",{"Joueurs","PNJ","Joueurs et PNJ"})
toggle("Combat","Cible manuelle uniquement","manual")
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
            local ignore=button(r,ignored[tostring(other.UserId)] and "Ignoré" or "Ignorer",
                UDim2.new(0,12,0,54),UDim2.new(.5,-18,0,44))
            local choose=button(r,"Choisir comme cible",UDim2.new(.5,6,0,54),UDim2.new(.5,-18,0,44),accent)
            listOn(ignore.Activated,function()
                local key=tostring(other.UserId)
                ignored[key]=not ignored[key] or nil
                ignore.Text=ignored[key] and "Ignoré" or "Ignorer"
                notify(ignored[key] and (other.DisplayName.." ignoré.") or (other.DisplayName.." réintégré."))
            end)
            listOn(choose.Activated,function()
                ignored[tostring(other.UserId)]=nil
                manualTargetId=other.UserId; cfg.manual=true; cfg.aim=true; cfg.targetMode=1
                refreshAll(); notify("Cible manuelle : "..other.DisplayName)
            end)
        end
    end
end
action("Combat","Actualiser la liste des joueurs",rebuildPlayers)
action("Combat","Revenir au choix automatique",function()
    cfg.manual=false; manualTargetId=nil; refreshAll(); notify("Choix automatique rétabli.")
end)
on(Players.PlayerAdded,rebuildPlayers)
on(Players.PlayerRemoving,function(other)
    if manualTargetId==other.UserId then
        manualTargetId=nil; notify("La cible manuelle a quitté la partie.")
    end
    -- Removing fires before GetPlayers loses the departing player; use deferred refresh.
    task.defer(function() if not stopped then rebuildPlayers() end end)
end)
rebuildPlayers()
toggle("Visual","Afficher les alliés","showAllies")
choice("Visual","Couleur des alliés","allyColor",colorNames)
slider("Visual","Taille du texte ESP","espTextSize",12,24)
slider("Visual","Épaisseur des traits","lineWidth",1,4)
slider("Visual","Transparence surbrillance (%)","espTransparency",0,100)
toggle("Misc","Mode performances","performance")
slider("Misc","Fréquence des visuels (Hz)","visualFps",10,60)
note("Misc","Le mode performances limite les visuels. La visée reste mise à jour à chaque image.")
local profileRow=row("Misc")
text(profileRow,"Profil de réglages",UDim2.fromOffset(12,0),UDim2.new(1,-152,1,0))
local profileButton=button(profileRow,"Personnalisé",UDim2.new(1,-138,0,6),UDim2.fromOffset(128,32),accent)
local profileNames={"Visuels","Visée fluide","Personnalisé"}
profileRefresh=function() profileButton.Text=profileNames[cfg.profile] end
table.insert(refreshers,profileRefresh)
registerKey("Misc","profile")
on(profileButton.Activated,function()
    cfg.profile=cfg.profile%3+1
    if cfg.profile==1 then
        cfg.aim=false; cfg.lockNpc=false; cfg.esp=true; cfg.highlight=true
        cfg.name=true; cfg.distance=true; cfg.healthBar=true
    elseif cfg.profile==2 then
        cfg.aim=true; cfg.targetMode=1; cfg.manual=false; cfg.sticky=true; cfg.useFov=true
        cfg.wallCheck=true; cfg.teamCheck=true; cfg.instant=false; cfg.smooth=85
        cfg.fov=130; cfg.aimPart=1; cfg.prediction=false
    end
    refreshAll(); notify("Profil : "..profileNames[cfg.profile])
end)
action("Misc","SAUVEGARDER CONFIG",function()
    if type(writefile)~="function" then notify("Sauvegarde fichier non disponible dans cet environnement."); return end
    local ok,err=pcall(function() writefile(configFile,Http:JSONEncode({version=3,settings=cfg,ignored=ignored})) end)
    notify(ok and "Configuration enregistrée." or ("Erreur de sauvegarde : "..tostring(err)))
end,Color3.fromRGB(50,155,90))
action("Misc","CHARGER CONFIG",function()
    if type(readfile)~="function" then notify("Lecture fichier non disponible dans cet environnement."); return end
    local ok,data=pcall(function() return Http:JSONDecode(readfile(configFile)) end)
    if not ok or type(data)~="table" or (data.version~=2 and data.version~=3) or type(data.settings)~="table" then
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
    table.clear(ignored)
    if type(data.ignored)=="table" then
        for id,value in pairs(data.ignored) do
            if type(id)=="string" and id:match("^%d+$") and value==true then ignored[id]=true end
        end
    end
    cfg.manual=false; manualTargetId=nil
    rebuildPlayers(); refreshAll(); notify("Configuration chargée.")
end,Color3.fromRGB(55,110,190))
action("Misc","REINITIALISER CONFIG",function()
    for key,value in pairs(defaults) do cfg[key]=value end
    table.clear(ignored); manualTargetId=nil
    rebuildPlayers(); refreshAll(); notify("Réglages réinitialisés. La sauvegarde reste présente.")
end,Color3.fromRGB(160,55,65))
action("Misc","SUPPRIMER CONFIG FICHIER",function()
    if type(delfile)~="function" then notify("Suppression fichier non disponible."); return end
    local ok,err=pcall(function() delfile(configFile) end)
    notify(ok and "Fichier supprimé." or ("Suppression impossible : "..tostring(err)))
end)
note("Misc","La sauvegarde locale nécessite que cet environnement permette de créer et lire des fichiers.")
action("Misc","FERMER ET TOUT RESTAURER",function() gui:Destroy() end)
for _,tab in ipairs(tabOrder) do
    action(tab,"Réinitialiser cet onglet",function()
        confirm("Réinitialiser l'onglet « "..tabNames[tab].." » ?",function()
            for key in pairs(tabKeys[tab] or {}) do cfg[key]=defaults[key] end
            if tab=="Combat" then table.clear(ignored); manualTargetId=nil; rebuildPlayers() end
            refreshAll(); notify("Onglet réinitialisé : "..tabNames[tab])
        end)
    end)
end
choice("Misc","Taille du menu","uiSize",{"Compact","Standard","Large"})
toggle("Misc","Afficher l’aide détaillée","showHelp")
toggle("Misc","Afficher le diagnostic","showDiagnostics")
local diagnosticRow=row("Misc",210)
diagnosticBox=make("TextBox",{Position=UDim2.fromOffset(8,8),Size=UDim2.new(1,-16,1,-16),
    BackgroundColor3=Color3.fromRGB(18,16,22),TextColor3=white,TextSize=14,
    Font=Enum.Font.Code,Text="Aucune erreur enregistrée.",ClearTextOnFocus=false,
    TextEditable=false,MultiLine=true,TextWrapped=true,
    TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top},diagnosticRow)
local copyDiagnostic=action("Misc","Copier le diagnostic",function()
    local export="MobileAssist V5\n"..table.concat(diagnostics,"\n\n")
    if type(setclipboard)=="function" then
        local ok,err=pcall(function() setclipboard(export) end)
        notify(ok and "Diagnostic copié." or ("Copie impossible : "..tostring(err)))
    else
        diagnosticBox.Text=export; diagnosticBox.TextEditable=true; diagnosticBox:CaptureFocus()
        diagnosticBox.SelectionStart=1; diagnosticBox.CursorPosition=#export+1
        status.Text="Sélectionne le texte du diagnostic puis copie-le."
    end
end)
local clearDiagnostic=action("Misc","Effacer le diagnostic",function() table.clear(diagnostics); updateDiagnostics() end)
local resumeDiagnostic=action("Misc","Reprendre après une erreur",function()
    runtimeFailed=false; notify("Reprise demandée. Les fonctions restent désactivées.")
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
    safeTop=math.max(80,inset.Y+12)
    -- Resize the container, not the font: the default occupies a small part of a landscape display.
    local sizes={{520,350},{620,420},{740,480}}
    local preference=sizes[cfg.uiSize]
    local portrait=viewport.X<viewport.Y
    local preferredWidth=portrait and (350+(cfg.uiSize-1)*20) or preference[1]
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
    title.Size=UDim2.fromOffset(uiWidth-116,26); title.TextSize=18
    subtitle.Size=UDim2.fromOffset(uiWidth-40,18)
    subtitle.TextWrapped=false; subtitle.TextTruncate=Enum.TextTruncate.AtEnd
    minimize.Position=UDim2.new(1,-84,0,10); minimize.Size=UDim2.fromOffset(32,32)
    close.Position=UDim2.new(1,-44,0,10); close.Size=UDim2.fromOffset(32,32)
    navigation.Position=UDim2.fromOffset(12,62)
    navigation.Size=UDim2.fromOffset(uiWidth-24,34)
    navigation.ScrollingDirection=Enum.ScrollingDirection.X
    navigation.CanvasSize=UDim2.new()
    navigation.ScrollBarThickness=0
    local tabWidth=(uiWidth-24)/6
    for i,tab in ipairs(tabOrder) do
        nav[tab].Position=UDim2.fromOffset((i-1)*tabWidth,0)
        nav[tab].Size=UDim2.fromOffset(tabWidth-2,32)
        pages[tab].Position=UDim2.fromOffset(12,104)
        pages[tab].Size=UDim2.fromOffset(uiWidth-24,math.max(30,uiHeight-140))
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
        floating.Text=cfg.aim and "Visée : activée" or "Visée : arrêt"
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
        local partName=selected.part.Name=="Head" and "Tête" or
            ((selected.part.Name=="UpperTorso" or selected.part.Name=="Torso") and "Torse" or selected.part.Name)
        targetStatus.Text=string.format("Cible : %s | %s | %d studs",selected.label,
            partName,math.floor(selected.distance))
    else
        targetStatus.Text=holding and "Cible temporairement hors vue"
            or "Recherche d’une cible dans le cercle"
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
