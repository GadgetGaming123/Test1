-- Paint: a little MS Paint. Hold the mouse to draw
local P = require("core")
local UI, S, cfg, Store = P.UI, P.S, P.cfg, P.Store

local W, H, SCALE = 56, 72, 2          -- canvas pixels, and screen units per pixel
local X0, Y0 = 4, 38
local colors = { "#000000", "#7f7f7f", "#ffffff", "#880015", "#ed1c24", "#ff7f27", "#fff200", "#b5e61d",
  "#22b14c", "#00a2e8", "#3f48cc", "#a349a4", "#b97a57", "#ffaec9", "#ffc90e", "#99d9ea" }
local px, tex, color, brush, tool = {}, nil, 1, 1, "brush"
local undo, last, paneX, dirtyFile = {}, nil, 0, false

local function set(x, y, c)
  if x < 0 or y < 0 or x >= W or y >= H then return end
  local i = y * W + x + 1
  if px[i] ~= c then
    px[i] = c
    local v = UI.col(colors[c])
    tex:setPixel(x, y, v.x, v.y, v.z, 1)
  end
end

local function refresh()
  for y = 0, H - 1 do
    for x = 0, W - 1 do
      local v = UI.col(colors[px[y * W + x + 1]])
      tex:setPixel(x, y, v.x, v.y, v.z, 1)
    end
  end
  tex:update()
end

local function open()
  if tex then return end
  tex = textures:newTexture("pb_paint", W, H)
  local saved = Store.read("paint.txt") or ""
  for i = 1, W * H do
    local c = tonumber(saved:sub(i, i), 36)
    px[i] = (c and colors[c]) and c or 3
  end
  refresh()
end

local function keep()
  if not dirtyFile then return end
  dirtyFile = false
  local digits, out = "0123456789abcdefg", {}
  for i = 1, W * H do out[i] = digits:sub(px[i] + 1, px[i] + 1) end
  Store.write("paint.txt", table.concat(out))
end

local function snapshot()
  local copy = {}
  for i = 1, W * H do copy[i] = px[i] end
  undo[#undo + 1] = copy
  if #undo > 8 then table.remove(undo, 1) end
end

function P.paintUndo()
  local copy = table.remove(undo)
  if copy then px = copy; dirtyFile = true; refresh(); P.redraw() end
end

local function ink() return tool == "eraser" and 3 or color end

local function stamp(x, y)
  local r = tool == "eraser" and brush + 1 or brush
  for dy = 0, r - 1 do for dx = 0, r - 1 do set(x - math.floor((r - 1) / 2) + dx, y - math.floor((r - 1) / 2) + dy, ink()) end end
end

local function flood(x, y)
  local from, to = px[y * W + x + 1], color
  if from == to then return end
  local stack = { y * W + x }
  set(x, y, to)
  while #stack > 0 do
    local i = table.remove(stack)
    local cx, cy = i % W, math.floor(i / W)
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local nx, ny = cx + d[1], cy + d[2]
      if nx >= 0 and ny >= 0 and nx < W and ny < H and px[ny * W + nx + 1] == from then
        set(nx, ny, to); stack[#stack + 1] = ny * W + nx
      end
    end
  end
end

local function pointer()
  return math.floor((S.cx - paneX - X0) / SCALE), math.floor((S.cy - Y0) / SCALE)
end

local function down()
  if not S.cx then return end
  snapshot()
  local x, y = pointer()
  dirtyFile = true
  if tool == "fill" then
    if x >= 0 and y >= 0 and x < W and y < H then flood(x, y) end
  else
    last = { x, y }
    stamp(x, y)
  end
  tex:update()
  P.redraw()
end

-- follow the mouse: join the last point to this one so fast strokes have no gaps
local function stroke()
  if not (last and S.cx) then return end
  local x, y = pointer()
  if x == last[1] and y == last[2] then return end
  local n = math.max(math.abs(x - last[1]), math.abs(y - last[2]))
  for i = 1, n do stamp(math.floor(last[1] + (x - last[1]) * i / n + 0.5), math.floor(last[2] + (y - last[2]) * i / n + 0.5)) end
  last = { x, y }
  tex:update()
end

local release = P.release
function P.release()
  if last then last = nil; return end
  release()
end

local function export()
  local K = 6
  local big = textures:newTexture("pb_paint_big", W * K, H * K)
  for y = 0, H - 1 do
    for x = 0, W - 1 do
      local v = UI.col(colors[px[y * W + x + 1]])
      big:fill(x * K, y * K, K, K, v.x, v.y, v.z, 1)
    end
  end
  big:update()
  local d = client.getDate()
  local name = ("paint_%04d-%02d-%02d_%02d.%02d.%02d.png"):format(d.year, d.month, d.day, d.hour, d.minute, d.second)
  local ok = pcall(P.writePhoto, big, name)
  P.toast(ok and "Saved to Photos" or "Couldn't save")
end

P.pages.paint = {
  enter = open,
  leave = function() last = nil; keep() end,
  draw = function()
    open()
    paneX = UI.px + (UI.PW - 120) / 2
    stroke()
    UI.rect(0, 0, 0, 120, 256, UI.col("#c3c3c3"), 1, 0)
    UI.rect(2, X0 - 1, Y0 - 1, W * SCALE + 2, H * SCALE + 2, UI.col("#555555"), 1, 0)
    UI.image(3, tex, 0, 0, W, H, X0, Y0, W * SCALE, H * SCALE)
    UI.hit(X0, Y0, W * SCALE, H * SCALE, function() end, "canvas")
    local h = UI.hits[#UI.hits]
    h.down = down
    for i, c in ipairs(colors) do
      local x, y = 4 + ((i - 1) % 8) * 14.2, 186 + math.floor((i - 1) / 8) * 13
      if i == color then UI.rect(2, x - 1, y - 1, 14, 13, UI.col("#000000"), 1, 2) end
      UI.rect(4, x, y, 12, 11, UI.col(c), 1, 1)
      UI.hit(x, y, 12, 11, function() color = i; if tool == "eraser" then tool = "brush" end end, "col" .. i)
    end
    local function btn(id, x, y, w, label, fn, on)
      P.button(5, id, x, y, w, 13, label, fn, on and "#2f7cf6" or "#eeeeee", on and "#ffffff" or "#111111", 3)
    end
    btn("brush", 4, 214, 36, "Brush", function() tool = "brush" end, tool == "brush")
    btn("eraser", 42, 214, 36, "Erase", function() tool = "eraser" end, tool == "eraser")
    btn("fill", 80, 214, 36, "Fill", function() tool = "fill" end, tool == "fill")
    btn("size", 4, 230, 26, "x" .. brush, function() brush = brush % 4 + 1 end)
    btn("pundo", 32, 230, 28, "Undo", P.paintUndo)
    btn("clear", 62, 230, 26, "New", function() snapshot(); for i = 1, W * H do px[i] = 3 end; dirtyFile = true; refresh() end)
    btn("psave", 90, 230, 26, "Save", export)
    UI.icon(8, "back", 3, 22, 12, 12, UI.col("#111111"))
    UI.hit(0, 18, 20, 20, P.back, "back")
    UI.text(8, "Paint", 60, 23, 1.2, "#111111", "CENTER", 1, true)
    P.statusBar("#111111")
  end,
}
