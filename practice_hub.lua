-- Practice Hub
-- Client-side GUI wrapper for your Aim Assist code and Tung Tung Sahur overlay.
-- RightShift shows/hides the menu. Only run in your own practice experience.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
    error("Practice Hub must be run from a client executor.")
end

local ENV = (typeof(getgenv) == "function" and getgenv()) or _G
if type(ENV.PracticeHub_Destroy) == "function" then
    pcall(ENV.PracticeHub_Destroy)
end

local TUNG_URL = "https://raw.githubusercontent.com/cantcantcant01-arch/scripts/main/tung_tung_sahur_overlay.lua"

-- Aim Assist settings from your supplied script.
local Settings = {
    Strength = 0.32,
    MaxDistance = 130,
    FOV = 22,
    Smoothness = 0.16,
    AimPart = "Head",
    OnlyWhenAiming = true,
    WallCheck = true
}

local aimEnabled = false
local tungEnabled = false
local espEnabled = false
local highlights = {}
local espConnection
local aiming = false
local aimConnection
local inputBeganConnection
local inputEndedConnection
local destroyed = false

local function getCamera()
    return Workspace.CurrentCamera
end

local function getClosest()
    local camera = getCamera()
    if not camera then return nil end

    local closestPosition
    local closestAngle = Settings.FOV
    local origin = camera.CFrame.Position
    local look = camera.CFrame.LookVector

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character then
            local character = player.Character
            local humanoid = character:FindFirstChildOfClass("Humanoid")
            local part = character:FindFirstChild(Settings.AimPart)
                or character:FindFirstChild("HumanoidRootPart")

            if humanoid and humanoid.Health > 0 and part then
                local offset = part.Position - origin
                local distance = offset.Magnitude
                if distance > 0 and distance <= Settings.MaxDistance then
                    local direction = offset.Unit
                    local angle = math.deg(math.acos(math.clamp(look:Dot(direction), -1, 1)))

                    if angle < closestAngle then
                        if not Settings.WallCheck then
                            closestAngle = angle
                            closestPosition = part.Position
                        else
                        local params = RaycastParams.new()
                        params.FilterDescendantsInstances = {LocalPlayer.Character}
                        params.FilterType = Enum.RaycastFilterType.Exclude
                        local result = Workspace:Raycast(origin, direction * distance, params)

                        if not result or result.Instance:IsDescendantOf(character) then
                            closestAngle = angle
                            closestPosition = part.Position
                        end
                        end
                    end
                end
            end
        end
    end

    return closestPosition
end

local function stopAim()
    aimEnabled = false
    aiming = false
    if aimConnection then
        aimConnection:Disconnect()
        aimConnection = nil
    end
end

local function startAim()
    if aimEnabled then return end
    aimEnabled = true

    aimConnection = RunService.RenderStepped:Connect(function()
        if not aimEnabled then return end
        local holdingAim = aiming or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
        if Settings.OnlyWhenAiming and not holdingAim then return end

        local camera = getCamera()
        if not camera then return end

        local target = getClosest()
        if not target then return end

        local current = camera.CFrame
        local goal = CFrame.lookAt(current.Position, target)
        camera.CFrame = current:Lerp(goal, math.clamp(Settings.Strength * Settings.Smoothness, 0, 1))
    end)
end

inputBeganConnection = UserInputService.InputBegan:Connect(function(input)
    -- Do not filter RMB through gameProcessed: Roblox's default camera can
    -- consume right-click even though the user is holding the aim key.
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        aiming = true
    end
end)

inputEndedConnection = UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        aiming = false
    end
end)

local function startTung()
    if tungEnabled then return end
    local compile = loadstring
    if type(compile) ~= "function" then
        warn("Practice Hub: executor loadstring is unavailable.")
        return false
    end

    local ok, result = pcall(function()
        local source = game:HttpGet(TUNG_URL)
        local chunk, compileError = compile(source)
        if not chunk then error(compileError or "Could not compile Tung Tung Sahur module.") end
        return chunk()
    end)

    if not ok then
        warn("Practice Hub: Tung Tung Sahur failed: " .. tostring(result))
        return false
    end

    tungEnabled = true
    return true
end

local function stopTung()
    local stop = ENV.TungTungSahur_Stop
    if type(stop) == "function" then
        local ok, err = pcall(stop)
        if not ok then
            warn("Practice Hub: Tung Tung Sahur cleanup failed: " .. tostring(err))
        end
    end
    tungEnabled = false
end


local function clearESP(player)
    local h = highlights[player]
    if h then pcall(function() h:Destroy() end); highlights[player] = nil end
end

local function refreshESP()
    if not espEnabled then return end
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character then
            if not highlights[player] or highlights[player].Parent ~= player.Character then
                clearESP(player)
                local h = Instance.new("Highlight")
                h.Name = "PracticeHubChams"
                h.Adornee = player.Character
                h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                h.FillColor = Color3.fromRGB(75, 145, 255)
                h.OutlineColor = Color3.fromRGB(235, 240, 255)
                h.FillTransparency = 0.55
                h.OutlineTransparency = 0
                h.Parent = player.Character
                highlights[player] = h
            end
        else
            clearESP(player)
        end
    end
end

local function setESP(enabled)
    espEnabled = enabled
    if espConnection then espConnection:Disconnect(); espConnection = nil end
    if enabled then
        refreshESP()
        espConnection = RunService.Heartbeat:Connect(refreshESP)
    else
        for player in pairs(highlights) do clearESP(player) end
    end
end

-- Build a compact, draggable menu.
local gui = Instance.new("ScreenGui")
gui.Name = "PracticeHubGui"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local parent
if type(gethui) == "function" then
    local ok, hui = pcall(gethui)
    if ok and hui then parent = hui end
end
if not parent then
    parent = CoreGui
end
gui.Parent = parent

local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.fromOffset(270, 260)
main.Position = UDim2.new(0.5, -135, 0.5, -130)
main.BackgroundColor3 = Color3.fromRGB(22, 23, 29)
main.BorderSizePixel = 0
main.Parent = gui

local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 9)
corner.Parent = main

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(65, 68, 82)
stroke.Thickness = 1
stroke.Parent = main

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 38)
header.BackgroundColor3 = Color3.fromRGB(31, 33, 42)
header.BorderSizePixel = 0
header.Parent = main

local headerCorner = Instance.new("UICorner")
headerCorner.CornerRadius = UDim.new(0, 9)
headerCorner.Parent = header

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.new(1, -50, 1, 0)
title.Font = Enum.Font.GothamBold
title.Text = "PRACTICE HUB"
title.TextColor3 = Color3.fromRGB(240, 242, 250)
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = header

local close = Instance.new("TextButton")
close.Size = UDim2.fromOffset(30, 26)
close.Position = UDim2.new(1, -35, 0, 6)
close.BackgroundColor3 = Color3.fromRGB(55, 57, 69)
close.Text = "×"
close.TextColor3 = Color3.fromRGB(240, 240, 245)
close.TextSize = 20
close.Font = Enum.Font.Gotham
close.Parent = header
Instance.new("UICorner", close).CornerRadius = UDim.new(0, 6)

local function makeToggle(label, y)
    local button = Instance.new("TextButton")
    button.Name = label:gsub("%W", "") .. "Toggle"
    button.Size = UDim2.new(1, -24, 0, 42)
    button.Position = UDim2.fromOffset(12, y)
    button.BackgroundColor3 = Color3.fromRGB(42, 44, 55)
    button.BorderSizePixel = 0
    button.AutoButtonColor = true
    button.Font = Enum.Font.GothamSemibold
    button.TextSize = 13
    button.TextColor3 = Color3.fromRGB(230, 232, 240)
    button.Parent = main
    Instance.new("UICorner", button).CornerRadius = UDim.new(0, 7)

    local function paint(enabled)
        button.Text = label .. "     [" .. (enabled and "ON" or "OFF") .. "]"
        button.BackgroundColor3 = enabled
            and Color3.fromRGB(37, 105, 78)
            or Color3.fromRGB(42, 44, 55)
    end

    paint(false)
    return button, paint
end

local aimButton, paintAim = makeToggle("Aim Assist (hold RMB)", 48)
local tungButton, paintTung = makeToggle("Tung Tung Sahur", 92)
local espButton, paintESP = makeToggle("ESP / Chams", 136)

local hint = Instance.new("TextLabel")
hint.BackgroundTransparency = 1
hint.Position = UDim2.fromOffset(12, 218)
hint.Size = UDim2.new(1, -24, 0, 24)
hint.Font = Enum.Font.Gotham
hint.Text = "RightShift: hide/show  •  RMB: aim"
hint.TextColor3 = Color3.fromRGB(155, 160, 174)
hint.TextSize = 10
hint.TextXAlignment = Enum.TextXAlignment.Left
hint.Parent = main


local settingsButton = Instance.new("TextButton")
settingsButton.Size = UDim2.new(1, -24, 0, 30)
settingsButton.Position = UDim2.fromOffset(12, 164)
settingsButton.BackgroundColor3 = Color3.fromRGB(48, 57, 83)
settingsButton.BorderSizePixel = 0
settingsButton.Font = Enum.Font.GothamSemibold
settingsButton.TextSize = 11
settingsButton.TextColor3 = Color3.fromRGB(240, 242, 250)
settingsButton.Text = "AIM ASSIST SETTINGS"
settingsButton.Parent = main
Instance.new("UICorner", settingsButton).CornerRadius = UDim.new(0, 6)

local settingsFrame = Instance.new("Frame")
settingsFrame.Size = UDim2.new(1, -16, 1, -48)
settingsFrame.Position = UDim2.fromOffset(8, 42)
settingsFrame.BackgroundColor3 = Color3.fromRGB(25, 28, 36)
settingsFrame.BorderSizePixel = 0
settingsFrame.Visible = false
settingsFrame.ZIndex = 5
settingsFrame.Parent = main
Instance.new("UICorner", settingsFrame).CornerRadius = UDim.new(0, 7)
local settingsTitle = Instance.new("TextLabel")
settingsTitle.BackgroundTransparency = 1
settingsTitle.Position = UDim2.fromOffset(10, 5)
settingsTitle.Size = UDim2.new(1, -20, 0, 22)
settingsTitle.Font = Enum.Font.GothamBold
settingsTitle.Text = "AIM ASSIST SETTINGS"
settingsTitle.TextSize = 11
settingsTitle.TextColor3 = Color3.fromRGB(240, 242, 250)
settingsTitle.TextXAlignment = Enum.TextXAlignment.Left
settingsTitle.ZIndex = 6
settingsTitle.Parent = settingsFrame

local function addSetting(label, value, y, apply)
    local name = Instance.new("TextLabel")
    name.BackgroundTransparency = 1
    name.Position = UDim2.fromOffset(10, y)
    name.Size = UDim2.new(0.53, 0, 0, 25)
    name.Font = Enum.Font.Gotham
    name.Text = label
    name.TextSize = 10
    name.TextColor3 = Color3.fromRGB(215, 220, 232)
    name.TextXAlignment = Enum.TextXAlignment.Left
    name.ZIndex = 6
    name.Parent = settingsFrame
    local box = Instance.new("TextBox")
    box.Position = UDim2.new(0.57, 0, 0, y + 1)
    box.Size = UDim2.new(0.35, 0, 0, 23)
    box.BackgroundColor3 = Color3.fromRGB(48, 52, 65)
    box.BorderSizePixel = 0
    box.Font = Enum.Font.Gotham
    box.TextSize = 10
    box.TextColor3 = Color3.new(1, 1, 1)
    box.Text = tostring(value)
    box.ClearTextOnFocus = false
    box.ZIndex = 6
    box.Parent = settingsFrame
    Instance.new("UICorner", box).CornerRadius = UDim.new(0, 4)
    box.FocusLost:Connect(function()
        local n = tonumber(box.Text)
        if n then apply(n) else box.Text = tostring(value) end
    end)
end

addSetting("Strength (0.01-1)", Settings.Strength, 32, function(v) Settings.Strength = math.clamp(v, 0.01, 1) end)
addSetting("Max distance", Settings.MaxDistance, 62, function(v) Settings.MaxDistance = math.clamp(v, 10, 2000) end)
addSetting("FOV degrees", Settings.FOV, 92, function(v) Settings.FOV = math.clamp(v, 1, 180) end)
addSetting("Smoothness (0.01-1)", Settings.Smoothness, 122, function(v) Settings.Smoothness = math.clamp(v, 0.01, 1) end)

local partButton = Instance.new("TextButton")
partButton.Position = UDim2.fromOffset(10, 154)
partButton.Size = UDim2.new(1, -20, 0, 25)
partButton.BackgroundColor3 = Color3.fromRGB(45, 50, 64)
partButton.TextColor3 = Color3.new(1, 1, 1)
partButton.Font = Enum.Font.Gotham
partButton.TextSize = 10
partButton.Text = "Aim part: Head (click to switch)"
partButton.ZIndex = 6
partButton.Parent = settingsFrame
Instance.new("UICorner", partButton).CornerRadius = UDim.new(0, 4)
partButton.MouseButton1Click:Connect(function()
    Settings.AimPart = Settings.AimPart == "Head" and "HumanoidRootPart" or "Head"
    partButton.Text = "Aim part: " .. Settings.AimPart .. " (click to switch)"
end)

local wallButton = Instance.new("TextButton")
wallButton.Position = UDim2.fromOffset(10, 184)
wallButton.Size = UDim2.new(1, -20, 0, 25)
wallButton.BackgroundColor3 = Color3.fromRGB(45, 50, 64)
wallButton.TextColor3 = Color3.new(1, 1, 1)
wallButton.Font = Enum.Font.Gotham
wallButton.TextSize = 10
wallButton.Text = "Wall check: ON"
wallButton.ZIndex = 6
wallButton.Parent = settingsFrame
Instance.new("UICorner", wallButton).CornerRadius = UDim.new(0, 4)
wallButton.MouseButton1Click:Connect(function()
    Settings.WallCheck = not Settings.WallCheck
    wallButton.Text = "Wall check: " .. (Settings.WallCheck and "ON" or "OFF")
end)

local backButton = Instance.new("TextButton")
backButton.Position = UDim2.new(1, -62, 0, 5)
backButton.Size = UDim2.fromOffset(52, 22)
backButton.BackgroundColor3 = Color3.fromRGB(55, 62, 82)
backButton.TextColor3 = Color3.new(1, 1, 1)
backButton.Font = Enum.Font.Gotham
backButton.TextSize = 10
backButton.Text = "BACK"
backButton.ZIndex = 7
backButton.Parent = settingsFrame
Instance.new("UICorner", backButton).CornerRadius = UDim.new(0, 4)
settingsButton.MouseButton1Click:Connect(function()
    settingsFrame.Visible = true
    aimButton.Visible = false
    tungButton.Visible = false
    espButton.Visible = false
    hint.Visible = false
    settingsButton.Visible = false
end)
backButton.MouseButton1Click:Connect(function()
    settingsFrame.Visible = false
    aimButton.Visible = true
    tungButton.Visible = true
    espButton.Visible = true
    hint.Visible = true
    settingsButton.Visible = true
end)

espButton.MouseButton1Click:Connect(function()
    setESP(not espEnabled)
    paintESP(espEnabled)
end)


aimButton.MouseButton1Click:Connect(function()
    if aimEnabled then
        stopAim()
    else
        startAim()
    end
    paintAim(aimEnabled)
end)

tungButton.MouseButton1Click:Connect(function()
    if tungEnabled then
        stopTung()
    else
        local ok = startTung()
        if not ok then
            tungEnabled = false
        end
    end
    paintTung(tungEnabled)
end)

close.MouseButton1Click:Connect(function()
    main.Visible = false
end)

-- Drag by the title bar.
local dragging = false
local dragStart
local startPosition

header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = input.Position
        startPosition = main.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = input.Position - dragStart
        main.Position = UDim2.new(
            startPosition.X.Scale,
            startPosition.X.Offset + delta.X,
            startPosition.Y.Scale,
            startPosition.Y.Offset + delta.Y
        )
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = false
    end
end)

local toggleGuiConnection = UserInputService.InputBegan:Connect(function(input)
    if input.KeyCode == Enum.KeyCode.RightShift then
        main.Visible = not main.Visible
    end
end)

local function destroy()
    if destroyed then return end
    destroyed = true
    stopAim()
    stopTung()
    setESP(false)
    if inputBeganConnection then inputBeganConnection:Disconnect() end
    if inputEndedConnection then inputEndedConnection:Disconnect() end
    if toggleGuiConnection then toggleGuiConnection:Disconnect() end
    if gui then gui:Destroy() end
    ENV.PracticeHub_Destroy = nil
end

ENV.PracticeHub_Destroy = destroy
print("Practice Hub loaded. RightShift toggles the GUI.")
