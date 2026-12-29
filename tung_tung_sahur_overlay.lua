-- Tung Tung Sahur full-body overlay
-- Client-side executor script. Uses a public Roblox Creator Store mesh asset.
-- Source model: https://create.roblox.com/store/asset/138151705692565/Tung-Tung-Tung-Sahur
-- Model credit: @ArrogantArgon. The Creator Store listing describes it as one MeshPart.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
    error("Run this from a client executor.")
end

local ENV = (typeof(getgenv) == "function" and getgenv()) or _G
local MODEL_ASSET_ID = 138151705692565
local MODEL_URI = "rbxassetid://" .. tostring(MODEL_ASSET_ID)

-- If the mesh already includes a bat, leave this false to avoid a duplicate.
local ADD_BAT = false

if type(ENV.TungTungSahur_Stop) == "function" then
    pcall(ENV.TungTungSahur_Stop)
end

local running = true
local activeCharacter
local activeModel
local savedTransparency = {}
local charAddedConnection
local charRemovingConnection
local descendantConnection

local function disconnect(connection)
    if connection then
        pcall(function() connection:Disconnect() end)
    end
end

local function restoreCharacter()
    disconnect(descendantConnection)
    descendantConnection = nil

    for part, oldTransparency in pairs(savedTransparency) do
        if part and part.Parent then
            pcall(function()
                part.LocalTransparencyModifier = oldTransparency
            end)
        end
    end
    table.clear(savedTransparency)
end

local function cleanup()
    restoreCharacter()

    if activeModel then
        pcall(function() activeModel:Destroy() end)
        activeModel = nil
    end

    activeCharacter = nil
end

local function hideAvatar(character)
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

    descendantConnection = character.DescendantAdded:Connect(function(descendant)
        task.defer(function()
            if running and descendant.Parent then
                hide(descendant)
            end
        end)
    end)
end

local function fetchModel()
    -- GetObjects is provided by many executor environments. Try the method first.
    local ok, result = pcall(function()
        return game:GetObjects(MODEL_URI)
    end)

    if ok and type(result) == "table" and result[1] then
        return result[1]
    end

    -- Some executors expose the same operation as a global function.
    local getter = ENV.getobjects or ENV.GetObjects
    if type(getter) == "function" then
        local ok2, result2 = pcall(getter, MODEL_URI)
        if ok2 and type(result2) == "table" and result2[1] then
            return result2[1]
        end
    end

    error("Could not load the Roblox mesh asset. This executor must support GetObjects/getobjects and the asset must be accessible.")
end

local function stripExecutableInstances(root)
    for _, descendant in ipairs(root:GetDescendants()) do
        if descendant:IsA("LuaSourceContainer")
            or descendant:IsA("RemoteEvent")
            or descendant:IsA("RemoteFunction")
            or descendant:IsA("BindableEvent")
            or descendant:IsA("BindableFunction") then
            descendant:Destroy()
        end
    end
end

local function getModelBounds(root)
    if root:IsA("BasePart") then
        return root.CFrame, root.Size
    end

    if root:IsA("Model") then
        return root:GetBoundingBox()
    end

    local wrapper = Instance.new("Model")
    root.Parent = wrapper
    local cf, size = wrapper:GetBoundingBox()
    wrapper:Destroy()
    return cf, size
end

local function makeBat(parent, rootPart, targetBox, scale)
    local function makePiece(name, size, offset, color, shape)
        local part = Instance.new("Part")
        part.Name = name
        part.Size = size * scale
        part.Shape = shape
        part.Material = Enum.Material.Wood
        part.Color = color
        part.Anchored = false
        part.CanCollide = false
        part.CanTouch = false
        part.CanQuery = false
        part.Massless = true
        part.CFrame = targetBox * offset
        part.Parent = parent

        local weld = Instance.new("WeldConstraint")
        weld.Part0 = rootPart
        weld.Part1 = part
        weld.Parent = part
        return part
    end

    local tilt = CFrame.Angles(0, 0, math.rad(104))
    makePiece(
        "TungTung_Bat_Handle",
        Vector3.new(1.55, 0.15, 0.15),
        CFrame.new(1.02 * scale, -0.05 * scale, -0.18 * scale) * tilt,
        Color3.fromRGB(91, 48, 27),
        Enum.PartType.Cylinder
    )
    makePiece(
        "TungTung_Bat_Head",
        Vector3.new(0.53, 0.43, 0.43),
        CFrame.new(1.02 * scale, 0.82 * scale, -0.18 * scale) * tilt,
        Color3.fromRGB(151, 88, 45),
        Enum.PartType.Ball
    )
end

local function build(character)
    if not running or not character or not character.Parent then
        return
    end

    cleanup()

    local humanoid = character:FindFirstChildOfClass("Humanoid")
        or character:WaitForChild("Humanoid", 8)
    local rootPart = character:FindFirstChild("HumanoidRootPart")
    if not humanoid or not rootPart or character ~= LocalPlayer.Character then
        return
    end

    local avatarBox, avatarSize = character:GetBoundingBox()
    local loadedRoot = fetchModel()

    local container = Instance.new("Model")
    container.Name = "TungTungSahur_Overlay"
    loadedRoot.Parent = container
    stripExecutableInstances(container)

    local meshParts = {}
    for _, descendant in ipairs(container:GetDescendants()) do
        if descendant:IsA("BasePart") then
            table.insert(meshParts, descendant)
        end
    end
    if loadedRoot:IsA("BasePart") then
        table.insert(meshParts, loadedRoot)
    end
    if #meshParts == 0 then
        container:Destroy()
        error("The Roblox asset loaded, but it contained no BaseParts.")
    end

    local sourceBox, sourceSize
    if loadedRoot:IsA("BasePart") then
        sourceBox, sourceSize = loadedRoot.CFrame, loadedRoot.Size
    else
        sourceBox, sourceSize = container:GetBoundingBox()
    end

    if sourceSize.Y <= 0 then
        container:Destroy()
        error("The downloaded Tung Tung Sahur model has invalid dimensions.")
    end

    -- Fit the full mesh to the current avatar's height while preserving proportions.
    local desiredHeight = math.clamp(avatarSize.Y * 1.04, 4.4, 6.2)
    local scale = desiredHeight / sourceSize.Y

    -- Position and scale every mesh part around the model's original bounding-box center.
    for _, part in ipairs(meshParts) do
        local relative = sourceBox:ToObjectSpace(part.CFrame)
        local relativeRotation = relative.Rotation
        local relativePosition = relative.Position * scale

        part.Size = part.Size * scale
        part.CFrame = avatarBox * CFrame.new(relativePosition) * relativeRotation
        part.Anchored = false
        part.CanCollide = false
        part.CanTouch = false
        part.CanQuery = false
        part.Massless = true

        -- Make the model a rigid overlay that follows the local character.
        local weld = Instance.new("WeldConstraint")
        weld.Name = "TungTung_Attach"
        weld.Part0 = rootPart
        weld.Part1 = part
        weld.Parent = part
    end

    container.Parent = Workspace
    activeModel = container
    activeCharacter = character

    if ADD_BAT and #meshParts > 0 then
        makeBat(container, rootPart, avatarBox, scale)
    end

    hideAvatar(character)
end

local function stop()
    if not running then return end
    running = false
    disconnect(charAddedConnection)
    disconnect(charRemovingConnection)
    charAddedConnection = nil
    charRemovingConnection = nil
    cleanup()
    ENV.TungTungSahur_Stop = nil
    print("Tung Tung Sahur overlay removed.")
end

ENV.TungTungSahur_Stop = stop

charAddedConnection = LocalPlayer.CharacterAdded:Connect(function(character)
    task.wait(1)
    if running then
        local ok, err = pcall(build, character)
        if not ok then
            warn("Tung Tung Sahur: " .. tostring(err))
        end
    end
end)

charRemovingConnection = LocalPlayer.CharacterRemoving:Connect(function(character)
    if character == activeCharacter then
        cleanup()
    end
end)

if LocalPlayer.Character then
    task.spawn(function()
        task.wait(1)
        if running and LocalPlayer.Character then
            local ok, err = pcall(build, LocalPlayer.Character)
            if not ok then
                warn("Tung Tung Sahur: " .. tostring(err))
            end
        end
    end)
end

print("Tung Tung Sahur mesh overlay started. Run TungTungSahur_Stop() to remove it.")
