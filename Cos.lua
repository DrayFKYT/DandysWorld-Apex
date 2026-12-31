local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer
local Workspace = game:GetService("Workspace")
local camera = Workspace.CurrentCamera

-- State Management
local ScentToggled, AggressionToggled, CowerToggled, ESPEnabled = false, false, false, false
local InfiniteStaminaToggled, InfiniteOxygenToggled, InfiniteMoistureToggled = false, false, false
local AlwaysClimberToggled = false 
local AlwaysShowOnMap = false
local WalkEnabled, SprintEnabled, FlyEnabled, SwimEnabled = false, false, false, false
local WalkSpeedValue, SprintSpeedValue, FlySpeedValue = 16, 16, 16
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local localPlayer = Players.LocalPlayer

local TeleportToggled = false
local InputConnection = nil
local MiniMapToggled = false
local MiniMapHeartbeat = nil
-- stop out of bounds damage
local remote = game:GetService("ReplicatedStorage").Remotes.OutOfBoundsSelfDamage
local parent = remote.Parent

if parent then
	remote:Destroy()
end
-- Helper function to safely apply the setting to a player
local function ApplyMiniMapVisibility(p)
    if p == game:GetService("Players").LocalPlayer then return end
    
    local settingsFolder = p:WaitForChiFriendsld("Settings", 5)
    if settingsFolder then
        local minimapVisibility = settingsFolder:WaitForChild("MinimapVisibility", 5)
        if minimapVisibility then
            minimapVisibility.Value = MiniMapToggled and "Everyone" or "Default" 
        end
    end
end
-- Exploit Fly State (New)
local ExploitFlyEnabled = false
local ExploitFlySpeed = 75
local currentFlyPosition = nil
local flyInputs = { W = false, A = false, S = false, D = false, Space = false, LeftShift = false }

local GuiVisible = true
local KeenInitialized = false
local HideGuiKey = Enum.KeyCode.P

-- Remotes
local Remotes = ReplicatedStorage:WaitForChild("Remotes", 10)
local StateAilmentRemote = Remotes and Remotes:FindFirstChild("StateAilment")
local HideScentRemote = Remotes and Remotes:FindFirstChild("HideScent")

----------------------------------------------------------------
-- EXPLOIT FLY INPUT HANDLING
----------------------------------------------------------------
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if flyInputs[input.KeyCode.Name] ~= nil then
        flyInputs[input.KeyCode.Name] = true
    end
end)

UserInputService.InputEnded:Connect(function(input, gameProcessed)
    if flyInputs[input.KeyCode.Name] ~= nil then
        flyInputs[input.KeyCode.Name] = false
    end
end)

----------------------------------------------------------------
-- STAFF DETECTOR (ALWAYS ON)
----------------------------------------------------------------
local permissionPaths = {
    "Settings.Permissions.Admin",
    "Settings.Permissions.CommunityManager",
    "Settings.Permissions.Developer",
    "Settings.Permissions.Staff",
    "Settings.Permissions.Contributor",
    "Settings.Permissions.Translator",
    "Settings.Permissions.Tester"
}

local function checkPlayer(player)
    if player == LocalPlayer then return end
    
    for _, path in ipairs(permissionPaths) do
        local current = player
        local parts = string.split(path, ".")
        local found = true
        
        for _, part in ipairs(parts) do
            current = current:FindFirstChild(part)
            if not current then
                found = false
                break
            end
        end
        
        if found and current:IsA("BoolValue") and current.Value == true then
            LocalPlayer:Kick("Staff/Admin presence detected: " .. player.Name)
            return true
        end
    end
    return false
end

Players.PlayerAdded:Connect(checkPlayer)
for _, player in ipairs(Players:GetPlayers()) do
    task.spawn(checkPlayer, player)
end

----------------------------------------------------------------
-- HEARTBEAT / RENDER LOOP
----------------------------------------------------------------

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

local lastAlwaysClimberState = nil

-- Infinite Stamina: keep the game's real stamina tracker full every frame
-- instead of writing huge st (max stamina) / sr (stamina regen) attributes.
local function CallGameWithRegularIdentity(fn, ...)
    local getIdentity = getidentity or getthreadidentity
    local setIdentity = setidentity or setthreadidentity
    local restoreIdentity = nil
    if type(getIdentity) == "function" and type(setIdentity) == "function" then
        local okId, current = pcall(getIdentity)
        if okId and type(current) == "number" and current > 2 and pcall(setIdentity, 2) then
            restoreIdentity = current
        end
    end
    local results = table.pack(pcall(fn, ...))
    if restoreIdentity then
        pcall(setIdentity, restoreIdentity)
    end
    return table.unpack(results, 1, results.n)
end

local function GetStaminaTracker(character)
    if not character then
        return nil
    end
    local folder = ReplicatedStorage:FindFirstChild("_replicationFolder")
    local module = folder and folder:FindFirstChild("StaminaTracker")
    if not module then
        return nil
    end
    local ok, trackerModule = CallGameWithRegularIdentity(require, module)
    if not ok or type(trackerModule) ~= "table" or type(trackerModule.GetTracker) ~= "function" then
        return nil
    end
    local okGet, tracker = CallGameWithRegularIdentity(trackerModule.GetTracker, character)
    if okGet and type(tracker) == "table" then
        return tracker
    end
    return nil
end

-- Clean up values left by the old st/sr override if this session still has
-- them, using the species' own cached stamina definition.
local function CleanupLegacyStaminaAttributes(character, data)
    if not data then
        return
    end
    local okSt, st = pcall(function()
        return data:GetAttribute("st")
    end)
    local okSr, sr = pcall(function()
        return data:GetAttribute("sr")
    end)
    local hugeSt = okSt and type(st) == "number" and st >= 1e11
    local hugeSr = okSr and type(sr) == "number" and sr >= 1e11
    if not (hugeSt or hugeSr) then
        return
    end
    local tracker = GetStaminaTracker(character)
    local charData = tracker and (tracker.Data or (tracker.CharacterClass and tracker.CharacterClass.CharacterData))
    local species = charData and charData.Species
    local morph = charData and charData.Morph
    if not (charData and species and type(charData.GetAllCachedData) == "function") then
        return
    end
    local okAll, cached = CallGameWithRegularIdentity(charData.GetAllCachedData, charData, species, morph)
    if not okAll or type(cached) ~= "table" then
        return
    end
    if hugeSt and type(cached.Stamina) == "number" then
        pcall(function()
            data:SetAttribute("st", cached.Stamina)
        end)
    end
    if hugeSr and type(cached.StaminaRegen) == "number" then
        pcall(function()
            data:SetAttribute("sr", cached.StaminaRegen)
        end)
    end
    -- Clamp the live pool back to the restored maximum so the old huge value
    -- does not linger in the tracker when Infinite Stamina is off.
    CallGameWithRegularIdentity(tracker.Increment, tracker, 0)
end

local function EnforceInfiniteStamina(character, data)
    if not InfiniteStaminaToggled then
        return
    end
    local tracker = GetStaminaTracker(character)
    if not tracker then
        return
    end
    -- Do not skip when Enabled is false: the game disables the tracker while
    -- sprinting, and stamina still needs to stay full then.
    local okMax, maxStamina = CallGameWithRegularIdentity(tracker.GetMaxStamina, tracker)
    if not okMax or type(maxStamina) ~= "number" then
        return
    end
    local okCurrent, current = pcall(function()
        return tracker.Stamina
    end)
    if (not okCurrent or type(current) ~= "number") and type(tracker.GetStamina) == "function" then
        okCurrent, current = CallGameWithRegularIdentity(tracker.GetStamina, tracker)
    end
    if not okCurrent or type(current) ~= "number" then
        return
    end
    if current < maxStamina - 0.001 then
        CallGameWithRegularIdentity(tracker.Increment, tracker, maxStamina - current)
    elseif current > maxStamina + 0.001 then
        -- Maximum drifts down with age/stats; clamp back to full.
        CallGameWithRegularIdentity(tracker.Increment, tracker, 0)
    end
end

RunService.Heartbeat:Connect(function()
    -- Admin Check
    for _, player in ipairs(Players:GetPlayers()) do
        if checkPlayer(player) then break end
    end

    -- Attribute Enforcement
    local char = LocalPlayer.Character
    local data = char and char:FindFirstChild("Data")
    
    -- Always Climber Enforcement
    local charactersFolder = workspace:FindFirstChild("Characters")
    if charactersFolder then
        local playerFolder = charactersFolder:FindFirstChild(LocalPlayer.Name)
        local climberData = playerFolder and playerFolder:FindFirstChild("Data")
        if climberData then
            if AlwaysClimberToggled then
                -- Runs every frame when toggled on
                climberData:SetAttribute("Climber", true)
            else
                -- Runs only 1 time when toggled off (or when state changes to false)
                if lastAlwaysClimberState ~= false then
                    climberData:SetAttribute("Climber", false)
                end
            end
            lastAlwaysClimberState = AlwaysClimberToggled
        end
    end

    if data then
        CleanupLegacyStaminaAttributes(char, data)
    end
    if InfiniteStaminaToggled then
        EnforceInfiniteStamina(char, data)
    end

    if not data then return end

    -- Check if the toggle is true AND the Oxygen attribute exists
    if InfiniteOxygenToggled then 
        data:SetAttribute("Oxygen", 999999999999) 
    end
    
    -- Check if the toggle is true AND the Moisture attribute exists
    if InfiniteMoistureToggled then 
        data:SetAttribute("Moisture", 999999999999) 
    end

    
    if WalkEnabled then data:SetAttribute("s", WalkSpeedValue) end
    if SprintEnabled then data:SetAttribute("ss", SprintSpeedValue) end
    if FlyEnabled then data:SetAttribute("fs", FlySpeedValue) end
end)
task.spawn(function()
    while true do
        if CowerToggled and StateAilmentRemote then
            StateAilmentRemote:FireServer("Cower")
        end
        task.wait(8)
    end
end)

task.spawn(function()
    while true do
        if AggressionToggled and StateAilmentRemote then
            StateAilmentRemote:FireServer("Aggression")
        end
        task.wait(8)
    end
end)

task.spawn(function()
    while true do
        if ScentToggled and HideScentRemote then
            HideScentRemote:FireServer(true)
        end
        task.wait(5)
    end
end)
-- Exploit Fly Logic (CFrame Based)
RunService.RenderStepped:Connect(function(deltaTime)
    if not ExploitFlyEnabled then return end

    local character = LocalPlayer.Character
    if not character then return end

    local root = character.PrimaryPart or character:FindFirstChild("HumanoidRootPart")
    if not root then return end
    
    if not currentFlyPosition then
        currentFlyPosition = root.Position
    end

    local moveVector = Vector3.zero

    if flyInputs.W then moveVector += camera.CFrame.LookVector end
    if flyInputs.S then moveVector -= camera.CFrame.LookVector end
    if flyInputs.D then moveVector += camera.CFrame.RightVector end
    if flyInputs.A then moveVector -= camera.CFrame.RightVector end
    if flyInputs.Space then moveVector += Vector3.new(0, 1, 0) end
    if flyInputs.LeftShift then moveVector -= Vector3.new(0, 1, 0) end

    if moveVector.Magnitude > 0 then
        moveVector = moveVector.Unit
    end

    local translation = moveVector * ExploitFlySpeed * deltaTime
    currentFlyPosition += translation
    
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    root.CFrame = CFrame.new(currentFlyPosition) * root.CFrame.Rotation
end)



----------------------------------------------------------------
-- UI CONSTRUCTION
----------------------------------------------------------------

local function CreateCompactUI()
    local pg = LocalPlayer:WaitForChild("PlayerGui")
    if pg:FindFirstChild("AlwaysKeenFinal") then pg.AlwaysKeenFinal:Destroy() end

    local ScreenGui = Instance.new("ScreenGui", pg)
    ScreenGui.Name = "AlwaysKeenFinal"
    ScreenGui.ResetOnSpawn = false

    local Main = Instance.new("Frame", ScreenGui)
    Main.BackgroundColor3 = Color3.fromRGB(30, 31, 35)
    Main.Position = UDim2.new(0.5, -150, 0.5, -200)
    Main.Size = UDim2.new(0, 300, 0, 420) 
    Main.ClipsDescendants = true
    Main.Active = true
    Instance.new("UICorner", Main).CornerRadius = UDim.new(0, 12)

    local Header = Instance.new("Frame", Main)
    Header.Size = UDim2.new(1, 0, 0, 45)
    Header.BackgroundColor3 = Color3.fromRGB(40, 41, 46)
    Instance.new("UICorner", Header).CornerRadius = UDim.new(0, 12)

    local Title = Instance.new("TextLabel", Header)
    Title.Text = "Drk_Duck Hub <font color='#55ff7f'>+</font>"
    Title.RichText = true
    Title.TextColor3 = Color3.new(1, 1, 1)
    Title.Font = Enum.Font.GothamBold
    Title.TextSize = 14
    Title.Position = UDim2.new(0, 15, 0.35, 0)
    Title.Size = UDim2.new(0.6, 0, 0.5, 0)
    Title.AnchorPoint = Vector2.new(0, 0.5)
    Title.TextXAlignment = Enum.TextXAlignment.Left
    Title.BackgroundTransparency = 1

    local Subtitle = Instance.new("TextLabel", Header)
    Subtitle.Text = "Press [P] to hide gui"
    Subtitle.TextColor3 = Color3.fromRGB(150, 150, 155)
    Subtitle.Font = Enum.Font.GothamMedium
    Subtitle.TextSize = 10
    Subtitle.Position = UDim2.new(0, 15, 0.7, 0)
    Subtitle.Size = UDim2.new(0.6, 0, 0.3, 0)
    Subtitle.AnchorPoint = Vector2.new(0, 0.5)
    Subtitle.TextXAlignment = Enum.TextXAlignment.Left
    Subtitle.BackgroundTransparency = 1

    local Container = Instance.new("ScrollingFrame", Main)
    Container.Position = UDim2.new(0, 0, 0, 50)
    Container.Size = UDim2.new(1, 0, 1, -80)
    Container.BackgroundTransparency = 1
    Container.ScrollBarThickness = 3
    Container.ScrollBarImageColor3 = Color3.fromRGB(85, 255, 127)
    Container.CanvasSize = UDim2.new(0, 0, 0, 700)
    
    local List = Instance.new("UIListLayout", Container)
    List.Padding = UDim.new(0, 8)
    List.HorizontalAlignment = Enum.HorizontalAlignment.Center

    local function CreateToggle(name, callback)
        local Btn = Instance.new("TextButton", Container)
        Btn.Size = UDim2.new(0.92, 0, 0, 38)
        Btn.BackgroundColor3 = Color3.fromRGB(38, 39, 44)
        Btn.Text = ""
        Instance.new("UICorner", Btn)
        
        local Label = Instance.new("TextLabel", Btn)
        Label.Text = name
        Label.TextColor3 = Color3.fromRGB(200, 200, 205)
        Label.Font = Enum.Font.GothamMedium
        Label.TextSize = 13
        Label.Position = UDim2.new(0, 12, 0.5, 0)
        Label.Size = UDim2.new(0.6, 0, 1, 0)
        Label.AnchorPoint = Vector2.new(0, 0.5)
        Label.TextXAlignment = Enum.TextXAlignment.Left
        Label.BackgroundTransparency = 1

        local StatusBG = Instance.new("Frame", Btn)
        StatusBG.Size = UDim2.new(0, 30, 0, 16)
        StatusBG.Position = UDim2.new(1, -12, 0.5, 0)
        StatusBG.AnchorPoint = Vector2.new(1, 0.5)
        StatusBG.BackgroundColor3 = Color3.fromRGB(60, 60, 65)
        Instance.new("UICorner", StatusBG).CornerRadius = UDim.new(1, 0)

        local active = false
        Btn.MouseButton1Click:Connect(function()
            active = not active
            TweenService:Create(StatusBG, TweenInfo.new(0.2), {BackgroundColor3 = active and Color3.fromRGB(85, 255, 127) or Color3.fromRGB(60, 60, 65)}):Play()
            callback(active)
        end)
    end

    local function CreateInputWithToggle(name, placeholder, toggleCallback, valueCallback)
        local Row = Instance.new("Frame", Container)
        Row.Size = UDim2.new(0.92, 0, 0, 38)
        Row.BackgroundColor3 = Color3.fromRGB(38, 39, 44)
        Instance.new("UICorner", Row)

        local Label = Instance.new("TextLabel", Row)
        Label.Text = name
        Label.TextColor3 = Color3.fromRGB(200, 200, 205)
        Label.Font = Enum.Font.GothamMedium
        Label.TextSize = 13
        Label.Position = UDim2.new(0, 12, 0.5, 0)
        Label.Size = UDim2.new(0.5, 0, 1, 0)
        Label.AnchorPoint = Vector2.new(0, 0.5)
        Label.TextXAlignment = Enum.TextXAlignment.Left
        Label.BackgroundTransparency = 1

        local Box = Instance.new("TextBox", Row)
        Box.Size = UDim2.new(0, 50, 0, 24)
        Box.Position = UDim2.new(1, -45, 0.5, 0)
        Box.AnchorPoint = Vector2.new(1, 0.5)
        Box.BackgroundColor3 = Color3.fromRGB(25, 26, 30)
        Box.TextColor3 = Color3.new(1, 1, 1)
        Box.PlaceholderText = placeholder
        Box.Text = ""
        Box.Font = Enum.Font.GothamBold
        Box.TextSize = 11
        Instance.new("UICorner", Box)

        local Check = Instance.new("TextButton", Row)
        Check.Size = UDim2.new(0, 24, 0, 24)
        Check.Position = UDim2.new(1, -10, 0.5, 0)
        Check.AnchorPoint = Vector2.new(1, 0.5)
        Check.BackgroundColor3 = Color3.fromRGB(60, 60, 65)
        Check.Text = ""
        Instance.new("UICorner", Check)

        local active = false
        Check.MouseButton1Click:Connect(function()
            active = not active
            Check.BackgroundColor3 = active and Color3.fromRGB(85, 255, 127) or Color3.fromRGB(60, 60, 65)
            toggleCallback(active)
        end)

        Box.FocusLost:Connect(function()
            local n = tonumber(Box.Text)
            if n then valueCallback(n) end
        end)
    end

	CreateToggle("[J] Instant Menu", function(s)
		TeleportToggled = s
		
		if TeleportToggled then
			-- Listen for the key press only while the toggle is active
			if not InputConnection then
				InputConnection = UserInputService.InputBegan:Connect(function(input, gameProcessed)
					-- Ignore key presses if the player is typing in chat or a menu
					if gameProcessed then return end
					
					-- Check if the pressed key is 'J'
					if input.KeyCode == Enum.KeyCode.J then
						local character = localPlayer.Character
						local rootPart = character and character:FindFirstChild("HumanoidRootPart")
						
						if rootPart then
							-- Run the movement loop on a separate thread so it doesn't freeze the script
							task.spawn(function()
								local duration = 1
								local startTime = os.clock()
								local speed = 1111111
								
								-- Continuously adjust CFrame downwards for 2 seconds
								while os.clock() - startTime < duration and TeleportToggled do
									-- Run on every physics frame update
									local deltaTime = task.wait() 
									
									-- Move the CFrame straight down relative to world space
									rootPart.CFrame = rootPart.CFrame * CFrame.new(0, -(speed * deltaTime), 0)
								end
							end)
						end
					end
				end)
			end
		else
			-- Disconnect the key listener cleanly when toggled off
			if InputConnection then
				InputConnection:Disconnect()
				InputConnection = nil
			end
		end
	end)

	-- Outline ESP LocalScript for "Creatures But You Have ESP"
    -- Place in StarterPlayerScripts
    -- Same data sources as BoxESP.lua, but instead of a 2D screen-space box,
    -- this draws a true mesh outline (Highlight) around each creature and a
    -- floating info panel (BillboardGui) that lives in 3D space and scales
    -- with distance, instead of stacked 2D labels.

    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")

    local player = Players.LocalPlayer
    local camera = workspace.CurrentCamera
    local charactersFolder = workspace:WaitForChild("Characters")

    -- ============ CONFIG ============
    local OUTLINE_COLOR = Color3.fromRGB(255, 60, 60)
    local AGGRO_COLOR = Color3.fromRGB(255, 165, 0)
    local OUTLINE_FILL_TRANSPARENCY = 1 -- 1 = no fill, pure outline. Lower it (e.g. 0.85) for a faint glow fill.

    local MAX_DISTANCE = 1500 -- studs

    local SHOW_HEALTH_BAR = true
    local HEALTH_BAR_FILL_COLOR = Color3.fromRGB(60, 220, 60)
    local HEALTH_BAR_LOW_COLOR = Color3.fromRGB(220, 60, 60)
    local HEALTH_BAR_BG_COLOR = Color3.fromRGB(40, 40, 40)

    -- Distance based scaling for the floating info panel
    local BASE_PANEL_WIDTH, BASE_PANEL_HEIGHT = 220, 90 -- default (max) size
    local NEAR_RANGE = 200 -- studs; panel stays at full/default size within this range
    local MIN_SCALE = 0.30 -- never shrinks smaller than this, no matter how far
    local FALLOFF_POWER = 1 -- higher = shrinks harder/faster past NEAR_RANGE

    -- espData[model] = {
    --   highlight, billboard, playerLabel, nameLabel, traitsLabel,
    --   healthBarBg, healthBarFill, healthText, maxHealth, lastSpecies
    -- }
    local espData = {}

    -- Reads an attribute, falling back to a child instance's .Value if the attribute isn't set
    local function readValue(instance, name)
        local attr = instance:GetAttribute(name)
        if attr ~= nil then
            return attr
        end
        local child = instance:FindFirstChild(name)
        if child and child:IsA("ValueBase") then
            return child.Value
        end
        return nil
    end

    -- Pulls trait letters ("H/S") and aggression flag out of the Ailments folder's ATTRIBUTES
    local function getAilmentsInfo(ailmentsFolder)
        local traitLetters = {}
        local isAggressive = false

        if ailmentsFolder then
            for attrName, attrValue in pairs(ailmentsFolder:GetAttributes()) do
                local lowerName = string.lower(attrName)

                if string.find(lowerName, "trait") then
                    local base = attrName:gsub("[Tt][Rr][Aa][Ii][Tt]$", "")
                    if base == "" then
                        base = attrName
                    end
                    table.insert(traitLetters, string.upper(string.sub(base, 1, 1)))
                elseif string.find(lowerName, "aggro") or string.find(lowerName, "aggress") then
                    isAggressive = (attrValue ~= false)
                end
            end
        end

        return table.concat(traitLetters, "/"), isAggressive
    end

    local function createEntry(model)
        -- ---- True outline through walls ----
        local highlight = Instance.new("Highlight")
        highlight.Name = "ESP_Outline"
        highlight.FillTransparency = OUTLINE_FILL_TRANSPARENCY
        highlight.OutlineTransparency = 0
        highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        highlight.FillColor = OUTLINE_COLOR
        highlight.OutlineColor = OUTLINE_COLOR
        highlight.Adornee = model
        highlight.Parent = model

        -- ---- Floating info panel ----
        local billboard = Instance.new("BillboardGui")
        billboard.Name = "ESP_Info"
        billboard.Adornee = model
        billboard.AlwaysOnTop = true
        billboard.Size = UDim2.fromOffset(BASE_PANEL_WIDTH, BASE_PANEL_HEIGHT)
        billboard.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
        billboard.Parent = model

        local container = Instance.new("Frame")
        container.BackgroundTransparency = 1
        container.Size = UDim2.fromScale(1, 1)
        container.Parent = billboard

        local playerLabel = Instance.new("TextLabel")
        playerLabel.Name = "PlayerLabel"
        playerLabel.BackgroundTransparency = 1
        playerLabel.Font = Enum.Font.GothamBold
        playerLabel.TextSize = 15
        playerLabel.TextColor3 = Color3.fromRGB(120, 200, 255)
        playerLabel.TextStrokeTransparency = 0.3
        playerLabel.Size = UDim2.new(1, 0, 0.2, 0)
        playerLabel.Position = UDim2.new(0, 0, 0, 0)
        playerLabel.Text = ""
        playerLabel.Parent = container

        local nameLabel = Instance.new("TextLabel")
        nameLabel.Name = "NameLabel"
        nameLabel.BackgroundTransparency = 1
        nameLabel.Font = Enum.Font.GothamBold
        nameLabel.TextSize = 16
        nameLabel.TextColor3 = Color3.new(1, 1, 1)
        nameLabel.TextStrokeTransparency = 0.3
        nameLabel.Size = UDim2.new(1, 0, 0.222, 0)
        nameLabel.Position = UDim2.new(0, 0, 0.2, 0)
        nameLabel.Text = ""
        nameLabel.Parent = container

        local traitsLabel = Instance.new("TextLabel")
        traitsLabel.Name = "TraitsLabel"
        traitsLabel.BackgroundTransparency = 1
        traitsLabel.Font = Enum.Font.Gotham
        traitsLabel.TextSize = 13
        traitsLabel.TextColor3 = Color3.fromRGB(255, 220, 100)
        traitsLabel.TextStrokeTransparency = 0.3
        traitsLabel.Size = UDim2.new(1, 0, 0.178, 0)
        traitsLabel.Position = UDim2.new(0, 0, 0.444, 0)
        traitsLabel.Text = ""
        traitsLabel.Parent = container

        local healthBarBg = Instance.new("Frame")
        healthBarBg.Name = "HealthBarBg"
        healthBarBg.BackgroundColor3 = HEALTH_BAR_BG_COLOR
        healthBarBg.BorderSizePixel = 0
        healthBarBg.Size = UDim2.new(1, 0, 0.089, 0)
        healthBarBg.Position = UDim2.new(0, 0, 0.689, 0)
        healthBarBg.Visible = SHOW_HEALTH_BAR
        healthBarBg.Parent = container

        local healthBarFill = Instance.new("Frame")
        healthBarFill.Name = "HealthBarFill"
        healthBarFill.BackgroundColor3 = HEALTH_BAR_FILL_COLOR
        healthBarFill.BorderSizePixel = 0
        healthBarFill.Size = UDim2.new(1, 0, 1, 0)
        healthBarFill.Parent = healthBarBg

        local healthText = Instance.new("TextLabel")
        healthText.Name = "HealthText"
        healthText.BackgroundTransparency = 1
        healthText.Font = Enum.Font.GothamBold
        healthText.TextSize = 12
        healthText.TextColor3 = Color3.new(1, 1, 1)
        healthText.TextStrokeTransparency = 0.3
        healthText.TextXAlignment = Enum.TextXAlignment.Center
        healthText.Size = UDim2.new(1, 0, 0.156, 0)
        healthText.Position = UDim2.new(0, 0, 0.811, 0)
        healthText.Text = ""
        healthText.Visible = SHOW_HEALTH_BAR
        healthText.Parent = container

        return {
            highlight = highlight,
            billboard = billboard,
            playerLabel = playerLabel,
            nameLabel = nameLabel,
            traitsLabel = traitsLabel,
            healthBarBg = healthBarBg,
            healthBarFill = healthBarFill,
            healthText = healthText,
            maxHealth = nil,
            lastSpecies = nil,
        }
    end

    local function destroyEntry(model)
        local data = espData[model]
        if data then
            if data.highlight then data.highlight:Destroy() end
            if data.billboard then data.billboard:Destroy() end
            espData[model] = nil
        end
    end

    local function updateEntry(model, data)
        if not model or not model.Parent then
            destroyEntry(model)
            return
        end

        local dataFolder = model:FindFirstChild("Data")
        local ailmentsFolder = model:FindFirstChild("Ailments")

        local health = dataFolder and readValue(dataFolder, "h") or 0
        local species = (dataFolder and readValue(dataFolder, "Species")) or model.Name
        local venStage = dataFolder and readValue(dataFolder, "vt")

        -- Max health now comes straight from the "mh" attribute (or ValueBase child)
        -- living next to "h" in the Data folder. Fall back to the old "track the
        -- highest health seen" behavior only if mh isn't present on a creature yet,
        -- so nothing breaks for anything that hasn't been updated with mh.
        local mh = dataFolder and readValue(dataFolder, "mh")
        local maxHealth
        if mh ~= nil and mh > 0 then
            maxHealth = mh
            data.maxHealth = mh
            data.lastSpecies = species
        else
            if data.lastSpecies ~= species then
                data.lastSpecies = species
                data.maxHealth = health
            end
            if health > (data.maxHealth or 0) then
                data.maxHealth = health
            end
            maxHealth = math.max(data.maxHealth or 1, 1)
        end

        local traitsText, isAggressive = getAilmentsInfo(ailmentsFolder)

        local cf, size = model:GetBoundingBox()

        -- Use whichever is closer: the camera, or your own creature — so scaling
        -- still feels right even if your camera is zoomed/panned away from you.
        local camDistance = (camera.CFrame.Position - cf.Position).Magnitude
        local distance = camDistance

        local myCreatureModel = charactersFolder:FindFirstChild(player.Name)
        if myCreatureModel and myCreatureModel ~= model and myCreatureModel:IsA("Model") then
            local ok, myPos = pcall(function()
                return myCreatureModel:GetPivot().Position
            end)
            if ok and myPos then
                local ownDistance = (myPos - cf.Position).Magnitude
                distance = math.min(camDistance, ownDistance)
            end
        end

        if distance > MAX_DISTANCE then
            data.billboard.Enabled = false
            data.highlight.Enabled = false
            return
        end
        data.billboard.Enabled = true
        data.highlight.Enabled = true

        -- Outline color reacts to aggression
        local color = isAggressive and AGGRO_COLOR or OUTLINE_COLOR
        data.highlight.OutlineColor = color
        data.highlight.FillColor = color

        -- Keep the panel hovering just above the creature's actual size
        data.billboard.StudsOffsetWorldSpace = Vector3.new(0, size.Y * 0.5 + 1.5, 0)

        -- Full/default size within NEAR_RANGE, then shrinks more aggressively
        -- the farther out the creature is — never scales UP past default, only down.
        local scale
        if distance <= NEAR_RANGE then
            scale = 1
        else
            scale = math.clamp((NEAR_RANGE / distance) ^ FALLOFF_POWER, MIN_SCALE, 1)
        end
        data.billboard.Size = UDim2.fromOffset(BASE_PANEL_WIDTH * scale, BASE_PANEL_HEIGHT * scale)

        data.playerLabel.TextSize = math.max(10, math.floor(15 * scale))
        data.nameLabel.TextSize = math.max(10, math.floor(16 * scale))
        data.traitsLabel.TextSize = math.max(9, math.floor(13 * scale))
        data.healthText.TextSize = math.max(9, math.floor(12 * scale))

        -- Player display name lookup
        local rawName = model.Name:gsub("^@", "")
        local displayName = rawName
        local ok, players = pcall(function()
            return game:GetService("Players"):GetPlayers()
        end)
        if ok and players then
            for _, plr in ipairs(players) do
                if plr.Name == rawName then
                    displayName = plr.DisplayName
                    break
                end
            end
        end

        data.playerLabel.Text = displayName
        data.nameLabel.Text = species .. (isAggressive and "  ⚠" or "")

        local venText = venStage ~= nil and ("Ven " .. tostring(venStage)) or ""
        local aggroText = isAggressive and "Aggressive" or ""
        local parts = {}
        if traitsText ~= "" then table.insert(parts, traitsText) end
        if aggroText ~= "" then table.insert(parts, aggroText) end
        if venText ~= "" then table.insert(parts, venText) end
        data.traitsLabel.Text = table.concat(parts, "  |  ")
        data.traitsLabel.TextColor3 = isAggressive and AGGRO_COLOR or Color3.fromRGB(255, 220, 100)

        if SHOW_HEALTH_BAR then
            local pct = math.clamp(health / maxHealth, 0, 1)
            data.healthBarFill.Size = UDim2.new(pct, 0, 1, 0)
            data.healthBarFill.BackgroundColor3 = pct <= 0.25 and HEALTH_BAR_LOW_COLOR or HEALTH_BAR_FILL_COLOR
            data.healthText.Text = string.format("%d/%d", math.floor(health), math.floor(maxHealth))
        end
    end

    -- ============ TOGGLE ============
    CreateToggle("Outline ESP", function(s) ESPEnabled = s end)

    -- ============ MAIN HEARTBEAT LOOP ============
    RunService.Heartbeat:Connect(function()
        if not ESPEnabled then
            for _, data in pairs(espData) do
                data.billboard.Enabled = false
                data.highlight.Enabled = false
            end
            return
        end
        local seen = {}
        for _, model in ipairs(charactersFolder:GetChildren()) do
            if model:IsA("Model") and model.Name:gsub("^@", "") ~= player.Name then
                seen[model] = true
                if not espData[model] then
                    espData[model] = createEntry(model)
                end
                updateEntry(model, espData[model])
            end
        end
        for model in pairs(espData) do
            if not seen[model] then
                destroyEntry(model)
            end
        end
    end)


	CreateToggle("Minimap Esp", function(s)
		MiniMapToggled = s
		
		if MiniMapToggled then
			-- Start forcing the update on Heartbeat if it isn't running already
			if not MiniMapHeartbeat then
				MiniMapHeartbeat = RunService.Heartbeat:Connect(function()
					-- This loops through every player constantly every single frame
					for _, p in pairs(Players:GetPlayers()) do
						if p ~= localPlayer then
							local settingsFolder = p:FindFirstChild("Settings")
							if settingsFolder then
								local minimapVisibility = settingsFolder:FindFirstChild("MinimapVisibility")
								
								-- Force the value to "Everyone" if it gets changed back
								if minimapVisibility and minimapVisibility.Value ~= "Everyone" then
									minimapVisibility.Value = "Everyone"
								end
							end
						end
					end
				end)
			end
		else
			-- Completely kill the loop when the toggle is turned off
			if MiniMapHeartbeat then
				MiniMapHeartbeat:Disconnect()
				MiniMapHeartbeat = nil
			end
			
			-- Reset players back to Default one final time
			for _, p in pairs(Players:GetPlayers()) do
				if p ~= localPlayer then
					local settingsFolder = p:FindFirstChild("Settings")
					local minimapVisibility = settingsFolder and settingsFolder:FindFirstChild("MinimapVisibility")
					if minimapVisibility then
						minimapVisibility.Value = "Default"
					end
				end
			end
		end
	end)
    CreateToggle("Always Wall Climber", function(s) AlwaysClimberToggled = s end)
    CreateToggle("Infinite Oxygen", function(s) InfiniteOxygenToggled = s end)
    CreateToggle("Infinite Moisture", function(s) InfiniteMoistureToggled = s end)
	CreateToggle("Infinite Stamina", function(s) InfiniteStaminaToggled = s end)
    CreateToggle("Hide Scent", function(s) ScentToggled = s end)
    CreateToggle("Always Agro", function(s) AggressionToggled = s end)
    CreateToggle("Always Cower", function(s) CowerToggled = s end)

    CreateInputWithToggle("Walk/Swim Speed", "16", function(s) WalkEnabled = s end, function(v) WalkSpeedValue = v end)
    CreateInputWithToggle("Sprint Speed", "16", function(s) SprintEnabled = s end, function(v) SprintSpeedValue = v end)
    CreateInputWithToggle("Fly Speed", "16", function(s) FlyEnabled = s end, function(v) FlySpeedValue = v end)
    
    -- New Exploit Fly Toggle and Speed Input
    CreateInputWithToggle("Exploit Fly", "75", function(s) 
        ExploitFlyEnabled = s 
        if not s then currentFlyPosition = nil end
    end, function(v) 
        ExploitFlySpeed = v 
    end)

    local Footer = Instance.new("TextLabel", Main)
    Footer.Text = "By: Drk_Duck"
    Footer.TextColor3 = Color3.fromRGB(120, 120, 125)
    Footer.Font = Enum.Font.GothamMedium
    Footer.TextSize = 11
    Footer.Size = UDim2.new(1, 0, 0, 25)
    Footer.Position = UDim2.new(0, 0, 1, 0)
    Footer.AnchorPoint = Vector2.new(0, 1)
    Footer.BackgroundTransparency = 1

    local dragStart, startPos, dragging
    Header.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = true; dragStart = i.Position; startPos = Main.Position end end)
    UserInputService.InputChanged:Connect(function(i) if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then local delta = i.Position - dragStart; Main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y) end end)
    UserInputService.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end end)
    UserInputService.InputBegan:Connect(function(i, gpe) if not gpe and i.KeyCode == HideGuiKey then Main.Visible = not Main.Visible end end)
end

CreateCompactUI()