-- Lethal Ape Experience (117713779364528) - Snowy UI, v5.0
if game.PlaceId ~= 117713779364528 then
    error("This script is for Lethal Ape Experience only")
end

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local PathfindingService = game:GetService("PathfindingService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = workspace
local LocalPlayer = Players.LocalPlayer

local env = getgenv()
if type(env.SnowyStudiosUnload) == "function" then
    pcall(env.SnowyStudiosUnload)
end

local window
local alive = true
local original = {}
local espObjects = {}
local espFlags = { monsters = false, coins = false, players = false }
local escapeOn, bypassOn = false, false
local nightLight

local COINS = { "coin" }
local CAMERAS = { "camera" }
local TWEEN_SECONDS = 0.4
local TWEEN_ARRIVE = 6
local GLIDE_STEP = 4
local GLIDE_SECONDS = 0.16
local GLIDE_HOPS = 60
local HOP_SECONDS = 6
local ESCAPE_RANGE = 45
local ESCAPE_STEP = 12
local ESCAPE_PAUSE = 0.5

local function rootPart()
    local char = LocalPlayer.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function remember(key, value)
    if original[key] == nil then original[key] = value end
end

local function matches(text, words)

    local lower = string.lower(tostring(text or ""))
    for _, word in ipairs(words) do
        if string.find(lower, "%f[%a]" .. word) then return true end
    end
    return false
end

local function scan(root, accept, limit)
    local found, count = {}, 0
    if not root then return found end
    for _, object in ipairs(root:GetDescendants()) do
        if accept(object) then
            count = count + 1
            found[count] = object
            if limit and count >= limit then break end
        end
    end
    return found
end

local function pointOf(object)
    if object:IsA("BasePart") then return object end
    return object.PrimaryPart or object:FindFirstChild("HumanoidRootPart")
end

local function nearest(objects, position)
    local best, bestDistance
    for _, object in ipairs(objects) do
        local part = pointOf(object)
        if part then
            local distance = (part.Position - position).Magnitude
            if not bestDistance or distance < bestDistance then
                best, bestDistance = object, distance
            end
        end
    end
    return best, bestDistance
end

local function isPlayerCharacter(model)
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character == model then return true end
    end
    return false
end

local function monsterModels(limit)
    local found, seen = {}, {}
    for _, part in ipairs(CollectionService:GetTagged("dangersource")) do
        local model = part:FindFirstAncestorOfClass("Model")
        if model and not seen[model] and model:IsDescendantOf(workspace) and not isPlayerCharacter(model) then
            seen[model] = true
            found[#found + 1] = model
            if limit and #found >= limit then break end
        end
    end
    return found
end
local function coinPrompts(limit)

    return scan(workspace, function(object)
        if not object:IsA("ProximityPrompt") then return false end
        local text = (object.ObjectText or "") .. " " .. (object.ActionText or "")
        return matches(text, COINS) and not matches(text, { "buy", "spend" })
    end, limit)
end

local function fullbright(on)
    if on then
        remember("Brightness", Lighting.Brightness)
        remember("ClockTime", Lighting.ClockTime)
        remember("Ambient", Lighting.Ambient)
        remember("OutdoorAmbient", Lighting.OutdoorAmbient)
        remember("FogEnd", Lighting.FogEnd)
        remember("GlobalShadows", Lighting.GlobalShadows)
        Lighting.Brightness = 3
        Lighting.ClockTime = 14
        Lighting.Ambient = Color3.fromRGB(178, 178, 178)
        Lighting.OutdoorAmbient = Color3.fromRGB(178, 178, 178)
        Lighting.FogEnd = 100000
        Lighting.GlobalShadows = false
    else
        Lighting.Brightness = original.Brightness or Lighting.Brightness
        Lighting.ClockTime = original.ClockTime or Lighting.ClockTime
        Lighting.Ambient = original.Ambient or Lighting.Ambient
        Lighting.OutdoorAmbient = original.OutdoorAmbient or Lighting.OutdoorAmbient
        Lighting.FogEnd = original.FogEnd or Lighting.FogEnd
        if original.GlobalShadows ~= nil then Lighting.GlobalShadows = original.GlobalShadows end
    end
end

local function clearEsp()
    for _, object in pairs(espObjects) do
        pcall(function() object:Destroy() end)
    end
    espObjects = {}
end

local function highlight(adornee, fill, label)
    local ok, node = pcall(function()
        local item = Instance.new("Highlight")
        item.Name = "SB_ESP"
        item.FillColor = fill
        item.OutlineColor = Color3.fromRGB(255, 255, 255)
        item.FillTransparency = 0.55
        item.Adornee = adornee
        item.Parent = adornee
        return item
    end)
    if ok and node then espObjects[#espObjects + 1] = node end
    if not label then return end
    pcall(function()
        local tag = Instance.new("BillboardGui")
        tag.Name = "SB_ESP_Coin"
        tag.Adornee = adornee
        tag.Size = UDim2.fromOffset(130, 26)
        tag.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
        tag.AlwaysOnTop = true
        tag.MaxDistance = 3000
        local text = Instance.new("TextLabel")
        text.BackgroundTransparency = 1
        text.Size = UDim2.fromScale(1, 1)
        text.Font = Enum.Font.GothamBold
        text.TextScaled = true
        text.TextColor3 = fill
        text.TextStrokeTransparency = 0.15
        text.Text = label
        text.Parent = tag
        tag.Parent = adornee
        espObjects[#espObjects + 1] = tag
    end)
end

local function coinValue(prompt)
    local text = (prompt.ObjectText or "") .. " " .. (prompt.ActionText or "")
    return tonumber(string.match(text, "%+(%d+)"))
end

local ESP_FILL = {
    monsters = Color3.fromRGB(80, 255, 120),
    coins = Color3.fromRGB(255, 200, 60),
    players = Color3.fromRGB(255, 80, 80),
}

local COIN_FILL = {
    copper = Color3.fromRGB(205, 125, 70),
    silver = Color3.fromRGB(205, 210, 225),
    gold = Color3.fromRGB(255, 200, 60),
    emerald = Color3.fromRGB(60, 220, 120),
    ruby = Color3.fromRGB(235, 70, 90),
    diamond = Color3.fromRGB(130, 220, 255),
    crystal = Color3.fromRGB(190, 130, 255),
}

local function applyEsp()
    clearEsp()
    local counts = { monsters = 0, coins = 0, players = 0 }
    if espFlags.monsters then
        for _, model in ipairs(monsterModels(100000)) do
            highlight(model, ESP_FILL.monsters)
            counts.monsters = counts.monsters + 1
        end
    end
    if espFlags.coins then
        for _, prompt in ipairs(coinPrompts(2000)) do
            local adornee = prompt.Parent
            if adornee then
                local value = coinValue(prompt)
                local fill = COIN_FILL[string.lower(adornee.Name)] or ESP_FILL.coins
                highlight(adornee, fill,
                    value and (adornee.Name .. " +" .. value) or adornee.Name)
                counts.coins = counts.coins + 1
            end
        end
    end
    if espFlags.players then
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer and player.Character then
                highlight(player.Character, ESP_FILL.players)
                counts.players = counts.players + 1
            end
        end
    end
    return counts
end

local function espSummary(counts)
    return string.format("monsters %d, coins %d, players %d",
        counts.monsters, counts.coins, counts.players)
end

local function goTo(target, label)
    local part = pointOf(target)
    local root = rootPart()
    local character = root and root.Parent
    if not part or not root or not character then return false, "no living character" end
    local startDistance = (part.Position - root.Position).Magnitude
    if startDistance <= TWEEN_ARRIVE then return true, "already at " .. label end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local goal = part.Position + Vector3.new(0, 4, 0)
    local saved = {}
    for _, piece in ipairs(character:GetDescendants()) do
        if piece:IsA("BasePart") then
            saved[piece] = piece.CanCollide
            piece.CanCollide = false
        end
    end
    local wasAnchored = root.Anchored
    root.Anchored = true
    if humanoid then
        pcall(function() humanoid:SetStateEnabled(Enum.HumanoidStateType.Freefall, false) end)
    end
    local closest = startDistance
    local ok, failure = pcall(function()
        for _ = 1, GLIDE_HOPS do
            local live = rootPart()
            local body = live and live.Parent
            if not live or not body then break end
            local delta = goal - live.Position
            closest = math.min(closest, delta.Magnitude)
            if delta.Magnitude <= GLIDE_STEP then break end
            local value = Instance.new("CFrameValue")
            value.Value = body:GetPivot()
            local link = value:GetPropertyChangedSignal("Value"):Connect(function()
                pcall(function() body:PivotTo(value.Value) end)
            end)
            local tween = TweenService:Create(value, TweenInfo.new(GLIDE_SECONDS),
                { Value = body:GetPivot() + delta.Unit * GLIDE_STEP })
            tween:Play()
            tween.Completed:Wait()
            link:Disconnect()
            value:Destroy()
        end
    end)
    for piece, collide in pairs(saved) do
        pcall(function() piece.CanCollide = collide end)
    end
    root.Anchored = wasAnchored
    if humanoid then
        pcall(function() humanoid:SetStateEnabled(Enum.HumanoidStateType.Freefall, true) end)
        pcall(function() humanoid:ChangeState(Enum.HumanoidStateType.GettingUp) end)
    end
    task.wait(0.35)

    local fresh = LocalPlayer.Character
    if fresh then
        for _, piece in ipairs(fresh:GetDescendants()) do
            if piece:IsA("BasePart") and saved[piece] == nil then
                pcall(function() piece.CanCollide = true end)
            end
        end
    end
    if not ok then return false, "the glide failed on " .. label .. ": " .. tostring(failure) end
    local after = rootPart()
    local back = after and (part.Position - after.Position).Magnitude or startDistance
    local covered = math.max(0, math.floor(startDistance - closest))
    if closest <= TWEEN_ARRIVE then
        return true, string.format("glided to %s (%d studs); %s", label, covered,
            back > TWEEN_ARRIVE
                and string.format("the server pulled the body back to %d studs", math.floor(back))
                or "it stayed there")
    end
    return false, string.format("glided %d of %d studs toward %s, the server pulled it back to %d studs",
        covered, math.floor(startDistance), label, math.floor(back))
end

local SHOP_KEYS = { ["Energy Drink"] = "EnergyDrink", ["Noise Maker"] = "NoiseMaker" }

local function shopRemote()
    local storage = game:GetService("ReplicatedStorage")
    local remote = storage and storage:FindFirstChild("shoppurchase")
    if remote and (remote:IsA("RemoteFunction") or remote:IsA("RemoteEvent")) then return remote end
    return nil
end

local function coinsNow()
    local stats = LocalPlayer:FindFirstChild("leaderstats")
    local counter = stats and stats:FindFirstChild("Coins")
    return counter and counter.Value or nil
end

local function gameButton(words)
    return scan(workspace, function(object)
        local parent = object.Parent
        return object:IsA("ClickDetector") and parent ~= nil and matches(parent.Name, words)
    end, 1)[1]
end

local function pressGameButton(words, label)
    local detector = gameButton(words)
    if not detector then return false, "No " .. label .. " button in this server" end
    if type(fireclickdetector) ~= "function" then
        return false, "This executor cannot press the game's buttons"
    end
    local before = rootPart()
    local start = before and before.Position
    local ok, failure = pcall(function() fireclickdetector(detector) end)
    if not ok then return false, "the " .. label .. " button failed: " .. tostring(failure) end
    task.wait(2)
    local after = rootPart()
    local moved = (start and after) and (after.Position - start).Magnitude or 0
    if moved < 5 then
        return false, label .. " pressed, the body did not move (" .. math.floor(moved) .. " studs)"
    end
    return true, string.format("%s pressed: the body moved %d studs to %d, %d, %d", label,
        math.floor(moved), after.Position.X, after.Position.Y, after.Position.Z)
end

local Farm = (function()

local PhysicsService = game:GetService("PhysicsService")

local farmOpts = { farm = false, speed = 150, sellAt = 5, minValue = 1, ignoreMonsters = false, skipUpper = false, moveMode = "Instant" }
local FarmInfo = { State = "Idle", Zone = "lower", Collected = 0, Sold = 0, LastFail = nil, StuckAt = nil }
local Nav = { Token = 0, Monsters = {}, Doors = {}, Machines = {} }
local farmReport = function(text) end
local function setReport(fn) farmReport = fn end
local function reportNow(text) farmReport(text) end
local lastSaid = ""
local function farmSay(text)
    if text ~= lastSaid then
        lastSaid = text
        farmReport(text)
    end
end
local farmConnections = {}

local Route = nil
task.spawn(function()
    pcall(function()
        Route = require(ReplicatedStorage:WaitForChild("Train", 10):WaitForChild("Route", 10))
    end)
end)

local ScrapTypes = {}
do
    local folder = ReplicatedStorage:FindFirstChild("Scraps")
    if folder then
        for _, child in ipairs(folder:GetChildren()) do
            table.insert(ScrapTypes, child.Name)
        end
    end
    if #ScrapTypes == 0 then
        ScrapTypes = { "Copper", "Silver", "Gold", "Crystal", "Emerald", "Ruby", "Diamond" }
    end
end
local ScrapSet = {}
for _, name in ipairs(ScrapTypes) do
    ScrapSet[name] = true
end

local function localHumanoid()
    local character = LocalPlayer.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if humanoid and humanoid.Health > 0 then
        return humanoid, character:FindFirstChild("HumanoidRootPart"), character
    end
    return nil, nil, nil
end

local function scrapsFolder()
    return Workspace:FindFirstChild("Scraps")
end

local function scrapValue(scrap)
    local prompt = scrap:FindFirstChildOfClass("ProximityPrompt")
    local value = prompt and tonumber(string.match(prompt.ObjectText, "%d+"))
    return value or 1
end

local function heldScraps()
    local total = 0
    local containers = { LocalPlayer:FindFirstChildOfClass("Backpack"), LocalPlayer.Character }
    for _, container in ipairs(containers) do
        if container then
            for _, tool in ipairs(container:GetChildren()) do
                if tool:IsA("Tool") then
                    local base = string.match(tool.Name, "^(%a+)")
                    if base and ScrapSet[base] then
                        local stack = tool:GetAttribute("ItemStackCount")
                        local count = tonumber(string.match(tool.Name, "x(%d+)$"))
                            or (typeof(stack) == "number" and stack > 0 and math.floor(stack)) or 1
                        total = total + count
                    end
                end
            end
        end
    end
    return total
end

local function coins()
    local stats = LocalPlayer:FindFirstChild("leaderstats")
    local value = stats and stats:FindFirstChild("Coins")
    return value and value.Value or 0
end

local ZoneFolder = nil
local ModRecords = {}

local function modifierFor(part)
    local modifier = part:FindFirstChildOfClass("PathfindingModifier")
    if modifier then
        table.insert(ModRecords, { Modifier = modifier, PassThrough = modifier.PassThrough, Label = modifier.Label })
        return modifier
    end
    modifier = Instance.new("PathfindingModifier")
    modifier.Parent = part
    table.insert(ModRecords, { Modifier = modifier, Created = true })
    return modifier
end

local HazardNames = { drownpart = true, Waterblocker = true, AHHHHHITBURNS = true }

local function prepareNav()
    local groupCache = {}
    local function passable(group)
        if groupCache[group] == nil then
            local okGroup, collides = pcall(PhysicsService.CollisionGroupsAreCollidable, PhysicsService, group, "Players")
            groupCache[group] = okGroup and not collides
        end
        return groupCache[group]
    end
    for _, part in ipairs(Workspace:GetDescendants()) do
        if part:IsA("BasePart") then
            if HazardNames[part.Name] and part.Parent == Workspace then
                local modifier = modifierFor(part)
                modifier.PassThrough = false
                modifier.Label = "FlowHazard"
            elseif part.CanCollide and part.CollisionGroup ~= "Default" and passable(part.CollisionGroup)
                and not (part:FindFirstAncestorOfClass("Model") and part:FindFirstAncestorOfClass("Model"):FindFirstChildOfClass("Humanoid")) then
                local modifier = modifierFor(part)
                modifier.PassThrough = true
            end
        end
    end
    local triggers = Workspace:FindFirstChild("Door Triggers")
    local buttons = Workspace:FindFirstChild("Door Buttons")
    if triggers and buttons then
        for _, trigger in ipairs(triggers:GetChildren()) do
            local value = trigger:FindFirstChild("Value")
            local door = value and value.Value
            if door and door:IsA("BasePart") then
                local best, bestDistance = nil, math.huge
                for _, button in ipairs(buttons:GetChildren()) do
                    local part = button:FindFirstChildWhichIsA("BasePart", true)
                    local detector = button:FindFirstChildWhichIsA("ClickDetector", true)
                    if part and detector then
                        local distance = (part.Position - door.Position).Magnitude
                        if distance < bestDistance then
                            best, bestDistance = detector, distance
                        end
                    end
                end
                table.insert(Nav.Doors, { Part = door, Top = door.Position.Y, Button = best, Clicked = 0 })
            end
        end
    end
    local map = Workspace:FindFirstChild("Map")
    if map then
        for _, part in ipairs(map:GetDescendants()) do
            if part.Name == "ScrapMachine" and part:IsA("BasePart") then
                local prompt = part:FindFirstChildWhichIsA("ProximityPrompt", true)
                if prompt then
                    table.insert(Nav.Machines, { Part = part, Prompt = prompt })
                end
            end
        end
    end
end

local navPrepared = false
local function ensureNavPrepared()
    if navPrepared then return end
    navPrepared = true
    ZoneFolder = Instance.new("Folder")
    ZoneFolder.Name = tostring(math.random(1000000, 9999999))
    ZoneFolder.Parent = Workspace
    local prepared, failure = pcall(prepareNav)
    if not prepared then farmSay("navigation set-up stopped early: " .. tostring(failure)) end
end

local function isMonsterModel(model)
    if not model:IsA("Model") or model == LocalPlayer.Character then
        return false
    end
    if model:GetAttribute("MonsterRoomRig") or Players:GetPlayerFromCharacter(model) then
        return false
    end
    local root = model:FindFirstChild("HumanoidRootPart")
    return root ~= nil and not root.Anchored and model:FindFirstChildOfClass("Humanoid") ~= nil
end

task.spawn(function()
    while alive do
        pcall(function()
            local list = {}
            for _, model in ipairs(Workspace:GetChildren()) do
                if isMonsterModel(model) then
                    table.insert(list, model.HumanoidRootPart)
                end
            end
            Nav.Monsters = list
        end)
        task.wait(0.25)
    end
end)

local ThreatRadius = { Gooba = 35, Blud = 14, Taller = 14 }

local function threatAt(position, scale)
    for _, root in ipairs(Nav.Monsters) do
        if root.Parent then
            local radius = (ThreatRadius[root.Parent.Name] or 16) * (scale or 1)
            if (root.Position - position).Magnitude < radius then
                return root.Parent.Name
            end
        end
    end
    return nil
end

local function nearestMonster(position)
    local bestName, bestDistance = nil, math.huge
    for _, root in ipairs(Nav.Monsters) do
        if root.Parent then
            local distance = (root.Position - position).Magnitude
            if distance < bestDistance then
                bestName, bestDistance = root.Parent.Name, distance
            end
        end
    end
    return bestName, bestDistance
end

local function rayParams()
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local excluded = {}
    if ZoneFolder then table.insert(excluded, ZoneFolder) end
    if LocalPlayer.Character then
        table.insert(excluded, LocalPlayer.Character)
    end
    local train = Workspace:FindFirstChild("MetroTrain")
    if train then
        table.insert(excluded, train)
    end
    params.FilterDescendantsInstances = excluded
    return params
end

local function groundBelow(position)
    local hit = Workspace:Raycast(position + Vector3.new(0, 2, 0), Vector3.new(0, -24, 0), rayParams())
    return hit and hit.Position + Vector3.new(0, 2, 0) or position
end

local ZoneStamp = 0
local function refreshZones()
    if os.clock() - ZoneStamp < 0.3 then
        return
    end
    ZoneStamp = os.clock()
    if not ZoneFolder then return end
    ZoneFolder:ClearAllChildren()
    if farmOpts.ignoreMonsters then
        return
    end
    for _, root in ipairs(Nav.Monsters) do
        if root.Parent then
            local part = Instance.new("Part")
            part.Anchored = true
            part.CanCollide = false
            part.CanQuery = false
            part.CanTouch = false
            part.Transparency = 1
            part.Size = Vector3.new(56, 24, 56)
            part.CFrame = CFrame.new(root.Position)
            local modifier = Instance.new("PathfindingModifier")
            modifier.Label = "FlowMonster"
            modifier.Parent = part
            part.Parent = ZoneFolder
        end
    end
end

local function computePath(from, goal)
    refreshZones()
    local path = PathfindingService:CreatePath({
        AgentRadius = 1.5,
        AgentHeight = 5,
        AgentCanJump = true,
        AgentCanClimb = true,
        Costs = { FlowHazard = math.huge, FlowMonster = 400 },
    })
    local computed = pcall(function()
        path:ComputeAsync(from, goal)
    end)
    if computed and path.Status == Enum.PathStatus.Success then
        return path:GetWaypoints()
    end
    return nil
end

local function computeFrom(position, goal)
    local start = groundBelow(position)
    local waypoints = computePath(start, goal)
    if waypoints then
        return waypoints, nil
    end
    local params = rayParams()
    for _, radius in ipairs({ 4, 8, 14 }) do
        for angle = 0, 315, 45 do
            local offset = CFrame.Angles(0, math.rad(angle), 0):VectorToWorldSpace(Vector3.new(radius, 0, 0))
            if not Workspace:Raycast(position, offset, params) then
                local candidate = groundBelow(position + offset)
                waypoints = computePath(candidate, goal)
                if waypoints then
                    return waypoints, candidate + Vector3.new(0, 1, 0)
                end
            end
        end
    end
    return nil, nil
end

local function cancelNav()
    Nav.Token = Nav.Token + 1
end

local function glideTo(goal, speed, token, avoid)
    local _, root = localHumanoid()
    if not root then
        return false, "dead"
    end
    local best, since = (goal - root.Position).Magnitude, os.clock()
    while (goal - root.Position).Magnitude > 0.5 do
        local dt = RunService.Heartbeat:Wait()
        if not alive or token ~= Nav.Token then
            return false, "cancel"
        end
        local humanoid
        humanoid, root = localHumanoid()
        if not root then
            return false, "dead"
        end
        local remaining = (goal - root.Position).Magnitude
        if remaining < best - 0.5 then
            best, since = remaining, os.clock()
        elseif os.clock() - since > 0.5 then
            FarmInfo.StuckAt = { From = root.Position, Goal = goal }
            return false, "stuck"
        end
        if avoid then
            local threat = threatAt(root.Position)
            if threat then
                return false, "threat"
            end
        end
        local direction = goal - root.Position
        local flat = Vector3.new(direction.X, 0, direction.Z)
        local mode = farmOpts.moveMode
        if mode == "Instant" then
            root.CFrame = flat.Magnitude > 0.01 and CFrame.lookAt(goal, goal + flat) or CFrame.new(goal)
            root.AssemblyLinearVelocity = Vector3.zero
        elseif mode == "Velocity" then
            root.AssemblyLinearVelocity = direction.Unit * math.min(speed, direction.Magnitude / math.max(dt, 1 / 60))
            if flat.Magnitude > 0.01 then
                root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
            end
        else
            local step = math.min(direction.Magnitude, speed * dt)
            local nextPosition = root.Position + direction.Unit * step
            root.CFrame = flat.Magnitude > 0.01 and CFrame.lookAt(nextPosition, nextPosition + flat) or CFrame.new(nextPosition)
            root.AssemblyLinearVelocity = Vector3.zero
        end
    end
    if farmOpts.moveMode == "Velocity" then
        local _, live = localHumanoid()
        if live then live.AssemblyLinearVelocity = Vector3.zero end
    end
    return true
end

local function openDoors(waitForOpen)
    local pending = {}
    for _, door in ipairs(Nav.Doors) do
        if door.Part.Parent and door.Button and door.Part.Position.Y > door.Top - 5 and os.clock() - door.Clicked > 4 then
            door.Clicked = os.clock()
            pcall(fireclickdetector, door.Button)
            table.insert(pending, door)
        end
    end
    if waitForOpen and #pending > 0 then
        local started = os.clock()
        repeat
            task.wait(0.2)
            local open = true
            for _, door in ipairs(pending) do
                if door.Part.Position.Y > door.Top - 6 then
                    open = false
                end
            end
        until open or os.clock() - started > 5
    end
    return #pending
end

local function flee(token)
    local _, root = localHumanoid()
    if not root then
        return
    end
    local away = Vector3.zero
    for _, monster in ipairs(Nav.Monsters) do
        if monster.Parent then
            local offset = root.Position - monster.Position
            if offset.Magnitude < 60 then
                away = away + offset.Unit / math.max(offset.Magnitude, 1)
            end
        end
    end
    away = Vector3.new(away.X, 0, away.Z)
    if away.Magnitude < 1e-3 then
        return
    end
    away = away.Unit
    local params = rayParams()
    local best = nil
    for angle = 0, 330, 30 do
        local direction = CFrame.Angles(0, math.rad(angle), 0):VectorToWorldSpace(away)
        local hit = Workspace:Raycast(root.Position, direction * 60, params)
        local reach = hit and math.max(hit.Distance - 3, 0) or 60
        local score = reach * (1 + direction:Dot(away))
        if not best or score > best.Score then
            best = { Score = score, Position = root.Position + direction * reach }
        end
    end
    if best then
        glideTo(best.Position, 200, token, false)
    end
end

local function travelPath(waypoints, speed, token, avoid)
    for index = 2, #waypoints do
        local goal = waypoints[index].Position + Vector3.new(0, 3, 0)
        if avoid and threatAt(goal) then
            return false, "threat"
        end
        local moved, reason = glideTo(goal, speed, token, avoid)
        if not moved then
            return false, reason
        end
    end
    return true
end

local function travel(goal, token, attempts)
    local speed = farmOpts.speed or 150
    local avoid = not farmOpts.ignoreMonsters
    for _ = 1, attempts or 12 do
        if token ~= Nav.Token or not alive then
            return false, "cancel"
        end
        local _, root = localHumanoid()
        if not root then
            return false, "dead"
        end
        local waypoints, entry = computeFrom(root.Position, goal)
        if not waypoints then
            if openDoors(true) == 0 then
                return false, "nopath"
            end
            waypoints, entry = computeFrom(root.Position, goal)
            if not waypoints then
                return false, "nopath"
            end
        end
        if entry then
            glideTo(entry, speed, token, false)
        end
        local arrived, reason = travelPath(waypoints, speed, token, avoid)
        if arrived then
            return true
        end
        FarmInfo.LastFail = reason
        if reason == "dead" or reason == "cancel" then
            return false, reason
        end
        if reason == "threat" then
            flee(token)
            if (attempts or 12) <= 3 then
                return false, "threat"
            end
            task.wait(0.1)
        else
            task.wait(0.05)
        end
    end
    return false, "blocked"
end

local Station1 = Vector3.new(-231, 143.3, 91)
local Station2 = Vector3.new(-215, 206, 601)

local function rideTunnel(up, token)
    if not Route then
        return false
    end
    local from, to, step = Route.Stops.S1, Route.Stops.S2, 6
    if not up then
        from, to, step = to, from, -6
    end
    if not glideTo(Route.position(from) + Vector3.new(0, 4, 0), 150, token, false) then
        return false
    end
    for distance = from, to, step do
        if not glideTo(Route.position(distance) + Vector3.new(0, 4, 0), 300, token, false) then
            return false
        end
    end
    if not glideTo(Route.position(to) + Vector3.new(0, 4, 0), 300, token, false) then
        return false
    end
    if not glideTo(up and Station2 or Station1, 150, token, false) then
        return false
    end
    FarmInfo.Zone = up and "upper" or "lower"
    return true
end

local function switchZone(up, token)
    FarmInfo.State = up and "Going upstairs" or "Going downstairs"
    farmSay(FarmInfo.State)
    local moved = travel(up and Station1 or Station2, token)
    if not moved then
        return false
    end
    return rideTunnel(up, token)
end

local function quickPlayButton()
    local buttons = Workspace:FindFirstChild("TPButtons")
    local button = buttons and buttons:FindFirstChild("QuickPlay")
    if not button then
        return nil, nil
    end
    local part = button:IsA("BasePart") and button or button:FindFirstChildWhichIsA("BasePart", true)
    return button:FindFirstChildWhichIsA("ClickDetector", true), part
end

local LobbyCenter = Vector3.new(-345, 82, 260)
local function inLobby()
    local _, root = localHumanoid()
    if not root or root.Position.Y > 87 then
        return false
    end
    local _, part = quickPlayButton()
    local center = part and Vector3.new(part.Position.X, 82, part.Position.Z) or LobbyCenter
    return (Vector3.new(root.Position.X, 82, root.Position.Z) - center).Magnitude < 110
end

local function leaveLobby()
    if not inLobby() then
        return true
    end
    local detector = quickPlayButton()
    if not detector then
        return false
    end
    FarmInfo.State = "Leaving lobby"
    farmSay("In the waiting room: pressing QuickPlay")
    pcall(fireclickdetector, detector)
    local started = os.clock()
    while inLobby() and os.clock() - started < 4 do
        task.wait(0.1)
    end
    task.wait(0.3)
    FarmInfo.Zone = "lower"
    return not inLobby()
end

table.insert(farmConnections, LocalPlayer.CharacterAdded:Connect(function()
    FarmInfo.Zone = "lower"
end))

local Blacklist = setmetatable({}, { __mode = "k" })
local UpperRegions = { ["main-floor3-floor4"] = true }
local LowerRegions = { ["main-floor1"] = true, backrooms = true, forest = true }

local function scrapZone(scrap)
    local region = scrap:GetAttribute("ScrapRegion")
    if UpperRegions[region] then
        return "upper"
    elseif LowerRegions[region] then
        return "lower"
    end
    return "any"
end

local function pickScrap(position, zone)
    local folder = scrapsFolder()
    if not folder then
        return nil
    end
    local avoid = not farmOpts.ignoreMonsters
    local candidates = {}
    local now = os.clock()
    for _, scrap in ipairs(folder:GetChildren()) do
        if scrap:IsA("BasePart") and (Blacklist[scrap] or 0) < now then
            local zoneOf = scrapZone(scrap)
            if (zoneOf == "any" or zoneOf == zone) and scrap:FindFirstChildOfClass("ProximityPrompt")
                and scrapValue(scrap) >= (farmOpts.minValue or 1) then
                if not avoid or not threatAt(scrap.Position, 2.5) then
                    local distance = (scrap.Position - position).Magnitude
                    table.insert(candidates, { Scrap = scrap, Score = math.sqrt(scrapValue(scrap)) / (distance + 20) })
                end
            end
        end
    end
    table.sort(candidates, function(a, b)
        return a.Score > b.Score
    end)
    for index = 1, math.min(6, #candidates) do
        local scrap = candidates[index].Scrap
        local waypoints = computeFrom(position, scrap.Position)
        if waypoints then
            return scrap
        end
        Blacklist[scrap] = now + 25
    end
    return nil
end

local function collectScrap(scrap, token)
    FarmInfo.State = "Collecting " .. scrap.Name
    farmSay("Collecting " .. scrap.Name .. " (+" .. tostring(scrapValue(scrap)) .. ")")
    local arrived, why = travel(scrap.Position, token, 2)
    if not arrived then
        Blacklist[scrap] = os.clock() + 12
        farmSay("Could not reach " .. scrap.Name .. " (" .. tostring(why) .. ")")
        return false
    end
    task.wait(0.25)
    local prompt = scrap:FindFirstChildOfClass("ProximityPrompt")
    if not prompt or not scrap.Parent then
        return false
    end
    local before = heldScraps()
    pcall(fireproximityprompt, prompt)
    local started = os.clock()
    while scrap.Parent and os.clock() - started < 1.5 do
        task.wait(0.05)
    end
    if scrap.Parent and scrap.Parent == scrapsFolder() then
        Blacklist[scrap] = os.clock() + 20
        farmSay(scrap.Name .. " was not taken (holding " .. tostring(heldScraps()) .. ")")
        return false, heldScraps() <= before
    end
    FarmInfo.Collected = FarmInfo.Collected + 1
    farmSay(string.format("Collected %s, holding %d", scrap.Name, heldScraps()))
    return true
end

local function machineGoal(machine)
    local front = groundBelow(machine.Part.Position + machine.Part.CFrame.LookVector * 4 + Vector3.new(0, 3, 0))
    return front
end

local function sellScraps(token)
    if heldScraps() <= 0 then
        return true
    end
    local _, root = localHumanoid()
    if not root then
        return false
    end
    FarmInfo.State = "Selling"
    farmSay("Selling " .. tostring(heldScraps()) .. " scrap(s)")
    table.sort(Nav.Machines, function(a, b)
        return (a.Part.Position - root.Position).Magnitude < (b.Part.Position - root.Position).Magnitude
    end)
    for _, machine in ipairs(Nav.Machines) do
        if machine.Part.Parent and computeFrom(root.Position, machineGoal(machine)) then
            if travel(machineGoal(machine), token, 8) then
                task.wait(0.25)
                local before = coins()
                pcall(fireproximityprompt, machine.Prompt)
                local started = os.clock()
                while coins() == before and os.clock() - started < 2.5 do
                    task.wait(0.05)
                end
                if coins() > before then
                    FarmInfo.Sold = FarmInfo.Sold + 1
                    farmSay(string.format("Sold: Coins %d -> %d", before, coins()))
                    return true
                end
                farmSay("The machine did not pay (Coins still " .. tostring(coins()) .. ")")
            else
                farmSay("Could not reach the Scrap Machine")
            end
            return false
        end
    end
    if FarmInfo.Zone == "upper" and not farmOpts.skipUpper then
        return switchZone(false, token)
    end
    farmSay("No reachable Scrap Machine")
    return false
end

local FarmFails = 0

local function farmStep(token)
    ensureNavPrepared()
    if not leaveLobby() then
        return
    end
    local _, root = localHumanoid()
    if not root then
        FarmInfo.State = "Respawning"
        task.wait(0.5)
        return
    end
    local held = heldScraps()
    if held >= (farmOpts.sellAt or 5) or FarmFails >= 3 then
        FarmFails = 0
        if not sellScraps(token) then
            task.wait(0.5)
        end
        return
    end
    local scrap = pickScrap(root.Position, FarmInfo.Zone)
    if not scrap then
        if held > 0 then
            sellScraps(token)
            return
        end
        if not farmOpts.skipUpper then
            switchZone(FarmInfo.Zone == "lower", token)
        else
            FarmInfo.State = "Waiting for scraps"
            farmSay("Waiting for scraps")
            task.wait(1)
        end
        return
    end
    local collected, full = collectScrap(scrap, token)
    if collected then
        FarmFails = 0
    elseif full then
        FarmFails = FarmFails + 1
    end
end

local Requests = {}
local hooks = {}

local function request(kind, payload)
    cancelNav()
    table.insert(Requests, { Kind = kind, Payload = payload })
end

local function travelTo(position, token)
    ensureNavPrepared()
    if inLobby() then
        leaveLobby()
    end
    FarmInfo.State = "Travelling"
    local arrived = travel(position, token, 12)
    if not arrived and Route then
        local upperGoal = position.Y > 175
        if upperGoal ~= (FarmInfo.Zone == "upper") and switchZone(upperGoal, token) then
            arrived = travel(position, token, 12)
        end
    end
    return arrived
end

local farmErrors = {}
local function agentStep()
    local token = Nav.Token
    if #Requests > 0 then
        local job = table.remove(Requests, 1)
        token = Nav.Token
        ensureNavPrepared()
        if job.Kind == "sell" then
            leaveLobby()
            local sold = sellScraps(token)
            farmSay(sold and "Sold scraps" or "Nothing sold")
        elseif job.Kind == "zone" then
            leaveLobby()
            local switched = switchZone(job.Payload, token)
            farmSay(switched and "Train tunnel: done" or "Train tunnel: could not get there")
        elseif hooks.request then
            hooks.request(job, token)
        end
        return
    end
    if hooks.before and hooks.before(token) then
        return
    end
    if farmOpts.farm then
        FarmInfo.FarmStart = FarmInfo.FarmStart or os.clock()
        farmStep(token)
        return
    end
    FarmInfo.State = "Idle"
    if hooks.idle then hooks.idle(token) end
    task.wait(0.15)
end

task.spawn(function()
    while alive do
        local ran, failure = pcall(agentStep)
        if not ran and farmErrors[1] ~= tostring(failure) then
            farmErrors[1] = tostring(failure)
            farmSay("Farm error: " .. tostring(failure))
        end
        task.wait(0.03)
    end
end)

local function farmShutdown()
    farmOpts.farm = false
    cancelNav()
    for _, connection in ipairs(farmConnections) do
        pcall(function() connection:Disconnect() end)
    end
    for index = #farmConnections, 1, -1 do farmConnections[index] = nil end
    for _, record in ipairs(ModRecords) do
        pcall(function()
            if record.Created then
                record.Modifier:Destroy()
            else
                record.Modifier.PassThrough = record.PassThrough
                record.Modifier.Label = record.Label
            end
        end)
    end
    ModRecords = {}
    if ZoneFolder then
        pcall(function() ZoneFolder:Destroy() end)
        ZoneFolder = nil
    end
end

return { farmOpts = farmOpts, FarmInfo = FarmInfo, Nav = Nav, farmSay = farmSay, farmConnections = farmConnections, hooks = hooks, request = request, Requests = Requests, cancelNav = cancelNav, travel = travel, travelTo = travelTo, threatAt = threatAt, flee = flee, groundBelow = groundBelow, localHumanoid = localHumanoid, ensureNavPrepared = ensureNavPrepared, openDoors = openDoors, coins = coins, heldScraps = heldScraps, nearestMonster = nearestMonster, Station1 = Station1, Station2 = Station2, farmShutdown = farmShutdown, setReport = setReport, reportNow = reportNow }
end)()
local farmOpts, FarmInfo, Nav, farmSay, farmConnections, hooks, request, Requests, cancelNav, travel, travelTo, threatAt, flee, groundBelow, localHumanoid, ensureNavPrepared, openDoors, coins, heldScraps, nearestMonster, Station1, Station2, farmShutdown, setReport, reportNow = Farm.farmOpts, Farm.FarmInfo, Farm.Nav, Farm.farmSay, Farm.farmConnections, Farm.hooks, Farm.request, Farm.Requests, Farm.cancelNav, Farm.travel, Farm.travelTo, Farm.threatAt, Farm.flee, Farm.groundBelow, Farm.localHumanoid, Farm.ensureNavPrepared, Farm.openDoors, Farm.coins, Farm.heldScraps, Farm.nearestMonster, Farm.Station1, Farm.Station2, Farm.farmShutdown, Farm.setReport, Farm.reportNow
local Extras = (function()
local farmReport = reportNow

local UserInputService = game:GetService("UserInputService")
local fx = {
    speed = false, speedValue = 60, jump = false, jumpValue = 100, infjump = false,
    fly = false, flySpeed = 80, clicktravel = false, travelPick = "Shop",
    autobuy = false, buyItems = { EnergyDrink = true, SpeedPotion = true }, buyPick = "EnergyDrink",
    cosmetic = nil, skin = nil, boost = false, boostMult = 2, taller = false, doors = false,
    instant = false, power = false, alert = false, alertRadius = 45, dodge = false, clean = false,
    hud = false, antiafk = true,
}
local extraCleanups = {}

local function asString(value)
    if type(value) == "string" then return value end
    if type(value) == "table" then
        if type(value[1]) == "string" then return value[1] end
        for key, flag in pairs(value) do
            if type(key) == "string" and flag then return key end
        end
    end
    return nil
end

local fxErrors = {}
local function fxGuard(name, fn)
    return function(...)
        local ran, failure = pcall(fn, ...)
        if not ran and fxErrors[name] ~= tostring(failure) then
            fxErrors[name] = tostring(failure)
            farmReport(name .. " error: " .. tostring(failure))
        end
    end
end
local function fxLoop(name, interval, fn)
    local step = fxGuard(name, fn)
    task.spawn(function()
        while alive do
            step()
            task.wait(interval)
        end
    end)
end
local function fxBind(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(farmConnections, connection)
    return connection
end

local Saved = setmetatable({}, { __mode = "k" })
local function saveProp(object, key)
    local record = Saved[object] or {}
    Saved[object] = record
    if record[key] == nil then record[key] = object[key] end
end
local function loadProp(object, key)
    local record = Saved[object]
    if record and record[key] ~= nil then
        pcall(function() object[key] = record[key] end)
        record[key] = nil
    end
end
table.insert(extraCleanups, function()
    for object, record in pairs(Saved) do
        for key, value in pairs(record) do
            pcall(function() object[key] = value end)
        end
    end
    Saved = setmetatable({}, { __mode = "k" })
end)

local function hiddenParent()
    local found, gui = pcall(function() return gethui and gethui() end)
    if found and typeof(gui) == "Instance" then return gui end
    return game:GetService("CoreGui")
end

local ItemKeys = { "SpeedPotion", "EnergyDrink", "Radar", "NoiseMaker", "Molotov", "Flashlight" }
local ItemNames = { SpeedPotion = "Speed Potion", EnergyDrink = "Energy Drink", Radar = "Radar",
    NoiseMaker = "Noise Maker", Molotov = "Molotov", Flashlight = "Flashlight" }
pcall(function()
    local shop = ReplicatedStorage:FindFirstChild("Shop")
    local module = shop and shop:FindFirstChild("Catalog")
    local Catalog = module and require(module)
    if Catalog and type(Catalog.Items) == "table" then
        local keys, names = {}, {}
        for _, item in ipairs(Catalog.Items) do
            table.insert(keys, item.Key)
            names[item.Key] = item.Name
        end
        if #keys > 0 then ItemKeys, ItemNames = keys, names end
    end
end)

local ItemInfo = {}
local function loadItemInfo(result)
    if type(result) == "table" then
        for key, entry in pairs(result) do
            if type(entry) == "table" then
                ItemInfo[key] = { Price = tonumber(entry.price) or 0, Max = tonumber(entry.maxowned) or 1, Name = entry.item or key }
            end
        end
    end
end
task.spawn(function()
    local remote = ReplicatedStorage:FindFirstChild("ATTENCIOOOOOOON")
    if remote then
        local got, result = pcall(remote.InvokeServer, remote)
        if got then loadItemInfo(result) end
    end
end)
do
    local push = ReplicatedStorage:FindFirstChild("letmeplaylimbus.inpeace")
    if push then fxBind(push.OnClientEvent, loadItemInfo) end
end

local function ownedCount(key)
    local name = ItemNames[key]
    local total = 0
    for _, container in ipairs({ LocalPlayer:FindFirstChildOfClass("Backpack"), LocalPlayer.Character }) do
        if container then
            for _, tool in ipairs(container:GetChildren()) do
                if tool:IsA("Tool") and (tool:GetAttribute("ShopItemKey") == key or tool.Name == name) then
                    local stack = tool:GetAttribute("ItemStackCount")
                    total = total + ((typeof(stack) == "number" and stack > 0) and math.floor(stack) or 1)
                end
            end
        end
    end
    return total
end

local function buyByKey(key)
    local remote = ReplicatedStorage:FindFirstChild("shoppurchase")
    if not remote then return false end
    local done, result = pcall(remote.InvokeServer, remote, key)
    return done and result == true
end

local function carryLimit(key)
    local info = ItemInfo[key]
    local limit = info and info.Max or 1
    if limit > 1 and LocalPlayer:GetAttribute("biginv") == true then limit = limit * 2 end
    return limit
end

fxLoop("autobuy", 2, function()
    if not fx.autobuy then return end
    for _, key in ipairs(ItemKeys) do
        if fx.buyItems[key] then
            local info = ItemInfo[key]
            if info and ownedCount(key) < carryLimit(key) and coins() >= info.Price then
                buyByKey(key)
                task.wait(0.3)
            end
        end
    end
end)

local function useItem(key)
    local humanoid, _, character = localHumanoid()
    if not humanoid then return false end
    local name = ItemNames[key]
    local function findTool(container)
        if not container then return nil end
        for _, item in ipairs(container:GetChildren()) do
            if item:IsA("Tool") and (item:GetAttribute("ShopItemKey") == key or item.Name == name
                or string.sub(item.Name, 1, #name + 2) == name .. " x") then
                return item
            end
        end
        return nil
    end
    local tool = findTool(character)
    if not tool then
        tool = findTool(LocalPlayer:FindFirstChildOfClass("Backpack"))
        if tool then
            humanoid:EquipTool(tool)
            task.wait(0.15)
        end
    end
    if tool and tool:IsA("Tool") then
        tool:Activate()
        return true
    end
    return false
end

local function clickModel(model)
    local detector = model and model:FindFirstChildWhichIsA("ClickDetector", true)
    if detector then
        pcall(fireclickdetector, detector)
        return true
    end
    return false
end

local Lockers = {
    { Key = "TopHat", Name = "Top Hat (200)", Locker = "TopHatLocker" },
    { Key = "Sunglasses", Name = "Sunglasses (150)", Locker = "SunglassesLocker" },
    { Key = "TrafficCone", Name = "Traffic Cone (250)", Locker = "TrafficConeLocker" },
    { Key = "BlackValk", Name = "Black Valk (3500)", Locker = "BlackValkLocker" },
    { Key = "PumpkinHat", Name = "Pumpkin Hat", Locker = "PumpkinHatLocker" },
    { Key = "VIPMonkey", Name = "Shiny Ape", Locker = "VIPmonkeyLocker" },
    { Key = "VIPAccessory", Name = "VIP Accessory", Locker = "VIPaccessoryLocker" },
    { Key = "ContentCreatorBadge", Name = "Content Creator Badge", Locker = "ContentCreatorBadgeLocker" },
}
local LockerNames, LockerByName = {}, {}
for _, locker in ipairs(Lockers) do
    table.insert(LockerNames, locker.Name)
    LockerByName[locker.Name] = locker
end
fx.cosmetic = LockerNames[1]

local function useLocker(name)
    local locker = LockerByName[name]
    local map = Workspace:FindFirstChild("Map")
    local model = locker and map and map:FindFirstChild(locker.Locker)
    local button = model and model:FindFirstChild("Button")
    return clickModel(button)
end

local SkinNames = {}
do
    local folder = Workspace:FindFirstChild("ColorCustomizations")
    if folder then
        for _, child in ipairs(folder:GetChildren()) do table.insert(SkinNames, child.Name) end
        table.sort(SkinNames)
    end
end
fx.skin = SkinNames[1]

local BoostEntry = nil
fxLoop("speedboost", 0.5, function()
    local list = shared.SpeedBoostTable
    if type(list) ~= "table" then
        BoostEntry = nil
        return
    end
    local index = BoostEntry and table.find(list, BoostEntry)
    if fx.boost then
        local multiplier = fx.boostMult or 2
        if not index then
            BoostEntry = { tag = "flowboost", time = time(), duration = 1e999, hidden = true, mult = multiplier }
            table.insert(list, BoostEntry)
        else
            BoostEntry.mult = multiplier
        end
    elseif index then
        table.remove(list, index)
        BoostEntry = nil
    end
end)
table.insert(extraCleanups, function()
    local list = shared.SpeedBoostTable
    local index = type(list) == "table" and BoostEntry and table.find(list, BoostEntry)
    if index then table.remove(list, index) end
end)

local HookInstalled = false
local function installHook()
    if HookInstalled or not hookmetamethod or not getnamecallmethod then return HookInstalled end
    local tallerLook = ReplicatedStorage:FindFirstChild("TallerLook")
    if not tallerLook then return false end
    local wrap = newcclosure or function(fn) return fn end
    local original
    local hooked = pcall(function()
        original = hookmetamethod(game, "__namecall", wrap(function(self, ...)
            if alive and self == tallerLook and getnamecallmethod() == "FireServer" and fx.taller then
                return original(self, true)
            end
            return original(self, ...)
        end))
    end)
    HookInstalled = hooked and original ~= nil
    return HookInstalled
end
fxLoop("taller", 0.5, function()
    if not fx.taller then return end
    installHook()
    local remote = ReplicatedStorage:FindFirstChild("TallerLook")
    if remote then remote:FireServer(true) end
end)

local PromptHolds = {}
local PromptConnection = nil
local function setInstantPrompts(enabled)
    if enabled then
        local function apply(prompt)
            if prompt:IsA("ProximityPrompt") and prompt.HoldDuration > 0 then
                if PromptHolds[prompt] == nil then PromptHolds[prompt] = prompt.HoldDuration end
                prompt.HoldDuration = 0
            end
        end
        for _, prompt in ipairs(Workspace:GetDescendants()) do apply(prompt) end
        if not PromptConnection then PromptConnection = Workspace.DescendantAdded:Connect(apply) end
    else
        if PromptConnection then
            PromptConnection:Disconnect()
            PromptConnection = nil
        end
        for prompt, hold in pairs(PromptHolds) do
            if prompt.Parent then prompt.HoldDuration = hold end
        end
        PromptHolds = {}
    end
end
table.insert(extraCleanups, function() setInstantPrompts(false) end)

fxLoop("doors", 3, function()
    if fx.doors then
        ensureNavPrepared()
        openDoors(false)
    end
end)

local JunctionPrompt = nil
local function junction()
    if JunctionPrompt and JunctionPrompt.Parent then return JunctionPrompt end
    local box = Workspace:FindFirstChild("JunctionBox")
    JunctionPrompt = box and box:FindFirstChildWhichIsA("ProximityPrompt", true)
    return JunctionPrompt
end
local function outage()
    local value = ReplicatedStorage:FindFirstChild("inoutage")
    return value ~= nil and value.Value == true
end
local function restorePower(token)
    ensureNavPrepared()
    local prompt = junction()
    if not prompt then return false end
    FarmInfo.State = "Restoring power"
    farmSay("Restoring power")
    local part = prompt.Parent:IsA("BasePart") and prompt.Parent or prompt.Parent:FindFirstChildWhichIsA("BasePart", true)
    if not part then return false end
    if not travel(groundBelow(part.Position + Vector3.new(0, 3, 0)), token, 10) then return false end
    task.wait(0.25)
    pcall(fireproximityprompt, prompt, prompt.HoldDuration)
    return true
end

hooks.request = function(job, token)
    if job.Kind == "travel" then
        local arrived = travelTo(job.Payload, token)
        farmSay(arrived and "Travel: arrived" or "Travel: could not reach that spot")
    elseif job.Kind == "power" then
        farmSay(restorePower(token) and "Power: restore fired" or "Power: junction box unreachable")
    end
end
hooks.before = function(token)
    if fx.power and outage() then
        restorePower(token)
        task.wait(1)
        return true
    end
    return false
end
hooks.idle = function(token)
    if fx.dodge then
        local _, root = localHumanoid()
        if root and threatAt(root.Position, 1.6) then flee(token) end
    end
end

local FlyHeight = nil
local function stepMovement(dt)
    local humanoid, root = localHumanoid()
    if not humanoid then
        FlyHeight = nil
        return
    end
    if fx.speed then
        saveProp(humanoid, "WalkSpeed")
        humanoid.WalkSpeed = fx.speedValue
    else
        local record = Saved[humanoid]
        if record then record.WalkSpeed = nil end
    end
    if fx.jump then
        saveProp(humanoid, "UseJumpPower")
        saveProp(humanoid, "JumpPower")
        humanoid.UseJumpPower = true
        humanoid.JumpPower = fx.jumpValue
    else
        loadProp(humanoid, "JumpPower")
        loadProp(humanoid, "UseJumpPower")
    end
    if root and fx.fly and not farmOpts.farm then
        local move = humanoid.MoveDirection
        local vertical = (UserInputService:IsKeyDown(Enum.KeyCode.Space) and 1 or 0)
            - (UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) and 1 or 0)
        local speed = fx.flySpeed
        local lift = vertical * speed
        if vertical == 0 then
            FlyHeight = FlyHeight or root.Position.Y
            lift = (FlyHeight - root.Position.Y) * 10 + Workspace.Gravity * (dt or 0) * 0.5
        else
            FlyHeight = nil
        end
        root.AssemblyLinearVelocity = Vector3.new(move.X * speed, lift, move.Z * speed)
    else
        FlyHeight = nil
    end
end
fxBind(RunService.Stepped, fxGuard("movement", function(_, dt) stepMovement(dt) end))

fxBind(UserInputService.JumpRequest, fxGuard("infjump", function()
    if not fx.infjump then return end
    local humanoid = localHumanoid()
    if humanoid then humanoid:ChangeState(Enum.HumanoidStateType.Jumping) end
end))

fxBind(UserInputService.InputBegan, fxGuard("clicktravel", function(input, processed)
    if processed or not fx.clicktravel then return end
    if input.UserInputType ~= Enum.UserInputType.MouseButton1
        or not UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then return end
    local mouse = LocalPlayer:GetMouse()
    if mouse.Hit then request("travel", groundBelow(mouse.Hit.Position + Vector3.new(0, 3, 0))) end
end))

local Places = {
    ["Shop"] = function()
        local prompt = Workspace:FindFirstChild("ShopPrompt")
        return prompt and prompt.Position
    end,
    ["Scrap machine F1"] = function() return Vector3.new(-169, 92, 317) end,
    ["Scrap machine F2"] = function() return Vector3.new(-45, 155, 160) end,
    ["Train station 1"] = function() return Station1 end,
    ["Train station 2"] = function() return Station2 end,
    ["Junction box"] = function()
        local prompt = junction()
        return prompt and prompt.Parent:IsA("BasePart") and prompt.Parent.Position
    end,
    ["Elevator F1"] = function() return Vector3.new(-229, 93, 172) end,
}
local PlaceNames = { "Shop", "Scrap machine F1", "Scrap machine F2", "Train station 1", "Train station 2", "Junction box", "Elevator F1" }

local AlertTimes = {}
fxLoop("alerts", 0.3, function()
    if not fx.alert then return end
    local _, myRoot = localHumanoid()
    if not myRoot then return end
    for _, root in ipairs(CollectionService:GetTagged("dangersource")) do
        if root:IsA("BasePart") and root.Parent and root:IsDescendantOf(Workspace)
            and (root.Position - myRoot.Position).Magnitude < fx.alertRadius
            and os.clock() - (AlertTimes[root] or 0) > 6 then
            AlertTimes[root] = os.clock()
            farmReport(string.format("Monster nearby: %s is %d studs away", root.Parent.Name,
                math.floor((root.Position - myRoot.Position).Magnitude)))
        end
    end
end)

local CleanTargets = { "MonsterVignettes", "MolotovBurn" }
local CleanFrames = { "Static", "RunStatic", "LostStatic" }
fxLoop("cleanscreen", 0.5, function()
    local gui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not gui then return end
    for _, name in ipairs(CleanTargets) do
        local target = gui:FindFirstChild(name)
        if target and target:IsA("ScreenGui") then
            if fx.clean then
                saveProp(target, "Enabled")
                target.Enabled = false
            else
                loadProp(target, "Enabled")
            end
        end
    end
    local screen = gui:FindFirstChild("ScreenGui")
    if screen then
        for _, name in ipairs(CleanFrames) do
            local frame = screen:FindFirstChild(name)
            if frame and frame:IsA("GuiObject") then
                if fx.clean then
                    saveProp(frame, "Visible")
                    frame.Visible = false
                else
                    loadProp(frame, "Visible")
                end
            end
        end
    end
end)

local Earned, LastCoins = 0, nil
task.spawn(function()
    local stats = LocalPlayer:WaitForChild("leaderstats", 30)
    local value = stats and stats:FindFirstChild("Coins")
    if value and alive then
        LastCoins = value.Value
        fxBind(value:GetPropertyChangedSignal("Value"), function()
            if LastCoins and value.Value > LastCoins then Earned = Earned + (value.Value - LastCoins) end
            LastCoins = value.Value
        end)
    end
end)
local hudGui, hudLabel
fxLoop("hud", 0.5, function()
    if not fx.hud then
        if hudGui then hudGui.Enabled = false end
        return
    end
    if not hudGui or not hudGui.Parent then
        hudGui = Instance.new("ScreenGui")
        hudGui.Name = "LethalApeStats"
        hudGui.ResetOnSpawn = false
        hudGui.DisplayOrder = 890
        hudGui.Parent = hiddenParent()
        local frame = Instance.new("Frame")
        frame.AnchorPoint = Vector2.new(0, 0.5)
        frame.Position = UDim2.new(0, 14, 0.5, 0)
        frame.Size = UDim2.fromOffset(230, 150)
        frame.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
        frame.BackgroundTransparency = 0.15
        frame.BorderSizePixel = 0
        frame.Parent = hudGui
        hudLabel = Instance.new("TextLabel")
        hudLabel.BackgroundTransparency = 1
        hudLabel.Size = UDim2.new(1, -16, 1, -12)
        hudLabel.Position = UDim2.fromOffset(8, 6)
        hudLabel.Font = Enum.Font.GothamMedium
        hudLabel.TextSize = 13
        hudLabel.TextColor3 = Color3.fromRGB(235, 235, 245)
        hudLabel.TextXAlignment = Enum.TextXAlignment.Left
        hudLabel.TextYAlignment = Enum.TextYAlignment.Top
        hudLabel.Parent = frame
    end
    hudGui.Enabled = true
    local minutes = FarmInfo.FarmStart and math.max((os.clock() - FarmInfo.FarmStart) / 60, 1 / 60) or nil
    local _, root = localHumanoid()
    local monster, distance = nil, nil
    if root then monster, distance = nearestMonster(root.Position) end
    hudLabel.Text = table.concat({
        "Coins: " .. tostring(coins()),
        "Earned: " .. tostring(Earned),
        "Coins / min: " .. (minutes and string.format("%.1f", Earned / minutes) or "-"),
        "Scraps held: " .. tostring(heldScraps()),
        "State: " .. tostring(FarmInfo.State),
        "Zone: " .. (FarmInfo.Zone == "upper" and "Floors 2-4" or "Floor 1 / Forest / Backrooms"),
        "Closest monster: " .. (monster and string.format("%s %d", monster, math.floor(distance)) or "-"),
    }, "\n")
end)
table.insert(extraCleanups, function()
    if hudGui then pcall(function() hudGui:Destroy() end) hudGui = nil end
end)

local function antiAfkPulse()
    local virtualUser = game:GetService("VirtualUser")
    virtualUser:CaptureController()
    virtualUser:ClickButton2(Vector2.new())
end
fxBind(LocalPlayer.Idled, fxGuard("antiafk", function()
    if fx.antiafk then antiAfkPulse() end
end))
fxLoop("antiafk-keepalive", 60, function()
    if fx.antiafk then antiAfkPulse() end
end)

local function rejoin()
    TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
end

local function extrasShutdown()
    fx.speed, fx.jump, fx.fly, fx.boost, fx.taller, fx.instant, fx.doors = false, false, false, false, false, false, false
    fx.clean, fx.hud, fx.autobuy, fx.power, fx.dodge, fx.alert = false, false, false, false, false, false
    for _, cleanup in ipairs(extraCleanups) do pcall(cleanup) end
end

return { fx = fx, asString = asString, ItemKeys = ItemKeys, ItemNames = ItemNames, buyByKey = buyByKey, useItem = useItem, LockerNames = LockerNames, useLocker = useLocker, SkinNames = SkinNames, clickModel = clickModel, setInstantPrompts = setInstantPrompts, PlaceNames = PlaceNames, Places = Places, rejoin = rejoin, extrasShutdown = extrasShutdown }
end)()
local fx, asString, ItemKeys, ItemNames, buyByKey, useItem, LockerNames, useLocker, SkinNames, clickModel, setInstantPrompts, PlaceNames, Places, rejoin, extrasShutdown = Extras.fx, Extras.asString, Extras.ItemKeys, Extras.ItemNames, Extras.buyByKey, Extras.useItem, Extras.LockerNames, Extras.useLocker, Extras.SkinNames, Extras.clickModel, Extras.setInstantPrompts, Extras.PlaceNames, Extras.Places, Extras.rejoin, Extras.extrasShutdown
local function watchCoins(report)
    local stats = LocalPlayer:FindFirstChild("leaderstats")
    local counter = stats and stats:FindFirstChild("Coins")
    if not counter then return end
    local last = counter.Value
    counter:GetPropertyChangedSignal("Value"):Connect(function()
        local now = counter.Value
        local delta = now - last
        last = now
        if delta ~= 0 then
            report(string.format("Coins %s%d -> %d", delta > 0 and "+" or "", delta, now))
        end
    end)
end

local function holds(toolName)
    local function inContainer(container)
        if not container then return false end
        for _, item in ipairs(container:GetChildren()) do
            if item:IsA("Tool") and (item.Name == toolName
                or string.sub(item.Name, 1, #toolName + 2) == toolName .. " x") then
                return true
            end
        end
        return false
    end
    return inContainer(LocalPlayer:FindFirstChild("Backpack"))
        or inContainer(LocalPlayer.Character)
end

local function buyItem(name)
    local key = SHOP_KEYS[name]
    local remote = shopRemote()
    if not key then return false, "no shop key for " .. tostring(name) end
    if not remote then return false, "this server exposes no shop remote" end
    local before = coinsNow()
    if not before then return false, "no coin counter to read" end
    local ok, answer = pcall(function() return remote:InvokeServer(key) end)
    task.wait(0.8)
    local after = coinsNow() or before
    local owned = holds(name)
    if ok and answer ~= false and after < before then
        return true, string.format("bought a %s for %d coins through shoppurchase (%d -> %d coins)%s",
            name, before - after, before, after,
            owned and ", it is in the backpack" or ", but it never reached the backpack")
    end
    return false, string.format("the shop remote refused %s (%d -> %d coins)", name, before, after)
end

local function shopUi()
    local gui = LocalPlayer:FindFirstChild("PlayerGui")
    return gui and gui:FindFirstChild("ShopUI")
end

local function shopFrame()
    local ui = shopUi()
    return ui and ui:FindFirstChild("Shop", true)
end

local shopShown = {}

local function setShopVisible(on)
    local ui = shopUi()
    if not ui then return false end
    if on then
        ui.Enabled = true
        shopShown = {}
        local node = shopFrame()
        while node and node ~= LocalPlayer.PlayerGui do
            if node:IsA("GuiObject") and not node:IsA("GuiButton") then
                shopShown[#shopShown + 1] = { node = node, was = node.Visible }
                node.Visible = true
            end
            node = node.Parent
        end
        return true
    end
    local frame = shopFrame()
    if frame then frame.Visible = false end
    for _, entry in ipairs(shopShown) do
        if entry.node and entry.node.Parent then entry.node.Visible = entry.was end
    end
    shopShown = {}
    ui.Enabled = false
    return true
end

local function shopVisible()
    local ui = shopUi()
    if not ui then return false end
    local frame = shopFrame()
    if not frame then return ui.Enabled end
    return ui.Enabled == true and frame.Visible == true
end

local function openShop()
    if shopVisible() then return true, "the shop is already open" end
    local ui = shopUi()
    if not ui then return false, "this client has no shop UI" end
    setShopVisible(true)
    task.wait(0.4)
    if shopVisible() then
        local frame = shopFrame()
        local buttons = 0
        for _, node in ipairs(frame:GetDescendants()) do
            if node:IsA("GuiButton") and (node.Name == "SpeedPotion" or node.Name == "EnergyDrink"
                or node.Name == "Radar" or node.Name == "NoiseMaker" or node.Name == "Molotov") then
                buttons = buttons + 1
            end
        end
        return true, string.format("shop open: the Ape Shop window with %d item(s). "
            .. "Its own tiles stay inert from here, so buying runs through shoppurchase", buttons)
    end
    return false, "enabled the shop UI but its frame stayed hidden"
end

local function closeShop()
    local ui = shopUi()
    if not ui then return false, "this client has no shop UI" end
    setShopVisible(false)
    task.wait(0.2)
    if shopVisible() then return false, "the shop frame is still on screen" end
    return true, "shop closed: ShopUI is off again and the frames it opened are hidden"
end

local function cameraVisible()
    local gui = LocalPlayer:FindFirstChild("PlayerGui")
    local ui = gui and gui:FindFirstChild("CameraGui", true)
    if not ui then return false end
    if ui:IsA("GuiObject") then return ui.Visible == true end
    return ui.Enabled ~= false
end

local function openCameras()
    if cameraVisible() then return true, "the camera feed is already open" end
    local prompt = scan(workspace, function(object)
        return object:IsA("ProximityPrompt")
            and matches(object.Name .. " " .. (object.ObjectText or "") .. " "
                .. (object.ActionText or ""), CAMERAS)
    end, 1)[1]
    if prompt then

        pcall(function()
            prompt:InputHoldBegin()
            task.wait(math.max(0.4, (prompt.HoldDuration or 0.5) + 0.2))
            prompt:InputHoldEnd()
        end)
        task.wait(0.6)
        if cameraVisible() then return true, "opened the camera feed" end
        return false, "fired the camera prompt but no camera feed appeared"
    end
    return false, "no camera prompt on this map, so there is nothing to fire"
end

local function serverHop(report)
    local ok, job = pcall(function()
        local body = game:HttpGet("https://games.roblox.com/v1/games/" .. tostring(game.PlaceId)
            .. "/servers/Public?sortOrder=Asc&limit=100")
        local data = HttpService:JSONDecode(body)
        local options = {}
        for _, server in ipairs(data.data or {}) do
            if server.id and server.id ~= game.JobId
                and (server.playing or 0) < (server.maxPlayers or 0) then
                options[#options + 1] = server.id
            end
        end
        if #options == 0 then return nil end
        return options[math.random(1, #options)]
    end)
    if not ok or not job then return false, "no other server answered" end
    local jobId = tostring(job)

    report("asked the game for server " .. jobId:sub(1, 8) .. ", checking...")
    task.spawn(function()
        local before = game.JobId
        pcall(function()
            TeleportService:TeleportToPlaceInstance(game.PlaceId, jobId, LocalPlayer)
        end)
        task.wait(HOP_SECONDS)
        if alive and game.JobId == before then
            report("still on this server after " .. HOP_SECONDS
                .. "s, so the hop did not happen")
        end
    end)
    return true
end

local function enhanced(on)
    if on then
        fullbright(true)
        remember("FogStart", Lighting.FogStart)
        Lighting.FogStart = 100000
        Lighting.FogEnd = 100000
        local root = rootPart()
        if root and (not nightLight or not nightLight.Parent) then
            nightLight = Instance.new("PointLight")
            nightLight.Name = "SB_Light"
            nightLight.Range = 80
            nightLight.Brightness = 3
            nightLight.Shadows = false
            nightLight.Parent = root
        end
        return string.format("clock %.0f, fog %d, light on", Lighting.ClockTime, Lighting.FogEnd)
    end
    if nightLight then
        pcall(function() nightLight:Destroy() end)
        nightLight = nil
    end
    Lighting.FogStart = original.FogStart or Lighting.FogStart
    fullbright(false)
    return string.format("clock %.0f, fog %d, light off", Lighting.ClockTime, Lighting.FogEnd)
end

local function setCollisions(off)
    local char = LocalPlayer.Character
    if not char then return 0, 0 end
    local changed, solid = 0, 0
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            if off then
                if part.CanCollide then
                    part.CanCollide = false
                    changed = changed + 1
                end
            else
                part.CanCollide = true
            end
            if part.CanCollide then solid = solid + 1 end
        end
    end
    return changed, solid
end

local function bypassReport()
    local changed = setCollisions(true)
    task.wait(2)
    local _, solidAfter = setCollisions(true)
    if solidAfter > 0 then
        return string.format("collision off on %d part(s), but %d came back on",
            changed, solidAfter)
    end
    return string.format("collision off on %d part(s), still off after 2s", changed)
end

local function escapeOnce()
    local root = rootPart()
    if not root then return false, "No living character" end
    local model, distance = nearest(monsterModels(100000), root.Position)
    if not model then return false, "No monster on this map" end
    local part = pointOf(model)
    if not part then return false, "The nearest monster has no part to run from" end
    local away = root.Position - part.Position
    if away.Magnitude < 0.1 then away = Vector3.new(0, 0, ESCAPE_STEP) end
    local before = root.Position
    local goal = CFrame.new(before + away.Unit * ESCAPE_STEP)
    pcall(function()
        local tween = TweenService:Create(root,
            TweenInfo.new(TWEEN_SECONDS, Enum.EasingStyle.Linear), { CFrame = goal })
        tween:Play()
        tween.Completed:Wait()
    end)
    task.wait(0.2)
    local after = rootPart()
    if not after then return false, "lost the character" end
    local moved = (after.Position - before).Magnitude
    local now = (part.Position - after.Position).Magnitude
    return true, string.format("tweened %d studs away (%d -> %d studs from the monster)",
        math.floor(moved + 0.5), math.floor(distance or 0), math.floor(now))
end

local function startEscape(report)
    task.spawn(function()
        while escapeOn and alive do
            local root = rootPart()
            local model, distance = nil, nil
            if root then model, distance = nearest(monsterModels(100000), root.Position) end
            if root and model and (distance or 0) <= ESCAPE_RANGE then
                local _, message = escapeOnce()
                report(message)
                task.wait(0.2)
            else
                task.wait(ESCAPE_PAUSE)
            end
        end
    end)
end

local function restore()
    pcall(farmShutdown)
    pcall(extrasShutdown)
    clearEsp()
    escapeOn = false
    bypassOn = false
    setShopVisible(false)
    setCollisions(false)
    if nightLight then
        pcall(function() nightLight:Destroy() end)
        nightLight = nil
    end
    if original.FogStart then Lighting.FogStart = original.FogStart end
    fullbright(false)
end

local function findOurGui()

    for _, node in ipairs(gethui():GetDescendants()) do
        if node:IsA("ScreenGui") and node.Name == "SnowyStudios" then
            for _, label in ipairs(node:GetDescendants()) do
                if label:IsA("TextLabel")
                    and string.find(label.Text or "", "Lethal Ape", 1, true) then
                    return node
                end
            end
        end
    end
end

local function anySnowyGui()
    for _, node in ipairs(gethui():GetChildren()) do
        if node:IsA("ScreenGui") and node.Name == "SnowyStudios" then return node end
    end
end

local statusGui, statusLabel, statusSerial = nil, nil, 0
local STATUS_SECONDS = 5

local function uiParent()
    local ok, parent = pcall(function() return gethui() end)
    if ok and parent then return parent end
    return LocalPlayer:FindFirstChildOfClass("PlayerGui")
        or LocalPlayer:WaitForChild("PlayerGui", 5)
end

local function statusPanel()
    if statusGui and statusGui.Parent then return statusGui, statusLabel end
    local holder, label
    local parent = uiParent()
    if not parent then return nil end
    pcall(function()
        holder = Instance.new("ScreenGui")
        holder.Name = "LethalApeStatus"
        holder.ResetOnSpawn = false
        holder.DisplayOrder = 900
        holder.IgnoreGuiInset = true
        holder.Parent = parent
        local frame = Instance.new("Frame")
        frame.Name = "Panel"
        frame.AnchorPoint = Vector2.new(0.5, 1)
        frame.Position = UDim2.new(0.5, 0, 1, -24)
        frame.Size = UDim2.fromOffset(560, 66)
        frame.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
        frame.BackgroundTransparency = 0.12
        frame.BorderSizePixel = 0
        frame.Parent = holder
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 8)
        corner.Parent = frame
        label = Instance.new("TextLabel")
        label.Name = "Text"
        label.BackgroundTransparency = 1
        label.Position = UDim2.fromOffset(10, 0)
        label.Size = UDim2.new(1, -20, 1, 0)
        label.Font = Enum.Font.GothamMedium
        label.TextSize = 15
        label.TextColor3 = Color3.fromRGB(235, 235, 245)
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextWrapped = true
        label.Text = ""
        label.Parent = frame
    end)
    if holder and label then statusGui, statusLabel = holder, label end
    return statusGui, statusLabel
end

local logQueue = {}

local history = {}

local function writeConsole(text)
    logQueue[#logQueue + 1] = text
    if #logQueue > 80 then table.remove(logQueue, 1) end
end

task.spawn(function()
    while alive do
        while #logQueue > 0 do
            local line = table.remove(logQueue, 1)
            pcall(print, line)
        end
        task.wait(0.2)
    end
end)

local function showStatus(text)
    local gui, label = statusPanel()
    if not gui or not label then return end
    statusSerial = statusSerial + 1
    local serial = statusSerial
    label.Text = tostring(text)
    gui.Enabled = true
    task.delay(STATUS_SECONDS, function()
        if serial == statusSerial and gui.Parent then gui.Enabled = false end
    end)
end

local function unload()

    alive = false
    pcall(clearEsp)
    for key in pairs(espFlags) do espFlags[key] = false end
    pcall(restore)
    if window then
        if type(window.Destroy) == "function" then
            pcall(function() window:Destroy() end)
        elseif type(window.Close) == "function" then
            pcall(function() window:Close() end)
        end
    end

    local gui = findOurGui()
    if not gui and window then gui = anySnowyGui() end
    if gui then pcall(function() gui:Destroy() end) end
    if statusGui then
        pcall(function() statusGui:Destroy() end)
        statusGui, statusLabel = nil, nil
    end
    if env.SnowyStudiosUnload == unload then env.SnowyStudiosUnload = nil end
    env.LethalApe = nil
end

local ICONS = {
    coins = 10709811110,
    mappin = 10734886004,
    shoppingcart = 10734952479,
    rocket = 10734934585,
    eye = 10723346959,
    shield = 10734951847,
    settings = 10734950309,
}

-- Snowy renders numeric Icon ids on tabs only; Lucide name strings draw a dot.
local function icon(name)
    local id = ICONS[name]
    assert(type(id) == "number", "icon missing from Icons.lua: " .. tostring(name))
    return id
end

-- Reward parts are touch-driven; payout is unverified, so the result is the measured Coins change.
local function claimReward(name)
    local part = Workspace:FindFirstChild(name)
    local root = rootPart()
    if not part or not part:IsA("BasePart") then return false, name .. " is not in this server" end
    if not root then return false, "no living character" end
    if type(firetouchinterest) ~= "function" then return false, "this executor has no firetouchinterest" end
    local before = coinsNow()
    local attributesBefore = LocalPlayer:GetAttributes()
    local ok, failure = pcall(function()
        firetouchinterest(root, part, 0)
        task.wait(0.15)
        firetouchinterest(root, part, 1)
    end)
    if not ok then return false, name .. " touch failed: " .. tostring(failure) end
    task.wait(1.5)
    local after = coinsNow()
    if before and after and after > before then
        return true, string.format("%s paid: Coins %d -> %d", name, before, after)
    end
    local changed = {}
    for key, value in pairs(LocalPlayer:GetAttributes()) do
        if attributesBefore[key] ~= value then changed[#changed + 1] = key .. "=" .. tostring(value) end
    end
    if #changed > 0 then
        return true, name .. " changed: " .. table.concat(changed, ", ")
    end
    return false, name .. " touched, nothing changed (already claimed, not eligible, or not touch-driven)"
end

local started, startupError = pcall(function()
    local lib = loadstring(game:HttpGet(
        "https://raw.githubusercontent.com/0x1s2s/Snowy-Ui-Library/refs/heads/main/SnowyUi"))()
    assert(type(lib) == "table" and type(lib.Window) == "function", "Snowy unavailable")

    window = lib:Window({
        Subtitle = "Lethal Ape Experience - utilities",
        Keybind = Enum.KeyCode.RightControl,
        Width = 580,
        Height = 440,
        MinHeight = 320,
        MaxHeight = 580,
    })

    local function notify(text)
        if not alive then return end
        writeConsole("[LethalApe] " .. text)
        history[#history + 1] = string.format("[%4.0fs] %s", os.clock() % 10000, tostring(text))
        if #history > 60 then table.remove(history, 1) end
        showStatus(text)
    end
    watchCoins(notify)
    setReport(notify)

    local function flagToggle(section, text, key)
        section:Toggle({Text = text, Default = fx[key] == true, Callback = function(state)
            if not alive or state == fx[key] then return end
            fx[key] = state
        end})
    end

    local farmTab = window:Tab({Name = "Farm", Icon = icon("coins")})
    local farmSection = farmTab:Section({Title = "Auto scrap farm", Column = 1})
    farmSection:Toggle({Text = "Auto farm: collect scraps, sell them at the machine", Default = false,
        Callback = function(state)
            if not alive or state == farmOpts.farm then return end
            farmOpts.farm = state
            cancelNav()
            if state then
                FarmInfo.FarmStart = os.clock()
                notify("Auto farm on")
            else
                notify("Auto farm off")
            end
        end})
    farmSection:Dropdown({Text = "Movement mode", Options = { "Instant", "Velocity", "Glide" }, Default = "Instant",
Callback = function(v) farmOpts.moveMode = asString(v) or farmOpts.moveMode end})
        farmSection:Slider({Text = "Travel speed", Min = 60, Max = 250, Default = 150, Decimals = 0,
        Suffix = " studs/s", Callback = function(v) farmOpts.speed = v end})
    farmSection:Slider({Text = "Sell when holding", Min = 1, Max = 30, Default = 5, Decimals = 0,
        Suffix = " scraps", Callback = function(v) farmOpts.sellAt = v end})
    farmSection:Slider({Text = "Minimum scrap value", Min = 1, Max = 10, Default = 1, Decimals = 0,
        Suffix = " coins", Callback = function(v) farmOpts.minValue = v end})
    farmSection:Toggle({Text = "Ignore monsters (do not route around them)", Default = false,
        Callback = function(state)
            if not alive or state == farmOpts.ignoreMonsters then return end
            farmOpts.ignoreMonsters = state
        end})
    farmSection:Toggle({Text = "Stay on floor 1 (skip the train tunnel)", Default = false,
        Callback = function(state)
            if not alive or state == farmOpts.skipUpper then return end
            farmOpts.skipUpper = state
        end})
    local actionSection = farmTab:Section({Title = "Farm actions", Column = 2})
    actionSection:Button({Text = "Sell now", Callback = function()
        if not alive then return end
        request("sell")
    end})
    actionSection:Button({Text = "Stop moving", Callback = function()
        if not alive then return end
        farmOpts.farm = false
        table.clear(Requests)
        cancelNav()
        notify("Farm stopped")
    end})
    actionSection:Button({Text = "Train tunnel up (floors 2-4)", Callback = function()
        if not alive then return end
        request("zone", true)
    end})
    actionSection:Button({Text = "Train tunnel down (floor 1)", Callback = function()
        if not alive then return end
        request("zone", false)
    end})
    actionSection:Button({Text = "Copy the last messages (send these if the farm fails)", Callback = function()
        if not alive then return end
        local text = table.concat(history, "\n")
        if type(setclipboard) == "function" and pcall(setclipboard, text) then
            notify("copied " .. #history .. " message(s) to the clipboard")
        else
            notify("this executor cannot copy; read them with LethalApe.log()")
        end
    end})
    local hudSection = farmTab:Section({Title = "Live stats", Column = 2})
    flagToggle(hudSection, "Stats panel (coins, earned, rate, scraps, state, monster)", "hud")

    local moveTab = window:Tab({Name = "Move", Icon = icon("mappin")})
    local speedSection = moveTab:Section({Title = "Speed and jumping", Column = 1})
    flagToggle(speedSection, "Walk speed", "speed")
    speedSection:Slider({Text = "Walk speed value", Min = 16, Max = 150, Default = 60, Decimals = 0,
        Callback = function(v) fx.speedValue = v end})
    flagToggle(speedSection, "Jump power", "jump")
    speedSection:Slider({Text = "Jump power value", Min = 50, Max = 300, Default = 100, Decimals = 0,
        Callback = function(v) fx.jumpValue = v end})
    flagToggle(speedSection, "Infinite jump", "infjump")
    local flySection = moveTab:Section({Title = "Flight and travel", Column = 2})
    flagToggle(flySection, "Fly (Space up, Shift down; off while the farm runs)", "fly")
    flySection:Slider({Text = "Fly speed", Min = 20, Max = 200, Default = 80, Decimals = 0,
        Callback = function(v) fx.flySpeed = v end})
    flagToggle(flySection, "Ctrl+click travel (pathfinding)", "clicktravel")
    flySection:Dropdown({Text = "Place", Options = PlaceNames, Default = PlaceNames[1],
        Callback = function(v) fx.travelPick = asString(v) or fx.travelPick end})
    flySection:Button({Text = "Travel to the place", Callback = function()
        if not alive then return end
        local resolver = Places[fx.travelPick]
        local position = resolver and resolver()
        if position then
            request("travel", groundBelow(position + Vector3.new(0, 3, 0)))
        else
            notify("Place not loaded")
        end
    end})
    local placeSection = moveTab:Section({Title = "Game pads (move the body on the server)", Column = 1})
    local function padRow(text, words, label)
        placeSection:Button({Text = text, Callback = function()
            if not alive then return end
            task.spawn(function()
                local _, message = pressGameButton(words, label)
                if alive then notify(message) end
            end)
        end})
    end
    padRow("Monster Room (game button)", { "monsterroom" }, "Monster Room")
    padRow("QuickPlay (game button)", { "quickplay" }, "QuickPlay")
    local glideSection = moveTab:Section({Title = "Noclip glide (the server keeps its own copy)", Column = 2})
    glideSection:Button({Text = "Nearest coin / scrap (tween)", Callback = function()
        if not alive then return end
        local root = rootPart()
        if not root then notify("No character") return end
        local parts = {}
        for _, prompt in ipairs(coinPrompts(2000)) do
            local parent = prompt.Parent
            if parent and parent:IsA("BasePart") then parts[#parts + 1] = parent end
        end
        local target, distance = nearest(parts, root.Position)
        if not target then notify("No coin part on this map") return end
        notify(string.format("Gliding to the nearest coin (%d studs)...", math.floor(distance or 0)))
        task.spawn(function()
            local _, message = goTo(target, "coin")
            if alive then notify(message) end
        end)
    end})
    glideSection:Button({Text = "Nearest monster", Callback = function()
        if not alive then return end
        local root = rootPart()
        if not root then notify("No character") return end
        local model, distance = nearest(monsterModels(20), root.Position)
        if not model then notify("No monster on this map") return end
        notify(string.format("Gliding to the nearest monster (%d studs)...", math.floor(distance or 0)))
        task.spawn(function()
            local _, message = goTo(model, "Monster")
            if alive then notify(message) end
        end)
    end})

    local shopTab = window:Tab({Name = "Shop", Icon = icon("shoppingcart")})
    local uiSection = shopTab:Section({Title = "The game's own controls", Column = 1})
    uiSection:Button({Text = "Open / close shop", Callback = function()
        if not alive then return end
        task.spawn(function()
            local message
            if shopVisible() then
                local _, text = closeShop()
                message = text
            else
                local _, text = openShop()
                message = text
            end
            if alive then notify(message) end
        end)
    end})
    uiSection:Button({Text = "Open cameras", Callback = function()
        if not alive then return end
        local _, message = openCameras()
        notify(message)
    end})
    local autoBuy = shopTab:Section({Title = "Auto buy (remote, from anywhere)", Column = 1})
    flagToggle(autoBuy, "Auto buy: keep these stocked", "autobuy")
    for _, key in ipairs(ItemKeys) do
        autoBuy:Toggle({Text = "  keep " .. tostring(ItemNames[key] or key), Default = fx.buyItems[key] == true,
            Callback = function(state)
                if not alive then return end
                fx.buyItems[key] = state and true or nil
            end})
    end
    local remoteShop = shopTab:Section({Title = "Remote shop", Column = 2})
    local itemOptions = {}
    for _, key in ipairs(ItemKeys) do table.insert(itemOptions, key) end
    remoteShop:Dropdown({Text = "Item", Options = itemOptions, Default = "EnergyDrink",
        Callback = function(v) fx.buyPick = asString(v) or fx.buyPick end})
    remoteShop:Button({Text = "Buy the selected item", Callback = function()
        if not alive then return end
        task.spawn(function()
            local key = fx.buyPick
            local bought = key and buyByKey(key)
            notify(bought and ("Bought " .. tostring(ItemNames[key])) or "Purchase refused (coins or carry limit)")
        end)
    end})
    remoteShop:Button({Text = "Use the selected item", Callback = function()
        if not alive then return end
        task.spawn(function()
            local key = fx.buyPick
            notify(useItem(key) and ("Used " .. tostring(ItemNames[key])) or "You do not have that item")
        end)
    end})
    remoteShop:Button({Text = "Buy Energy Drink (checked)", Callback = function()
        if not alive then return end
        task.spawn(function()
            local _, message = buyItem("Energy Drink")
            if alive then notify(message) end
        end)
    end})
    remoteShop:Button({Text = "Buy Noise Maker (checked)", Callback = function()
        if not alive then return end
        task.spawn(function()
            local _, message = buyItem("Noise Maker")
            if alive then notify(message) end
        end)
    end})
    local cosmetics = shopTab:Section({Title = "Cosmetic lockers", Column = 1})
    cosmetics:Dropdown({Text = "Cosmetic", Options = LockerNames, Default = LockerNames[1],
        Callback = function(v) fx.cosmetic = asString(v) or fx.cosmetic end})
    cosmetics:Button({Text = "Buy / equip remotely", Callback = function()
        if not alive then return end
        notify(useLocker(fx.cosmetic) and "Locker pressed" or "Locker not found")
    end})
    if #SkinNames > 0 then
        local skins = shopTab:Section({Title = "Skin colors", Column = 2})
        skins:Dropdown({Text = "Color", Options = SkinNames, Default = SkinNames[1],
            Callback = function(v) fx.skin = asString(v) or fx.skin end})
        skins:Button({Text = "Apply remotely", Callback = function()
            if not alive then return end
            local folder = Workspace:FindFirstChild("ColorCustomizations")
            local pick = folder and folder:FindFirstChild(fx.skin or "")
            notify(clickModel(pick) and "Applied" or "Not found")
        end})
    end

    local opTab = window:Tab({Name = "OP", Icon = icon("rocket")})
    local boost = opTab:Section({Title = "Free speed boost", Column = 1})
    boost:Toggle({Text = "Free speed boost (the game trusts it)", Default = false, Callback = function(state)
        if not alive or state == fx.boost then return end
        fx.boost = state
        if state and type(shared.SpeedBoostTable) ~= "table" then
            notify("Speed boost armed, but shared.SpeedBoostTable does not exist yet in this server")
        end
    end})
    boost:Slider({Text = "Boost multiplier", Min = 1, Max = 3, Default = 2, Decimals = 1, Suffix = "x",
        Callback = function(v) fx.boostMult = v end})
    flagToggle(boost, "Taller freeze", "taller")
    local world = opTab:Section({Title = "World", Column = 2})
    flagToggle(world, "Keep gates open", "doors")
    world:Button({Text = "Open all gates now", Callback = function()
        if not alive then return end
        task.spawn(function()
            ensureNavPrepared()
            notify(string.format("Opened %d gate(s)", openDoors(false)))
        end)
    end})
    world:Button({Text = "Call the elevator to F1", Callback = function()
        local elevators = Workspace:FindFirstChild("Elevators")
        clickModel(elevators and elevators:FindFirstChild("f1"))
    end})
    world:Button({Text = "Call the elevator to F2", Callback = function()
        local elevators = Workspace:FindFirstChild("Elevators")
        clickModel(elevators and elevators:FindFirstChild("f2"))
    end})
    world:Toggle({Text = "Instant prompts (no hold time)", Default = false, Callback = function(state)
        if not alive or state == fx.instant then return end
        fx.instant = state
        setInstantPrompts(state)
    end})
    flagToggle(world, "Auto restore power", "power")
    world:Button({Text = "Restore power now", Callback = function()
        if not alive then return end
        request("power")
    end})
    local rewards = opTab:Section({Title = "Rewards (touch parts; payout is measured, not assumed)", Column = 1})
    local function rewardRow(text, partName)
        rewards:Button({Text = text, Callback = function()
            if not alive then return end
            task.spawn(function()
                local _, message = claimReward(partName)
                if alive then notify(message) end
            end)
        end})
    end
    rewardRow("Claim group reward", "GroupReward")
    rewardRow("Claim daily favorite reward", "DailyFavoriteRewards")
    rewardRow("Claim daily VIP reward", "DailyVipRewards")

    local visuals = window:Tab({Name = "Visuals", Icon = icon("eye")})
    local espSection = visuals:Section({Title = "ESP (client only)", Column = 1})
    local function espToggle(text, keys)
        local on = false
        espSection:Toggle({Text = text, Default = false, Callback = function(state)
            if not alive or state == on then return end
            on = state
            for _, key in ipairs(keys) do espFlags[key] = state end
            local counts = applyEsp()
            notify((state and "ESP on: " or "ESP off: ") .. espSummary(counts))
        end})
    end
    espToggle("ESP: monsters", { "monsters" })
    espToggle("ESP: coins / scraps (shows value)", { "coins" })
    espToggle("ESP: players", { "players" })
    local lightSection = visuals:Section({Title = "Lighting (client only)", Column = 2})
    local fullbrightOn = false
    lightSection:Button({Text = "Toggle fullbright", Callback = function()
        if not alive then return end
        fullbrightOn = not fullbrightOn
        fullbright(fullbrightOn)
        notify(fullbrightOn and "Fullbright on" or "Fullbright off")
    end})
    local enhancedOn = false
    lightSection:Button({Text = "Enhanced visibility (no fog + light)", Callback = function()
        if not alive then return end
        enhancedOn = not enhancedOn
        notify((enhancedOn and "Enhanced visibility on: " or "Enhanced visibility off: ")
            .. enhanced(enhancedOn))
    end})

    local survival = window:Tab({Name = "Survival", Icon = icon("shield")})
    local survivalSection = survival:Section({Title = "Escape and collision, each one measured", Column = 1})
    survivalSection:Button({Text = "Auto escape (tween away from monster)", Callback = function()
        if not alive then return end
        escapeOn = not escapeOn
        if not escapeOn then notify("Auto escape off") return end
        notify("Auto escape on: runs while a monster is within " .. ESCAPE_RANGE .. " studs")
        startEscape(notify)
    end})
    survivalSection:Button({Text = "Obstacle bypass (collision off)", Callback = function()
        if not alive then return end
        bypassOn = not bypassOn
        if not bypassOn then
            setCollisions(false)
            notify("Obstacle bypass off, collisions restored")
            return
        end
        task.spawn(function()
            local message = bypassReport()
            if alive then notify(message) end
            while bypassOn and alive do
                setCollisions(true)
                task.wait(1)
            end
        end)
    end})
    local moreSurvival = survival:Section({Title = "Monster awareness", Column = 2})
    flagToggle(moreSurvival, "Monster alerts", "alert")
    moreSurvival:Slider({Text = "Alert radius", Min = 15, Max = 120, Default = 45, Decimals = 0, Suffix = " studs",
        Callback = function(v) fx.alertRadius = v end})
    flagToggle(moreSurvival, "Auto dodge (flee a close monster when idle)", "dodge")
    flagToggle(moreSurvival, "Clean screen (hide monster static and vignettes)", "clean")

    local settings = window:Tab({Name = "Settings", Icon = icon("settings")})
    local scriptSection = settings:Section({Title = "Script", Column = 1})
    flagToggle(scriptSection, "Anti AFK (on by default)", "antiafk")
    scriptSection:Button({Text = "Server hop (checked)", Callback = function()
        if not alive then return end
        local ok, message = serverHop(notify)
        if not ok then notify(message) end
    end})
    scriptSection:Button({Text = "Rejoin this server", Callback = function()
        if not alive then return end
        rejoin()
    end})
    scriptSection:Button({Text = "Unload (restore everything)", Callback = function() unload() end})
end)

if not started then
    pcall(unload)
    warn("Lethal Ape utilities failed to start: " .. tostring(startupError))
    return
end

getgenv().SnowyStudiosUnload = unload

getgenv().LethalApe = { shopOpen = openShop, shopClose = closeShop, shopVisible = shopVisible,
    farm = function()
        local _, root = localHumanoid()
        local monster, distance = nil, nil
        if root then monster, distance = nearestMonster(root.Position) end
        return string.format("on=%s state=%s zone=%s held=%d collected=%d sold=%d lastFail=%s monster=%s",
            tostring(farmOpts.farm), FarmInfo.State, FarmInfo.Zone, heldScraps(), FarmInfo.Collected,
            FarmInfo.Sold, tostring(FarmInfo.LastFail),
            monster and string.format("%s %d", monster, math.floor(distance)) or "-")
    end,
    log = function() return table.concat(history, "\n") end }
writeConsole("[LethalApe] loaded for 117713779364528")

