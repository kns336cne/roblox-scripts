-- ClientGeometryDump.lua: loaded geometry only; no saveinstance or remote uploads.
local env = getgenv and getgenv() or _G
local write = env.writefile or writefile
local clipboard = env.setclipboard or setclipboard
local Players = game:GetService("Players")
local Http = game:GetService("HttpService")
local me = assert(Players.LocalPlayer, "LocalPlayer unavailable")
local playerGui = assert(me:WaitForChild("PlayerGui", 10), "PlayerGui unavailable")
local old = playerGui:FindFirstChild("GeometryExport")
if old then old:Destroy() end
local gui = Instance.new("ScreenGui")
gui.Name = "GeometryExport"
gui.ResetOnSpawn = false
gui.DisplayOrder = 10000
local panel = Instance.new("Frame")
panel.Position = UDim2.fromScale(0.05, 0.1)
panel.Size = UDim2.new(0.9, 0, 0, 300)
panel.BackgroundColor3 = Color3.fromRGB(25, 30, 40)
panel.Parent = gui
local function label(y, height, value)
    local o = Instance.new("TextLabel")
    o.Position = UDim2.new(0, 10, 0, y)
    o.Size = UDim2.new(1, -20, 0, height)
    o.BackgroundTransparency = 1
    o.TextColor3 = Color3.new(1, 1, 1)
    o.TextWrapped = true
    o.TextSize = 15
    o.Text = value
    o.Parent = panel
    return o
end
label(5, 28, "MAP + MODÈLES VISIBLES + RÉFÉRENCES AUDIO — V2")
local status = label(35, 85, "Initialisation…")
local filename = "MAP_ARMES_3D_" .. tostring(game.PlaceId) .. "_" .. tostring(os.time()) .. ".json"
label(120, 45, filename)
label(250, 45, "Déplace-toi normalement dans une autre zone, puis ajoute-la. Les pièces déjà capturées sont conservées.")
local function button(y, caption)
    local o = Instance.new("TextButton")
    o.Position = UDim2.new(0, 10, 0, y)
    o.Size = UDim2.new(1, -20, 0, 36)
    o.Text = caption
    o.TextSize = 15
    o.TextColor3 = Color3.new(1, 1, 1)
    o.BackgroundColor3 = Color3.fromRGB(40, 100, 175)
    o.Parent = panel
    return o
end
local captureButton = button(170, "AJOUTER LA ZONE CHARGÉE ET SAUVER")
local copyButton = button(210, "COPIER LE NOM DU FICHIER")
gui.Parent = playerGui
copyButton.Activated:Connect(function()
    if type(clipboard) == "function" then
        local ok = pcall(clipboard, filename)
        copyButton.Text = ok and "NOM COPIÉ" or "Copie impossible : lis le nom au-dessus"
    end
end)
local function setStatus(message)
    if gui.Parent then status.Text = message end
    print("GeometryExport: " .. message)
end
if type(write) ~= "function" then
    setStatus("ERREUR : writefile indisponible. Aucun fichier ne peut être créé.")
    return
end
local data = {
    format = "client-geometry-v1", placeId = game.PlaceId,
    streamingEnabled = workspace.StreamingEnabled,
    map = {}, weapons = {}, visualModels = {}, sounds = {}, animations = {}, captures = 0,
    exporterVersion = 2,
    limitations = {
        "Only client-loaded BaseParts are captured; this is not a full place backup.",
        "Terrain voxels, CSG union geometry, scripts, joints and constraints are not exported.",
        "Meshes/textures are asset references, not embedded files; permissions may prevent loading.",
        "Moving objects may appear more than once across captures; overlapping models are possible.",
        "Sound and animation entries are asset references, not downloaded media files.",
    },
    errors = {},
}
local function vector(v) return {v.X, v.Y, v.Z} end
local function color(v) return {v.R, v.G, v.B} end
local function problem(message)
    if #data.errors < 100 then table.insert(data.errors, tostring(message)) end
end
local function get(object, property)
    local ok, value = pcall(function() return object[property] end)
    if ok then return value end
    problem(object.ClassName .. "." .. property .. ": " .. tostring(value))
end
local function pathOf(object, root)
    local path = {}
    local cursor = object
    while cursor and cursor ~= root do
        table.insert(path, 1, cursor.Name)
        cursor = cursor.Parent
    end
    return path
end
local function capturePart(part, root)
    local record = {
        name = part.Name, path = pathOf(part, root), className = part.ClassName,
        size = vector(part.Size), cframe = {part.CFrame:GetComponents()},
        color = color(part.Color), material = part.Material.Value,
        transparency = part.Transparency, reflectance = part.Reflectance,
        canCollide = part.CanCollide, castShadow = part.CastShadow,
        anchored = part.Anchored, decorations = {},
    }
    if part:IsA("Part") then record.shape = part.Shape.Value end
    if part:IsA("MeshPart") then
        record.meshId = get(part, "MeshId")
        record.textureId = get(part, "TextureID")
        local meshSize = get(part, "MeshSize")
        if meshSize then record.meshSize = vector(meshSize) end
    elseif part:IsA("UnionOperation") then
        record.geometryWarning = "Union geometry unavailable; importer creates a box placeholder."
    end
    for _, child in ipairs(part:GetChildren()) do
        local entry
        if child:IsA("SpecialMesh") then
            entry = {className = "SpecialMesh", meshType = child.MeshType.Value,
                meshId = child.MeshId, textureId = child.TextureId,
                scale = vector(child.Scale), offset = vector(child.Offset), vertexColor = vector(child.VertexColor)}
        elseif child:IsA("BlockMesh") or child:IsA("CylinderMesh") then
            entry = {className = child.ClassName, scale = vector(child.Scale), offset = vector(child.Offset)}
        elseif child:IsA("Decal") then
            entry = {className = child.ClassName, texture = child.Texture, face = child.Face.Value,
                transparency = child.Transparency, color = color(child.Color3)}
            if child:IsA("Texture") then
                entry.studsPerTileU = child.StudsPerTileU
                entry.studsPerTileV = child.StudsPerTileV
                entry.offsetStudsU = child.OffsetStudsU
                entry.offsetStudsV = child.OffsetStudsV
            end
        elseif child:IsA("SurfaceAppearance") then
            entry = {className = "SurfaceAppearance", colorMap = get(child, "ColorMap"),
                normalMap = get(child, "NormalMap"), roughnessMap = get(child, "RoughnessMap"),
                metalnessMap = get(child, "MetalnessMap"), alphaMode = child.AlphaMode.Value}
        end
        if entry then table.insert(record.decorations, entry) end
    end
    return record
end
local mapIndex, weaponIndex, visualIndex, visualPartIndex = {}, {}, {}, {}
local soundIndex, animationIndex = {}, {}
local storageServices = {ReplicatedStorage = true, StarterPack = true, StarterPlayer = true}
local function clientVisualRoot(object)
    local cursor = object
    local highestModel
    while cursor and cursor ~= game do
        if cursor.Name == "GA_Visual" then return cursor end
        if cursor:IsA("Tool") then return nil end
        if cursor:IsA("Model") then highestModel = cursor end
        if storageServices[cursor.ClassName] then return highestModel or object.Parent end
        cursor = cursor.Parent
    end
end
local function mediaAllowed(object)
    local cursor = object
    while cursor and cursor ~= game do
        if cursor.ClassName == "CoreGui" or cursor.Name == "CorePackages"
            or cursor.Name == "RobloxReplicatedStorage" then return false end
        cursor = cursor.Parent
    end
    return true
end
local function fingerprint(record)
    local fields = {table.concat(record.path, "/"), record.className}
    for _, v in ipairs(record.cframe) do fields[#fields + 1] = string.format("%.4f", v) end
    return table.concat(fields, "|")
end
local function inCharacterOrTool(object)
    local cursor = object.Parent
    while cursor and cursor ~= workspace do
        if cursor:IsA("Tool") then return true end
        if cursor:IsA("Model") and cursor:FindFirstChildOfClass("Humanoid") then return true end
        cursor = cursor.Parent
    end
    return false
end
local busy = false
local function capture()
    if busy then return end
    busy = true
    captureButton.Text = "CAPTURE EN COURS…"
    local ok, err = xpcall(function()
        local objects = workspace:GetDescendants()
        for i, object in ipairs(objects) do
            if not gui.Parent then error("Capture arrêtée : interface fermée") end
            if object:IsA("BasePart") and not object:IsA("Terrain") and not inCharacterOrTool(object) then
                local success, record = pcall(capturePart, object, workspace)
                if success then
                    local key = fingerprint(record)
                    local index = mapIndex[key]
                    if not index then index = #data.map + 1; mapIndex[key] = index end
                    data.map[index] = record
                else problem(record) end
            end
            if i % 200 == 0 then
                setStatus("Map : " .. #data.map .. " pièces capturées\nLecture " .. i .. "/" .. #objects)
                task.wait()
            end
        end
        for i, object in ipairs(game:GetDescendants()) do
            if object:IsA("BasePart") and not object:IsA("Terrain") then
                local visualRoot = clientVisualRoot(object)
                if visualRoot then
                    local key = visualRoot:GetFullName()
                    local index = visualIndex[key]
                    if not index then
                        index = #data.visualModels + 1
                        visualIndex[key] = index
                        visualPartIndex[key] = {}
                        data.visualModels[index] = {name = visualRoot.Name, path = key, parts = {}}
                    end
                    local success, record = pcall(capturePart, object, visualRoot)
                    if success then
                        local partKey = table.concat(record.path, "/")
                        local model = data.visualModels[index]
                        local partIndex = visualPartIndex[key][partKey]
                        if not partIndex then
                            partIndex = #model.parts + 1
                            visualPartIndex[key][partKey] = partIndex
                        end
                        model.parts[partIndex] = record
                    else problem(record) end
                end
            elseif object:IsA("Sound") and mediaAllowed(object) then
                local key = object:GetFullName()
                local index = soundIndex[key]
                if not index then index = #data.sounds + 1; soundIndex[key] = index end
                data.sounds[index] = {path = key, name = object.Name, soundId = object.SoundId,
                    volume = object.Volume, playbackSpeed = object.PlaybackSpeed, looped = object.Looped}
            elseif object:IsA("Animation") and mediaAllowed(object) then
                local key = object:GetFullName()
                local index = animationIndex[key]
                if not index then index = #data.animations + 1; animationIndex[key] = index end
                data.animations[index] = {path = key, animationId = object.AnimationId}
            end
            if object:IsA("Tool") then
                local weapon = {name = object.Name, path = object:GetFullName(), parts = {}}
                for _, part in ipairs(object:GetDescendants()) do
                    if part:IsA("BasePart") then
                        local success, record = pcall(capturePart, part, object)
                        if success then table.insert(weapon.parts, record) else problem(record) end
                    end
                end
                local key = weapon.path
                local index = weaponIndex[key]
                if not index then index = #data.weapons + 1; weaponIndex[key] = index end
                data.weapons[index] = weapon
            end
            if i % 200 == 0 then
                setStatus("Modèles visuels : " .. #data.visualModels .. "\nRéférences audio : " .. #data.sounds)
                task.wait()
            end
        end
        data.captures = data.captures + 1
        data.savedAt = os.time()
        setStatus("Écriture du fichier… " .. #data.map .. " pièces, " .. #data.weapons .. " objets Tool")
        task.wait()
        write(filename, Http:JSONEncode(data))
        setStatus("FICHIER PRÊT À ENVOYER\n" .. #data.map .. " pièces de map, " .. #data.visualModels .. " modèles visuels.\n" .. #data.sounds .. " références audio (pas de MP3). Capture n° " .. data.captures)
    end, function(message) return tostring(message) end)
    busy = false
    captureButton.Text = "AJOUTER LA ZONE CHARGÉE ET SAUVER"
    if not ok then setStatus("ERREUR : " .. tostring(err)) end
end
captureButton.Activated:Connect(function() task.spawn(capture) end)
task.spawn(capture)
