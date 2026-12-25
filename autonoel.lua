--[[========================================================================
    AUTO FARM EVENT GIÁNG SINH - SANTA / ỐNG KHÓI  (v2.0.0)
    Dành cho executor Roblox (Delta, Fluxus, Synapse, Wave, ...).

    THAY ĐỔI v2.0.0 (theo phản hồi + cơ chế sự kiện thật):
      * FIX bay: bỏ hẳn tween dài (nguyên nhân "bay tít lên trời"). Bay mới =
        dịch chuyển từng chặng ngắn (80 studs lên / 250 studs ngang / 50 hạ),
        có trần độ cao tuyệt đối + luôn chốt tới nơi bằng teleport ép.
        -> KHÔNG THỂ bay lên trời vô hạn nữa.
      * FIX quả cầu thu nhỏ: chuyển lên góc PHẢI trên màn hình (không đè
        nút di chuyển / nút nhảy của điện thoại).
      * FIX vào ống khói: đứng NGAY ĐỈNH ống khói (đúng cơ chế "rơi xuống
        ống khói") -> chạm trigger -> bấm prompt nếu có -> tự rơi xuống lòng
        ống khói nếu không có prompt.
      * FIX bật ON khi đang ở TRONG NHÀ: script phát hiện đang trong nhà
        (vòng tròn trắng + prompt Interact) và làm tiếp nhiệm vụ, KHÔNG tự
        ý dịch chuyển đi đâu hết.
      * NHIỆM VỤ TRONG NHÀ theo đúng 11 loại nhà của sự kiện ( xem bảng
        bên dưới ), tín hiệu hoàn thành = dòng chữ
        "All done here! Head back up the chimney."

    QUY TẮC CHUNG (cứng trong logic):
      Rơi xuống ống khói -> đi tới VÒNG TRẮNG trên sàn -> bấm INTERACT
      -> làm mini-task -> chờ chữ "All done here! Head back up the chimney."
      -> LEO NGƯỢC ỐNG KHÓI ra ngoài.

    BẢNG 11 NHÀ (script tự nhận diện & xử lý):
      1  Fruit Spinner Stall ..... vòng trắng + trao quà trực tiếp
      2  Father Tyrant ........... trao quà -> biến thể NÉ ĐÒN sinh tồn /
                                   biến thể ĐÁNH BẠI (melee)
      3  Stone Mygame ............ trao quà -> né xiềng xích (di chuyển /
                                   lơ lửng liên tục) đến hết giờ
      4  The Snow House .......... trao quà -> hạ 3 người tuyết
      5  Zer0's Lab .............. trao quà -> hòa bình (xong ngay) hoặc
                                   hạ Zer0 khi ông ta uống potion
      6  Two Bandits ............. trao quà -> hạ 2 tên cướp (Lv.2650)
      7  Luxury Boat Dealer ...... đại bác bắn trúng dấu X trên quả cầu
                                   tuyết đúng 3 phát -> quay lại chốt đơn
      8  Blox Fruit Dealer ....... trao quà -> giấy gói: xong ngay / than
                                   đá: hạ 2 Shipment Guards (Lv.2650)
      9  Rich Man ................ tương tác BÌNH HOA trước -> mới đặt quà
                                   vào vòng trắng
      10 Elves at Break Table .... nói chuyện Jingle + trao quà trực tiếp
      11 Chimney Inspector ....... thoại -> chọn "Special delivery! One
                                   present." -> đóng dấu APPROVED

    CHỐNG LỖI / CHỐNG TREO:
      - Mọi bước chờ đều có timeout; không có vòng lặp vô hạn.
      - pcall bao toàn bộ chu kỳ; lỗi lặp 10 lần liên tiếp thì tự tắt.
      - Chết => đợi hồi sinh rồi tự chạy tiếp. Anti-AFK tự động.
      - Chạy lại script không bị trùng GUI / trùng vòng lặp.

    CẢNH BÁO: Dùng script auto có thể trái quy định của game - tự cân nhắc rủi ro.
========================================================================]]

--========================================================================
-- 0) DỌN BẢN CŨ (chạy lại script không bị trùng)
--========================================================================
pcall(function()
    if getgenv and getgenv().AF_XMAS_Stop then
        getgenv().AF_XMAS_Stop("Nạp bản script mới - tự dừng bản cũ.")
    end
end)

--========================================================================
-- 1) SERVICES
--========================================================================
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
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

--========================================================================
-- 2) CONFIG - mọi thông số chỉnh tại đây
--========================================================================
local CONFIG = {
    -- [GUI]
    GuiName      = "AF_XmasEvent_Gui",
    HotkeyToggle = Enum.KeyCode.RightControl,

    -- [Di chuyển - Bay từng chặng ngắn, KHÔNG dùng tween dài]
    FlyTransitAltitude = 120,  -- độ cao bay ngang khi đường xa (so với đích)
    FlyStepUp          = 80,   -- mỗi bước leo cao tối đa (studs)
    FlyStepHoriz       = 250,  -- mỗi bước bay ngang tối đa (studs)
    FlyStepDelay       = 0.07, -- nghỉ giữa các bước (giây)
    FlyArriveDist      = 12,   -- khoảng cách coi như đã tới nơi
    FlyTimeoutFar      = 240,  -- giây tối đa cho đường bay xa
    FlyTimeoutNear     = 60,   -- giây tối đa cho đường bay ngắn

    -- [Điều kiện tham gia sự kiện (tự kiểm chứng)]
    MinLevel = 1,

    -- [Cơ chế ống khói]
    MaxChimneysPerCycle = 8,   -- tối đa 8 ống khói mỗi lượt Santa
    EnterTimeout        = 15,
    EnterRetry          = 3,   -- số lần thử chui vào mỗi ống khói
    RoomTaskTimeout     = 240, -- giây tối đa làm nhiệm vụ trong 1 nhà
    RoomScanRadius      = 120, -- bán kính quét đại bác / vòng trắng trong nhà
    RoomEnemyRadius     = 70,  -- bán kính nhận diện NPC cần đánh quanh người
    MaxExtraPrompts     = 4,   -- số lần thử bấm prompt lạ (nhiệm vụ đặc biệt)

    -- [Né đòn / sinh tồn (Father Tyrant biến thể 1, Stone Mygame)]
    DodgeMaxSec = 20,          -- mỗi đợt né tối đa (lặp lại đến khi xong)

    -- [Cooldown sự kiện]
    CooldownMinSec = 15 * 60,
    CooldownMaxSec = 25 * 60,

    -- [Chiến đấu - Melee]
    MeleeKeywords  = {"combat", "melee", "fist", "blackleg", "black leg", "superhuman",
                      "electric", "deathstep", "sharkman", "dragon", "godhuman", "sanguine"},
    AttackInterval = 0.22,
    HoverHeight    = 5,

    -- [Đại bác (Luxury Boat Dealer): bắn dấu X trên quả cầu tuyết 3 phát]
    CannonShots   = 3,
    CannonShotGap = 1.6,

    -- [Zioles / Gacha (nếu gặp)]
    GachaTimeout = 120,

    -- [Từ khóa nhận diện đối tượng] (viết thường, không dấu)
    SantaKeywords        = {"santa", "claws", "noel", "xmas"},
    IslandKeywords       = {"xmas", "christmas", "winter", "snow", "noel", "frost"},
    ChimneyKeywords      = {"chimney", "ongkhoi", "smokestack"},
    ExitKeywords         = {"fireplace", "exit", "leave", "outside"},
    CannonKeywords       = {"cannon", "daibac", "artillery"},
    GlobeKeywords        = {"snowglobe", "snow globe", "globe", "snowball"},
    MarkKeywords         = {"xmark", "redx", "mark", "target", "glass"},
    JarTargetKeywords    = {"bottle", "jar", "cage", "hostage"},
    VaseKeywords         = {"vase", "binhhoa"},
    WhiteCircleKeywords  = {"circle", "ring", "pad", "marker", "spot", "deliver", "giver", "standpoint"},
    InteractKeywords     = {"interact", "give", "deliver", "gift", "present", "handover"},
    GachaKeywords        = {"zioles", "gacha"},
    GachaResultKeywords  = {"fake", "plush", "stuffed", "toy", "thu nhoi", "thú",
                            "kẹo", "keo", "candy", "trai fake", "trái fake"},
    DialogKeywords       = {"dialog", "dialogue", "talk", "speech", "bubble", "conversation"},
    SkipButtonKeywords   = {"next", "skip", "continue", "close", "exit", "tiep", "boqua", "ok", "confirm"},
    DialogOptionKeywords = {"special delivery", "one present", "delivery"}, -- thoại Chimney Inspector
    SafeZoneKeywords     = {"safezone", "safe", "spawn"},
    CooldownTextKeywords = {"come back", "comeback", "cooldown", "wait", "minutes", "minute",
                            "phút", "phut", "đợi", "chờ", "cho mình", "tomorrow",
                            "ngày mai", "mai quay lại", "hẹn gặp"},
    -- Tín hiệu HOÀN THÀNH nhiệm vụ trong nhà (chữ trên màn hình)
    CompletionTextKeywords = {"all done here", "head back up the chimney", "back up the chimney"},

    -- [Khác]
    AntiAFK              = true,
    MaxConsecutiveErrors = 10,
    FindRetryLimit       = 6,
    FindRetryWait        = 20,
}

--========================================================================
-- 3) TRẠNG THÁI + GIAO DIỆN (khai báo trước)
--========================================================================
local State = {
    running           = false,
    attemptsDone      = 0,
    cooldownUntil     = 0,
    cooldownTotal     = 0,
    currentChimneyPos = nil,
    currentInsidePos  = nil,
    currentSpotPos    = nil,  -- vị trí vòng tròn trắng đang làm (chống đánh nhầm NPC thân thiện)
    unavailable       = {},
    promptCache       = {},
    clickCache        = {},
    humCache          = {},  -- model có Humanoid (NPC / BOSS trong nhà)
    humCacheTime      = 0,
    circleParts       = {},  -- part có tên kiểu vòng tròn
    whiteParts        = {},  -- part màu trắng phẳng nhỏ (vòng tròn trắng trên sàn)
}

local UI       = {}
local lastAntiAfk = 0
local qualifyFails = 0
local zeroAvailable = 0
local consecutiveErrors = 0

-- Hàm GUI gán thật ở phần buildGui (khai báo trước để logic gọi được)
local setStatus, setPhase, updateInfo, setToggleUI, startAutoFarm, stopAutoFarm
-- Hàm đọc text GUI (định nghĩa ở phần 9, nhưng được dùng sớm hơn)
local guiTextSnapshot

--========================================================================
-- 4) TIỆN ÍCH CƠ BẢN
--========================================================================
local function now()
    return os.clock()
end

local function rand(a, b)
    return a + math.random() * (b - a)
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
    return nil
end

--========================================================================
-- 6) NOCLIP + BAY TỪNG CHẶNG NGẮN (FIX "BAY TÍT LÊN TRỜI")
--    - Không dùng tween dài nữa (nguyên nhân các script khác bị bay lên trời)
--    - Mỗi bước chỉ di chuyển tối đa FlyStepUp / FlyStepHoriz studs
--    - Có deadline + chốt teleport ép => luôn tới nơi, không treo
--========================================================================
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

local function flyTo(targetPos, opts)
    opts = opts or {}
    local timeout = opts.timeout or CONFIG.FlyTimeoutNear
    local root = getRoot(5)
    if not root then
        return false
    end
    noclipOn()

    -- giới hạn biên an toàn cho tọa độ đích
    targetPos = Vector3.new(
        math.clamp(targetPos.X, -60000, 60000),
        math.clamp(targetPos.Y, -50, 5000),
        math.clamp(targetPos.Z, -60000, 60000)
    )

    local startPos = root.Position
    local flatStart = Vector3.new(targetPos.X - startPos.X, 0, targetPos.Z - startPos.Z).Magnitude
    local transitY
    if flatStart > 300 then
        transitY = targetPos.Y + CONFIG.FlyTransitAltitude -- đường xa: bay ngang cao over-an-toàn
    else
        transitY = math.max(startPos.Y, targetPos.Y) + 25  -- đường gần: chỉ hơi nhô lên
    end

    local deadline = now() + timeout
    local arrived = false

    while State.running and now() < deadline do
        local hum = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 then
            break
        end
        local pos = root.Position
        local flatVec = Vector3.new(targetPos.X - pos.X, 0, targetPos.Z - pos.Z)
        local flatDist = flatVec.Magnitude
        local dist3 = (targetPos - pos).Magnitude

        if dist3 < CONFIG.FlyArriveDist then
            arrived = true
            break
        elseif pos.Y < transitY - 6 then
            -- PHASE A: leo lên độ cao an toàn (từng bước 80 studs - không thể bay vô hạn)
            local ny = math.min(pos.Y + CONFIG.FlyStepUp, transitY)
            root.CFrame = CFrame.new(Vector3.new(pos.X, ny, pos.Z))
            task.wait(CONFIG.FlyStepDelay)
        elseif flatDist > CONFIG.FlyStepHoriz then
            -- PHASE B: bay ngang từng chặng 250 studs ở độ cao an toàn
            local dir = flatVec.Unit
            local move = math.min(CONFIG.FlyStepHoriz, flatDist - 100)
            if move < 10 then
                move = 10
            end
            local np = Vector3.new(pos.X + dir.X * move, transitY, pos.Z + dir.Z * move)
            root.CFrame = CFrame.new(np)
            task.wait(CONFIG.FlyStepDelay)
        else
            -- PHASE C: hạ xuống mục tiêu từng bước 50 studs
            local dir3 = (targetPos - pos)
            if dir3.Magnitude > 0 then
                dir3 = dir3.Unit
                local move = math.min(50, dist3)
                root.CFrame = CFrame.new(pos + dir3 * move)
                task.wait(CONFIG.FlyStepDelay)
            end
        end
    end

    -- luôn chốt tới nơi: nếu hết giờ mà chưa tới thì dịch chuyển thẳng (không treo)
    if not arrived and State.running then
        pcall(function()
            root.CFrame = CFrame.new(targetPos)
        end)
        task.wait(0.12)
        arrived = true
    end

    noclipOff()
    task.wait(0.1)
    return arrived
end

local function smallTeleport(cf)
    local root = getRoot(3)
    if root then
        pcall(function() root.CFrame = cf end)
    end
end

--========================================================================
-- 7) QUÉT WORKSPACE (CACHE) + PROMPT / CLICK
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

local function findPartNear(keywords, pos, radius)
    local cands = findModelsByKeywords(Workspace, keywords, 40)
    local sorted = sortByDistance(cands, pos)
    if sorted[1] and sorted[1].dist <= radius then
        return sorted[1]
    end
    return nil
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

-- Refresh toàn bộ cache: prompt, click, NPC (Humanoid), vòng tròn trắng
local function refreshPromptCache(force)
    State.promptCache = {}
    State.clickCache  = {}
    State.humCache    = {}
    State.circleParts = {}
    State.whiteParts  = {}
    for _, inst in ipairs(getWorkspaceDescendants(force)) do
        if inst:IsA("ProximityPrompt") then
            table.insert(State.promptCache, inst)
        elseif inst:IsA("ClickDetector") then
            table.insert(State.clickCache, inst)
        elseif inst:IsA("Model") and inst:FindFirstChildOfClass("Humanoid") then
            table.insert(State.humCache, inst)
        elseif inst:IsA("BasePart") then
            if matchesKeywords(inst.Name, CONFIG.WhiteCircleKeywords) then
                table.insert(State.circleParts, inst)
            else
                local okCol, col = pcall(function() return inst.Color end)
                if okCol and col.R > 0.85 and col.G > 0.85 and col.B > 0.85 then
                    local okSz, sz = pcall(function() return inst.Size end)
                    if okSz and sz.X < 22 and sz.Y < 4 and sz.Z < 22 then
                        table.insert(State.whiteParts, inst)
                        if #State.whiteParts >= 600 then
                            -- đủ rồi, không quét thêm cho nhẹ
                        end
                    end
                end
            end
        end
    end
    State.humCacheTime = now()
end

-- Tìm ProximityPrompt gần 1 vị trí (lọc từ khóa + cho phép fallback)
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

-- Prompt tương tác KHÔNG phải "Talk" (dùng cho vòng tròn trắng / bàn / bình...)
local function findInteractPrompt(pos, radius)
    local best = nil
    for _, pr in ipairs(State.promptCache) do
        local holder = pr.Parent
        if holder and pr.Enabled ~= false then
            local pp = holder:IsA("BasePart") and holder or holder:FindFirstChildWhichIsA("BasePart", true)
            local p  = pp and pp.Position or nil
            if p then
                local d = (p - pos).Magnitude
                if d <= radius then
                    local txt = pr.Name.." "..tostring(pr.ActionText).." "..tostring(pr.ObjectText)
                    if not matchesKeywords(txt, {"talk", "speak", "chat", "noichuyen"}) then
                        if not best or d < best.d then
                            best = {pr = pr, d = d}
                        end
                    end
                end
            end
        end
    end
    return best and best.pr or nil
end

-- Bấm ProximityPrompt an toàn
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
-- 8) DIALOG NPC - BỎ QUA NHANH + CHỌN ĐÚNG PHƯƠNG ÁN (VD: Chimney Inspector)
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
    for _, b in ipairs(btns) do
        if matchesKeywords(b.Name, CONFIG.SkipButtonKeywords)
            or (b:IsA("TextButton") and matchesKeywords(b.Text or "", CONFIG.SkipButtonKeywords)) then
            return b
        end
    end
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

-- Bấm 1 lần: ưu tiên PHƯƠNG ÁN thoại đúng nhiệm vụ -> nút skip -> nút bên phải
local function handleDialogOnce()
    local f = findDialogFrame()
    if not f or not f.Visible then
        return false
    end
    -- chọn phương án có từ khóa (VD: "Special delivery! One present.")
    for _, b in ipairs(getDialogButtons(f)) do
        if b:IsA("TextButton") and matchesKeywords(b.Text or "", CONFIG.DialogOptionKeywords) then
            return clickButton(b)
        end
    end
    local b = pickSkipButton(f)
    if b then
        return clickButton(b)
    end
    -- không có nút -> bấm vào thân khung thoại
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
        handleDialogOnce()
        task.wait(0.3)
    end
end

--========================================================================
-- 9) ĐỌC TEXT GUI + TÍN HIỆU HOÀN THÀNH ("All done here! Head back up...")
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
            if #parts >= 200 then
                break
            end
        end
    end
    return (table.concat(parts, " | "):lower())
end

local function guiContains(keywords)
    local txt = guiTextSnapshot(nil)
    if #txt == 0 then
        return false
    end
    for _, kw in ipairs(keywords) do
        local k = kw:lower()
        if #k > 0 and txt:find(k, 1, true) then
            return true
        end
    end
    return false
end

--========================================================================
-- 10) MELEE + CHIẾN ĐẤU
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

-- NPC địch gần nhất; loại trừ NPC thân thiện đứng tại điểm giao quà
-- (chỉ đánh khi đã interact xong -> NPC bị xung đột sẽ TỰ DI CHUYỂN ra khỏi điểm đó)
local function nearestEnemy(centerPos, radius)
    local best, bd = nil, math.huge
    local spot = State.currentSpotPos

    local function consider(m)
        local p = posOf(m)
        if not p then
            return
        end
        local d = (p - centerPos).Magnitude
        if d > radius or d >= bd then
            return
        end
        if spot and (p - spot).Magnitude < 14 then
            return
        end
        best, bd = m, d
    end

    local folder = Workspace:FindFirstChild("Enemies")
    if folder then
        for _, m in ipairs(folder:GetChildren()) do
            if isEnemyCandidate(m) then
                consider(m)
            end
        end
        if best then
            return best
        end
    end
    for _, m in ipairs(State.humCache) do
        if m.Parent and isEnemyCandidate(m) then
            consider(m)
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

    local hbConn = RunService.Heartbeat:Connect(function()
        local h    = enemyModel:FindFirstChildOfClass("Humanoid")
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
-- 11) ĐIỂM GIAO QUÀ (VÒNG TRẮNG + INTERACT) & NHẬN BIẾT ĐANG Ở TRONG NHÀ
--========================================================================
-- Chế độ NGHIÊM: phải có "vòng tròn/phần trắng" GHÉ Prompt interact
local function findDeliverySpotStrict(pos, radius)
    -- duyệt theo PROMPT (ít) để nhanh: prompt interact + có part vòng trắng cạnh nó
    for _, pr in ipairs(State.promptCache) do
        local holder = pr.Parent
        if holder and pr.Enabled ~= false then
            local pp = holder:IsA("BasePart") and holder or holder:FindFirstChildWhichIsA("BasePart", true)
            local p  = pp and pp.Position or nil
            if p then
                local txt = pr.Name.." "..tostring(pr.ActionText).." "..tostring(pr.ObjectText)
                if matchesKeywords(txt, CONFIG.InteractKeywords) then
                    local d = (p - pos).Magnitude
                    if d <= radius + 16 then
                        -- tìm part vòng trắng gần prompt nhất
                        local spotPos, cd = nil, 17
                        for _, wp in ipairs(State.circleParts) do
                            local wpPos = posOf(wp)
                            if wpPos then
                                local dd = (wpPos - p).Magnitude
                                if dd < cd then
                                    cd = dd
                                    spotPos = wpPos
                                end
                            end
                        end
                        for _, wp in ipairs(State.whiteParts) do
                            local wpPos = posOf(wp)
                            if wpPos then
                                local dd = (wpPos - p).Magnitude
                                if dd < cd then
                                    cd = dd
                                    spotPos = wpPos
                                end
                            end
                        end
                        local usePos = spotPos or p
                        if (usePos - pos).Magnitude <= radius then
                            return {pos = usePos, prompt = pr}
                        end
                    end
                end
            end
        end
    end
    return nil
end

-- Chế độ tổng quát: strict trước, sau đó chấp nhận prompt interact đơn lẻ
local function findDeliverySpot(pos, radius)
    local spot = findDeliverySpotStrict(pos, radius)
    if spot then
        return spot
    end
    local pr = findInteractPrompt(pos, math.min(radius, 60))
    if pr then
        local holder = pr.Parent
        local pp = holder and (holder:IsA("BasePart") and holder or holder:FindFirstChildWhichIsA("BasePart", true))
        local p  = pp and pp.Position or pos
        return {pos = p, prompt = pr}
    end
    return nil
end

-- Đang ở TRONG nhà ống khói? (vòng trắng + interact / chữ hoàn thành)
local function amIInsideHouse(fromPos)
    local p = getRootPos(false)
    if not p then
        return false
    end
    if fromPos and (p - fromPos).Magnitude > 45 then
        return true
    end
    if guiContains(CONFIG.CompletionTextKeywords) then
        return true
    end
    if findDeliverySpotStrict(p, 40) then
        return true
    end
    return false
end

-- Đã ra khỏi nhà chưa? (dùng khi leo ngược ống khói)
local function isOutsideNow()
    local p = getRootPos(false)
    if not p then
        return false
    end
    if guiContains(CONFIG.CompletionTextKeywords) then
        return false
    end
    if findDeliverySpotStrict(p, 35) then
        return false
    end
    return true
end

--========================================================================
-- 12) NHIỆM VỤ ĐẠI BÁC (LUXURY BOAT DEALER): BẮN DẤU X TRÊN QUẢ CẦU TUYẾT 3 PHÁT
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
        local aimPos = targetPos + Vector3.new(0, dir.Magnitude * 0.12, 0)
        prim.CFrame = CFrame.lookAt(src, aimPos)
    end)
end

local function doCannonTask(roomPos)
    setPhase("ĐẠI BÁC: BẮN ĐÚNG 3 PHÁT VÀO DẤU X TRÊN QUẢ CẦU TUYẾT")
    local cannonE = findPartNear(CONFIG.CannonKeywords, roomPos, CONFIG.RoomScanRadius)
    if not cannonE then
        setStatus("Không tìm thấy đại bác trong khu vực - bỏ qua.")
        return false
    end

    flyTo(cannonE.pos + Vector3.new(0, 4, 0), {timeout = 40})
    refreshPromptCache(true)

    -- mục tiêu ưu tiên: dấu X / tấm kính đánh dấu -> quả cầu tuyết -> lọ NPC
    local targetPos = nil
    local mark = findPartNear(CONFIG.MarkKeywords, cannonE.pos, 120)
    if mark then
        targetPos = mark.pos
    end
    if not targetPos then
        local globe = findPartNear(CONFIG.GlobeKeywords, cannonE.pos, 120)
        if globe then
            targetPos = globe.pos
        end
    end
    if not targetPos then
        local jar = findPartNear(CONFIG.JarTargetKeywords, cannonE.pos, 120)
        if jar then
            targetPos = jar.pos
        end
    end
    if targetPos then
        setStatus("Đã khóa mục tiêu dấu X - bắt đầu bắn "..CONFIG.CannonShots.." phát.")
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
    setStatus("Đã bắn "..fired.."/"..CONFIG.CannonShots.." phát - quay lại chốt đơn với NPC.")
    return fired > 0
end

--========================================================================
-- 13) NÉ ĐÒN / SINH TỒN (FATHER TYRANT BIẾN THỂ 1, STONE MYGAME XIỀNG XÍCH)
--========================================================================
local function dodgeSurvival(maxSecs)
    setPhase("NÉ ĐÒN - DI CHUYỂN/LƯỞNG LIÊN TỤC ĐẾN HẾT GIỜ")
    noclipOn()
    local deadline = now() + (maxSecs or 20)
    local anchor = State.currentInsidePos
    while State.running and now() < deadline do
        if guiContains(CONFIG.CompletionTextKeywords) then
            break
        end
        if dialogActive() then
            handleDialogOnce()
        end
        if now() - State.humCacheTime > 6 then
            refreshPromptCache(true)
        end
        local en = nearestEnemy(getRootPos(1) or anchor or Vector3.new(), CONFIG.RoomEnemyRadius)
        if en then
            break -- có địch -> trả quyền điều khiển về vòng lặp chính để đánh
        end
        local root = getRoot(false)
        local myPos = root and root.Position or nil
        if root and myPos and anchor then
            -- lướt quanh phòng, nhô cao 4-9 studs để né vùng đỏ trên sàn
            local nx = anchor.X + rand(-13, 13)
            local nz = anchor.Z + rand(-13, 13)
            local ny = math.max(anchor.Y, myPos.Y) + rand(4, 9)
            pcall(function()
                root.CFrame = CFrame.new(Vector3.new(nx, ny, nz))
            end)
        end
        task.wait(0.8)
    end
    noclipOff()
end

--========================================================================
-- 13b) ZIOLES / GACHA (nếu gặp): đợi kết quả trái fake -> bỏ qua hết thoại
--========================================================================
local function doGachaTask(roomPos)
    setPhase("ZIOLES - ĐỢI GACHA XONG RỒI BỎ QUA THOẠI")
    local deadline  = now() + CONFIG.GachaTimeout
    local gotResult = false

    while State.running and now() < deadline do
        if guiContains(CONFIG.CompletionTextKeywords) then
            gotResult = true
            break
        end
        local en = nearestEnemy(getRootPos(1) or roomPos or Vector3.new(), CONFIG.RoomEnemyRadius)
        if en then
            break -- có địch (biến thể hung hãn) -> quay lại vòng chính để đánh
        end
        local txt = guiTextSnapshot(findDialogFrame())
        if #txt > 0 then
            for _, kw in ipairs(CONFIG.GachaResultKeywords) do
                local k1 = kw:lower()
                if #k1 > 0 and txt:find(k1, 1, true) then
                    gotResult = true
                    break
                end
            end
        end
        if gotResult then
            break
        end
        handleDialogOnce()
        task.wait(0.4)
    end

    if gotResult then
        setStatus("Đã bắt được kết quả gacha (trái fake / nhân kẹo) - bỏ qua hết thoại.")
    else
        setStatus("Không bắt được kết quả gacha - bỏ qua thoại theo cách tổng quát.")
    end
    skipAllDialogs(25)
    return true
end

--========================================================================
-- 14) ENGINE NHIỆM VỤ TRONG NHÀ (ĐỦ 11 LOẠI NHÀ)
--     Rơi xuống -> vòng trắng -> Interact -> task -> chờ "All done here!"
--========================================================================
local function doInsideTasks()
    local insidePos = getRootPos(3)
    if not insidePos then
        return
    end
    State.currentInsidePos = insidePos

    local flags = {interacted = false, vase = false, cannon = false, gacha = false, extra = 0}
    local deadline = now() + CONFIG.RoomTaskTimeout
    refreshPromptCache(true)
    setPhase("LÀM NHIỆM VỤ TRONG NHÀ ỐNG KHÓI")
    setStatus("Đi tới vòng tròn trắng -> Interact -> chờ 'All done here!'")

    while State.running and now() < deadline do
        waitRespawn(15)
        local myPos = getRootPos(2)
        if not myPos then
            break
        end

        -- (1) HOÀN THÀNH? -> dừng, chuẩn bị leo ngược ống khói
        if guiContains(CONFIG.CompletionTextKeywords) then
            setStatus("Thấy 'All done here!' - nhiệm vụ hoàn tất, leo ngược ống khói!")
            break
        end

        -- (2) THOẠI NPC -> chọn phương án đúng / bấm bỏ qua nhanh nhất
        if dialogActive() then
            handleDialogOnce()
            task.wait(0.25)
        else
            -- (3) ĐỊCH TRONG NHÀ -> đánh bằng Melee (chỉ khi đã interact, tránh
            --     đánh nhầm NPC thân thiện đứng ở điểm giao quà)
            local enemy = nearestEnemy(myPos, CONFIG.RoomEnemyRadius)
            if enemy and flags.interacted then
                setPhase("ĐÁNH NPC BẰNG MELEE (TRONG NHÀ)")
                while State.running do
                    local en = nearestEnemy(getRootPos(1) or myPos, CONFIG.RoomEnemyRadius)
                    if not en then
                        break
                    end
                    fightEnemy(en, 120)
                    if guiContains(CONFIG.CompletionTextKeywords) then
                        break
                    end
                end
                refreshPromptCache(true)
                task.wait(0.5)
            elseif not flags.vase then
                -- (4) RICH MAN: tương tác BÌNH HOA TRƯỚC rồi mới đặt quà
                local vase = findPartNear(CONFIG.VaseKeywords, myPos, 60)
                if vase then
                    setPhase("RICH MAN: TƯƠNG TÁC BÌNH HOA TRƯỚC")
                    flyTo(vase.pos + Vector3.new(0, 3, 0), {timeout = 25})
                    refreshPromptCache(true)
                    local pr = findPromptNear(vase.pos, 18, nil, true)
                    if pr then
                        firePrompt(pr)
                    else
                        fireClickNear(vase.pos, 18)
                    end
                    task.wait(1)
                end
                flags.vase = true
            elseif not flags.interacted then
                -- (5) VÒNG TRẮNG + INTERACT: trao quà / bắt đầu nhiệm vụ
                setPhase("TÌM VÒNG TRẮNG TRÊN SÀN & INTERACT")
                local spot = findDeliverySpot(myPos, 55)
                if spot then
                    State.currentSpotPos = spot.pos
                    flyTo(spot.pos + Vector3.new(0, 3, 0), {timeout = 30})
                    refreshPromptCache(true)
                    local pr = findPromptNear(spot.pos, 20, nil, true) or spot.prompt
                    firePrompt(pr)
                    flags.interacted = true
                    setStatus("Đã trao quà - chờ nhiệm vụ diễn ra (đánh / né / hoàn tất)...")
                    task.wait(1.2)
                    refreshPromptCache(true)
                else
                    -- không thấy vòng trắng: thử prompt tương tác quanh người
                    flags.extra = flags.extra + 1
                    if flags.extra <= CONFIG.MaxExtraPrompts then
                        setStatus("Không thấy vòng trắng - thử prompt quanh người ("..flags.extra..")...")
                        local pr = findInteractPrompt(myPos, 50)
                        if pr then
                            local holder = pr.Parent
                            local pp = holder and (holder:IsA("BasePart") and holder or holder:FindFirstChildWhichIsA("BasePart", true))
                            if pp then
                                flyTo(pp.Position + Vector3.new(0, 3, 0), {timeout = 20})
                            end
                            firePrompt(pr)
                            State.currentSpotPos = pp and pp.Position or myPos
                            flags.interacted = true
                            task.wait(1.2)
                            refreshPromptCache(true)
                        else
                            task.wait(1)
                        end
                    else
                        task.wait(1)
                    end
                end
            elseif not flags.cannon then
                -- (6) ĐẠI BÁC (LUXURY BOAT DEALER) -> xong thì quay lại chốt đơn
                local cannon = findPartNear(CONFIG.CannonKeywords, myPos, CONFIG.RoomScanRadius)
                if cannon then
                    doCannonTask(myPos)
                    flags.cannon = true
                    flags.interacted = false -- cho phép interact lần nữa để "chốt đơn"
                else
                    flags.cannon = true
                end
            elseif not flags.gacha then
                -- (6b) ZIOLES / GACHA (nếu phòng có)
                local gs = findPartNear(CONFIG.GachaKeywords, myPos, CONFIG.RoomScanRadius)
                if gs then
                    doGachaTask(myPos)
                end
                flags.gacha = true
            else
                -- (7) đã interact, chưa hoàn thành, không địch / thoại -> NÉ ĐÒN
                if now() - State.humCacheTime > 5 then
                    refreshPromptCache(true)
                end
                dodgeSurvival(CONFIG.DodgeMaxSec)
            end
        end
    end
end

--========================================================================
-- 15) VÀO / RA NHÀ ỐNG KHÓI (ĐÚNG CƠ CHẾ "RƠI XUỐNG - LEO NGƯỢC")
--========================================================================
local function getChimneyCenterSize(inst)
    if inst:IsA("BasePart") then
        return inst.Position, inst.Size
    end
    if inst:IsA("Model") then
        local ok, cf, sz = pcall(function()
            local c, s = inst:GetBoundingBox()
            return c, s
        end)
        if ok and cf then
            return cf.Position, sz
        end
    end
    local p = posOf(inst)
    return p, Vector3.new(6, 9, 6)
end

local function enterChimney(entry)
    setPhase("CHUI XUỐNG ỐNG KHÓI NHÀ GẦN NHẤT")
    local ch = entry.inst
    local center, size = getChimneyCenterSize(ch)
    if not center then
        State.unavailable[ch] = true
        return false
    end
    State.currentChimneyPos = center
    local topPos = Vector3.new(center.X, center.Y + math.max(size.Y / 2, 2) + 2, center.Z)

    for attempt = 1, CONFIG.EnterRetry do
        if not State.running then
            return false
        end
        setStatus("Lần "..attempt.."/"..CONFIG.EnterRetry.." - đứng NGAY ĐỈNH ống khói để rơi xuống...")
        -- (1) đứng đúng đỉnh ống khói -> game cho rơi xuống khi chạm (cơ chế thật)
        flyTo(topPos, {timeout = 40})
        task.wait(1.5)
        if waitUntil(function()
            local p = getRootPos(false)
            if not p then
                return false
            end
            if p.Y < topPos.Y - 12 then
                return true -- đã bị kéo xuống dưới đỉnh ống khói = đang rơi/vào trong
            end
            if (p - topPos).Magnitude > 45 then
                return true
            end
            return guiContains(CONFIG.CompletionTextKeywords)
        end, 3.5, 0.2) then
            setStatus("Đã rơi vào trong nhà qua ống khói!")
            task.wait(0.8)
            return true
        end

        -- (2) có prompt ở đỉnh ống khói thì bấm
        refreshPromptCache(true)
        local pr = findPromptNear(topPos, 22, nil, true)
        if pr then
            firePrompt(pr)
            if waitUntil(function()
                local p = getRootPos(false)
                if not p then
                    return false
                end
                return p.Y < topPos.Y - 12 or (p - topPos).Magnitude > 45
            end, 7, 0.25) then
                setStatus("Đã vào trong nhà qua ống khói!")
                task.wait(0.8)
                return true
            end
        end

        -- (3) không có prompt: TỰ RƠI xuống lòng ống khói (noclip hạ vào tâm)
        setStatus("Tự rơi xuống lòng ống khói...")
        noclipOn()
        local r = getRoot(false)
        if r then
            pcall(function() r.CFrame = CFrame.new(topPos) end)
        end
        task.wait(0.25)
        local bottom = Vector3.new(center.X, center.Y - math.max(size.Y / 2, 2) - 1, center.Z)
        local r2 = getRoot(false)
        if r2 then
            pcall(function() r2.CFrame = CFrame.new(bottom) end)
        end
        task.wait(0.8)
        local pr2 = findPromptNear(center, 15, nil, true)
        if pr2 then
            firePrompt(pr2)
        end
        noclipOff()
        if waitUntil(function()
            local p = getRootPos(false)
            if not p then
                return false
            end
            if p.Y < topPos.Y - 12 then
                return true
            end
            if (p - topPos).Magnitude > 45 then
                return true
            end
            return guiContains(CONFIG.CompletionTextKeywords)
        end, CONFIG.EnterTimeout, 0.25) then
            setStatus("Đã vào trong nhà ống khói!")
            task.wait(0.8)
            return true
        end
        task.wait(0.5)
    end

    setStatus("Ống khói này không vào được - đánh dấu bỏ qua.")
    State.unavailable[ch] = true
    return false
end

local function exitChimney()
    setPhase("LEO NGƯỢC ỐNG KHÓI RA NGOÀI")
    local insidePos = getRootPos(2) or State.currentInsidePos
    if not insidePos then
        return false
    end
    refreshPromptCache(true)

    -- (1) bay tới phần ống khói / lối thoát gần nhất rồi ĐỨNG ĐÓ (trigger leo ra)
    local exitE = findPartNear(CONFIG.ExitKeywords, insidePos, 110)
        or findPartNear(CONFIG.ChimneyKeywords, insidePos, 110)
    if exitE then
        local hSize = 6
        if exitE.inst:IsA("BasePart") then
            hSize = math.max(exitE.inst.Size.Y / 2, 2)
        end
        flyTo(exitE.pos + Vector3.new(0, hSize + 1, 0), {timeout = 30})
        task.wait(2)
        if isOutsideNow() then
            State.currentSpotPos = nil
            setStatus("Đã leo ra khỏi nhà ống khói.")
            return true
        end
        refreshPromptCache(true)
        local pr = findPromptNear(exitE.pos, 20, CONFIG.ExitKeywords, false)
        if pr then
            firePrompt(pr)
            task.wait(1.5)
            if isOutsideNow() then
                State.currentSpotPos = nil
                return true
            end
        end
    end

    -- (2) thử prompt thoát quanh người
    local myPos = getRootPos(2) or insidePos
    local pr2 = findPromptNear(myPos, 40, CONFIG.ExitKeywords, false)
    if pr2 then
        firePrompt(pr2)
        task.wait(1.5)
        if isOutsideNow() then
            State.currentSpotPos = nil
            return true
        end
    end

    -- (3) luôn thoát được: bay xuyên trần lên trời (leo ngược ống khói)
    setStatus("Leo ngược ống khói bằng cách bay xuyên lên...")
    noclipOn()
    flyTo(insidePos + Vector3.new(0, 85, 0), {timeout = 35})
    noclipOff()
    State.currentSpotPos = nil
    task.wait(0.3)
    return true
end

--========================================================================
-- 16) DÒ ĐỐI TƯỢNG SỰ KIỆN (SANTA / ĐẢO / ỐNG KHÓI / SAFE ZONE)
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
    entries = dedupeClose(entries, 12)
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
        return island + Vector3.new(0, CONFIG.FlyTransitAltitude + 80, 0)
    end
    return Vector3.new(0, 200, 0)
end

--========================================================================
-- 17) GẶP SANTA - KIỂM TRA LƯỢT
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
-- 18) COOLDOWN - TREO SAFE ZONE 15-25 PHÚT + ANTI-AFK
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
-- 19) KIỂM TRA ĐIỀU KIỆN + BAY TỚI ĐẢO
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
    if myPos and (myPos - island).Magnitude < 160 then
        setStatus("Đã đang ở đảo sự kiện.")
        return true
    end
    setStatus("Đang bay tới đảo Giáng sinh (bay từng chặng, chống rơi biển)...")
    local okFly = flyTo(island + Vector3.new(0, 10, 0), {timeout = CONFIG.FlyTimeoutFar})
    task.wait(0.5)
    return okFly
end

--========================================================================
-- 20) CHU KỲ CHÍNH (STATE MACHINE)
--========================================================================
local function stepCycle()
    -- đang trong cooldown -> treo tiếp phần còn lại
    if now() < State.cooldownUntil then
        setPhase("TIẾP TỤC CHỜ COOLDOWN")
        cooldownCountdownLoop()
        return
    end

    refreshPromptCache(now() - State.humCacheTime > 10)

    -- (0) ĐANG Ở TRONG NHÀ ỐNG KHÓI? (VD: người dùng tự chui vào rồi mới bật ON)
    --     -> làm TIẾP nhiệm vụ trong nhà, KHÔNG dịch chuyển đi đâu hết
    if amIInsideHouse(nil) then
        setPhase("PHÁT HIỆN ĐANG TRONG NHÀ - TIẾP TỤC NHIỆM VỤ")
        doInsideTasks()
        exitChimney()
        if State.running then
            State.attemptsDone = State.attemptsDone + 1
            updateInfo()
            notify("Auto Farm Event",
                "Hoàn thành ống khói "..State.attemptsDone.."/"..CONFIG.MaxChimneysPerCycle, 3)
            task.wait(1)
        end
        return
    end

    -- (1) kiểm tra điều kiện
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

    -- (2) bay tới đảo sự kiện
    goIsland()
    if not State.running then
        return
    end

    -- (3) gặp Santa kiểm tra lượt
    local santaStatus = talkToSantaSafe()
    if santaStatus == "COOLDOWN" then
        waitCooldown("Santa báo đang trong thời gian chờ")
        return
    end

    -- (4) quét ống khói khả dụng (gần nhất trước)
    refreshPromptCache(true)
    State.currentSpotPos = nil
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

    -- (5) lần lượt: rơi xuống ống khói -> nhiệm vụ -> leo ngược ra -> ống kế tiếp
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
            exitChimney()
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

    -- (6) hết lượt / không vào được ống nào -> treo safe zone chờ cooldown
    if State.attemptsDone >= CONFIG.MaxChimneysPerCycle then
        waitCooldown("Đã làm hết "..CONFIG.MaxChimneysPerCycle.." ống khói")
    elseif not didAny and #chimneys > 0 then
        waitCooldown("Không thể vào ống khói nào - theo cơ chế phải chờ")
    end
end

--========================================================================
-- 21) VÒNG LẶP CHÍNH + BẬT/TẮT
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
-- 22) GUI (XANH DƯƠNG - NÚT BẬT/TẮT GIỮA, X = THÀNH QUẢ CẦU GÓC PHẢI MÀN HÌNH)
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
        Position         = UDim2.new(0, 18, 0, 90),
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
        Text             = "RightCtrl = ẩn/hiện | Kéo tiêu đề để di chuyển | v2.0.0",
        Font             = Enum.Font.Gotham,
        TextSize         = 11,
        TextColor3       = THEME.SubText,
        BackgroundTransparency = 1,
        Size             = UDim2.new(1, -24, 0, 16),
        Position         = UDim2.new(0, 12, 0, 236),
        TextXAlignment   = Enum.TextXAlignment.Left,
    }, main)

    -- quả cầu tròn nhỏ - mặc định GÓC PHẢI TRÊN màn hình
    -- (tránh nút di chuyển / nút nhảy ở dưới màn hình điện thoại)
    local ball = make("Frame", {
        Name             = "Ball",
        Size             = UDim2.fromOffset(54, 54),
        Position         = UDim2.new(1, -74, 0, 70),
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

    -- kéo thả chung (chuột + cảm ứng, phân biệt kéo / bấm)
    local function makeDraggable(handle, target, onClick)
        local dragging = false
        local dragStart, startPos
        local moved = 0
        handle.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging  = true
                moved     = 0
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

    -- Anti-AFK
    if CONFIG.AntiAFK and VirtualUser then
        LP.Idled:Connect(function()
            pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new())
            end)
        end)
    end

    -- hồi sinh: dọn noclip cũ
    LP.CharacterAdded:Connect(function(c)
        noclipOff()
        pcall(function() c:WaitForChild("HumanoidRootPart", 10) end)
    end)

    setToggleUI(false)
    updateInfo()
    notify("Auto Farm Event", "Đã nạp script v2.0.0 thành công!", 4)
end

--========================================================================
-- 23) KHỞI CHẠY + XUẤT API RA getgenv
--========================================================================
buildGui()

pcall(function()
    if getgenv then
        getgenv().AF_XMAS_Stop   = stopAutoFarm
        getgenv().AF_XMAS_State  = State
        getgenv().AF_XMAS_Config = CONFIG
    end
end)
