-- Steal a Brainrot | Delta Executor
-- AC Bypass: hookmetamethod · kick hook · script silencer · speed persistence
-- Teknik kaynak: github.com/ic3w0lf22/Unnamed-ESP · Sirius · LuaU-Bypass patterns

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")
local HttpService      = game:GetService("HttpService")

local lp       = Players.LocalPlayer
local isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

-- ═══════════════════════════════════════════════════════════════════
--  CONFIG
-- ═══════════════════════════════════════════════════════════════════
local cfg = {
    walkSpeed   = 50,
    jumpPower   = 80,
    floatOffset = -3.0,
}

-- ═══════════════════════════════════════════════════════════════════
--  CHARACTER
-- ═══════════════════════════════════════════════════════════════════
local char, hum, hrp
local function refreshChar(c)
    char = c
    hum  = c:WaitForChild("Humanoid")
    hrp  = c:WaitForChild("HumanoidRootPart")
end
refreshChar(lp.Character or lp.CharacterAdded:Wait())
lp.CharacterAdded:Connect(refreshChar)

-- ═══════════════════════════════════════════════════════════════════
--  ── ANTI-CHEAT BYPASS KATMANI ──
-- ═══════════════════════════════════════════════════════════════════

-- ── 1. hookmetamethod: RemoteEvent/Function fire'larını filtrele ──
--    AC'nin server'a "oyuncu hile yapıyor" göndermesini keser
local ACKeywords = {
    "anti","cheat","detect","flag","report",
    "kick","ban","sanity","speed","hack",
    "exploit","chk","check","viol"
}
local function isACRemote(name)
    local low = name:lower()
    for _, kw in ipairs(ACKeywords) do
        if low:find(kw) then return true end
    end
    return false
end

local oldNamecall
oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
    local method = getnamecallmethod()

    -- RemoteEvent:FireServer / RemoteFunction:InvokeServer filtresi
    if (method == "FireServer" or method == "InvokeServer") then
        local ok, name = pcall(function() return self.Name end)
        if ok and isACRemote(name) then
            -- AC remote'u sessizce düşür — server'a ulaşmaz
            return nil
        end
    end

    -- Players:Kick() hook — oyunu kendi kendine atamaz
    if method == "Kick" and typeof(self) == "Instance"
       and self:IsA("Player") and self == lp then
        return nil
    end

    return oldNamecall(self, ...)
end)

-- ── 2. __index hook: WalkSpeed / JumpPower okuma spoofı ──
--    Bazı AC'ler değeri okuyup server'a yollar; onlara sahte 16 döndür
local speedOn = false
local mt = getrawmetatable(game)
local oldIndex = mt.__index
setreadonly(mt, false)
mt.__index = newcclosure(function(self, key)
    if speedOn and typeof(self) == "Instance"
       and self:IsA("Humanoid") and self == hum then
        if key == "WalkSpeed" then return 16 end   -- AC sahte değer okur
        if key == "JumpPower"  then return 50 end
    end
    return oldIndex(self, key)
end)
setreadonly(mt, true)

-- ── 3. AC script silencer ──
--    getgc() üzerinden tüm fonksiyonları tara, AC upvalue'larını kör et
task.spawn(function()
    task.wait(2) -- oyun scriptleri yüklensin
    local gc = getgc(true)
    for _, v in ipairs(gc) do
        if typeof(v) == "function" then
            local ok, info = pcall(debug.getinfo, v)
            if ok and info and info.source then
                local src = tostring(info.source):lower()
                -- oyun AC scriptini bul
                if src:find("anticheat") or src:find("anti_cheat")
                   or src:find("detection") or src:find("sanitychk") then
                    -- upvalue'larını sıfırla (döngü ve bayrak değişkenlerini kör et)
                    local ok2, uvc = pcall(debug.getupvalues, v)
                    if ok2 then
                        for i, uv in ipairs(uvc) do
                            if typeof(uv) == "boolean" then
                                pcall(debug.setupvalue, v, i, false)
                            elseif typeof(uv) == "number" then
                                pcall(debug.setupvalue, v, i, math.huge)
                            end
                        end
                    end
                end
            end
        end
    end
end)

-- ── 4. WalkSpeed persistence — AC reset'e karşı ──
--    AC WalkSpeed'i 16'ya çekerse anında geri yaz
local function hookSpeedPersist()
    if not hum then return end
    hum:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
        if speedOn and hum and hum.WalkSpeed ~= cfg.walkSpeed then
            task.defer(function()
                if speedOn and hum then
                    hum.WalkSpeed = cfg.walkSpeed
                end
            end)
        end
    end)
end
hookSpeedPersist()
lp.CharacterAdded:Connect(function(c)
    refreshChar(c)
    task.wait(0.1)
    hookSpeedPersist()
end)

-- ── 5. BodyVelocity hız motoru (WalkSpeed AC'sini tamamen atla) ──
--    İstenirse saf BodyVelocity ile hareket — Humanoid'e dokunmaz
local bv = nil
local bvConn = nil
local useBV = false  -- toggle ile açılır

local function enableBodyVelocity()
    if not hrp then return end
    if bv then bv:Destroy() end
    bv = Instance.new("BodyVelocity")
    bv.MaxForce   = Vector3.new(1e5, 0, 1e5)
    bv.Velocity   = Vector3.zero
    bv.Parent     = hrp

    bvConn = RunService.Heartbeat:Connect(function()
        if not hrp or not bv then return end
        local mv  = Vector3.zero
        local cf  = hrp.CFrame
        local spd = cfg.walkSpeed

        if UserInputService:IsKeyDown(Enum.KeyCode.W) then mv = mv + cf.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then mv = mv - cf.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then mv = mv - cf.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then mv = mv + cf.RightVector end

        mv = mv * Vector3.new(1, 0, 1)
        if mv.Magnitude > 0 then mv = mv.Unit * spd end
        bv.Velocity = mv
    end)
end

local function disableBodyVelocity()
    if bvConn then bvConn:Disconnect(); bvConn = nil end
    if bv     then bv:Destroy();        bv     = nil end
end

-- ═══════════════════════════════════════════════════════════════════
--  SPEED (standart mod — WalkSpeed + persistence)
-- ═══════════════════════════════════════════════════════════════════
local function setSpeed(state)
    speedOn = state
    if hum then
        hum.WalkSpeed = state and cfg.walkSpeed or 16
        hum.JumpPower = state and cfg.jumpPower  or 50
    end
end

-- ═══════════════════════════════════════════════════════════════════
--  FLOAT PLATFORM
--  AlignPosition kullan — WeldConstraint server'da daha görünür
-- ═══════════════════════════════════════════════════════════════════
local floatOn   = false
local floatPart = nil
local floatConn = nil
local ap        = nil     -- AlignPosition

local function buildPlatform()
    if floatPart then floatPart:Destroy() end

    floatPart = Instance.new("Part")
    floatPart.Name         = "_fp_" .. HttpService:GenerateGUID(false):sub(1,6)
    floatPart.Size         = Vector3.new(5, 0.4, 5)
    floatPart.Anchored     = false
    floatPart.CanCollide   = true
    floatPart.Transparency = 0.4
    floatPart.BrickColor   = BrickColor.new("Cyan")
    floatPart.Material     = Enum.Material.Neon
    floatPart.CastShadow   = false
    floatPart.Massless     = true  -- fizik ağırlığı sıfır — daha az detection
    floatPart.Parent       = workspace

    -- AlignPosition: parçayı HRP altında kilitle
    local att0 = Instance.new("Attachment", floatPart)
    local att1 = Instance.new("Attachment", hrp)

    ap = Instance.new("AlignPosition")
    ap.Attachment0     = att0
    ap.Attachment1     = att1
    ap.RigidityEnabled = false
    ap.Responsiveness  = 50
    ap.MaxForce        = 1e6
    ap.Parent          = floatPart

    floatConn = RunService.Heartbeat:Connect(function()
        if floatPart and hrp then
            -- offset'i güncelle
            att1.WorldPosition = hrp.Position + Vector3.new(0, cfg.floatOffset, 0)
        end
    end)
end

local function enableFloat()
    floatOn = true
    buildPlatform()
    lp.CharacterAdded:Connect(function(c)
        refreshChar(c)
        task.wait(0.15)
        if floatOn then buildPlatform() end
    end)
end

local function disableFloat()
    floatOn = false
    if floatConn then floatConn:Disconnect(); floatConn = nil end
    if floatPart then floatPart:Destroy();    floatPart = nil end
end

-- ═══════════════════════════════════════════════════════════════════
--  GUI
-- ═══════════════════════════════════════════════════════════════════
local W  = isMobile and 240 or 210
local BH = isMobile and 54  or 44

local sg = Instance.new("ScreenGui")
sg.Name           = "BrainrotHub"
sg.ResetOnSpawn   = false
sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
sg.DisplayOrder   = 999
pcall(function() sg.Parent = game:GetService("CoreGui") end)
if not sg.Parent then sg.Parent = lp:WaitForChild("PlayerGui") end

-- ── Frame ──
local frame = Instance.new("Frame")
frame.Size             = UDim2.new(0, W, 0, 36)
frame.Position         = UDim2.new(0, 14, 0.25, 0)
frame.BackgroundColor3 = Color3.fromRGB(10, 10, 18)
frame.BorderSizePixel  = 0
frame.ClipsDescendants = true
frame.Active           = true
frame.Draggable        = not isMobile
frame.Parent           = sg
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)

-- stroke
local fStroke = Instance.new("UIStroke", frame)
fStroke.Color     = Color3.fromRGB(40, 40, 70)
fStroke.Thickness = 1

-- ── Title bar ──
local titleBar = Instance.new("Frame", frame)
titleBar.Size             = UDim2.new(1, 0, 0, 36)
titleBar.BackgroundColor3 = Color3.fromRGB(18, 18, 36)
titleBar.BorderSizePixel  = 0
Instance.new("UICorner", titleBar).CornerRadius = UDim.new(0, 10)

local titleLbl = Instance.new("TextLabel", titleBar)
titleLbl.Size               = UDim2.new(1, -44, 1, 0)
titleLbl.Position           = UDim2.new(0, 12, 0, 0)
titleLbl.Text               = "🧠  Brainrot Hub  |  Delta"
titleLbl.Font               = Enum.Font.GothamBold
titleLbl.TextSize           = isMobile and 15 or 13
titleLbl.TextColor3         = Color3.fromRGB(80, 195, 255)
titleLbl.TextXAlignment     = Enum.TextXAlignment.Left
titleLbl.BackgroundTransparency = 1

local minBtn = Instance.new("TextButton", titleBar)
minBtn.Size             = UDim2.new(0, 28, 0, 28)
minBtn.Position         = UDim2.new(1, -34, 0, 4)
minBtn.Text             = "▾"
minBtn.Font             = Enum.Font.GothamBold
minBtn.TextSize         = 15
minBtn.TextColor3       = Color3.fromRGB(180, 180, 210)
minBtn.BackgroundColor3 = Color3.fromRGB(30, 30, 55)
minBtn.BorderSizePixel  = 0
minBtn.AutoButtonColor  = false
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 6)

-- ── Content ──
local content = Instance.new("Frame", frame)
content.Size               = UDim2.new(1, 0, 1, -36)
content.Position           = UDim2.new(0, 0, 0, 36)
content.BackgroundTransparency = 1

local ll = Instance.new("UIListLayout", content)
ll.Padding             = UDim.new(0, 7)
ll.HorizontalAlignment = Enum.HorizontalAlignment.Center

local pad = Instance.new("UIPadding", content)
pad.PaddingTop   = UDim.new(0, 10)
pad.PaddingLeft  = UDim.new(0, 10)
pad.PaddingRight = UDim.new(0, 10)

-- ── Toggle factory ──
local function makeToggle(label, onEnable, onDisable)
    local btn = Instance.new("TextButton", content)
    btn.Size             = UDim2.new(1, -20, 0, BH)
    btn.Text             = "[ OFF ]  " .. label
    btn.Font             = Enum.Font.GothamBold
    btn.TextSize         = isMobile and 14 or 12
    btn.TextColor3       = Color3.fromRGB(150, 150, 170)
    btn.BackgroundColor3 = Color3.fromRGB(20, 20, 36)
    btn.BorderSizePixel  = 0
    btn.AutoButtonColor  = false
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)

    local st = Instance.new("UIStroke", btn)
    st.Color     = Color3.fromRGB(40, 40, 72)
    st.Thickness = 1

    local active = false
    btn.MouseButton1Click:Connect(function()
        active = not active
        if active then
            btn.Text             = "[ ON ]   " .. label
            btn.TextColor3       = Color3.fromRGB(70, 255, 130)
            btn.BackgroundColor3 = Color3.fromRGB(12, 32, 20)
            st.Color             = Color3.fromRGB(70, 255, 130)
            onEnable()
        else
            btn.Text             = "[ OFF ]  " .. label
            btn.TextColor3       = Color3.fromRGB(150, 150, 170)
            btn.BackgroundColor3 = Color3.fromRGB(20, 20, 36)
            st.Color             = Color3.fromRGB(40, 40, 72)
            onDisable()
        end
    end)
    return btn
end

-- ── Speed input ──
local sLbl = Instance.new("TextLabel", content)
sLbl.Size               = UDim2.new(1, -20, 0, isMobile and 20 or 16)
sLbl.Text               = "Hız değeri:"
sLbl.Font               = Enum.Font.Gotham
sLbl.TextSize           = isMobile and 13 or 11
sLbl.TextColor3         = Color3.fromRGB(110, 110, 140)
sLbl.TextXAlignment     = Enum.TextXAlignment.Left
sLbl.BackgroundTransparency = 1

local sBox = Instance.new("TextBox", content)
sBox.Size             = UDim2.new(1, -20, 0, isMobile and 42 or 34)
sBox.Text             = tostring(cfg.walkSpeed)
sBox.PlaceholderText  = "10 – 500"
sBox.Font             = Enum.Font.Gotham
sBox.TextSize         = isMobile and 14 or 12
sBox.TextColor3       = Color3.fromRGB(220, 220, 240)
sBox.PlaceholderColor3 = Color3.fromRGB(80, 80, 110)
sBox.BackgroundColor3 = Color3.fromRGB(16, 16, 30)
sBox.BorderSizePixel  = 0
sBox.ClearTextOnFocus = false
Instance.new("UICorner", sBox).CornerRadius = UDim.new(0, 7)
local sbSt = Instance.new("UIStroke", sBox)
sbSt.Color = Color3.fromRGB(40, 40, 72); sbSt.Thickness = 1

sBox.FocusLost:Connect(function()
    local v = tonumber(sBox.Text)
    if v and v >= 10 and v <= 500 then
        cfg.walkSpeed = v
        if speedOn and hum then hum.WalkSpeed = v end
    else
        sBox.Text = tostring(cfg.walkSpeed)
    end
end)

-- ── Butonlar ──
makeToggle("Speed Boost",        function() setSpeed(true)         end,
                                 function() setSpeed(false)        end)
makeToggle("BodyVel Speed (AC↓)",function() useBV=true; enableBodyVelocity()  end,
                                 function() useBV=false; disableBodyVelocity() end)
makeToggle("Float Platform",     enableFloat,  disableFloat)

-- ── Status label ──
local statusLbl = Instance.new("TextLabel", content)
statusLbl.Size               = UDim2.new(1, -20, 0, isMobile and 20 or 16)
statusLbl.Text               = "✓ AC Bypass aktif"
statusLbl.Font               = Enum.Font.Gotham
statusLbl.TextSize           = isMobile and 12 or 10
statusLbl.TextColor3         = Color3.fromRGB(70, 200, 100)
statusLbl.TextXAlignment     = Enum.TextXAlignment.Left
statusLbl.BackgroundTransparency = 1

-- ── Yükseklik hesapla ──
task.wait(0.05)
local totalH = 36 + 10
for _, c in ipairs(content:GetChildren()) do
    if c:IsA("GuiObject") then totalH = totalH + c.AbsoluteSize.Y + 7 end
end
local fullH = totalH + 12

-- ── Minimize ──
local open = false
minBtn.MouseButton1Click:Connect(function()
    open = not open
    content.Visible = open
    frame.Size      = UDim2.new(0, W, 0, open and fullH or 36)
    minBtn.Text     = open and "▴" or "▾"
end)

-- ── Mobil drag ──
if isMobile then
    local drag, ds, sp = false
    titleBar.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.Touch then
            drag = true; ds = inp.Position; sp = frame.Position
        end
    end)
    titleBar.InputChanged:Connect(function(inp)
        if drag and inp.UserInputType == Enum.UserInputType.Touch then
            local d = inp.Position - ds
            frame.Position = UDim2.new(sp.X.Scale, sp.X.Offset + d.X,
                                       sp.Y.Scale, sp.Y.Offset + d.Y)
        end
    end)
    titleBar.InputEnded:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.Touch then drag = false end
    end)
end

print("[BrainrotHub] ✓  Delta | AC Bypass yüklendi")
