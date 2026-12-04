-- MobileAssist.lua
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Input = game:GetService("UserInputService")

local me = Players.LocalPlayer
local playerGui = me:WaitForChild("PlayerGui")

local previous = playerGui:FindFirstChild("MobileAssist")
if previous then
    previous:Destroy()
end

local config = {
    esp = false,
    names = true,
    aim = false,
    teams = true,
    visibility = true,
    fov = 120,
    range = 1000,
    smoothing = 10,
    part = "Head",
}

local connections = {}
local visuals = {}
local stopped = false

local colors = {
    background = Color3.fromRGB(23, 24, 29),
    panel = Color3.fromRGB(32, 34, 41),
    button = Color3.fromRGB(45, 48, 58),
    accent = Color3.fromRGB(93, 150, 255),
    text = Color3.fromRGB(235, 238, 245),
    muted = Color3.fromRGB(160, 167, 182),
    enemy = Color3.fromRGB(255, 105, 115),
}

local function connect(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(connections, connection)
    return connection
end

local function create(className, properties, parent)
    local object = Instance.new(className)

    for key, value in pairs(properties) do
        object[key] = value
    end

    object.Parent = parent
    return object
end

local function round(object, radius)
    create("UICorner", {
        CornerRadius = UDim.new(0, radius),
    }, object)
end

local gui = create("ScreenGui", {
    Name = "MobileAssist",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 100,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

local visualFolder = create("Folder", {
    Name = "CharacterVisuals",
}, gui)

local circle = create("Frame", {
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(240, 240),
    BackgroundTransparency = 1,
    Visible = false,
}, gui)

round(circle, 10000)

create("UIStroke", {
    Color = colors.accent,
    Thickness = 1,
    Transparency = 0.25,
}, circle)

local window = create("Frame", {
    Position = UDim2.fromOffset(18, 90),
    Size = UDim2.fromOffset(286, 430),
    BackgroundColor3 = colors.background,
    BorderSizePixel = 0,
    Active = true,
}, gui)

round(window, 9)

create("UIStroke", {
    Color = Color3.fromRGB(65, 69, 82),
    Thickness = 1,
}, window)

local header = create("Frame", {
    Size = UDim2.new(1, 0, 0, 42),
    BackgroundColor3 = colors.panel,
    BorderSizePixel = 0,
    Active = true,
}, window)

round(header, 9)

create("TextLabel", {
    Position = UDim2.fromOffset(12, 0),
    Size = UDim2.new(1, -96, 1, 0),
    BackgroundTransparency = 1,
    Text = "MOBILE / ASSIST",
    TextColor3 = colors.text,
    Font = Enum.Font.Code,
    TextSize = 16,
    TextXAlignment = Enum.TextXAlignment.Left,
}, header)

local function headerButton(text, offset)
    local button = create("TextButton", {
        Position = UDim2.new(1, offset, 0, 6),
        Size = UDim2.fromOffset(32, 30),
        BackgroundColor3 = colors.button,
        Text = text,
        TextColor3 = colors.text,
        Font = Enum.Font.Code,
        TextSize = 18,
    }, header)

    round(button, 5)
    return button
end

local collapseButton = headerButton("-", -74)
local closeButton = headerButton("X", -38)

local body = create("ScrollingFrame", {
    Position = UDim2.fromOffset(8, 49),
    Size = UDim2.new(1, -16, 1, -79),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 3,
    ScrollBarImageColor3 = colors.accent,
    AutomaticCanvasSize = Enum.AutomaticSize.Y,
    CanvasSize = UDim2.new(),
    ScrollingDirection = Enum.ScrollingDirection.Y,
}, window)

create("UIListLayout", {
    Padding = UDim.new(0, 6),
    SortOrder = Enum.SortOrder.LayoutOrder,
}, body)

create("UIPadding", {
    PaddingLeft = UDim.new(0, 2),
    PaddingRight = UDim.new(0, 2),
    PaddingBottom = UDim.new(0, 8),
}, body)

local status = create("TextLabel", {
    Position = UDim2.new(0, 10, 1, -25),
    Size = UDim2.new(1, -20, 0, 20),
    BackgroundTransparency = 1,
    Text = "En attente",
    TextColor3 = colors.muted,
    Font = Enum.Font.Code,
    TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left,
}, window)

local order = 0

local function row()
    order = order + 1

    local frame = create("Frame", {
        LayoutOrder = order,
        Size = UDim2.new(1, -4, 0, 36),
        BackgroundColor3 = colors.panel,
        BorderSizePixel = 0,
    }, body)

    round(frame, 5)
    return frame
end

local function section(text)
    order = order + 1

    create("TextLabel", {
        LayoutOrder = order,
        Size = UDim2.new(1, -4, 0, 24),
        BackgroundTransparency = 1,
        Text = text,
        TextColor3 = colors.accent,
        Font = Enum.Font.Code,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, body)
end

local function toggle(label, key)
    local button = create("TextButton", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Font = Enum.Font.Code,
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, row())

    local function refresh()
        button.Text = "  " .. label .. "  ["
            .. (config[key] and "ON" or "OFF") .. "]"

        button.TextColor3 = config[key]
            and colors.accent or colors.text
    end

    refresh()

    connect(button.Activated, function()
        config[key] = not config[key]
        refresh()
    end)
end

local function stepper(label, key, step, minimum, maximum)
    local frame = row()

    local labelObject = create("TextLabel", {
        Position = UDim2.fromOffset(9, 0),
        Size = UDim2.new(1, -84, 1, 0),
        BackgroundTransparency = 1,
        TextColor3 = colors.text,
        Font = Enum.Font.Code,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, frame)

    local function refresh()
        labelObject.Text = label .. " : " .. tostring(config[key])
    end

    for index, direction in ipairs({ -1, 1 }) do
        local button = create("TextButton", {
            Position = UDim2.new(
                1, -76 + (index - 1) * 37, 0, 3
            ),
            Size = UDim2.fromOffset(33, 30),
            BackgroundColor3 = colors.button,
            Text = direction == -1 and "-" or "+",
            TextColor3 = colors.text,
            Font = Enum.Font.Code,
            TextSize = 18,
        }, frame)

        round(button, 4)

        connect(button.Activated, function()
            config[key] = math.clamp(
                config[key] + step * direction,
                minimum,
                maximum
            )
            refresh()
        end)
    end

    refresh()
end

section("VISUELS")
toggle("ESP personnages", "esp")
toggle("Noms et distances", "names")

section("VISEE CAMERA")
toggle("Activer la visee", "aim")
toggle("Verifier les obstacles", "visibility")
toggle("Ignorer les allies", "teams")

stepper("Rayon FOV (px)", "fov", 20, 40, 320)
stepper("Portee (studs)", "range", 100, 100, 3000)
stepper("Reactivite", "smoothing", 2, 2, 30)

local partButton = create("TextButton", {
    Size = UDim2.fromScale(1, 1),
    BackgroundTransparency = 1,
    Text = "  Cible : tete",
    TextColor3 = colors.text,
    Font = Enum.Font.Code,
    TextSize = 13,
    TextXAlignment = Enum.TextXAlignment.Left,
}, row())

connect(partButton.Activated, function()
    config.part = config.part == "Head"
        and "HumanoidRootPart" or "Head"

    partButton.Text = config.part == "Head"
        and "  Cible : tete" or "  Cible : torse"
end)

local collapsed = false

connect(collapseButton.Activated, function()
    collapsed = not collapsed
    body.Visible = not collapsed
    status.Visible = not collapsed

    window.Size = UDim2.fromOffset(
        286, collapsed and 42 or 430
    )

    collapseButton.Text = collapsed and "+" or "-"
end)

connect(closeButton.Activated, function()
    gui:Destroy()
end)

local dragging = false
local dragInput
local dragStart
local startPosition

connect(header.InputBegan, function(input)
    if input.UserInputType ~= Enum.UserInputType.Touch
        and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
        return
    end

    if input.Position.X >= header.AbsolutePosition.X
        + header.AbsoluteSize.X - 80 then
        return
    end

    dragging = true
    dragInput = input
    dragStart = Vector2.new(input.Position.X, input.Position.Y)
    startPosition = window.AbsolutePosition
end)

connect(Input.InputChanged, function(input)
    if not dragging then
        return
    end

    local touch = dragInput.UserInputType
        == Enum.UserInputType.Touch

    if touch and input ~= dragInput then
        return
    end

    if not touch
        and input.UserInputType ~= Enum.UserInputType.MouseMovement then
        return
    end

    local camera = workspace.CurrentCamera
    if not camera then
        return
    end

    local current = Vector2.new(input.Position.X, input.Position.Y)
    local position = startPosition + current - dragStart
    local viewport = camera.ViewportSize

    window.Position = UDim2.fromOffset(
        math.clamp(
            position.X, 0, math.max(0, viewport.X - 286)
        ),
        math.clamp(
            position.Y,
            0,
            math.max(0, viewport.Y - window.AbsoluteSize.Y)
        )
    )
end)

connect(Input.InputEnded, function(input)
    if input == dragInput
        or input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = false
        dragInput = nil
    end
end)

local function removeVisual(other)
    local visual = visuals[other]

    if visual then
        visual.highlight:Destroy()
        visual.billboard:Destroy()
        visuals[other] = nil
    end
end

local function getVisual(other, character, anchor)
    local visual = visuals[other]

    if visual and visual.character ~= character then
        removeVisual(other)
        visual = nil
    end

    if not visual then
        local highlight = create("Highlight", {
            Adornee = character,
            FillColor = colors.enemy,
            OutlineColor = colors.text,
            FillTransparency = 0.72,
            OutlineTransparency = 0.15,
            DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
            Enabled = false,
        }, visualFolder)

        local billboard = create("BillboardGui", {
            Adornee = anchor,
            Size = UDim2.fromOffset(180, 34),
            StudsOffsetWorldSpace = Vector3.new(0, 2.8, 0),
            AlwaysOnTop = true,
            Enabled = false,
        }, visualFolder)

        local label = create("TextLabel", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            TextColor3 = colors.text,
            TextStrokeTransparency = 0.15,
            Font = Enum.Font.Code,
            TextSize = 12,
        }, billboard)

        visual = {
            character = character,
            highlight = highlight,
            billboard = billboard,
            label = label,
        }

        visuals[other] = visual
    end

    visual.billboard.Adornee = anchor
    return visual
end

local function enemy(other)
    if other == me then
        return false
    end

    if config.teams
        and not me.Neutral
        and not other.Neutral
        and other.Team == me.Team then
        return false
    end

    return true
end

local function unobstructed(camera, character, part)
    if not config.visibility then
        return true
    end

    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = me.Character
        and { me.Character } or {}
    params.IgnoreWater = true

    local origin = camera.CFrame.Position

    local hit = workspace:Raycast(
        origin,
        part.Position - origin,
        params
    )

    return not hit or hit.Instance:IsDescendantOf(character)
end

connect(Players.PlayerRemoving, removeVisual)

local renderName = "MobileAssistCamera"
local statusElapsed = 0

RunService:BindToRenderStep(
    renderName,
    Enum.RenderPriority.Camera.Value + 1,
    function(dt)
        if stopped then
            return
        end

        local camera = workspace.CurrentCamera
        if not camera then
            return
        end

        circle.Visible = config.aim
        circle.Size = UDim2.fromOffset(
            config.fov * 2,
            config.fov * 2
        )

        local center = camera.ViewportSize / 2
        local origin = camera.CFrame.Position

        local ownRoot = me.Character
            and me.Character:FindFirstChild("HumanoidRootPart")

        local distanceOrigin = ownRoot
            and ownRoot.Position or origin

        local target
        local targetPlayer
        local best = config.fov
        local count = 0

        for _, other in ipairs(Players:GetPlayers()) do
            if other ~= me then
                local character = other.Character

                local humanoid = character
                    and character:FindFirstChildOfClass("Humanoid")

                local part = character
                    and character:FindFirstChild(config.part)

                local head = character
                    and character:FindFirstChild("Head")

                local valid = enemy(other)
                    and humanoid
                    and humanoid.Health > 0
                    and part
                    and part:IsA("BasePart")

                local distance = valid
                    and (part.Position - distanceOrigin).Magnitude
                    or math.huge

                if valid and distance <= config.range then
                    count = count + 1

                    if config.esp then
                        local anchor = head
                            and head:IsA("BasePart")
                            and head or part

                        local visual = getVisual(
                            other, character, anchor
                        )

                        visual.highlight.Enabled = true
                        visual.billboard.Enabled = config.names

                        visual.label.Text = string.format(
                            "%s\n%d studs",
                            other.DisplayName,
                            math.floor(distance)
                        )
                    else
                        removeVisual(other)
                    end

                    if config.aim then
                        local point, onScreen =
                            camera:WorldToViewportPoint(part.Position)

                        if onScreen then
                            local separation = (
                                Vector2.new(point.X, point.Y) - center
                            ).Magnitude

                            if separation < best
                                and unobstructed(
                                    camera, character, part
                                ) then
                                best = separation
                                target = part
                                targetPlayer = other
                            end
                        end
                    end
                else
                    removeVisual(other)
                end
            end
        end

        if target
            and (target.Position - origin).Magnitude > 0.01 then
            camera.CFrame = camera.CFrame:Lerp(
                CFrame.lookAt(origin, target.Position),
                1 - math.exp(-config.smoothing * dt)
            )
        end

        statusElapsed = statusElapsed + dt

        if statusElapsed >= 0.15 then
            statusElapsed = 0

            status.Text = targetPlayer
                and ("Cible : " .. targetPlayer.DisplayName)
                or string.format(
                    "%d joueur(s) dans la portee",
                    count
                )
        end
    end
)

gui.Destroying:Connect(function()
    if stopped then
        return
    end

    stopped = true
    RunService:UnbindFromRenderStep(renderName)

    for _, connection in ipairs(connections) do
        connection:Disconnect()
    end

    for _, visual in pairs(visuals) do
        visual.highlight:Destroy()
        visual.billboard:Destroy()
    end

    table.clear(visuals)
    table.clear(connections)
end)
