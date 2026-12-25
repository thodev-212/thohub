
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local TweenService     = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local StarterGui       = game:GetService("StarterGui")
local Workspace        = game:GetService("Workspace")

local VirtualUser         = nil
local VirtualInputManager = nil
pcall(function() VirtualUser = game:GetService("VirtualUser") end)
pcall(function() VirtualInputManager = game:GetService("VirtualInputManager") end)

local LP = Players.LocalPlayer
while not LP do
    task.wait(0.2)
    LP = Players.LocalPlayer
end

math.randomseed(os.time())

local CONFIG = {
    -- [GUI]
    GuiName      = "AF_XmasEvent_Gui",
    HotkeyToggle = Enum.KeyCode.RightControl,

    -- [Di chuyển / bay]
    FlySpeed       = 330,        -- studs/giây
    FlyAltitude    = 130,        -- độ cao bay vượt địa hình / biển
    FlyTimeoutFar  = 240,        -- giây tối đa cho đường bay xa
    FlyTimeoutNear = 60,         -- giây tối đa cho đường bay ngắn

    -- [Điều kiện tham gia sự kiện (tự kiểm chứng)]
    MinLevel = 1,                -- level tối thiểu; nếu không đọc được level thì bỏ qua

    -- [Cơ chế ống khói]
    MaxChimneysPerCycle = 8,     -- tối đa 8 ống khói mỗi lượt Santa
    EnterTimeout        = 18,    -- giây chờ xác nhận "đã vào trong nhà"
    EnterRetry          = 2,     -- số lần thử chui vào mỗi ống khói
    RoomTaskTimeout     = 240,   -- giây tối đa làm nhiệm vụ trong 1 nhà
    RoomScanRadius      = 200,   -- bán kính quét đại bác / Zioles trong nhà
    RoomEnemyRadius     = 90,    -- bán kính nhận diện NPC cần đánh quanh người
    MaxExtraPrompts     = 4,     -- số lần thử bấm prompt lạ (nhiệm vụ đặc biệt)

    -- [Cooldown sự kiện]
    CooldownMinSec = 15 * 60,    -- đợi tối thiểu 15 phút
    CooldownMaxSec = 25 * 60,    -- đợi tối đa 25 phút

    -- [Chiến đấu - Melee]
    MeleeKeywords  = {"combat", "melee", "fist", "blackleg", "black leg", "superhuman",
                      "electric", "deathstep", "sharkman", "dragon", "godhuman", "sanguine"},
    AttackInterval = 0.22,       -- giây giữa mỗi cú M1
    HoverHeight    = 5,          -- độ cao lơ lửng trên đầu NPC khi đánh

    -- [Đại bác]
    CannonShots   = 3,           -- bắn đúng 3 phát để cứu NPC trong lọ
    CannonShotGap = 1.6,         -- giây nghỉ giữa 2 phát

    -- [Zioles / Gacha]
    GachaTimeout = 120,          -- giây tối đa đợi kết quả gacha

    -- [Từ khóa nhận diện đối tượng] (viết thường, không dấu, không cần đúng 100%)
    SantaKeywords        = {"santa", "claws", "noel", "xmas"},
    IslandKeywords       = {"xmas", "christmas", "winter", "snow", "noel", "frost", "ice"},
    ChimneyKeywords      = {"chimney", "ongkhoi", "smokestack", "smoke"},
    ExitKeywords         = {"fireplace", "exit", "leave", "outside"},
    CannonKeywords       = {"cannon", "daibac", "artillery"},
    JarTargetKeywords    = {"bottle", "jar", "glass", "cage", "hostage", "pirate"},
    GachaKeywords        = {"zioles", "gacha", "dealer", "trader"},
    GachaResultKeywords  = {"fake", "plush", "stuffed", "toy", "thu nhoi", "thú",
                            "kẹo", "keo", "candy", "trai fake", "trái fake"},
    DialogKeywords       = {"dialog", "dialogue", "talk", "speech", "bubble", "conversation"},
    SkipButtonKeywords   = {"next", "skip", "continue", "close", "exit", "tiep", "boqua", "ok", "confirm"},
    SafeZoneKeywords     = {"safezone", "safe", "spawn"},
    CooldownTextKeywords = {"come back", "comeback", "cooldown", "wait", "minutes", "minute",
                            "phút", "phut", "đợi", "chờ", "cho mình", "tomorrow",
                            "ngày mai", "mai quay lại", "hẹn gặp"},

    -- [Khác]
    AntiAFK              = true,
    MaxConsecutiveErrors = 10,   -- lỗi liên tiếp quá số này thì tự tắt
    FindRetryLimit       = 6,    -- dò sự kiện thất bại quá số này thì tự tắt
    FindRetryWait        = 20,   -- giây nghỉ giữa các lần dò lại
}

--========================================================================
-- 3) TRẠNG THÁI + GIAO DIỆN (khai báo trước)
--========================================================================
local State = {
    running           = false,
    attemptsDone      = 0,      -- số ống khói đã làm trong lượt hiện tại
    cooldownUntil     = 0,      -- thời điểm hết cooldown (os.clock)
    cooldownTotal     = 0,
    currentChimneyPos = nil,    -- vị trí ống khói đang xử lý
    currentInsidePos  = nil,    -- vị trí bên trong nhà
    unavailable       = {},     -- ống khói không vào được -> bỏ qua
    promptCache       = {},     -- cache toàn bộ ProximityPrompt
    clickCache        = {},     -- cache toàn bộ ClickDetector
}

local UI       = {}
local lastAntiAfk = 0
local qualifyFails = 0
local zeroAvailable = 0
local consecutiveErrors = 0

-- Hàm GUI gán thật ở phần buildGui (khai báo trước để logic gọi được)
local setStatus, setPhase, updateInfo, setToggleUI, startAutoFarm, stopAutoFarm
-- Hàm đọc text GUI (định nghĩa ở phần 11, nhưng dialogActive phần 8 dùng trước)
local guiTextSnapshot

--========================================================================
-- 4) TIỆN ÍCH CƠ BẢN
--========================================================================
local function now()
    return os.clock()
end

local function randInt(a, b)
    return math.random(a, b)
end

local function fmtTime(secs)
    secs = math.max(0, math.floor(secs))
    local m = math.floor(secs / 60)
    local s = secs - m * 60
    return string.format("%02d:%02d", m, s)
end

local function notify(title, msg, dur)
    pcall(function()
        StarterGui:SetCore("SendNotification", {
            Title = title, Text = msg, Duration = dur or 4
        })
    end)
end

-- So khớp tên đối tượng với danh sách từ khóa (bỏ qua khoảng trắng, _, -)
local function matchesKeywords(name, keywords)
    if type(name) ~= "string" or type(keywords) ~= "table" then
        return false
    end
    local n = (name:lower():gsub("[%s_%-%.]", ""))
    for _, kw in ipairs(keywords) do
        local k = (tostring(kw):lower():gsub("[%s_%-%.]", ""))
        if #k > 0 and n:find(k, 1, true) then
            return true
        end
    end
    return false
end

--========================================================================
-- 5) NHÂN VẬT
--========================================================================
local function getChar()
    return LP.Character
end

local function getRoot(waitUpTo)
    local t0 = now()
    while true do
        local c = LP.Character
        local r = c and c:FindFirstChild("HumanoidRootPart")
        local h = c and c:FindFirstChildOfClass("Humanoid")
        if r and h and h.Health > 0 then
            return r
        end
        if not waitUpTo or now() - t0 > waitUpTo then
            return nil
        end
        task.wait(0.2)
    end
end

local function getRootPos(waitUpTo)
    local r = getRoot(waitUpTo)
    return r and r.Position or nil
end

local function isAlive()
    local c = LP.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    if h and h.Health > 0 then
        return true
    end
    return false
end

-- Đợi hồi sinh (có timeout, không treo)
local function waitRespawn(timeout)
    if isAlive() and getRoot(false) then
        return true
    end
    local t0 = now()
    while now() - t0 < (timeout or 45) do
        if not State.running then
            return false
        end
        if isAlive() and getRoot(false) then
            task.wait(0.5)
            return true
        end
        task.wait(0.3)
    end
    return isAlive()
end

-- Chờ predicate trả về true, luôn có timeout => không bao giờ treo
local function waitUntil(pred, timeout, poll)
    local t0 = now()
    poll = poll or 0.15
    while now() - t0 < (timeout or 10) do
        if not State.running then
            return false
        end
        local ok, res = pcall(pred)
        if ok and res then
            return true
        end
        task.wait(poll)
    end
    return false
end

local function getLevel()
    local ok, lvl = pcall(function()
        local d = LP:FindFirstChild("Data")
        if d and d:FindFirstChild("Level") then
            return d.Level.Value
        end
        return -1
    end)
    if ok and lvl and lvl >= 0 then
        return lvl
    end
    return nil -- không đọc được -> coi như đạt (không chặn người dùng)
end

--========================================================================
-- 6) NOCLIP + BAY (TWEEN + WATCHDOG CHỐNG KẸT)
--========================================================================
local currentTween = nil

local function cancelTween()
    if currentTween then
        pcall(function() currentTween:Cancel() end)
        currentTween = nil
    end
end

local noclipConn = nil

local function noclipOn()
    if noclipConn then
        return
    end
    noclipConn = RunService.Stepped:Connect(function()
        local c = LP.Character
        if c then
            for _, p in ipairs(c:GetDescendants()) do
                if p:IsA("BasePart") and p.CanCollide then
                    p.CanCollide = false
                end
            end
        end
    end)
end

local function noclipOff()
    if noclipConn then
        noclipConn:Disconnect()
        noclipConn = nil
    end
    local c = LP.Character
    if c then
        for _, p in ipairs(c:GetDescendants()) do
            if p:IsA("BasePart") then
                p.CanCollide = true
            end
        end
    end
end

-- Bay đến 1 điểm: tạo tween, theo dõi từng chặng, kẹt thì tự tạo lại
local function flyTo(targetPos, opts)
    opts = opts or {}
    local timeout  = opts.timeout or CONFIG.FlyTimeoutNear
    local speed    = opts.speed or CONFIG.FlySpeed
    local targetCF = opts.cframe or CFrame.new(targetPos)
    local root = getRoot(5)
    if not root then
        return false
    end
    noclipOn()
    local deadline = now() + timeout
    local arrived  = false
    local guard    = 0

    while State.running and now() < deadline and guard < 10 do
        local hum = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 then
            break
        end
        local dist = (targetPos - root.Position).Magnitude
        if dist < 10 then
            arrived = true
            break
        end
        guard = guard + 1

        local t = math.max(0.15, dist / speed)
        local okT = pcall(function()
            currentTween = TweenService:Create(
                root,
                TweenInfo.new(t, Enum.EasingStyle.Linear),
                {CFrame = targetCF}
            )
            currentTween:Play()
        end)

        if not okT then
            task.wait(0.3)
        else
            local segEnd   = math.min(deadline, now() + t + 1.5)
            local lastPos  = root.Position
            local lastMove = now()
            while State.running and now() < segEnd do
                if not root.Parent then
                    break
                end
                local h2 = root.Parent:FindFirstChildOfClass("Humanoid")
                if not h2 or h2.Health <= 0 then
                    break
                end
                if (targetPos - root.Position).Magnitude < 10 then
                    arrived = true
                    break
                end
                if (root.Position - lastPos).Magnitude > 2 then
                    lastPos  = root.Position
                    lastMove = now()
                elseif now() - lastMove > 2.2 then
                    break -- kẹt -> hủy, tạo tween mới ở vòng ngoài
                end
                task.wait(0.05)
            end
            cancelTween()
            if arrived then
                break
            end
        end
        task.wait(0.12)
    end

    noclipOff()
    return arrived
end

-- Bay nhiều chặng (lên cao -> bay ngang -> hạ xuống) để không rơi xuống biển
local function flyPath(points, opts)
    local okAll = true
    for _, p in ipairs(points) do
        if not State.running then
            return false
        end
        local o = {}
        if opts then
            for k, v in pairs(opts) do
                o[k] = v
            end
        end
        if not flyTo(p, o) then
            okAll = false
        end
    end
    return okAll
end

local function smallTeleport(cf)
    local root = getRoot(3)
    if root then
        pcall(function() root.CFrame = cf end)
    end
end

--========================================================================
-- 7) QUÉT WORKSPACE (CACHE 10 GIÂY - TRÁNH QUÉT NẶNG LẶP ĐI LẶP LẠI)
--========================================================================
local wsCache, wsCacheTime = {}, 0

local function getWorkspaceDescendants(force)
    if not force and wsCacheTime > 0 and now() - wsCacheTime < 10 then
        return wsCache
    end
    local ok, list = pcall(function() return Workspace:GetDescendants() end)
    if ok and list then
        wsCache     = list
        wsCacheTime = now()
    end
    return wsCache
end

local function descendantsOf(root, force)
    if root == Workspace then
        return getWorkspaceDescendants(force)
    end
    if not root then
        return {}
    end
    local ok, list = pcall(function() return root:GetDescendants() end)
    return (ok and list) or {}
end

local function posOf(inst)
    if not inst then
        return nil
    end
    if inst:IsA("BasePart") then
        return inst.Position
    end
    if inst:IsA("Model") then
        local pp = inst.PrimaryPart
        if not pp then
            pp = inst:FindFirstChild("HumanoidRootPart")
        end
        if not pp then
            pp = inst:FindFirstChildWhichIsA("BasePart", true)
        end
        return pp and pp.Position or nil
    end
    return nil
end

local function findModelsByKeywords(root, keywords, maxResults)
    local results = {}
    for _, inst in ipairs(descendantsOf(root)) do
        if (inst:IsA("Model") or inst:IsA("BasePart")) and matchesKeywords(inst.Name, keywords) then
            table.insert(results, inst)
            if maxResults and #results >= maxResults then
                break
            end
        end
    end
    return results
end

local function sortByDistance(list, refPos)
    local arr = {}
    for _, inst in ipairs(list) do
        local p = posOf(inst)
        if p then
            table.insert(arr, {
                inst = inst,
                pos  = p,
                dist = (p - refPos).Magnitude,
            })
        end
    end
    table.sort(arr, function(a, b) return a.dist < b.dist end)
    return arr
end

local function dedupeClose(entries, minDist)
    local kept = {}
    for _, e in ipairs(entries) do
        local close = false
        for _, k in ipairs(kept) do
            if (e.pos - k.pos).Magnitude < minDist then
                close = true
                break
            end
        end
        if not close then
            table.insert(kept, e)
        end
    end
    return kept
end

local function refreshPromptCache(force)
    State.promptCache = {}
    State.clickCache  = {}
    for _, inst in ipairs(getWorkspaceDescendants(force)) do
        if inst:IsA("ProximityPrompt") then
            table.insert(State.promptCache, inst)
        elseif inst:IsA("ClickDetector") then
            table.insert(State.clickCache, inst)
        end
    end
end

-- Tìm ProximityPrompt gần 1 vị trí (có lọc từ khóa + cho phép fallback "prompt nào cũng bấm")
local function findPromptNear(pos, radius, keywords, allowAny)
    local bestKw, bestAny = nil, nil
    for _, pr in ipairs(State.promptCache) do
        local holder = pr.Parent
        if holder and pr.Enabled ~= false then
            local pp = holder:IsA("BasePart") and holder or holder:FindFirstChildWhichIsA("BasePart", true)
            local p  = pp and pp.Position or nil
            if p then
                local d = (p - pos).Magnitude
                if d <= radius then
                    if not bestAny or d < bestAny.d then
                        bestAny = {pr = pr, d = d}
                    end
                    if keywords then
                        local okKw =
                            matchesKeywords(pr.Name, keywords) or
                            matchesKeywords(tostring(pr.ActionText), keywords) or
                            matchesKeywords(tostring(pr.ObjectText), keywords) or
                            matchesKeywords(holder.Name, keywords)
                        if okKw and (not bestKw or d < bestKw.d) then
                            bestKw = {pr = pr, d = d}
                        end
                    end
                end
            end
        end
    end
    if bestKw then
        return bestKw.pr
    end
    if allowAny and bestAny then
        return bestAny.pr
    end
    return nil
end

-- Bấm ProximityPrompt an toàn (có executor API thì dùng, không thì dùng InputHold)
local function firePrompt(pr)
    if not pr then
        return false
    end
    local done = false
    pcall(function()
        if fireproximityprompt then
            fireproximityprompt(pr)
            done = true
        end
    end)
    if not done then
        pcall(function()
            pr:InputHoldBegin()
            task.wait((pr.HoldDuration or 0) + 0.15)
            pr:InputHoldEnd()
            done = true
        end)
    end
    return done
end

local function fireClickNear(pos, radius)
    local best, bd = nil, math.huge
    for _, cd in ipairs(State.clickCache) do
        local holder = cd.Parent
        if holder then
            local pp = holder:IsA("BasePart") and holder or holder:FindFirstChildWhichIsA("BasePart", true)
            local p  = pp and pp.Position or nil
            if p then
                local d = (p - pos).Magnitude
                if d <= radius and d < bd then
                    best, bd = cd, d
                end
            end
        end
    end
    if best then
        pcall(function()
            if fireclickdetector then
                fireclickdetector(best)
            elseif firesignal and best.MouseClick then
                firesignal(best.MouseClick)
            end
        end)
        return true
    end
    return false
end

--========================================================================
-- 8) DIALOG NPC - TỰ BẤM NÚT BỎ QUA (ƯU TIÊN NÚT BÊN PHẢI)
--========================================================================
local function getPlayerGui()
    return LP:FindFirstChildOfClass("PlayerGui")
end

local pgCache, pgCacheTime = nil, 0

local function getPlayerGuiDescendants()
    if pgCache and pgCacheTime > 0 and now() - pgCacheTime < 1 then
        return pgCache
    end
    local pg = getPlayerGui()
    if not pg then
        return {}
    end
    local ok, list = pcall(function() return pg:GetDescendants() end)
    pgCache     = (ok and list) or {}
    pgCacheTime = now()
    return pgCache
end

local function isVisibleChain(obj, stopAt)
    local p = obj
    while p and p ~= stopAt do
        if p:IsA("GuiObject") and p.Visible == false then
            return false
        end
        p = p.Parent
    end
    return true
end

local function getDialogButtons(f)
    local btns = {}
    if not f then
        return btns
    end
    for _, inst in ipairs(descendantsOf(f)) do
        if inst:IsA("GuiButton")
            and isVisibleChain(inst, f)
            and inst.AbsoluteSize.X > 8
            and inst.AbsoluteSize.Y > 8 then
            table.insert(btns, inst)
            if #btns >= 15 then
                break
            end
        end
    end
    return btns
end

local function findDialogFrame()
    local pg = getPlayerGui()
    if not pg then
        return nil
    end
    -- thử các path quen thuộc trước (nhanh)
    local direct = nil
    pcall(function()
        local mainGui = pg:FindFirstChild("Main")
        direct = pg:FindFirstChild("Dialog")
            or (mainGui and mainGui:FindFirstChild("Dialog"))
            or pg:FindFirstChild("DialogFrame")
            or (mainGui and mainGui:FindFirstChild("DialogFrame"))
    end)
    if direct and direct:IsA("GuiObject") and direct.Visible then
        if #getDialogButtons(direct) > 0 then
            return direct
        end
    end
    -- quét tổng quát theo từ khóa
    local bestF, bestA = nil, 0
    for _, inst in ipairs(getPlayerGuiDescendants()) do
        if (inst:IsA("Frame") or inst:IsA("ImageLabel"))
            and inst.Visible
            and matchesKeywords(inst.Name, CONFIG.DialogKeywords) then
            local sz = inst.AbsoluteSize
            if sz.Y > 60 and sz.X > 120 then
                local a = sz.X * sz.Y
                if a > bestA then
                    bestF, bestA = inst, a
                end
            end
        end
    end
    if bestF and #getDialogButtons(bestF) > 0 then
        return bestF
    end
    return nil
end

local function pickSkipButton(f)
    local btns = getDialogButtons(f)
    if #btns == 0 then
        return nil
    end
    -- 1) ưu tiên nút có tên gợi ý "bỏ qua / tiếp theo"
    for _, b in ipairs(btns) do
        if matchesKeywords(b.Name, CONFIG.SkipButtonKeywords)
            or (b:IsA("TextButton") and matchesKeywords(b.Text or "", CONFIG.SkipButtonKeywords)) then
            return b
        end
    end
    -- 2) nút nằm bên phải cùng của khung thoại (như game thường đặt)
    local right, rx = nil, -math.huge
    for _, b in ipairs(btns) do
        local x = b.AbsolutePosition.X + b.AbsoluteSize.X
        if x > rx then
            rx, right = x, b
        end
    end
    return right
end

local function clickButton(btn)
    if not btn then
        return false
    end
    local clicked = false
    if VirtualInputManager then
        pcall(function()
            local ap = btn.AbsolutePosition
            local as = btn.AbsoluteSize
            local x = ap.X + as.X / 2
            local y = ap.Y + as.Y / 2
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, true,  game, 1)
            task.wait(0.04)
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
            clicked = true
        end)
    end
    if not clicked then
        pcall(function()
            if firesignal and btn.MouseButton1Click then
                firesignal(btn.MouseButton1Click)
            end
            clicked = true
        end)
        pcall(function()
            if firesignal and btn.Activated then
                firesignal(btn.Activated)
            end
        end)
    end
    return clicked
end

local function dialogActive()
    local f = findDialogFrame()
    if not f or not f.Visible then
        return false
    end
    if #getDialogButtons(f) > 0 then
        return true
    end
    local txt = guiTextSnapshot(f)
    return #txt > 5
end

local function skipDialogOnce()
    local f = findDialogFrame()
    if not f or not f.Visible then
        return false
    end
    local b = pickSkipButton(f)
    if b then
        return clickButton(b)
    end
    -- không tìm thấy nút -> thử bấm vào giữa khung thoại (dưới cùng)
    pcall(function()
        if VirtualInputManager then
            local ap, as = f.AbsolutePosition, f.AbsoluteSize
            local x = ap.X + as.X / 2
            local y = ap.Y + as.Y * 0.85
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, true,  game, 1)
            task.wait(0.04)
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
        end
    end)
    return true
end

local function skipAllDialogs(timeout)
    local deadline = now() + (timeout or 20)
    while now() < deadline do
        if not State.running then
            return
        end
        if not dialogActive() then
            return
        end
        skipDialogOnce()
        task.wait(0.3)
    end
end

--========================================================================
-- 9) MELEE + CHIẾN ĐẤU
--========================================================================
local function findMeleeTool()
    local c = getChar()
    if c then
        local cur = c:FindFirstChildOfClass("Tool")
        if cur and matchesKeywords(cur.Name, CONFIG.MeleeKeywords) then
            return cur
        end
    end
    local bp = LP:FindFirstChildOfClass("Backpack")
    if bp then
        for _, t in ipairs(bp:GetChildren()) do
            if t:IsA("Tool") and matchesKeywords(t.Name, CONFIG.MeleeKeywords) then
                return t
            end
        end
    end
    return nil
end

local function equipMelee()
    local c = getChar()
    if not c then
        return nil
    end
    local cur = c:FindFirstChildOfClass("Tool")
    if cur and matchesKeywords(cur.Name, CONFIG.MeleeKeywords) then
        return cur
    end
    local tool = findMeleeTool()
    if not tool then
        -- fallback: tool đầu tiên không phải trái ác quỷ / súng / kiếm
        local bp = LP:FindFirstChildOfClass("Backpack")
        if bp then
            for _, t in ipairs(bp:GetChildren()) do
                if t:IsA("Tool") and not matchesKeywords(t.Name, {"fruit", "gun", "sword"}) then
                    tool = t
                    break
                end
            end
            if not tool then
                for _, t in ipairs(bp:GetChildren()) do
                    if t:IsA("Tool") then
                        tool = t
                        break
                    end
                end
            end
        end
    end
    if tool then
        local h = c:FindFirstChildOfClass("Humanoid")
        if h then
            pcall(function() h:EquipTool(tool) end)
        end
        waitUntil(function()
            local cc = getChar()
            return cc ~= nil and cc:FindFirstChildOfClass("Tool") == tool
        end, 2, 0.1)
    end
    return tool
end

local function attackOnce()
    local c = getChar()
    local t = c and c:FindFirstChildOfClass("Tool")
    if t then
        pcall(function() t:Activate() end)
    end
end

local function isEnemyCandidate(m)
    if not m:IsA("Model") then
        return false
    end
    if m == getChar() then
        return false
    end
    if Players:GetPlayerFromCharacter(m) then
        return false
    end
    local h = m:FindFirstChildOfClass("Humanoid")
    if not h or h.Health <= 0 then
        return false
    end
    return true
end

local function nearestEnemy(centerPos, radius)
    local best, bd = nil, math.huge
    local folder = Workspace:FindFirstChild("Enemies")
    if folder then
        for _, m in ipairs(folder:GetChildren()) do
            if isEnemyCandidate(m) then
                local p = posOf(m)
                if p then
                    local d = (p - centerPos).Magnitude
                    if d <= radius and d < bd then
                        best, bd = m, d
                    end
                end
            end
        end
        if best then
            return best
        end
    end
    -- fallback: quét model cấp cao nhất của workspace
    for _, m in ipairs(Workspace:GetChildren()) do
        if isEnemyCandidate(m) then
            local p = posOf(m)
            if p then
                local d = (p - centerPos).Magnitude
                if d <= radius and d < bd then
                    best, bd = m, d
                end
            end
        end
    end
    return best
end

-- Đánh 1 mục tiêu bằng Melee: lơ lửng trên đầu, tự M1 đến khi chết
local function fightEnemy(enemyModel, timeout)
    if not enemyModel then
        return false
    end
    local hum = enemyModel:FindFirstChildOfClass("Humanoid")
    if not hum then
        return false
    end
    equipMelee()
    noclipOn()

    -- giữ vị trí trên đầu NPC bằng Heartbeat (mượt, không bị văng ra)
    local hbConn = RunService.Heartbeat:Connect(function()
        local h   = enemyModel:FindFirstChildOfClass("Humanoid")
        local ehrp = enemyModel:FindFirstChild("HumanoidRootPart")
            or enemyModel.PrimaryPart
            or enemyModel:FindFirstChildWhichIsA("BasePart", true)
        local root = getRoot(false)
        if h and h.Health > 0 and ehrp and root then
            local epos  = ehrp.Position
            local hover = epos + Vector3.new(0, CONFIG.HoverHeight, 0)
            pcall(function()
                root.CFrame = CFrame.lookAt(hover, Vector3.new(epos.X, hover.Y, epos.Z))
            end)
        end
    end)

    local deadline = now() + (timeout or 90)
    local killed = false
    while State.running and now() < deadline do
        if not enemyModel.Parent then
            killed = true
            break
        end
        local h = enemyModel:FindFirstChildOfClass("Humanoid")
        if not h or h.Health <= 0 then
            killed = true
            break
        end
        attackOnce()
        task.wait(CONFIG.AttackInterval)
    end

    hbConn:Disconnect()
    noclipOff()
    return killed
end

--========================================================================
-- 10) NHIỆM VỤ ĐẠI BÁC (BẮN 3 PHÁT CỨU NPC TRONG LỌ)
--========================================================================
local function aimCannonAt(cannonModel, targetPos)
    local prim = cannonModel.PrimaryPart or cannonModel:FindFirstChildWhichIsA("BasePart", true)
    if not prim or not targetPos then
        return
    end
    pcall(function()
        local src = prim.Position
        local dir = targetPos - src
        if dir.Magnitude < 1 then
            return
        end
        -- ngắm hơi chếch lên để đạn đi theo quỹ đạo xa hơn
        local aimPos = targetPos + Vector3.new(0, dir.Magnitude * 0.15, 0)
        prim.CFrame = CFrame.lookAt(src, aimPos)
    end)
end

local function doCannonTask(roomPos)
    setPhase("NHIỆM VỤ ĐẠI BÁC - CỨU NPC")
    local cands = findModelsByKeywords(Workspace, CONFIG.CannonKeywords, 12)
    local near  = sortByDistance(cands, roomPos)
    local cannonE = near[1]
    if not cannonE then
        setStatus("Không tìm thấy đại bác trong khu vực - bỏ qua.")
        return false
    end

    flyTo(cannonE.pos + Vector3.new(0, 4, 0), {timeout = 45})
    refreshPromptCache(true)

    -- mục tiêu: NPC trong lọ tròn (bottle / jar / cage ...)
    local targets = findModelsByKeywords(Workspace, CONFIG.JarTargetKeywords, 12)
    local tsorted = sortByDistance(targets, cannonE.pos)
    local targetPos = tsorted[1] and tsorted[1].pos or nil
    if not targetPos then
        local en = nearestEnemy(cannonE.pos, CONFIG.RoomScanRadius)
        targetPos = en and posOf(en) or nil
    end
    if targetPos then
        setStatus("Đã khóa mục tiêu - bắt đầu bắn "..CONFIG.CannonShots.." phát.")
    else
        setStatus("Không rõ mục tiêu - bắn theo hướng mặc định.")
    end

    local prompt = findPromptNear(cannonE.pos, 35, nil, false)
    local fired = 0
    for i = 1, CONFIG.CannonShots do
        if not State.running then
            break
        end
        if targetPos then
            aimCannonAt(cannonE.inst, targetPos)
        end
        local okF = false
        if prompt then
            okF = firePrompt(prompt)
        else
            okF = fireClickNear(cannonE.pos, 35)
        end
        if okF then
            fired = fired + 1
        end
        setStatus("Bắn đại bác: phát "..i.."/"..CONFIG.CannonShots)
        task.wait(CONFIG.CannonShotGap)
    end
    setStatus("Đại bác: đã bắn "..fired.."/"..CONFIG.CannonShots.." phát.")
    return fired > 0
end

--========================================================================
-- 11) ZIOLES / GACHA - ĐỢI KẾT QUẢ RỒI BỎ QUA THOẠI
--========================================================================
guiTextSnapshot = function(scope)
    local root = scope or findDialogFrame() or getPlayerGui()
    if not root then
        return ""
    end
    local parts = {}
    for _, inst in ipairs(descendantsOf(root)) do
        if (inst:IsA("TextLabel") or inst:IsA("TextBox"))
            and inst.Visible and inst.Text and #inst.Text > 0 then
            table.insert(parts, inst.Text)
            if #parts >= 120 then
                break
            end
        end
    end
    return (table.concat(parts, " | "):lower())
end

local function doGachaTask(roomPos)
    setPhase("ZIOLES - ĐỢI GACHA XONG")
    local deadline  = now() + CONFIG.GachaTimeout
    local gotResult = false

    while State.running and now() < deadline do
        local txt = guiTextSnapshot(findDialogFrame())
        if #txt > 0 then
            for _, kw in ipairs(CONFIG.GachaResultKeywords) do
                local k1 = kw:lower()
                local k2 = (kw:lower():gsub("[%s_%-%.]", ""))
                if (#k1 > 0 and txt:find(k1, 1, true))
                    or (#k2 > 0 and txt:find(k2, 1, true)) then
                    gotResult = true
                    break
                end
            end
        end
        if gotResult then
            break
        end
        skipDialogOnce()
        task.wait(0.4)
    end

    if gotResult then
        setStatus("Đã bắt được kết quả gacha (trái fake / nhân kẹo) - bỏ qua hết thoại.")
    else
        setStatus("Không bắt được chữ kết quả gacha - bỏ qua thoại theo cách tổng quát.")
    end
    skipAllDialogs(25)
    return true
end

--========================================================================
-- 12) NHIỆM VỤ TRONG NHÀ ỐNG KHÓI
--========================================================================
local function doInsideTasks()
    local insidePos = getRootPos(3)
    if not insidePos then
        return
    end
    State.currentInsidePos = insidePos

    local flags     = {cannon = false, gacha = false, extra = 0}
    local idleSince = now()
    local deadline  = now() + CONFIG.RoomTaskTimeout
    refreshPromptCache(true)
    setPhase("LÀM NHIỆM VỤ TRONG NHÀ ỐNG KHÓI")

    while State.running and now() < deadline do
        waitRespawn(15)
        local myPos = getRootPos(2)
        if not myPos then
            break
        end

        if dialogActive() then
            -- thoại NPC -> bấm nút bỏ qua liên tục
            skipDialogOnce()
            idleSince = now()
            task.wait(0.25)
        else
            local enemy = nearestEnemy(myPos, CONFIG.RoomEnemyRadius)
            if enemy then
                setPhase("ĐÁNH NPC BẰNG MELEE (TRONG NHÀ)")
                fightEnemy(enemy, 150)
                idleSince = now()
                refreshPromptCache(true)
            elseif not flags.cannon then
                local cands = findModelsByKeywords(Workspace, CONFIG.CannonKeywords, 12)
                local near  = sortByDistance(cands, myPos)
                if near[1] and near[1].dist <= CONFIG.RoomScanRadius then
                    doCannonTask(myPos)
                end
                flags.cannon = true
                idleSince = now()
            elseif not flags.gacha then
                local gs = findModelsByKeywords(Workspace, CONFIG.GachaKeywords, 12)
                local gn = sortByDistance(gs, myPos)
                if gn[1] and gn[1].dist <= CONFIG.RoomScanRadius then
                    doGachaTask(myPos)
                end
                flags.gacha = true
                idleSince = now()
            else
                -- nhiệm vụ đặc biệt chưa biết: thử bấm prompt quanh người
                local pr = findPromptNear(myPos, 25, nil, false)
                if pr and flags.extra < CONFIG.MaxExtraPrompts then
                    flags.extra = flags.extra + 1
                    setStatus("Thử xử lý nhiệm vụ phụ ("..flags.extra.."/"..CONFIG.MaxExtraPrompts..")...")
                    firePrompt(pr)
                    task.wait(1.5)
                    idleSince = now()
                elseif now() - idleSince > 2 then
                    setStatus("Nhiệm vụ trong nhà hoàn tất - chuẩn bị thoát.")
                    break
                else
                    task.wait(0.3)
                end
            end
        end
    end
end

--========================================================================
-- 13) VÀO / RA NHÀ ỐNG KHÓI
--========================================================================
local function enterChimney(entry)
    setPhase("BAY TỚI ỐNG KHÓI GẦN NHẤT & CHUI VÀO")
    local ch   = entry.inst
    local pos  = entry.pos
    State.currentChimneyPos = pos
    local basePos = getRootPos(2) or pos

    for attempt = 1, CONFIG.EnterRetry do
        if not State.running then
            return false
        end
        setStatus("Lần thử "..attempt.."/"..CONFIG.EnterRetry.." - đang chui vào ống khói...")
        noclipOn()
        flyTo(pos + Vector3.new(0, 6, 0), {timeout = 45})
        noclipOn() -- flyTo tự tắt noclip, bật lại để chui không kẹt

        refreshPromptCache(true)
        local prompt = findPromptNear(pos, 30, nil, false)
        if prompt then
            firePrompt(prompt)
        else
            -- không thấy prompt: tự teleport xuyên xuống ống khói
            smallTeleport(CFrame.new(pos - Vector3.new(0, 5, 0)))
        end

        local entered = waitUntil(function()
            local p = getRootPos(false)
            if not p then
                return false
            end
            if (p - basePos).Magnitude > 45 then
                return true
            end
            if dialogActive() then
                return true
            end
            return nearestEnemy(p, 55) ~= nil
        end, CONFIG.EnterTimeout, 0.2)

        noclipOff()
        if entered then
            setStatus("Đã vào trong nhà ống khói!")
            task.wait(0.8)
            return true
        end
        task.wait(0.6)
    end

    setStatus("Ống khói này không vào được - đánh dấu bỏ qua.")
    State.unavailable[ch] = true
    return false
end

local function exitHouse()
    setPhase("THOÁT NHÀ QUA LÒ SƯỞI")
    local insidePos = getRootPos(2) or State.currentInsidePos
    if not insidePos then
        return false
    end
    refreshPromptCache(true)

    local pr = findPromptNear(insidePos, 130, CONFIG.ExitKeywords, false)
        or findPromptNear(getRootPos(1) or insidePos, 130, CONFIG.ExitKeywords, false)
        or findPromptNear(insidePos, 90, nil, true)

    if pr then
        firePrompt(pr)
        local moved = waitUntil(function()
            local p = getRootPos(false)
            return p ~= nil and (p - insidePos).Magnitude > 60
        end, 22, 0.25)
        if moved then
            setStatus("Đã thoát khỏi nhà ống khói.")
            task.wait(0.5)
            return true
        end
    end

    -- fallback: bay xuyên tường lên trời rồi ra mép ống khói
    setStatus("Không tìm thấy lò sưởi - bay xuyên tường ra ngoài.")
    noclipOn()
    flyTo(insidePos + Vector3.new(0, 75, 0), {timeout = 35})
    if State.currentChimneyPos then
        flyTo(State.currentChimneyPos + Vector3.new(0, 12, 0), {timeout = 50})
    end
    noclipOff()
    return true
end

--========================================================================
-- 14) DÒ ĐỐI TƯỢNG SỰ KIỆN (SANTA / ĐẢO / ỐNG KHÓI / SAFE ZONE)
--========================================================================
local function findSanta()
    local myPos = getRootPos(2) or Vector3.new()
    local cands = findModelsByKeywords(Workspace, CONFIG.SantaKeywords, 30)
    local best = nil
    for _, c in ipairs(cands) do
        local p = posOf(c)
        if p then
            local score = (p - myPos).Magnitude
            if c:FindFirstChildOfClass("Humanoid") then
                score = score - 5000 -- ưu tiên NPC thật (model có Humanoid)
            elseif c.Parent and c.Parent:IsA("Model") and c.Parent:FindFirstChildOfClass("Humanoid") then
                score = score - 2500
            end
            if not best or score < best.score then
                best = {inst = c, pos = p, score = score}
            end
        end
    end
    return best
end

local function findChimneyEntries()
    local myPos = getRootPos(2) or Vector3.new()
    local cands = findModelsByKeywords(Workspace, CONFIG.ChimneyKeywords, 60)
    local entries = {}
    for _, c in ipairs(cands) do
        if State.unavailable[c] ~= true then
            local p = posOf(c)
            if p then
                table.insert(entries, {
                    inst = c,
                    pos  = p,
                    dist = (p - myPos).Magnitude,
                })
            end
        end
    end
    table.sort(entries, function(a, b) return a.dist < b.dist end)
    entries = dedupeClose(entries, 15)
    return entries
end

local function findEventIslandPos()
    local santa = findSanta()
    if santa then
        return santa.pos
    end
    local chim = findChimneyEntries()
    if chim[1] then
        return chim[1].pos
    end
    local myPos  = getRootPos(2) or Vector3.new()
    local islands = findModelsByKeywords(Workspace, CONFIG.IslandKeywords, 30)
    local sorted  = sortByDistance(islands, myPos)
    for _, e in ipairs(sorted) do
        if e.inst:IsA("Model") then
            return e.pos
        end
    end
    if sorted[1] then
        return sorted[1].pos
    end
    return nil
end

local function findSafeZonePos()
    local myPos = getRootPos(2) or Vector3.new()
    local sz    = findModelsByKeywords(Workspace, CONFIG.SafeZoneKeywords, 20)
    local sorted = sortByDistance(sz, myPos)
    for _, e in ipairs(sorted) do
        if matchesKeywords(e.inst.Name, {"safe"}) then
            return e.pos + Vector3.new(0, 4, 0)
        end
    end
    local sp = Workspace:FindFirstChildOfClass("SpawnLocation")
    if sp then
        return sp.Position + Vector3.new(0, 4, 0)
    end
    if sorted[1] then
        return sorted[1].pos + Vector3.new(0, 4, 0)
    end
    local island = findEventIslandPos()
    if island then
        return island + Vector3.new(0, CONFIG.FlyAltitude + 80, 0)
    end
    return Vector3.new(0, 200, 0)
end

--========================================================================
-- 15) GẶP SANTA - KIỂM TRA LƯỢT
--========================================================================
local function talkToSanta()
    local santa = findSanta()
    if not santa then
        return "NO_SANTA"
    end
    setPhase("GẶP SANTA - KIỂM TRA LƯỢT CÒN LẠI")
    flyTo(santa.pos + Vector3.new(0, 4, 0), {timeout = 60})
    refreshPromptCache(true)

    local pr = findPromptNear(santa.pos, 25, nil, true)
    if pr then
        firePrompt(pr)
    end

    local opened = waitUntil(function()
        return dialogActive()
    end, 6, 0.2)
    if not opened then
        return "UNKNOWN"
    end
    task.wait(0.6)

    -- đọc nội dung thoại để nhận biết cooldown
    local text = guiTextSnapshot(findDialogFrame())
    local isCooldown = false
    for _, kw in ipairs(CONFIG.CooldownTextKeywords) do
        local k1 = kw:lower()
        if #k1 > 0 and text:find(k1, 1, true) then
            isCooldown = true
            break
        end
    end
    skipAllDialogs(20)
    if isCooldown then
        return "COOLDOWN"
    end
    return "OK"
end

local function talkToSantaSafe()
    local ok, res = pcall(talkToSanta)
    if ok and type(res) == "string" then
        return res
    end
    return "UNKNOWN"
end

--========================================================================
-- 16) COOLDOWN - TREO SAFE ZONE 15-25 PHÚT (NGẪU NHIÊN) + ANTI-AFK
--========================================================================
local function cooldownCountdownLoop()
    while State.running and now() < State.cooldownUntil do
        waitRespawn(20)
        local remain = State.cooldownUntil - now()
        setStatus("Treo ở Safe Zone - còn lại "..fmtTime(remain).." | Anti-AFK đang chạy.")
        if UI.barFill then
            local ratio = 1 - remain / math.max(1, State.cooldownTotal)
            UI.barFill.Size = UDim2.new(math.clamp(ratio, 0, 1), 0, 1, 0)
        end
        if CONFIG.AntiAFK and now() - lastAntiAfk > 45 then
            lastAntiAfk = now()
            pcall(function()
                if VirtualUser then
                    VirtualUser:CaptureController()
                    VirtualUser:ClickButton2(Vector2.new())
                end
            end)
        end
        task.wait(1)
    end
    if UI.barFill then
        UI.barFill.Size = UDim2.new(0, 0, 1, 0)
    end
    if State.running and now() >= State.cooldownUntil then
        State.attemptsDone = 0
        State.unavailable  = {}
        updateInfo()
        setStatus("Hết thời gian chờ! Bắt đầu chu kỳ ống khói mới.")
        notify("Auto Farm Event", "Cooldown kết thúc - farm tiếp!", 4)
    end
end

local function waitCooldown(reason)
    local secs = randInt(CONFIG.CooldownMinSec, CONFIG.CooldownMaxSec)
    State.cooldownTotal = secs
    State.cooldownUntil = now() + secs
    setPhase("TREO SAFE ZONE - CHỜ COOLDOWN")
    setStatus(tostring(reason or "").." | Chờ "..fmtTime(secs)..".")
    updateInfo()
    notify("Auto Farm Event",
        "Hết lượt ống khói. Treo "..math.floor(secs / 60).." phút ở Safe Zone.", 6)

    local okSz, szPos = pcall(findSafeZonePos)
    if okSz and szPos then
        flyTo(szPos, {timeout = CONFIG.FlyTimeoutFar})
    end
    cooldownCountdownLoop()
end

--========================================================================
-- 17) KIỂM TRA ĐIỀU KIỆN + BAY TỚI ĐẢO
--========================================================================
local function qualifyCheck()
    setPhase("KIỂM TRA ĐIỀU KIỆN SỰ KIỆN")
    waitRespawn(30)
    if not isAlive() then
        setStatus("Nhân vật chưa hồi sinh - đợi...")
        return false
    end

    local lvl = getLevel()
    if lvl and lvl < CONFIG.MinLevel then
        setStatus("Level "..lvl.." chưa đủ "..CONFIG.MinLevel.." để làm sự kiện.")
        stopAutoFarm("Không đủ level cho sự kiện - tự tắt.")
        return false
    end

    refreshPromptCache(true)
    local santa    = findSanta()
    local chimneys = findChimneyEntries()
    local island   = findEventIslandPos()
    if not santa and #chimneys == 0 and not island then
        setStatus("Chưa thấy Santa / ống khói / đảo sự kiện nào - dò lại...")
        return false
    end

    setStatus("Đã xác nhận đủ điều kiện (Level: "..(lvl and tostring(lvl) or "?")..").")
    return true
end

local function goIsland()
    setPhase("BAY TỚI ĐẢO GIÁNG SINH")
    local island = findEventIslandPos()
    if not island then
        setStatus("Không xác định được đảo sự kiện.")
        return false
    end
    local myPos = getRootPos(2)
    if myPos and (myPos - island).Magnitude < 150 then
        setStatus("Đã đang ở đảo sự kiện.")
        return true
    end
    setStatus("Đang bay tới đảo Giáng sinh...")
    local base = myPos or island
    flyPath({
        Vector3.new(base.X, base.Y + CONFIG.FlyAltitude, base.Z),
        Vector3.new(island.X, island.Y + CONFIG.FlyAltitude, island.Z),
        island + Vector3.new(0, 12, 0),
    }, {timeout = CONFIG.FlyTimeoutFar})
    task.wait(0.5)
    return true
end

--========================================================================
-- 18) CHU KỲ CHÍNH (STATE MACHINE, MỌI BƯỚC CÓ TIMEOUT)
--========================================================================
local function stepCycle()
    -- đang trong cooldown -> treo tiếp phần còn lại
    if now() < State.cooldownUntil then
        setPhase("TIẾP TỤC CHỜ COOLDOWN")
        cooldownCountdownLoop()
        return
    end

    -- 1) kiểm tra điều kiện
    if not qualifyCheck() then
        if not State.running then
            return
        end
        qualifyFails = qualifyFails + 1
        if qualifyFails >= CONFIG.FindRetryLimit then
            stopAutoFarm("Không tìm thấy sự kiện / không đủ điều kiện sau nhiều lần dò.")
        else
            task.wait(CONFIG.FindRetryWait)
        end
        return
    end
    qualifyFails = 0

    -- 2) bay tới đảo sự kiện
    goIsland()
    if not State.running then
        return
    end

    -- 3) gặp Santa kiểm tra lượt
    local santaStatus = talkToSantaSafe()
    if santaStatus == "COOLDOWN" then
        waitCooldown("Santa báo đang trong thời gian chờ")
        return
    end

    -- 4) quét ống khói khả dụng (gần nhất trước)
    refreshPromptCache(true)
    local chimneys = findChimneyEntries()
    if #chimneys == 0 then
        if State.attemptsDone >= CONFIG.MaxChimneysPerCycle then
            waitCooldown("Đã làm hết "..CONFIG.MaxChimneysPerCycle.." ống khói")
        else
            zeroAvailable = zeroAvailable + 1
            if zeroAvailable >= 3 then
                zeroAvailable = 0
                waitCooldown("Không còn ống khói khả dụng")
            else
                setStatus("Tạm chưa có ống khói khả dụng - dò lại sau giây lát...")
                task.wait(CONFIG.FindRetryWait)
            end
        end
        return
    end
    zeroAvailable = 0

    -- 5) lần lượt vào từng ống khói gần nhất
    local didAny = false
    for _, entry in ipairs(chimneys) do
        if not State.running then
            break
        end
        if State.attemptsDone >= CONFIG.MaxChimneysPerCycle then
            setStatus("Đã đạt giới hạn "..CONFIG.MaxChimneysPerCycle.." lượt / chu kỳ.")
            break
        end
        if enterChimney(entry) then
            doInsideTasks()
            exitHouse()
            State.attemptsDone = State.attemptsDone + 1
            didAny = true
            updateInfo()
            notify("Auto Farm Event",
                "Hoàn thành ống khói "..State.attemptsDone.."/"..CONFIG.MaxChimneysPerCycle, 3)
            task.wait(1)
        else
            task.wait(0.5)
        end
    end
    if not State.running then
        return
    end

    -- 6) hết lượt / không vào được ống nào -> treo safe zone chờ cooldown
    if State.attemptsDone >= CONFIG.MaxChimneysPerCycle then
        waitCooldown("Đã làm hết "..CONFIG.MaxChimneysPerCycle.." ống khói")
    elseif not didAny and #chimneys > 0 then
        waitCooldown("Không thể vào ống khói nào - theo cơ chế phải chờ")
    end
end

--========================================================================
-- 19) VÒNG LẶP CHÍNH + BẬT/TẮT
--========================================================================
local function mainLoop()
    notify("Auto Farm Event", "BẬT Auto Farm sự kiện!", 4)
    while State.running do
        waitRespawn(30)
        if not State.running then
            break
        end
        local ok, err = pcall(stepCycle)
        if not ok then
            consecutiveErrors = consecutiveErrors + 1
            setStatus("Lỗi: "..tostring(err))
            notify("Auto Farm Event", "Lỗi: "..tostring(err), 5)
            if consecutiveErrors >= CONFIG.MaxConsecutiveErrors then
                stopAutoFarm("Dừng vì lỗi lặp lại nhiều lần.")
                break
            end
            task.wait(2)
        else
            consecutiveErrors = 0
        end
        task.wait(0.5)
    end
end

startAutoFarm = function()
    if State.running then
        return
    end
    State.running     = true
    qualifyFails      = 0
    consecutiveErrors = 0
    if setToggleUI then
        setToggleUI(true)
    end
    setStatus("Đang khởi động quy trình Auto Farm...")
    task.spawn(function()
        mainLoop()
        if not State.running and setToggleUI then
            setToggleUI(false)
        end
    end)
end

stopAutoFarm = function(reason)
    State.running = false
    cancelTween()
    noclipOff()
    if setToggleUI then
        setToggleUI(false)
    end
    if setPhase then
        setPhase("ĐÃ TẮT")
    end
    if setStatus then
        setStatus(tostring(reason or "Auto Farm đã tắt."))
    end
    notify("Auto Farm Event", tostring(reason or "Đã tắt Auto Farm."), 4)
end

--========================================================================
-- 20) GUI (XANH DƯƠNG - VIỀN XANH DƯƠNG, NÚT BẬT/TẮT GIỮA, X = THÀNH QUẢ CẦU)
--========================================================================
local THEME = {
    Bg      = Color3.fromRGB(10, 22, 48),
    Panel   = Color3.fromRGB(16, 34, 70),
    Border  = Color3.fromRGB(0, 132, 255),
    Accent  = Color3.fromRGB(0, 170, 255),
    Text    = Color3.fromRGB(215, 235, 255),
    SubText = Color3.fromRGB(150, 190, 235),
    On      = Color3.fromRGB(0, 185, 105),
    Off     = Color3.fromRGB(205, 62, 62),
}

local function destroyOldGui()
    local targets = {}
    pcall(function()
        if gethui then
            table.insert(targets, gethui())
        end
    end)
    pcall(function()
        table.insert(targets, game:GetService("CoreGui"))
    end)
    pcall(function()
        local pg = LP:FindFirstChildOfClass("PlayerGui")
        if pg then
            table.insert(targets, pg)
        end
    end)
    for _, par in ipairs(targets) do
        if par then
            pcall(function()
                for _, chd in ipairs(par:GetChildren()) do
                    if chd.Name == CONFIG.GuiName then
                        chd:Destroy()
                    end
                end
            end)
        end
    end
end

local function make(class, props, parent)
    local inst = Instance.new(class)
    for k, v in pairs(props) do
        inst[k] = v
    end
    if parent then
        inst.Parent = parent
    end
    return inst
end

local function buildGui()
    destroyOldGui()

    local gui = make("ScreenGui", {
        Name           = CONFIG.GuiName,
        ResetOnSpawn   = false,
        DisplayOrder   = 9999,
        IgnoreGuiInset = true,
    })
    local parented = false
    pcall(function()
        if gethui then
            gui.Parent = gethui()
            parented   = true
        end
    end)
    if not parented then
        pcall(function()
            gui.Parent = game:GetService("CoreGui")
            parented   = true
        end)
    end
    if not parented or not gui.Parent then
        gui.Parent = LP:WaitForChild("PlayerGui")
    end

    -- khung chính
    local main = make("Frame", {
        Name             = "Main",
        Size             = UDim2.fromOffset(330, 276),
        Position         = UDim2.new(0, 18, 0, 110),
        BackgroundColor3 = THEME.Bg,
        BorderSizePixel  = 0,
        Active           = true,
    }, gui)
    make("UICorner", {CornerRadius = UDim.new(0, 12)}, main)
    make("UIStroke", {Color = THEME.Border, Thickness = 2}, main)

    -- thanh tiêu đề (kéo di chuyển)
    local titleBar = make("Frame", {
        Name             = "TitleBar",
        Size             = UDim2.new(1, 0, 0, 34),
        BackgroundColor3 = THEME.Panel,
        BorderSizePixel  = 0,
    }, main)
    make("UICorner", {CornerRadius = UDim.new(0, 12)}, titleBar)
    make("TextLabel", {
        Name             = "Title",
        Text             = "AUTO FARM EVENT | SANTA XMAS",
        Font             = Enum.Font.GothamBold,
        TextSize         = 14,
        TextColor3       = THEME.Text,
        BackgroundTransparency = 1,
        Size             = UDim2.new(1, -44, 1, 0),
        Position         = UDim2.new(0, 12, 0, 0),
        TextXAlignment   = Enum.TextXAlignment.Left,
    }, titleBar)

    local closeBtn = make("TextButton", {
        Name             = "Close",
        Text             = "X",
        Size             = UDim2.fromOffset(24, 24),
        Position         = UDim2.new(1, -30, 0, 5),
        BackgroundColor3 = Color3.fromRGB(58, 22, 34),
        TextColor3       = Color3.fromRGB(255, 130, 130),
        Font             = Enum.Font.GothamBold,
        TextSize         = 14,
        BorderSizePixel  = 0,
    }, titleBar)
    make("UICorner", {CornerRadius = UDim.new(0, 8)}, closeBtn)

    -- nút bật / tắt ở GIỮA menu
    local toggleBtn = make("TextButton", {
        Name             = "Toggle",
        Text             = "AUTO FARM EVENT: OFF",
        Size             = UDim2.fromOffset(266, 52),
        Position         = UDim2.new(0.5, 0, 0, 52),
        AnchorPoint      = Vector2.new(0.5, 0),
        BackgroundColor3 = THEME.Off,
        TextColor3       = Color3.fromRGB(255, 255, 255),
        Font             = Enum.Font.GothamBold,
        TextSize         = 16,
        BorderSizePixel  = 0,
    }, main)
    make("UICorner", {CornerRadius = UDim.new(0, 10)}, toggleBtn)
    make("UIStroke", {Color = THEME.Border, Thickness = 1.5}, toggleBtn)

    -- trạng thái
    local phaseLbl = make("TextLabel", {
        Name             = "Phase",
        Text             = "TRẠNG THÁI: CHỜ LỆNH",
        Font             = Enum.Font.GothamBold,
        TextSize         = 13,
        TextColor3       = THEME.Accent,
        BackgroundTransparency = 1,
        Size             = UDim2.new(1, -24, 0, 18),
        Position         = UDim2.new(0, 12, 0, 114),
        TextXAlignment   = Enum.TextXAlignment.Left,
    }, main)

    local statusLbl = make("TextLabel", {
        Name             = "Status",
        Text             = "Nhấn nút giữa để bật Auto Farm Event.",
        Font             = Enum.Font.Gotham,
        TextSize         = 12,
        TextColor3       = THEME.Text,
        TextWrapped      = true,
        BackgroundTransparency = 1,
        Size             = UDim2.new(1, -24, 0, 56),
        Position         = UDim2.new(0, 12, 0, 134),
        TextXAlignment   = Enum.TextXAlignment.Left,
        TextYAlignment   = Enum.TextYAlignment.Top,
    }, main)

    -- thanh tiến trình cooldown
    local barBg = make("Frame", {
        Name             = "BarBg",
        Size             = UDim2.new(1, -24, 0, 8),
        Position         = UDim2.new(0, 12, 0, 196),
        BackgroundColor3 = Color3.fromRGB(8, 16, 34),
        BorderSizePixel  = 0,
    }, main)
    make("UICorner", {CornerRadius = UDim.new(0, 4)}, barBg)
    local barFill = make("Frame", {
        Name             = "BarFill",
        Size             = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = THEME.Accent,
        BorderSizePixel  = 0,
    }, barBg)
    make("UICorner", {CornerRadius = UDim.new(0, 4)}, barFill)

    local infoLbl = make("TextLabel", {
        Name             = "Info",
        Text             = "Ống khói: 0/"..CONFIG.MaxChimneysPerCycle,
        Font             = Enum.Font.Gotham,
        TextSize         = 12,
        TextColor3       = THEME.SubText,
        BackgroundTransparency = 1,
        Size             = UDim2.new(1, -24, 0, 18),
        Position         = UDim2.new(0, 12, 0, 210),
        TextXAlignment   = Enum.TextXAlignment.Left,
    }, main)

    local footLbl = make("TextLabel", {
        Name             = "Foot",
        Text             = "RightCtrl = ẩn/hiện | Kéo tiêu đề để di chuyển | v1.0.0",
        Font             = Enum.Font.Gotham,
        TextSize         = 11,
        TextColor3       = THEME.SubText,
        BackgroundTransparency = 1,
        Size             = UDim2.new(1, -24, 0, 16),
        Position         = UDim2.new(0, 12, 0, 236),
        TextXAlignment   = Enum.TextXAlignment.Left,
    }, main)

    -- quả cầu tròn nhỏ (trạng thái thu gọn)
    local ball = make("Frame", {
        Name             = "Ball",
        Size             = UDim2.fromOffset(54, 54),
        Position         = UDim2.new(0, 20, 0, 430),
        BackgroundColor3 = THEME.Bg,
        BorderSizePixel  = 0,
        Visible          = false,
        Active           = true,
    }, gui)
    make("UICorner", {CornerRadius = UDim.new(1, 0)}, ball)
    make("UIStroke", {Color = THEME.Border, Thickness = 2}, ball)
    make("TextLabel", {
        Name             = "BallText",
        Text             = "AF",
        Size             = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        TextColor3       = THEME.Text,
        Font             = Enum.Font.GothamBold,
        TextSize         = 18,
    }, ball)

    UI.gui      = gui
    UI.main     = main
    UI.ball     = ball
    UI.toggleBtn = toggleBtn
    UI.phaseLbl = phaseLbl
    UI.statusLbl = statusLbl
    UI.infoLbl  = infoLbl
    UI.barFill  = barFill

    -- gán hàm hiển thị
    setStatus = function(text)
        if UI.statusLbl then
            UI.statusLbl.Text = tostring(text)
        end
    end
    setPhase = function(text)
        if UI.phaseLbl then
            UI.phaseLbl.Text = "TRẠNG THÁI: "..tostring(text)
        end
    end
    updateInfo = function()
        if UI.infoLbl then
            local cdTxt = "không"
            if now() < State.cooldownUntil then
                cdTxt = fmtTime(State.cooldownUntil - now())
            end
            UI.infoLbl.Text = "Ống khói: "..State.attemptsDone.."/"..CONFIG.MaxChimneysPerCycle
                .."  |  Cooldown: "..cdTxt
        end
    end
    setToggleUI = function(on)
        if UI.toggleBtn then
            UI.toggleBtn.Text = "AUTO FARM EVENT: "..(on and "ON" or "OFF")
            UI.toggleBtn.BackgroundColor3 = on and THEME.On or THEME.Off
        end
    end

    -- kéo thả chung (hỗ trợ chuột + cảm ứng, phân biệt kéo / bấm)
    local function makeDraggable(handle, target, onClick)
        local dragging = false
        local dragStart, startPos
        local moved = 0
        handle.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                moved    = 0
                dragStart = input.Position
                startPos  = target.Position
            end
        end)
        handle.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                if dragging and moved < 6 and onClick then
                    pcall(onClick)
                end
                dragging = false
            end
        end)
        UserInputService.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
                or input.UserInputType == Enum.UserInputType.Touch) then
                local delta = input.Position - dragStart
                moved = math.max(moved, delta.Magnitude)
                target.Position = UDim2.new(
                    startPos.X.Scale, startPos.X.Offset + delta.X,
                    startPos.Y.Scale, startPos.Y.Offset + delta.Y
                )
            end
        end)
    end

    makeDraggable(titleBar, main, nil)
    makeDraggable(ball, ball, function()
        ball.Visible = false
        main.Visible = true
    end)

    closeBtn.MouseButton1Click:Connect(function()
        main.Visible = false
        ball.Visible = true
    end)

    toggleBtn.MouseButton1Click:Connect(function()
        if State.running then
            stopAutoFarm("Đã tắt Auto Farm theo yêu cầu.")
        else
            startAutoFarm()
        end
    end)

    -- phím tắt ẩn / hiện menu
    UserInputService.InputBegan:Connect(function(input, gp)
        if gp then
            return
        end
        if input.KeyCode == CONFIG.HotkeyToggle then
            if main.Visible then
                main.Visible = false
                ball.Visible = true
            else
                ball.Visible = false
                main.Visible = true
            end
        end
    end)

    -- Anti-AFK (khi bị game để idle quá lâu)
    if CONFIG.AntiAFK and VirtualUser then
        LP.Idled:Connect(function()
            pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new())
            end)
        end)
    end

    -- hồi sinh: dọn noclip / tween cũ
    LP.CharacterAdded:Connect(function(c)
        cancelTween()
        noclipOff()
        pcall(function() c:WaitForChild("HumanoidRootPart", 10) end)
    end)

    setToggleUI(false)
    updateInfo()
    notify("Auto Farm Event", "Đã nạp script thành công!", 4)
end

buildGui()

pcall(function()
    if getgenv then
        getgenv().AF_XMAS_Stop  = stopAutoFarm
        getgenv().AF_XMAS_State = State
        getgenv().AF_XMAS_Config = CONFIG
    end
end)
