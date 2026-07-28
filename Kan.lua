-- โหลด Rayfield Library
local Rayfield = loadstring(game:HttpGet('https://sirius.menu/rayfield'))()

-- ดึงบริการพื้นฐาน
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

----------------------------------------------------
-- ⚙️ VARIABLES & CONFIGURATIONS
----------------------------------------------------
-- ค่าพื้นฐานตัวละคร
local DEFAULT_SPEED = 16
local DEFAULT_JUMP = 50

-- System 1 Status
local speedEnabled = false
local speedMultiplier = 1
local jumpEnabled = false
local jumpMultiplier = 1

local safetyEnabled = false
local healthThreshold = 15
local flyHeight = 150
local spinSpeed = 30

local isEmergencyActive = false
local bodyVelocity = nil
local bodyGyro = nil

-- System 2 Status (PVP Controls)
local targetLockEnabled = false
local pvpMaxDistance = 500 -- ระยะการยิง/ตรวจจับ (ปรับได้ 100 - 1500)
local aimHeadOnly = false   -- โหมดยิงเข้าหัว
local wallbangEnabled = false -- โหมดยิงทะลุกำแพง

local hitboxEnabled = false
local hitboxSize = 10
local originalSizes = {}

local espEnabled = false
local espHighlights = {}

----------------------------------------------------
-- 🛠️ SYSTEM 1: CHARACTER FUNCTIONS
----------------------------------------------------
local function updatePlayerStats()
    if isEmergencyActive then return end
    local character = LocalPlayer.Character
    if character and character:FindFirstChild("Humanoid") then
        local humanoid = character.Humanoid
        humanoid.UseJumpPower = true
        humanoid.WalkSpeed = speedEnabled and (DEFAULT_SPEED * speedMultiplier) or DEFAULT_SPEED
        humanoid.JumpPower = jumpEnabled and (DEFAULT_JUMP * jumpMultiplier) or DEFAULT_JUMP
    end
end

local function startEmergencyFlight(hrp)
    if isEmergencyActive then return end
    isEmergencyActive = true
    
    if bodyVelocity then bodyVelocity:Destroy() end
    if bodyGyro then bodyGyro:Destroy() end
    
    bodyVelocity = Instance.new("BodyVelocity")
    bodyVelocity.MaxForce = Vector3.new(1e5, 1e5, 1e5)
    bodyVelocity.Velocity = Vector3.new(0, 50, 0)
    bodyVelocity.Parent = hrp
    
    local targetY = hrp.Position.Y + flyHeight
    task.spawn(function()
        while isEmergencyActive and hrp and hrp.Parent do
            if hrp.Position.Y < targetY then
                bodyVelocity.Velocity = Vector3.new(0, 40, 0)
            else
                bodyVelocity.Velocity = Vector3.new(0, 0, 0)
            end
            task.wait()
        end
    end)
    
    bodyGyro = Instance.new("BodyGyro")
    bodyGyro.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
    bodyGyro.CFrame = hrp.CFrame
    bodyGyro.Parent = hrp
    
    task.spawn(function()
        local angle = 0
        while isEmergencyActive and hrp and hrp.Parent do
            angle = (angle + spinSpeed) % 360
            bodyGyro.CFrame = CFrame.new(hrp.Position) * CFrame.Angles(0, math.rad(angle), 0)
            task.wait()
        end
    end)
    
    Rayfield:Notify({
        Title = "⚠️ Emergency Escape!",
        Content = "เลือดต่ำกว่ากำหนด! กำลังบินขึ้นฟ้าหนีออโต้...",
        Duration = 3,
        Image = 4483362458,
    })
end

local function stopEmergencyFlight()
    if not isEmergencyActive then return end
    isEmergencyActive = false
    
    if bodyVelocity then bodyVelocity:Destroy() bodyVelocity = nil end
    if bodyGyro then bodyGyro:Destroy() bodyGyro = nil end
    
    updatePlayerStats()
    
    Rayfield:Notify({
        Title = "✅ Safe Zone",
        Content = "เลือดฟื้นฟูแล้ว กลับสู่สภาวะปกติ",
        Duration = 3,
        Image = 4483362458,
    })
end

----------------------------------------------------
-- ⚔️ SYSTEM 2: PVP & AIMBOT / WALLBANG FUNCTIONS
----------------------------------------------------
-- ค้นหาผู้เล่นที่อยู่ใกล้ที่สุดตามระยะ (100 - 1500 Studs)
local function getClosestPlayer()
    local closestPlayer = nil
    local shortestDistance = pvpMaxDistance
    local myChar = LocalPlayer.Character
    
    if myChar and myChar:FindFirstChild("HumanoidRootPart") then
        local myPos = myChar.HumanoidRootPart.Position
        
        for _, player in pairs(Players:GetPlayers()) do
            if player ~= LocalPlayer and player.Character and player.Character:FindFirstChild("Humanoid") then
                if player.Character.Humanoid.Health > 0 then
                    -- เช็กตำแหน่ง Head หรือ HumanoidRootPart
                    local targetPart = player.Character:FindFirstChild("Head") or player.Character:FindFirstChild("HumanoidRootPart")
                    if targetPart then
                        local distance = (myPos - targetPart.Position).Magnitude
                        if distance < shortestDistance then
                            -- ถ้ายิงทะลุกำแพงปิดอยู่ ให้เช็กว่ามีกำแพงบังหรือไม่
                            if not wallbangEnabled then
                                local ray = Ray.new(myPos, (targetPart.Position - myPos).Unit * distance)
                                local hitPart = Workspace:FindPartOnWithIgnoreList(ray, {myChar})
                                if hitPart and hitPart:IsDescendantOf(player.Character) then
                                    shortestDistance = distance
                                    closestPlayer = player
                                end
                            else
                                -- ถ้ายิงทะลุกำแพงเปิดอยู่ ล็อกเป้าข้ามกำแพงได้ทันที
                                shortestDistance = distance
                                closestPlayer = player
                            end
                        end
                    end
                end
            end
        end
    end
    return closestPlayer
end

-- ระบบยิงทะลุกำแพง (ปรับแต่ง Collision ของศัตรูให้ยิงผ่านได้)
local function applyWallbangLogic()
    for _, player in pairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character then
            for _, part in pairs(player.Character:GetChildren()) do
                if part:IsA("BasePart") then
                    if wallbangEnabled then
                        part.CanCollide = false
                    end
                end
            end
        end
    end
end

-- อัปเดต Hitbox
local function updateHitbox()
    for _, player in pairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
            local hrp = player.Character.HumanoidRootPart
            if hitboxEnabled then
                if not originalSizes[hrp] then originalSizes[hrp] = hrp.Size end
                hrp.Size = Vector3.new(hitboxSize, hitboxSize, hitboxSize)
                hrp.Transparency = 0.7
                hrp.BrickColor = BrickColor.new("Really red")
                hrp.Material = Enum.Material.Neon
                hrp.CanCollide = false
            else
                if originalSizes[hrp] then
                    hrp.Size = originalSizes[hrp]
                    hrp.Transparency = 1
                    hrp.Material = Enum.Material.Plastic
                end
            end
        end
    end
end

-- อัปเดต ESP
local function updateESP()
    for _, player in pairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character then
            local char = player.Character
            if espEnabled and char:FindFirstChild("HumanoidRootPart") then
                if not espHighlights[player] then
                    local highlight = Instance.new("Highlight")
                    highlight.Name = "PVP_ESP"
                    highlight.FillColor = Color3.fromRGB(255, 0, 0)
                    highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
                    highlight.FillTransparency = 0.5
                    highlight.OutlineTransparency = 0
                    highlight.Parent = char
                    espHighlights[player] = highlight
                end
            else
                if espHighlights[player] then
                    espHighlights[player]:Destroy()
                    espHighlights[player] = nil
                end
            end
        end
    end
end

----------------------------------------------------
-- 🖥️ UI CREATION (RAYFIELD)
----------------------------------------------------
local Window = Rayfield:CreateWindow({
   Name = "Ultimate Player & PVP Hub",
   LoadingTitle = "Loading Systems...",
   LoadingSubtitle = "by Assistant",
   ConfigurationSaving = { Enabled = false },
   Discord = { Enabled = false },
   KeySystem = false
})

-- TAB 1: ระบบตัวละคร
local CharTab = Window:CreateTab("System 1: Character", 4483362458)

CharTab:CreateSection("Speed Settings (วิ่งไว 1-10)")
CharTab:CreateToggle({
   Name = "Enable Speed Boost",
   CurrentValue = false,
   Flag = "SpeedToggle",
   Callback = function(Value)
      speedEnabled = Value
      updatePlayerStats()
   end,
})
CharTab:CreateSlider({
   Name = "Speed Level",
   Range = {1, 10},
   Increment = 1,
   Suffix = "x",
   CurrentValue = 1,
   Flag = "SpeedSlider",
   Callback = function(Value)
      speedMultiplier = Value
      updatePlayerStats()
   end,
})

CharTab:CreateSection("Jump Settings (กระโดดสูง 1-5)")
CharTab:CreateToggle({
   Name = "Enable High Jump",
   CurrentValue = false,
   Flag = "JumpToggle",
   Callback = function(Value)
      jumpEnabled = Value
      updatePlayerStats()
   end,
})
CharTab:CreateSlider({
   Name = "Jump Level",
   Range = {1, 5},
   Increment = 1,
   Suffix = "x",
   CurrentValue = 1,
   Flag = "JumpSlider",
   Callback = function(Value)
      jumpMultiplier = Value
      updatePlayerStats()
   end,
})

CharTab:CreateSection("Emergency Safety (กันตาย บินหมุนตัว)")
CharTab:CreateToggle({
   Name = "Enable Auto Escape (HP <= 15)",
   CurrentValue = false,
   Flag = "SafetyToggle",
   Callback = function(Value)
      safetyEnabled = Value
      if not safetyEnabled and isEmergencyActive then stopEmergencyFlight() end
   end,
})

-- TAB 2: ระบบ PVP & ยิง
local PvpTab = Window:CreateTab("System 2: PVP & Aim", 4483362458)

PvpTab:CreateSection("Distance Settings (ระยะการยิง/ตรวจจับ)")
PvpTab:CreateSlider({
   Name = "Max Distance (ระยะ 100 - 1500)",
   Range = {100, 1500},
   Increment = 50,
   Suffix = " studs",
   CurrentValue = 500,
   Flag = "PvpDistanceSlider",
   Callback = function(Value)
      pvpMaxDistance = Value
   end,
})

PvpTab:CreateSection("Aim & Shooting System (ระบบยิง)")
PvpTab:CreateToggle({
   Name = "Enable Camera Lock / Auto Aim",
   CurrentValue = false,
   Flag = "LockToggle",
   Callback = function(Value)
      targetLockEnabled = Value
   end,
})
PvpTab:CreateToggle({
   Name = "Always Headshot (ยิงเข้าหัว)",
   CurrentValue = false,
   Flag = "HeadshotToggle",
   Callback = function(Value)
      aimHeadOnly = Value
   end,
})
PvpTab:CreateToggle({
   Name = "Enable Wallbang (ยิงทะลุกำแพง)",
   CurrentValue = false,
   Flag = "WallbangToggle",
   Callback = function(Value)
      wallbangEnabled = Value
   end,
})

PvpTab:CreateSection("Hitbox & Visuals (ขยายตัว & ESP)")
PvpTab:CreateToggle({
   Name = "Enable Big Hitbox",
   CurrentValue = false,
   Flag = "HitboxToggle",
   Callback = function(Value)
      hitboxEnabled = Value
      updateHitbox()
   end,
})
PvpTab:CreateSlider({
   Name = "Hitbox Size",
   Range = {2, 30},
   Increment = 2,
   Suffix = " studs",
   CurrentValue = 10,
   Flag = "HitboxSize",
   Callback = function(Value)
      hitboxSize = Value
      if hitboxEnabled then updateHitbox() end
   end,
})
PvpTab:CreateToggle({
   Name = "Enable Player ESP",
   CurrentValue = false,
   Flag = "EspToggle",
   Callback = function(Value)
      espEnabled = Value
      updateESP()
   end,
})

----------------------------------------------------
-- 🔄 MAIN LOOPS
----------------------------------------------------
-- Loop 1: Aim Lock (หันมุมกล้องล็อกหัวหรือตัวตามระยะที่กำหนด)
RunService.RenderStepped:Connect(function()
    if targetLockEnabled then
        local target = getClosestPlayer()
        if target and target.Character then
            -- เลือกล็อกที่ 'Head' (หัว) หรือ 'HumanoidRootPart' (ตัว)
            local targetPart = aimHeadOnly and target.Character:FindFirstChild("Head") or target.Character:FindFirstChild("HumanoidRootPart")
            if targetPart then
                Camera.CFrame = CFrame.new(Camera.CFrame.Position, targetPart.Position)
            end
        end
    end
end)

-- Loop 2: Checking Health, Hitbox, Wallbang & ESP
task.spawn(function()
    while task.wait(0.2) do
        -- เช็กตัวละครเรา
        local character = LocalPlayer.Character
        if character then
            local humanoid = character:FindFirstChild("Humanoid")
            local hrp = character:FindFirstChild("HumanoidRootPart")
            
            if humanoid and hrp and humanoid.Health > 0 then
                if safetyEnabled then
                    if humanoid.Health <= healthThreshold and not isEmergencyActive then
                        startEmergencyFlight(hrp)
                    elseif humanoid.Health > healthThreshold and isEmergencyActive then
                        stopEmergencyFlight()
                    end
                end
                
                if not isEmergencyActive and (speedEnabled or jumpEnabled) then
                    updatePlayerStats()
                end
            elseif humanoid and humanoid.Health <= 0 and isEmergencyActive then
                stopEmergencyFlight()
            end
        end
        
        -- อัปเดตระบบ PVP
        if wallbangEnabled then applyWallbangLogic() end
        if hitboxEnabled then updateHitbox() end
        if espEnabled then updateESP() end
    end
end)

Rayfield:Notify({
   Title = "PVP Upgrade Loaded!",
   Content = "เพิ่มระบบยิงเข้าหัว ยิงทะลุ และระยะ 100-1500 เรียบร้อย!",
   Duration = 3,
   Image = 4483362458,
})
