-- Tung Tung Sahur - local full-body cosmetic overlay
-- Upload this file to a PUBLIC GitHub repository, then fetch its RAW URL with your executor.
-- This is a client-side visual effect: only you will see it.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

if not LocalPlayer then
    error("Tung Tung Sahur: LocalPlayer is unavailable. Run this from a client executor.")
end

local Environment = (typeof(getgenv) == "function" and getgenv()) or _G

-- Stop an older copy before starting a new one.
if type(Environment.TungTungSahur_Stop) == "function" then
    pcall(Environment.TungTungSahur_Stop)
end

local active = true
local currentCharacter = nil
local currentModel = nil
local savedTransparency = {}
local characterAddedConnection = nil
local characterRemovingConnection = nil
local descendantAddedConnection = nil

local WOOD = Color3.fromRGB(142, 78, 38)
local WOOD_LIGHT = Color3.fromRGB(177, 105, 52)
local WOOD_DARK = Color3.fromRGB(83, 43, 24)
local EYE_WHITE = Color3.fromRGB(250, 246, 231)
local PUPIL = Color3.fromRGB(24, 17, 13)
local TEETH = Color3.fromRGB(255, 248, 220)

local function disconnect(connection)
    if connection then
        pcall(function()
            connection:Disconnect()
        end)
    end
end

local function restoreCharacter()
    disconnect(descendantAddedConnection)
    descendantAddedConnection = nil

    for part, oldValue in pairs(savedTransparency) do
        if part and part.Parent then
            pcall(function()
                part.LocalTransparencyModifier = oldValue
            end)
        end
    end
    table.clear(savedTransparency)
end

local function cleanupCurrent()
    restoreCharacter()

    if currentModel then
        pcall(function()
            currentModel:Destroy()
        end)
        currentModel = nil
    end

    currentCharacter = nil
end

local function hideOriginalCharacter(character)
    local function hide(instance)
        if instance:IsA("BasePart") and instance.Name ~= "HumanoidRootPart" then
            if savedTransparency[instance] == nil then
                savedTransparency[instance] = instance.LocalTransparencyModifier
            end
            instance.LocalTransparencyModifier = 1
        end
    end

    for _, descendant in ipairs(character:GetDescendants()) do
        hide(descendant)
    end

    descendantAddedConnection = character.DescendantAdded:Connect(function(descendant)
        task.defer(function()
            if active and descendant.Parent then
                hide(descendant)
            end
        end)
    end)
end

local function makePart(model, basePart, name, size, localOffset, color, material, shape, transparency)
    local part = Instance.new("Part")
    part.Name = name
    part.Size = size
    part.Color = color
    part.Material = material or Enum.Material.Wood
    part.Shape = shape or Enum.PartType.Block
    part.Anchored = false
    part.CanCollide = false
    part.CanTouch = false
    part.CanQuery = false
    part.Massless = true
    part.CastShadow = false
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    part.Transparency = transparency or 0
    part.CFrame = basePart.CFrame * localOffset
    part.Parent = model

    local weld = Instance.new("WeldConstraint")
    weld.Name = "TTS_Weld"
    weld.Part0 = basePart
    weld.Part1 = part
    weld.Parent = part

    return part
end

local function addLogCylinder(model, basePart, name, height, diameter, depth, offset, color)
    -- Roblox cylinder length runs along local X, so rotate it to stand vertically.
    return makePart(
        model,
        basePart,
        name,
        Vector3.new(height, diameter, depth),
        offset * CFrame.Angles(0, 0, math.rad(90)),
        color or WOOD,
        Enum.Material.Wood,
        Enum.PartType.Cylinder
    )
end

local function findPart(character, names)
    for _, name in ipairs(names) do
        local found = character:FindFirstChild(name, true)
        if found and found:IsA("BasePart") then
            return found
        end
    end
    return nil
end

local function addLimbCover(model, bodyPart)
    local name = bodyPart.Name
    local isHand = string.find(name, "Hand") ~= nil
    local isFoot = string.find(name, "Foot") ~= nil

    if isHand or isFoot then
        local scaleX = isFoot and 1.24 or 1.15
        local scaleY = isFoot and 1.16 or 1.12
        local scaleZ = isFoot and 1.30 or 1.15
        local offset = isFoot and CFrame.new(0, -bodyPart.Size.Y * 0.08, -0.06) or CFrame.new()
        makePart(
            model,
            bodyPart,
            "Wood_" .. name,
            Vector3.new(
                math.max(bodyPart.Size.X * scaleX, 0.35),
                math.max(bodyPart.Size.Y * scaleY, 0.28),
                math.max(bodyPart.Size.Z * scaleZ, 0.35)
            ),
            offset,
            WOOD_LIGHT,
            Enum.Material.Wood,
            Enum.PartType.Ball
        )
    else
        local length = math.max(bodyPart.Size.Y + 0.12, 0.42)
        local diameter = math.max(bodyPart.Size.X, bodyPart.Size.Z, 0.30) * 1.10
        makePart(
            model,
            bodyPart,
            "Wood_" .. name,
            Vector3.new(length, diameter, diameter),
            CFrame.Angles(0, 0, math.rad(90)),
            WOOD_LIGHT,
            Enum.Material.Wood,
            Enum.PartType.Cylinder
        )
    end
end

local function addFace(model, torso)
    -- The face points toward the front of a standard Roblox character (-Z).
    local frontZ = -0.88

    for _, side in ipairs({-1, 1}) do
        local x = side * 0.43
        makePart(model, torso, "Eye_White", Vector3.new(0.57, 0.62, 0.25),
            CFrame.new(x, 1.40, frontZ), EYE_WHITE, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
        makePart(model, torso, "Eye_Pupil", Vector3.new(0.31, 0.36, 0.18),
            CFrame.new(x + 0.025, 1.38, frontZ - 0.16), PUPIL, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
        makePart(model, torso, "Eye_Glint", Vector3.new(0.095, 0.11, 0.07),
            CFrame.new(x - 0.055, 1.48, frontZ - 0.255), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
        makePart(model, torso, "Eyebrow", Vector3.new(0.48, 0.105, 0.12),
            CFrame.new(x, 1.79, frontZ - 0.015) * CFrame.Angles(0, 0, side * math.rad(-7)),
            WOOD_DARK, Enum.Material.Wood, Enum.PartType.Block)
    end

    makePart(model, torso, "Nose", Vector3.new(0.20, 0.18, 0.20),
        CFrame.new(0, 1.08, frontZ - 0.18), WOOD_LIGHT, Enum.Material.Wood, Enum.PartType.Ball)

    makePart(model, torso, "Smile", Vector3.new(0.76, 0.22, 0.10),
        CFrame.new(0, 0.82, frontZ - 0.10), WOOD_DARK, Enum.Material.SmoothPlastic, Enum.PartType.Block)
    makePart(model, torso, "Teeth", Vector3.new(0.58, 0.075, 0.045),
        CFrame.new(0, 0.895, frontZ - 0.16), TEETH, Enum.Material.SmoothPlastic, Enum.PartType.Block)

    for tooth = -1, 1 do
        makePart(model, torso, "Tooth_Line", Vector3.new(0.035, 0.075, 0.025),
            CFrame.new(tooth * 0.17, 0.89, frontZ - 0.19), WOOD_DARK, Enum.Material.SmoothPlastic, Enum.PartType.Block)
    end
end

local function addWoodGrain(model, torso)
    local xPositions = {-0.72, -0.48, -0.20, 0.18, 0.48, 0.72}
    for index, x in ipairs(xPositions) do
        local normalized = math.min(math.abs(x) / 1.05, 0.95)
        local z = -0.90 * math.sqrt(1 - normalized * normalized) - 0.018
        local grainColor = (index % 2 == 0) and WOOD_DARK or WOOD_LIGHT
        makePart(model, torso, "Wood_Grain", Vector3.new(0.025, 2.75, 0.018),
            CFrame.new(x, 0.43, z), grainColor, Enum.Material.SmoothPlastic, Enum.PartType.Block, 0.28)
    end
end

local function addClub(model, hand, torso)
    if not hand then
        return
    end

    -- A simple wooden club welded to the right hand.
    makePart(model, hand, "Sahur_Club_Handle", Vector3.new(1.55, 0.14, 0.14),
        CFrame.new(0.20, -0.68, -0.18) * CFrame.Angles(0, 0, math.rad(90)),
        WOOD_DARK, Enum.Material.Wood, Enum.PartType.Cylinder)
    makePart(model, hand, "Sahur_Club_Head", Vector3.new(0.78, 0.34, 0.34),
        CFrame.new(0.20, 0.30, -0.18) * CFrame.Angles(0, 0, math.rad(90)),
        WOOD_LIGHT, Enum.Material.Wood, Enum.PartType.Cylinder)
    makePart(model, hand, "Sahur_Club_End", Vector3.new(0.18, 0.35, 0.35),
        CFrame.new(0.20, 0.66, -0.18) * CFrame.Angles(0, 0, math.rad(90)),
        WOOD, Enum.Material.Wood, Enum.PartType.Ball)
end

local function buildForCharacter(character)
    if not active or not character or not character.Parent then
        return
    end

    cleanupCurrent()
    currentCharacter = character

    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid then
        humanoid = character:WaitForChild("Humanoid", 8)
    end
    if not humanoid or not active or character ~= LocalPlayer.Character then
        return
    end

    local torso = findPart(character, {"UpperTorso", "Torso", "LowerTorso"})
    if not torso then
        warn("Tung Tung Sahur: couldn't find the character's torso.")
        return
    end

    local model = Instance.new("Model")
    model.Name = "TungTungSahur_LocalOverlay"
    currentModel = model
    model.Parent = Workspace

    hideOriginalCharacter(character)

    -- Long wooden body: covers the head and torso like the original log character.
    addLogCylinder(model, torso, "TungTung_Wooden_Body", 3.55, 2.12, 1.82,
        CFrame.new(0, 0.42, 0), WOOD)

    addWoodGrain(model, torso)
    addFace(model, torso)

    -- Cover the avatar's limbs with wooden pieces so the effect is full-body.
    local limbNames = {
        "LeftUpperArm", "LeftLowerArm", "LeftHand",
        "RightUpperArm", "RightLowerArm", "RightHand",
        "Left Arm", "Right Arm",
        "LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
        "RightUpperLeg", "RightLowerLeg", "RightFoot",
        "Left Leg", "Right Leg"
    }

    local covered = {}
    for _, name in ipairs(limbNames) do
        local limb = character:FindFirstChild(name, true)
        if limb and limb:IsA("BasePart") and not covered[limb] then
            covered[limb] = true
            addLimbCover(model, limb)
        end
    end

    local rightHand = findPart(character, {"RightHand", "Right Arm"})
    addClub(model, rightHand, torso)

    -- Keep the model local and non-interactive.
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            part.AssemblyLinearVelocity = Vector3.zero
            part.AssemblyAngularVelocity = Vector3.zero
        end
    end
end

local function stop()
    if not active then
        return
    end
    active = false
    disconnect(characterAddedConnection)
    disconnect(characterRemovingConnection)
    characterAddedConnection = nil
    characterRemovingConnection = nil
    cleanupCurrent()
    Environment.TungTungSahur_Stop = nil
end

Environment.TungTungSahur_Stop = stop

characterAddedConnection = LocalPlayer.CharacterAdded:Connect(function(character)
    task.wait(1)
    if active then
        local ok, err = pcall(buildForCharacter, character)
        if not ok then
            warn("Tung Tung Sahur error: " .. tostring(err))
        end
    end
end)

characterRemovingConnection = LocalPlayer.CharacterRemoving:Connect(function(character)
    if character == currentCharacter then
        cleanupCurrent()
    end
end)

if LocalPlayer.Character then
    task.spawn(function()
        task.wait(1)
        if active and LocalPlayer.Character then
            local ok, err = pcall(buildForCharacter, LocalPlayer.Character)
            if not ok then
                warn("Tung Tung Sahur error: " .. tostring(err))
            end
        end
    end)
end

print("Tung Tung Sahur overlay loaded. Run TungTungSahur_Stop() to remove it.")
