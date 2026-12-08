--[[
  TXA Farm Hub — loader (bản gác cổng theo UserId)
  Gửi UserId Roblox lên server riêng; server tự quyết định có trả code hay
  không, dựa trên danh sách ALLOWED_USER_IDS của server.

  THẬT THÀ VỀ MỨC BẢO VỆ: cách này chặn được người ngoài tự ý lấy link
  loadstring rồi dùng chùa. Nó KHÔNG chặn được người đã được cho phép tự lưu
  lại code lúc đang chạy (bắt gói tin, dump bộ nhớ) rồi đưa cho người khác —
  không có kỹ thuật phía client nào chặn được điều đó, vì máy họ cũng phải
  đọc được code thì mới chạy nổi.
]]

local GATE_URL = "https://txa-bf.vercel.app/api/payload"

local player = game:GetService("Players").LocalPlayer
local uid = tostring(player.UserId)

local ok, body = pcall(function()
    return game:HttpGet(GATE_URL .. "?uid=" .. uid .. "&t=" .. os.time())
end)
if not ok then
    error("[TXA] Không gọi được server gác cổng: " .. tostring(body))
end

local chunk, err = loadstring(body)
if not chunk then
    error("[TXA] Server trả dữ liệu không hợp lệ: " .. tostring(err))
end
chunk()
