-- Tung Tung Sahur animated full-body overlay
-- Loads a multipart Creator Store NPC model, removes executable contents, and locally
-- attaches its rig to your character. Only visible to your client.
--
-- Asset: https://create.roblox.com/store/asset/83138270236341/Tung-Tung-Tung-Sahur-NPC-Killer
-- The source listing reports 15 MeshParts and 2 scripts. All scripts/modules/remotes
-- are stripped before the model is used. Do not run unknown free-model scripts.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

if not LocalPlayer then
    error("Run this from a client executor.")
end

local ENV = (typeof(getgenv) == "function" and getgenv()) or _G

local MODEL_ASSET_ID = 83138270236341
local MODEL_URI = "rbxassetid://" .. tostring(MODEL_ASSET_ID)

-- Set true only if the imported model does not already include its bat.
local ADD_BAT = false

if type(ENV.TungTungSahur_Stop) == "function" then
    pcall(ENV.TungTungSahur_Stop)
end

local running = true
local activeCharacter
local activeModel
local avatarRoot
local savedTransparency = {}
local characterAddedConnection
local characterRemovingConnection
local descendantConnection
local animationConnection
local modelRootWeld

local function disconnect(connection)
    if connection then
        pcall(function()
            connection:Disconnect()
        end)
    end
end

local function restoreAvatar()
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
    disconnect(animationConnection)
    animationConnection = nil
    disconnect(modelRootWeld)
    modelRootWeld = nil
    restoreAvatar()

    if activeModel then
        pcall(function()
            activeModel:Destroy()
        end)
        activeModel = nil
    end

    activeCharacter = nil
    avatarRoot = nil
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
    local ok, result = pcall(function()
        return game:GetObjects(MODEL_URI)
    end)

    if ok and type(result) == "table" and result[1] then
        return result[1]
    end

    local getter = ENV.getobjects or ENV.GetObjects
    if type(getter) == "function" then
        local ok2, result2 = pcall(getter, MODEL_URI)
        if ok2 and type(result2) == "table" and result2[1] then
            return result2[1]
        end
    end

    error("Could not load the multipart Tung Tung Sahur asset. This executor must support GetObjects/getobjects, and the asset must be accessible.")
end

local function removeExecutableContent(root)
    for _, item in ipairs(root:GetDescendants()) do
        if item:IsA("LuaSourceContainer")
            or item:IsA("RemoteEvent")
            or item:IsA("RemoteFunction")
            or item:IsA("BindableEvent")
            or item:IsA("BindableFunction")
            or item:IsA("ClickDetector")
            or item:IsA("ProximityPrompt") then
            item:Destroy()
        end
    end
end

local function findNamedPart(model, wantedNames)
    for _, wanted in ipairs(wantedNames) do
        local found = model:FindFirstChild(wanted, true)
        if found and found:IsA("BasePart") then
            return found
        end
    end
    return nil
end

local function findRigRoot(model)
    if model.PrimaryPart then
        return model.PrimaryPart
    end

    return findNamedPart(model, {
        "HumanoidRootPart", "RootPart", "LowerTorso", "Torso",
        "UpperTorso", "Body", "Main", "HumanoidRoot"
    })
end

local function findAnimationJoints(model, rootPart)
    local joints = {}
    local used = {}

    local function classify(motor)
        local name = string.lower(motor.Name or "")
        local p1Name = motor.Part1 and string.lower(motor.Part1.Name) or ""
        local p0Name = motor.Part0 and string.lower(motor.Part0.Name) or ""
        local combined = name .. " " .. p1Name .. " " .. p0Name

        local side
        if string.find(combined, "right", 1, true) then
            side = "Right"
        elseif string.find(combined, "left", 1, true) then
            side = "Left"
        end

        local kind
        if string.find(combined, "shoulder", 1, true) or string.find(combined, "arm", 1, true) then
            kind = "Shoulder"
        elseif string.find(combined, "hip", 1, true) or string.find(combined, "leg", 1, true) then
            kind = "Hip"
        end

        if not side or not kind then
            local part = motor.Part1
            if part and rootPart then
                local localPosition = rootPart.CFrame:PointToObjectSpace(part.Position)
                if math.abs(localPosition.X) > 0.18 then
                    side = side or (localPosition.X > 0 and "Right" or "Left")
                    if localPosition.Y > 0.15 then
                        kind = kind or "Shoulder"
                    elseif localPosition.Y < -0.15 then
                        kind = kind or "Hip"
                    end
                end
            end
        end

        if side and kind then
            local key = side .. kind
            if not used[key] then
                used[key] = true
                table.insert(joints, {
                    motor = motor,
                    key = key,
                    baseC0 = motor.C0,
                    baseC1 = motor.C1
                })
            end
        end
    end

    for _, item in ipairs(model:GetDescendants()) do
        if item:IsA("Motor6D") and item.Part0 and item.Part1 then
            classify(item)
        end
    end

    -- Some simple multipart models have no Motor6Ds. Create shoulder/hip pivots
    -- only when clearly named independent limb MeshParts are available.
    if #joints == 0 and rootPart then
        local aliases = {
            {key = "LeftShoulder", names = {"leftarm", "left_arm", "left upper arm"}, kind = "Shoulder"},
            {key = "RightShoulder", names = {"rightarm", "right_arm", "right upper arm"}, kind = "Shoulder"},
            {key = "LeftHip", names = {"leftleg", "left_leg", "left upper leg"}, kind = "Hip"},
            {key = "RightHip", names = {"rightleg", "right_leg", "right upper leg"}, kind = "Hip"}
        }

        local parts = {}
        for _, item in ipairs(model:GetDescendants()) do
            if item:IsA("BasePart") then
                table.insert(parts, item)
            end
        end

        for _, alias in ipairs(aliases) do
            local target
            for _, part in ipairs(parts) do
                local lowerName = string.lower(part.Name)
                for _, name in ipairs(alias.names) do
                    if lowerName == name then
                        target = part
                        break
                    end
                end
                if target then break end
            end

            if target and target ~= rootPart then
                local pivotWorld = target.CFrame * CFrame.new(0, target.Size.Y * 0.45, 0)
                local motor = Instance.new("Motor6D")
                motor.Name = alias.key
                motor.Part0 = rootPart
                motor.Part1 = target
                motor.C0 = rootPart.CFrame:ToObjectSpace(pivotWorld)
                motor.C1 = target.CFrame:ToObjectSpace(pivotWorld)
                motor.Parent = rootPart

                table.insert(joints, {
                    motor = motor,
                    key = alias.key,
                    baseC0 = motor.C0,
                    baseC1 = motor.C1
                })
            end
        end
    end

    return joints
end

local function addBat(model, rootPart, characterBox, scale)
    local batModel = Instance.new("Model")
    batModel.Name = "TungTung_LocalBat"
    batModel.Parent = model

    local handle = Instance.new("Part")
    handle.Name = "BatHandle"
    handle.Shape = Enum.PartType.Cylinder
    handle.Size = Vector3.new(0.14, 0.14, 1.65) * scale
    handle.Material = Enum.Material.Wood
    handle.Color = Color3.fromRGB(93, 52, 29)
    handle.Anchored = false
    handle.CanCollide = false
    handle.CanTouch = false
    handle.CanQuery = false
    handle.Massless = true
    handle.CFrame = characterBox * CFrame.new(0.9 * scale, 0.1 * scale, -0.45 * scale)
        * CFrame.Angles(math.rad(18), 0, math.rad(68))
    handle.Parent = batModel

    local head = Instance.new("Part")
    head.Name = "BatBarrel"
    head.Shape = Enum.PartType.Cylinder
    head.Size = Vector3.new(0.34, 0.34, 0.62) * scale
    head.Material = Enum.Material.Wood
    head.Color = Color3.fromRGB(153, 94, 53)
    head.Anchored = false
    head.CanCollide = false
    head.CanTouch = false
    head.CanQuery = false
    head.Massless = true
    head.CFrame = handle.CFrame * CFrame.new(0, 0, -0.85 * scale)
    head.Parent = batModel

    for _, part in ipairs({handle, head}) do
        local weld = Instance.new("WeldConstraint")
        weld.Part0 = rootPart
        weld.Part1 = part
        weld.Parent = part
    end
end

local function startAnimation(joints, humanoid)
    local walkSpeed = 8
    animationConnection = RunService.RenderStepped:Connect(function()
        if not running or not activeModel or not humanoid.Parent then
            return
        end

        local moving = humanoid.MoveDirection.Magnitude > 0.05
        local state = humanoid:GetState()
        local airborne = state == Enum.HumanoidStateType.Jumping
            or state == Enum.HumanoidStateType.Freefall

        local phase = os.clock() * walkSpeed
        local swing = moving and math.sin(phase) * 0.62 or math.sin(os.clock() * 1.6) * 0.035
        local jumpPose = airborne and 0.48 or 0

        for _, entry in ipairs(joints) do
            local angle = 0
            if entry.key == "LeftShoulder" then
                angle = -swing - jumpPose
            elseif entry.key == "RightShoulder" then
                angle = swing - jumpPose
            elseif entry.key == "LeftHip" then
                angle = swing * 0.90 + (airborne and -0.30 or 0)
            elseif entry.key == "RightHip" then
                angle = -swing * 0.90 + (airborne and -0.30 or 0)
            end

            if entry.motor and entry.motor.Parent then
                entry.motor.C0 = entry.baseC0 * CFrame.Angles(angle, 0, 0)
                entry.motor.C1 = entry.baseC1
            end
        end
    end)
end

local function build(character)
    if not running or not character or not character.Parent then
        return
    end

    cleanup()

    local humanoid = character:FindFirstChildOfClass("Humanoid")
        or character:WaitForChild("Humanoid", 8)
    local playerRoot = character:FindFirstChild("HumanoidRootPart")
    if not humanoid or not playerRoot or character ~= LocalPlayer.Character then
        return
    end

    local loadedRoot = fetchModel()
    local model = Instance.new("Model")
    model.Name = "TungTungSahur_AnimatedOverlay"
    loadedRoot.Parent = model
    removeExecutableContent(model)

    if loadedRoot:IsA("BasePart") and not loadedRoot:IsA("Model") then
        model.PrimaryPart = loadedRoot
    end

    local baseParts = {}
    for _, item in ipairs(model:GetDescendants()) do
        if item:IsA("BasePart") then
            table.insert(baseParts, item)
        end
    end
    if #baseParts == 0 then
        model:Destroy()
        error("The multipart asset loaded but contains no BaseParts.")
    end

    local rigRoot = findRigRoot(model)
    if not rigRoot then
        -- Choose the largest central piece as a conservative root fallback.
        table.sort(baseParts, function(a, b)
            return a.Size.X * a.Size.Y * a.Size.Z > b.Size.X * b.Size.Y * b.Size.Z
        end)
        rigRoot = baseParts[1]
    end

    local joints = findAnimationJoints(model, rigRoot)
    if #joints == 0 then
        model:Destroy()
        error("The multipart asset has no recognizable shoulder/hip joints or named limb parts. It cannot be animated safely.")
    end

    -- Remove any built-in Humanoid/Animator so no bundled animation controller
    -- can fight the local walk-cycle below.
    for _, item in ipairs(model:GetDescendants()) do
        if item:IsA("Humanoid") or item:IsA("AnimationController") then
            item:Destroy()
        elseif item:IsA("Animator") then
            item:Destroy()
        end
    end

    local avatarBox, avatarSize = character:GetBoundingBox()
    local _, sourceSize = model:GetBoundingBox()
    if sourceSize.Y <= 0 then
        model:Destroy()
        error("The Tung Tung model has invalid dimensions.")
    end

    local desiredHeight = math.clamp(avatarSize.Y * 1.04, 4.3, 6.4)
    local scale = desiredHeight / sourceSize.Y

    local scaled = pcall(function()
        model:ScaleTo(scale)
    end)
    if not scaled then
        model:Destroy()
        error("This model could not be scaled by Roblox. Try a compatible executor/model asset.")
    end

    -- Model:ScaleTo also scales Motor6D offsets; store the scaled neutral pose.
    for _, entry in ipairs(joints) do
        if entry.motor and entry.motor.Parent then
            entry.baseC0 = entry.motor.C0
            entry.baseC1 = entry.motor.C1
        end
    end

    local modelPivot = model:GetPivot()
    local modelBox = model:GetBoundingBox()
    local pivotToBox = modelPivot:ToObjectSpace(modelBox)
    model:PivotTo(avatarBox * pivotToBox:Inverse())

    -- All visual parts are local, non-colliding and massless.
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            part.Anchored = false
            part.CanCollide = false
            part.CanTouch = false
            part.CanQuery = false
            part.Massless = true
        end
    end

    local rootWeld = Instance.new("WeldConstraint")
    rootWeld.Name = "TungTung_AttachToAvatar"
    rootWeld.Part0 = playerRoot
    rootWeld.Part1 = rigRoot
    rootWeld.Parent = rigRoot

    model.Parent = Workspace
    activeModel = model
    activeCharacter = character
    avatarRoot = playerRoot
    modelRootWeld = rootWeld

    if ADD_BAT then
        addBat(model, playerRoot, avatarBox, scale)
    end

    hideAvatar(character)
    startAnimation(joints, humanoid)

    print("Tung Tung Sahur animated overlay loaded. Animated joints: " .. tostring(#joints))
end

local function stop()
    if not running then
        return
    end

    running = false
    disconnect(characterAddedConnection)
    disconnect(characterRemovingConnection)
    characterAddedConnection = nil
    characterRemovingConnection = nil
    cleanup()
    ENV.TungTungSahur_Stop = nil
    print("Tung Tung Sahur overlay removed.")
end

ENV.TungTungSahur_Stop = stop

characterAddedConnection = LocalPlayer.CharacterAdded:Connect(function(character)
    task.wait(1)
    if running then
        local ok, err = pcall(build, character)
        if not ok then
            warn("Tung Tung Sahur: " .. tostring(err))
        end
    end
end)

characterRemovingConnection = LocalPlayer.CharacterRemoving:Connect(function(character)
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

print("Tung Tung Sahur animated loader started. Run TungTungSahur_Stop() to remove it.")
