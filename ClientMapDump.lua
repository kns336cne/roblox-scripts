-- Visible execution status, including failures during initialization.
local dumpStatus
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
    label.Size = UDim2.new(0.9, 0, 0, 150)
    label.Position = UDim2.new(0.05, 0, 0.1, 0)
    label.BackgroundColor3 = Color3.fromRGB(25, 28, 35)
    label.TextColor3 = Color3.new(1, 1, 1)
    label.TextSize = 17
    label.TextWrapped = true
    label.Parent = gui
    gui.Parent = parent
    dumpStatus = label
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
}

if type(write) ~= "function" or type(mkdir) ~= "function" then
    error("ClientDump: writefile/makefolder unavailable in this executor.")
end
mkdir(root)
mkdir(root .. "/scripts")
local function checkpoint()
    write(root .. "/report.json", Http:JSONEncode(report))
end
checkpoint()

-- Export scripts separately so a place serialization failure preserves them.
for _, object in ipairs(game:GetDescendants()) do
    if object:IsA("LocalScript") or object:IsA("ModuleScript") then
        local entry = {path = object:GetFullName(), className = object.ClassName}
        table.insert(report.scripts, entry)
        if type(decode) == "function" then
            local ok, source = pcall(decode, object)
            if ok and type(source) == "string" and #source > 0 then
                local name = string.format("scripts/%05d.luau", #report.scripts)
                local saved, err = pcall(write, root .. "/" .. name, source)
                entry.status = saved and "output_written_unverified" or "write_failed"
                entry.file = saved and name or nil
                entry.error = not saved and tostring(err) or nil
            else
                entry.status = "decompile_failed"
                entry.error = tostring(source)
            end
        else
            entry.status = "decompile_unavailable"
        end
        checkpoint()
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
        FilePath = root .. "/map",
        mode = "full",
        noscripts = true,
        Decompile = false,
    })
    report.mapStatus = ok and "serializer_returned_check_executor_files" or "serializer_failed"
    report.mapError = not ok and tostring(err) or nil
else
    report.mapStatus = "saveinstance_unavailable"
end
checkpoint()
print("ClientDump: " .. root .. " | " .. report.mapStatus)
warn("ClientDump: a returned serializer is not proof of a complete map. Read report.json.")

showDumpStatus("Terminé : " .. root .. "\nMap : " .. report.mapStatus .. "\nConsulte report.json dans les fichiers de Delta.")
end
task.spawn(function()
    local ok, err = xpcall(runDump, function(message) return tostring(message) end)
    if not ok then showDumpStatus("ERREUR : " .. tostring(err)) end
end)
