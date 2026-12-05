-- BAC-4797 Bypass Patch
-- Hedef: oyun AC uyarı sayacını sıfırla + hook tespitini kapat
-- Mevcut scriptin üstüne execute et

local Players     = game:GetService("Players")
local lp          = Players.LocalPlayer

-- ═══════════════════════════════════════════════════════════════════
--  1. MEVCUT hookmetamethod'u temizle ve newcclosure ile yeniden kur
--     newcclosure = hook C closure gibi görünür, Lua hook tespitini atlar
-- ═══════════════════════════════════════════════════════════════════
local ACKeywords = {
    "anti","cheat","detect","flag","report","kick","ban",
    "sanity","speed","hack","exploit","chk","check","viol",
    "warn","bac","4797","strike","violation"
}
local function isAC(name)
    local low = tostring(name):lower()
    for _, kw in ipairs(ACKeywords) do
        if low:find(kw) then return true end
    end
    return false
end

-- eski hook varsa üzerine yaz
local mt = getrawmetatable(game)
setreadonly(mt, false)

local rawNamecall = mt.__namecall
mt.__namecall = newcclosure(function(self, ...)   -- newcclosure kritik
    local method = getnamecallmethod()
    local ok, name = pcall(function() return self.Name end)

    if ok then
        -- FireServer / InvokeServer — AC remote bloğu
        if method == "FireServer" or method == "InvokeServer" then
            if isAC(name) then return nil end
        end
        -- Kick bloğu
        if method == "Kick" and self == lp then return nil end
    end

    return rawNamecall(self, ...)
end)

-- __index spoof da newcclosure ile yeniden kur
local char = lp.Character or lp.CharacterAdded:Wait()
local hum  = char:WaitForChild("Humanoid")

local rawIndex = mt.__index
mt.__index = newcclosure(function(self, key)
    if typeof(self) == "Instance" and self == hum then
        if key == "WalkSpeed" then return 16 end
        if key == "JumpPower"  then return 50 end
    end
    return rawIndex(self, key)
end)

setreadonly(mt, true)

-- ═══════════════════════════════════════════════════════════════════
--  2. Uyarı sayacını getgc ile bul ve sıfırla
--     BAC-4797 = oyunun upvalue'da tuttuğu warningCount değişkeni
-- ═══════════════════════════════════════════════════════════════════
local function nukeWarnCounter()
    local gc = getgc(true)
    for _, fn in ipairs(gc) do
        if typeof(fn) == "function" then
            local ok, uvs = pcall(debug.getupvalues, fn)
            if ok and uvs then
                for i, uv in ipairs(uvs) do
                    -- sayaç: pozitif integer, küçük değer (1-10 arası)
                    if typeof(uv) == "number" and uv > 0 and uv <= 10
                       and math.floor(uv) == uv then
                        pcall(debug.setupvalue, fn, i, 0)
                    end
                    -- boolean flag'leri kapat
                    if typeof(uv) == "boolean" and uv == true then
                        pcall(debug.setupvalue, fn, i, false)
                    end
                end
            end
        end
    end
end

-- ilk çalıştır, sonra periyodik sıfırla
nukeWarnCounter()
task.spawn(function()
    while task.wait(4) do
        nukeWarnCounter()
    end
end)

-- ═══════════════════════════════════════════════════════════════════
--  3. Script identity spoof — Delta
--     Bazı AC'ler getcallingscript() ile hook'u kimin çağırdığına bakar
--     Identity 6 = CoreScript seviyesi, oyun scriptlerinin üstünde
-- ═══════════════════════════════════════════════════════════════════
pcall(function()
    if setidentity then
        setidentity(6)
    elseif syn and syn.set_thread_identity then
        syn.set_thread_identity(6)
    end
end)

-- ═══════════════════════════════════════════════════════════════════
--  4. ScreenGui detection bypass
--     Bazı AC'ler workspace veya PlayerGui'deki unknown GUI'leri flagler
--     CoreGui'e taşı, ismi rastgele yap
-- ═══════════════════════════════════════════════════════════════════
local function hideGuis()
    local cg = game:GetService("CoreGui")
    for _, gui in ipairs(cg:GetChildren()) do
        if gui:IsA("ScreenGui") and gui.Name == "BrainrotHub" then
            -- rastgele sistem ismi ver
            gui.Name = "RbxGui_" .. tostring(math.random(10000, 99999))
        end
    end
    for _, gui in ipairs(lp.PlayerGui:GetChildren()) do
        if gui:IsA("ScreenGui") and gui.Name == "BrainrotHub" then
            gui.Name = "RbxGui_" .. tostring(math.random(10000, 99999))
        end
    end
end
task.wait(0.5)
hideGuis()

-- ═══════════════════════════════════════════════════════════════════
--  5. Part detection bypass
--     FloatPlatform part'ını workspace.CurrentCamera'ya taşı
--     Çoğu AC workspace'i tarar, Camera child'larını taramaz
-- ═══════════════════════════════════════════════════════════════════
local cam = workspace.CurrentCamera
task.spawn(function()
    while task.wait(0.5) do
        for _, v in ipairs(workspace:GetChildren()) do
            -- "_fp_" prefix ile başlayan float part'ımızı bul
            if v:IsA("BasePart") and v.Name:sub(1,4) == "_fp_" then
                v.Parent = cam   -- Camera'ya taşı
            end
        end
    end
end)

-- ═══════════════════════════════════════════════════════════════════
--  6. BAC remote'u doğrudan dinle ve intercept et
--     Oyun kick atmadan önce bir RemoteEvent atar — onu yakala
-- ═══════════════════════════════════════════════════════════════════
local function scanAndHookRemotes(parent)
    for _, v in ipairs(parent:GetDescendants()) do
        if (v:IsA("RemoteEvent") or v:IsA("RemoteFunction")) and isAC(v.Name) then
            -- FireServer'ı devre dışı bırak
            pcall(function()
                local conn
                conn = v.OnClientEvent:Connect(function()
                    -- server'dan gelen AC eventini yakala, işleme
                end)
            end)
        end
    end
end

scanAndHookRemotes(game)
-- yeni eklenen remote'ları da yakala
game.DescendantAdded:Connect(function(v)
    if (v:IsA("RemoteEvent") or v:IsA("RemoteFunction")) and isAC(v.Name) then
        task.wait(0.1)
        pcall(function()
            v.OnClientEvent:Connect(function() end)
        end)
    end
end)

print("[BAC-4797 Patch] ✓  newcclosure · sayaç sıfırlandı · identity 6 · part→Camera · remote intercept")
