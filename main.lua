--[[
  TXA Farm Hub — loader (bản checkpoint + key)
  1. Script tạo "checkpoint" trên server, nhận về 1 link /key.
  2. Người chơi mở link đó trong trình duyệt, đợi 15 giây, bấm Lấy Key.
  3. Người chơi dán key vào ô trong game, bấm Xác nhận.
  4. Server kiểm tra UserId + key + "máy" (xem bên dưới) rồi mới trả code thật.

  THẬT THÀ VỀ MỨC BẢO VỆ:
  - "Máy" ở đây KHÔNG phải vân tay phần cứng thật. Nó là một chuỗi ngẫu
    nhiên script tự sinh và lưu vào file cục bộ của executor (writefile).
    Xoá file đó hoặc đổi executor là coi như "đổi máy" theo cách hiểu của
    hệ thống này.
  - Ai đã nhập đúng key và đang chạy script thì key đó vẫn hiện ra được
    (đọc bộ nhớ, bắt gói tin) rồi đưa cho người khác dùng. Hệ thống chỉ
    chặn người ngoài tự ý lấy link rồi dùng chùa, không chặn được người
    đã có key chia sẻ lại.
]]

local GATE_URL = "https://txa-bf.vercel.app"

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local player = Players.LocalPlayer
local uid = tostring(player.UserId)

-- Mỗi executor hỗ trợ khác nhau: cái thì chỉ cho game:HttpGet (API cũ),
-- cái thì chặn nó và chỉ cho HttpService:GetAsync. Thử lần lượt cho chắc.
local function httpGet(url)
    if typeof(game.HttpGet) == "function" then
        local ok, result = pcall(game.HttpGet, game, url)
        if ok then return result end
    end
    return HttpService:GetAsync(url)
end

---------------------------------------------------------------- DEVICE ID
-- Lưu một chuỗi ngẫu nhiên vào file cục bộ để "nhận lại máy" giữa các lần chạy.
local DEVICE_FILE = "txa_device_id.txt"

local function randomDeviceId()
    local chars = "abcdefghijklmnopqrstuvwxyz0123456789"
    local out = {}
    for i = 1, 24 do
        local idx = math.random(1, #chars)
        out[i] = chars:sub(idx, idx)
    end
    return table.concat(out)
end

local function getDeviceId()
    if readfile and isfile and writefile then
        local ok, id = pcall(function()
            if isfile(DEVICE_FILE) then
                local existing = readfile(DEVICE_FILE):gsub("%s+", "")
                if existing:match("^[a-z0-9]+$") and #existing >= 8 then
                    return existing
                end
            end
            local fresh = randomDeviceId()
            writefile(DEVICE_FILE, fresh)
            return fresh
        end)
        if ok then return id end
    end
    -- Executor không có file IO: dùng id tạm theo phiên, không nhớ được giữa 2 lần chạy
    return "session-" .. randomDeviceId()
end

local deviceId = getDeviceId()

---------------------------------------------------------------- CHỐNG CHẠY TRÙNG
-- Bấm Run/loadstring nhiều lần liên tục trước đây sẽ chồng thêm khung GUI và
-- kết nối InputChanged mỗi lần. Gỡ sạch bản trước đó trước khi dựng bản mới.
local env = (getgenv and getgenv()) or _G
if env.TXA_Checkpoint_Unload then pcall(env.TXA_Checkpoint_Unload) end

local connections = {}
local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(connections, c)
    return c
end

local unloadCheckpoint -- gán giá trị thật ở cuối file, sau khi gui/frame đã tồn tại

---------------------------------------------------------------- GUI CHECKPOINT
local function new(class, props, parent)
    local obj = Instance.new(class)
    for k, v in pairs(props) do obj[k] = v end
    obj.Parent = parent
    return obj
end

local gui = new("ScreenGui", { Name = "TXACheckpoint", ResetOnSpawn = false })
local guiOk = not game:GetService("RunService"):IsStudio() and pcall(function()
    gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
end)
if not guiOk then gui.Parent = player:WaitForChild("PlayerGui") end

-- Lớp phủ toàn màn hình: chặn click/chạm xuyên qua khung xuống game bên dưới
local blocker = new("Frame", {
    Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
    BackgroundTransparency = 0.45, BorderSizePixel = 0, Active = true,
}, gui)

local frame = new("Frame", {
    Size = UDim2.fromOffset(420, 260), Position = UDim2.new(0.5, -210, 0.5, -130),
    BackgroundColor3 = Color3.fromRGB(20, 20, 24), BorderSizePixel = 0,
}, gui)
new("UICorner", {}, frame)

-- Khoá di chuyển nhân vật trong lúc khung đang mở (bàn phím/joystick không bị
-- lớp phủ GUI chặn, nên phải tắt riêng ở Humanoid)
local lockedSpeed, lockedJump = nil, nil
local function setMovementLocked(locked)
    local char = player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    if locked then
        if lockedSpeed == nil then
            lockedSpeed, lockedJump = hum.WalkSpeed, hum.JumpPower
        end
        hum.WalkSpeed, hum.JumpPower = 0, 0
    elseif lockedSpeed ~= nil then
        hum.WalkSpeed, hum.JumpPower = lockedSpeed, lockedJump
        lockedSpeed, lockedJump = nil, nil
    end
end
setMovementLocked(true)
connect(player.CharacterAdded, function()
    if blocker.Visible then
        lockedSpeed, lockedJump = nil, nil -- nhân vật mới, lấy lại tốc độ mặc định
        setMovementLocked(true)
    end
end)

local titleBar = new("TextLabel", {
    Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = Color3.fromRGB(30, 30, 36),
    BorderSizePixel = 0, Text = "  TXA Farm Hub — Kích Hoạt",
    Font = Enum.Font.GothamBold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left,
    TextColor3 = Color3.fromRGB(235, 235, 240), Active = true,
}, frame)
new("UICorner", {}, titleBar)

-- Nút đóng (ẩn khung này) + nút nổi để mở lại
local closeBtn = new("TextButton", {
    Size = UDim2.fromOffset(28, 28), Position = UDim2.new(1, -32, 0, 4),
    BackgroundColor3 = Color3.fromRGB(60, 45, 45), Text = "✕",
    Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Color3.fromRGB(235, 235, 240),
}, titleBar)
new("UICorner", { CornerRadius = UDim.new(0, 6) }, closeBtn)

local reopenBtn = new("TextButton", {
    Size = UDim2.fromOffset(48, 28), Position = UDim2.new(0, 10, 0.4, 0),
    BackgroundColor3 = Color3.fromRGB(63, 110, 230), Text = "TXA",
    Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Color3.new(1, 1, 1), Visible = false,
}, gui)
new("UICorner", { CornerRadius = UDim.new(0, 6) }, reopenBtn)

connect(closeBtn.Activated, function()
    frame.Visible = false
    blocker.Visible = false
    reopenBtn.Visible = true
    setMovementLocked(false)
end)
connect(reopenBtn.Activated, function()
    frame.Visible = true
    blocker.Visible = true
    reopenBtn.Visible = false
    setMovementLocked(true)
end)

-- Kéo khung bằng thanh tiêu đề (chuột và cảm ứng)
do
    local dragStart, startPos
    connect(titleBar.InputBegan, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragStart, startPos = input.Position, frame.Position
        end
    end)
    connect(UserInputService.InputChanged, function(input)
        if dragStart and (input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                                       startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
    connect(UserInputService.InputEnded, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragStart = nil
        end
    end)
end

local statusLabel = new("TextLabel", {
    Size = UDim2.new(1, -24, 0, 60), Position = UDim2.fromOffset(12, 40),
    BackgroundTransparency = 1, Text = "Bấm \"Lấy Key\" để nhận link. Mở link đó trong trình duyệt.",
    Font = Enum.Font.Gotham, TextSize = 13, TextWrapped = true,
    TextColor3 = Color3.fromRGB(170, 170, 180), TextYAlignment = Enum.TextYAlignment.Top,
}, frame)

local getKeyBtn = new("TextButton", {
    Size = UDim2.new(1, -24, 0, 36), Position = UDim2.fromOffset(12, 108),
    BackgroundColor3 = Color3.fromRGB(63, 110, 230), Text = "Lấy Key",
    Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.new(1, 1, 1),
}, frame)
new("UICorner", { CornerRadius = UDim.new(0, 8) }, getKeyBtn)

local keyBox = new("TextBox", {
    Size = UDim2.new(1, -24, 0, 36), Position = UDim2.fromOffset(12, 154),
    BackgroundColor3 = Color3.fromRGB(32, 32, 38), BorderSizePixel = 0,
    PlaceholderText = "Dán key vào đây", Text = "", ClearTextOnFocus = false,
    Font = Enum.Font.Code, TextSize = 14, TextColor3 = Color3.new(1, 1, 1),
}, frame)
new("UICorner", { CornerRadius = UDim.new(0, 8) }, keyBox)

local confirmBtn = new("TextButton", {
    Size = UDim2.new(1, -24, 0, 36), Position = UDim2.fromOffset(12, 200),
    BackgroundColor3 = Color3.fromRGB(46, 160, 90), Text = "Xác nhận",
    Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.new(1, 1, 1),
}, frame)
new("UICorner", { CornerRadius = UDim.new(0, 8) }, confirmBtn)

local checkpointToken = nil

local function setStatus(text, isError)
    statusLabel.Text = text
    statusLabel.TextColor3 = isError and Color3.fromRGB(230, 100, 100) or Color3.fromRGB(170, 170, 180)
end

connect(getKeyBtn.Activated, function()
    getKeyBtn.Text = "Đang tạo..."
    local ok, body = pcall(function()
        return httpGet(GATE_URL .. "/api/session/start?uid=" .. uid .. "&device=" .. deviceId)
    end)
    getKeyBtn.Text = "Lấy Key"
    if not ok then
        setStatus("Không gọi được server: " .. tostring(body), true)
        return
    end
    local decoded = game:GetService("HttpService"):JSONDecode(body)
    if not decoded.ok then
        setStatus("Lỗi: " .. tostring(decoded.error), true)
        return
    end
    checkpointToken = decoded.token
    if setclipboard then pcall(setclipboard, decoded.url) end
    setStatus("Đã copy link vào clipboard:\n" .. decoded.url .. "\nMở link đó, đợi 15s, bấm Lấy Key, rồi dán key vào ô bên dưới.")
    print("[TXA] Link lấy key: " .. decoded.url)
end)

connect(confirmBtn.Activated, function()
    local key = keyBox.Text:gsub("%s+", "")
    if key == "" then
        setStatus("Chưa nhập key", true)
        return
    end
    if not checkpointToken then
        setStatus("Chưa tạo yêu cầu kích hoạt. Bấm \"Lấy Key\" trước.", true)
        return
    end
    confirmBtn.Text = "Đang kiểm tra..."
    local ok, body = pcall(function()
        return httpGet(GATE_URL .. "/api/validate?uid=" .. uid
            .. "&key=" .. key .. "&device=" .. deviceId .. "&token=" .. checkpointToken)
    end)
    confirmBtn.Text = "Xác nhận"
    if not ok then
        setStatus("Không gọi được server: " .. tostring(body), true)
        return
    end

    local chunk, compileErr = loadstring(body)
    if not chunk then
        setStatus("Server trả dữ liệu không hợp lệ: " .. tostring(compileErr), true)
        return
    end

    -- Khi bị từ chối, server trả về đúng 1 câu lệnh error("..."); khi hợp lệ,
    -- server trả cả script thật nên chunk() sẽ không throw.
    local runOk, runErr = pcall(chunk)
    if not runOk then
        setStatus(tostring(runErr), true)
        return
    end

    unloadCheckpoint()
end)

function unloadCheckpoint()
    setMovementLocked(false)
    for _, c in ipairs(connections) do c:Disconnect() end
    table.clear(connections)
    gui:Destroy()
end
env.TXA_Checkpoint_Unload = unloadCheckpoint
