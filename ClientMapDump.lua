-- Visible execution status, including failures during initialization.
local dumpStatus
local dumpPathBox
local outputPath = ""
local function showDumpStatus(message)
    warn("ClientDump: " .. tostring(message))
    if dumpStatus then dumpStatus.Text = "CLIENT DUMP\n" .. tostring(message) end
end
local uiOk, uiError = pcall(function()
    local player = game:GetService("Players").LocalPlayer
    assert(player, "LocalPlayer unavailable")
    local parent = player:WaitForChild("PlayerGui", 10)
    assert(parent, "PlayerGui unavailable")
    local previous = parent:FindFirstChild("ClientDumpStatus")
    if previous then previous:Destroy() end
    local gui = Instance.new("ScreenGui")
    gui.Name = "ClientDumpStatus"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 10000
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0.9, 0, 0, 140)
    label.Position = UDim2.new(0.05, 0, 0.1, 0)
    label.BackgroundColor3 = Color3.fromRGB(25, 28, 35)
    label.TextColor3 = Color3.new(1, 1, 1)
    label.TextSize = 17
    label.TextWrapped = true
    label.Parent = gui
    gui.Parent = parent
    dumpStatus = label
    local pathBox = Instance.new("TextBox")
    pathBox.Size = UDim2.new(0.9, 0, 0, 60)
    pathBox.Position = UDim2.new(0.05, 0, 0.1, 145)
    pathBox.BackgroundColor3 = Color3.fromRGB(35, 40, 50)
    pathBox.TextColor3 = Color3.new(1, 1, 1)
    pathBox.TextSize = 14
    pathBox.TextWrapped = true
    pathBox.ClearTextOnFocus = false
    pathBox.TextEditable = false
    pathBox.Text = "Le chemin du fichier apparaîtra ici."
    pathBox.Parent = gui
    dumpPathBox = pathBox
    local copy = Instance.new("TextButton")
    copy.Size = UDim2.new(0.9, 0, 0, 48)
    copy.Position = UDim2.new(0.05, 0, 0.1, 210)
    copy.BackgroundColor3 = Color3.fromRGB(40, 100, 175)
    copy.TextColor3 = Color3.new(1, 1, 1)
    copy.TextSize = 17
    copy.Text = "COPIER LE CHEMIN"
    copy.Parent = gui
    copy.Activated:Connect(function()
        local clipboard = (getgenv and getgenv() or _G).setclipboard or setclipboard
        if outputPath == "" then return end
        if type(clipboard) == "function" then
            local ok = pcall(clipboard, outputPath)
            copy.Text = ok and "CHEMIN COPIÉ" or "Copie impossible : lis le chemin ci-dessus"
        else
            copy.Text = "Lis le chemin dans le champ ci-dessus"
        end
    end)
end)
if not uiOk then warn("ClientDump UI: " .. tostring(uiError)) end
showDumpStatus("Démarrage…")
local function runDump()
-- ClientMapDump.lua
-- Uses only functions already supplied by the executor.
local env = getgenv and getgenv() or _G
local save = env.saveinstance or saveinstance
local write = env.writefile or writefile
local mkdir = env.makefolder or makefolder
local decode = env.decompile or decompile
local Http = game:GetService("HttpService")
local root = "ClientDump_" .. tostring(game.PlaceId) .. "_" .. tostring(os.time())
local report = {
    placeId = game.PlaceId,
    streamingEnabled = workspace.StreamingEnabled,
    limitations = "Client-visible objects only; server scripts and unloaded regions unavailable.",
    scripts = {},
    animations = {},
    weapons = {},
    selection = "Workspace map, Tool objects, movement/weapon scripts selected by names and ancestry",
}

if type(write) ~= "function" or type(mkdir) ~= "function" then
    error("ClientDump: writefile/makefolder unavailable in this executor.")
end
mkdir(root)
local bundlePath = "DUMP_A_ENVOYER_" .. tostring(game.PlaceId) .. "_" .. tostring(os.time()) .. ".json"
outputPath = bundlePath
if dumpPathBox then dumpPathBox.Text = bundlePath end
local read = env.readfile or readfile
local list = env.listfiles or listfiles
-- Repackage the most recent previous export before doing another decompilation.
if type(read) == "function" and type(list) == "function" then
    local listed, paths = pcall(list, "")
    if listed and type(paths) == "table" then
        local candidates = {}
        for _, path in ipairs(paths) do
            local normalized = tostring(path):gsub("\\", "/"):gsub("/+$", "")
            if normalized:match("ClientDump_" .. tostring(game.PlaceId) .. "_%d+$") then
                table.insert(candidates, normalized)
            end
        end
        table.sort(candidates, function(a, b) return a > b end)
        for _, folder in ipairs(candidates) do
            local ok, previous = pcall(function() return Http:JSONDecode(read(folder .. "/report.json")) end)
            if ok and type(previous) == "table" and type(previous.scripts) == "table" then
                local recovered = 0
                for index, entry in ipairs(previous.scripts) do
                    if type(entry.file) == "string" and entry.file:match("^scripts/%d+%.luau$") then
                        local loaded, source = pcall(read, folder .. "/" .. entry.file)
                        if loaded and type(source) == "string" then
                            entry.source = source
                            recovered = recovered + 1
                        else
                            entry.bundleError = tostring(source)
                        end
                    end
                    if index % 25 == 0 then
                        showDumpStatus("Regroupement : " .. tostring(index) .. "/" .. tostring(#previous.scripts))
                        task.wait()
                    end
                end
                if recovered > 0 then
                    previous.bundleFormat = 1
                    previous.recoveredSources = recovered
                    previous.originalFolder = folder
                    write(bundlePath, Http:JSONEncode(previous))
                    showDumpStatus("PRÊT À ENVOYER\n" .. tostring(recovered) .. " scripts regroupés.\nCherche le fichier affiché ci-dessous dans les fichiers de Delta, puis joins-le ici.\nMap : " .. tostring(previous.mapStatus))
                    return
                end
            end
        end
    end
end
local function checkpoint()
    write(bundlePath, Http:JSONEncode(report))
end
checkpoint()

local keywords = {"weapon", "gun", "firearm", "bullet", "reload", "recoil", "combat", "shoot",
    "movement", "locomotion", "sprint", "crouch", "slide", "vault", "parkour", "jump",
    "charactercontrol", "controlmodule", "cameramodule", "playermodule", "animate",
    "startercharacterscripts", "starterplayerscripts", "arme", "deplacement"}
local function relevant(object)
    if object:FindFirstAncestorOfClass("Tool") then return true end
    local path = string.lower(object:GetFullName())
    for _, word in ipairs(keywords) do
        if string.find(path, word, 1, true) then return true end
    end
    return false
end
local toolObjects = {}
-- Gather assets already replicated to this client.
for _, object in ipairs(game:GetDescendants()) do
    if object:IsA("Tool") then
        table.insert(toolObjects, object)
        table.insert(report.weapons, {path = object:GetFullName(), status = "pending"})
    elseif object:IsA("Animation") and relevant(object) then
        table.insert(report.animations, {path = object:GetFullName(), animationId = object.AnimationId})
    end
end
local player = game:GetService("Players").LocalPlayer
local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
if humanoid then
    report.movement = {walkSpeed = humanoid.WalkSpeed, jumpPower = humanoid.JumpPower,
        jumpHeight = humanoid.JumpHeight, useJumpPower = humanoid.UseJumpPower,
        hipHeight = humanoid.HipHeight, rigType = humanoid.RigType.Name}
end
checkpoint()
-- Export only matching client scripts; the map serializer skips script sources.
for _, object in ipairs(game:GetDescendants()) do
    if (object:IsA("LocalScript") or object:IsA("ModuleScript")) and relevant(object) then
        local entry = {path = object:GetFullName(), className = object.ClassName}
        table.insert(report.scripts, entry)
        if type(decode) == "function" then
            local ok, source = pcall(decode, object)
            if ok and type(source) == "string" and #source > 0 then
                entry.source = source
                entry.status = "source_collected_unverified"
            else
                entry.status = "decompile_failed"
                entry.error = tostring(source)
            end
        else
            entry.status = "decompile_unavailable"
        end
        if #report.scripts % 25 == 0 then checkpoint() end
        showDumpStatus("Scripts traités : " .. tostring(#report.scripts))
        task.wait()
    end
end

if type(save) == "function" then
    showDumpStatus("Export de la map en cours…")
    report.mapStatus = "serializer_started"
    checkpoint()
    -- Table options are used by USSI-compatible saveinstance implementations.
    -- Native executor implementations may use a different signature.
    local ok, err = pcall(save, {
        Object = workspace,
        FilePath = root .. "/map",
        mode = "full",
        noscripts = true,
        Decompile = false,
    })
    report.mapStatus = ok and "serializer_returned_check_executor_files" or "serializer_failed"
    report.mapError = not ok and tostring(err) or nil
    for index, object in ipairs(toolObjects) do
        showDumpStatus("Export objet Tool : " .. tostring(index) .. "/" .. tostring(#toolObjects))
        local filename = root .. "/weapon_" .. tostring(index)
        local saved, saveError = pcall(save, {
            Object = object, FilePath = filename, mode = "full",
            noscripts = true, Decompile = false,
        })
        report.weapons[index].status = saved and "serializer_returned_check_executor_files" or "serializer_failed"
        report.weapons[index].requestedFile = filename
        report.weapons[index].error = not saved and tostring(saveError) or nil
        checkpoint()
        task.wait()
    end
else
    report.mapStatus = "saveinstance_unavailable"
    for _, entry in ipairs(report.weapons) do entry.status = "saveinstance_unavailable" end
end
checkpoint()
print("ClientDump: " .. root .. " | " .. report.mapStatus)
warn("ClientDump: a returned serializer is not proof of a complete map. Read the JSON bundle.")

showDumpStatus("PRÊT À ENVOYER\n" .. tostring(#report.scripts) .. " scripts traités.\nCherche le fichier affiché ci-dessous dans les fichiers de Delta, puis joins-le ici.\nMap : " .. report.mapStatus)
end
task.spawn(function()
    local ok, err = xpcall(runDump, function(message) return tostring(message) end)
    if not ok then showDumpStatus("ERREUR : " .. tostring(err)) end
end)
