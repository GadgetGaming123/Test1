-- Pebble UI engine: retained pool of sprite/text render tasks drawn in "screen units" (120 x 256)
local atlas = require("atlas")
local phone = models.phone.LeftArm.Phone
-- W/H is the whole canvas, px the left edge of the pane being drawn and PW its width
local UI = { W = 120, H = 256, PW = 120, px = 0, hits = {}, font = "minecraft:default", hover = nil }
local SUB = 2                      -- half-unit precision
local atlasTex = textures["phone.ui"]
local floor = math.floor
local function rnd(v) return floor(v + 0.5001) end

local layers = {}
for i = 0, 11 do
  local z = i < 3 and (-4.6 - i * 0.05) or (-5.0 - (i - 3) * 0.05)
  layers[i] = { part = phone["L" .. i], z = z, s = {}, t = {}, ns = 0, nt = 0, ls = 0, lt = 0 }
end

function UI.col(hex) return vectors.hexToRGB(hex) end

-- turn and slide every layer: used for landscape (the content stays upright while the phone turns)
function UI.place(roll, dx)
  if roll == UI.roll and dx == UI.dx then return end
  UI.roll, UI.dx = roll, dx
  for i = 0, 11 do layers[i].part:setRot(0, 0, roll):setPos(dx, 0, 0) end
end

-- UI.mode: "zone" anchors left/middle/right, "grid" stretches, "center" keeps the shape
local function shift(x)
  local extra = UI.PW - 120
  if UI.mode == "center" then return extra / 2 end
  return x < 40 and 0 or (x > 80 and extra or extra / 2)
end
local function span(x, w)
  if not UI.mode or UI.PW <= 120 then return x, w end
  if UI.mode == "grid" then local k = UI.PW / 120; return x * k, w * k end
  if w >= 119 then return 0, UI.PW end
  if w < 50 or UI.mode == "center" then return x + shift(x + w / 2), w end
  local a, b = x + shift(x), x + w + shift(x + w)
  return a, b - a
end

function UI.pane(x, w)
  UI.px, UI.PW = x, w
  UI.clip()
end

function UI.begin(w, h)
  UI.W, UI.H, UI.px, UI.PW = w or 120, h or 256, 0, w or 120
  for i = 0, 11 do layers[i].ns, layers[i].nt = 0, 0 end
  UI.hits = {}
  UI.ox, UI.oy, UI.alpha, UI.mask = 0, 0, 1, 0
  UI.clip()
end

function UI.clip(x, y, w, h)
  if x then x, w = span(x, w) end
  UI.cx0, UI.cy0 = (x or 0) + UI.px, y or 0
  UI.cx1, UI.cy1 = UI.cx0 + (w or UI.PW), UI.cy0 + (h or UI.H)
  UI.cx0 = math.max(UI.cx0, UI.mask or 0)  -- nothing draws under the slide-out menu
end

function UI.finish()
  for i = 0, 11 do
    local L = layers[i]
    for n = L.ns + 1, L.ls do L.s[n]:setVisible(false) end
    for n = L.nt + 1, L.lt do L.t[n]:setVisible(false) end
    L.ls, L.lt = L.ns, L.nt
  end
end

-- draw a region of a texture; all clipping happens here
function UI.image(layer, tex, u, v, uw, vh, x, y, w, h, color, a)
  local base = layer == 0                     -- backgrounds don't slide or fade
  a = (a or 1) * (base and 1 or UI.alpha)
  if not tex or a <= 0.01 or w <= 0 or h <= 0 then return end
  x, w = span(x, w)
  x = x + UI.px
  if not base then x, y = x + UI.ox, y + UI.oy end
  local x0, y0 = math.max(x, UI.cx0, 0), math.max(y, UI.cy0, 0)
  local x1, y1 = math.min(x + w, UI.cx1, UI.W), math.min(y + h, UI.cy1, UI.H)
  local hx0, hy0, hx1, hy1 = rnd(x0 * SUB), rnd(y0 * SUB), rnd(x1 * SUB), rnd(y1 * SUB)
  if hx1 <= hx0 or hy1 <= hy0 then return end
  local ru = u + (x0 - x) / w * uw
  local rv = v + (y0 - y) / h * vh
  local rw = math.max(1, rnd((x1 - x0) / w * uw))
  local rh = math.max(1, rnd((y1 - y0) / h * vh))
  local L = layers[layer]
  L.ns = L.ns + 1
  local task = L.s[L.ns]
  if not task then
    task = L.part:newSprite("s" .. layer .. "_" .. L.ns)
    task:setLight(15, 15):setScale(1 / SUB, 1 / SUB, 1)
    L.s[L.ns] = task
  end
  local c = color or vectors.vec3(1, 1, 1)
  local size = tex:getDimensions()
  task:setTexture(tex, size.x, size.y):setRegion(rw, rh):setUVPixels(ru, rv)
  task:setSize(hx1 - hx0, hy1 - hy0)
  task:setPos(UI.W / 2 - hx0 / SUB, UI.H / 2 - hy0 / SUB, L.z)
  task:setColor(vectors.vec4(c.x, c.y, c.z, a))
  task:setVisible(true)
end

function UI.icon(layer, name, x, y, w, h, color, a)
  local r = atlas[name]
  UI.image(layer, atlasTex, r[1], r[2], r[3], r[4], x, y, w, h or w, color, a)
end

-- smooth rounded rectangle built from quarter circles
function UI.rect(layer, x, y, w, h, color, a, r)
  x, w = span(x, w)
  local mode = UI.mode
  UI.mode = nil
  local W = atlas.white
  local function fill(px, py, pw, ph)
    if pw > 0 and ph > 0 then UI.image(layer, atlasTex, W[1], W[2], W[3], W[4], px, py, pw, ph, color, a) end
  end
  x, y, w, h = rnd(x * SUB) / SUB, rnd(y * SUB) / SUB, rnd(w * SUB) / SUB, rnd(h * SUB) / SUB
  r = floor(math.min(r or 0, w / 2, h / 2) * SUB) / SUB
  if r <= 0 then fill(x, y, w, h); UI.mode = mode return end
  local c = atlas.circle
  local q = c[3] / 2
  local function corner(px, py, su, sv)
    UI.image(layer, atlasTex, c[1] + su, c[2] + sv, q, q, px, py, r, r, color, a)
  end
  corner(x, y, 0, 0); corner(x + w - r, y, q, 0)
  corner(x, y + h - r, 0, q); corner(x + w - r, y + h - r, q, q)
  fill(x + r, y, w - 2 * r, h)
  fill(x, y + r, r, h - 2 * r)
  fill(x + w - r, y + r, r, h - 2 * r)
  UI.mode = mode
end

local function esc(s) return (s:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("[%c]", " ")) end
local function json(str, color, bold)
  return '{"text":"' .. esc(str) .. '","font":"' .. UI.font .. '"' ..
    (color and (',"color":"' .. color .. '"') or "") .. (bold and ',"bold":true' or "") .. "}"
end

local widths, widthCount = {}, 0
function UI.width(str, size, bold)
  local k = UI.font .. (bold and "b" or "") .. str
  local w = widths[k]
  if not w then
    if widthCount > 1500 then widths, widthCount = {}, 0 end
    w = client.getTextWidth(json(str, nil, bold))
    widths[k], widthCount = w, widthCount + 1
  end
  return w * (size or 1)
end

local function chars(s)  -- utf8-safe split
  local t = {}
  for c in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do t[#t + 1] = c end
  return t
end
UI.chars = chars

function UI.fit(str, maxw, size, bold)
  if UI.width(str, size, bold) <= maxw then return str end
  local t = chars(str)
  while #t > 0 do
    t[#t] = nil
    local s = table.concat(t) .. ".."
    if UI.width(s, size, bold) <= maxw then return s end
  end
  return ""
end

function UI.wrap(str, maxw, size)
  local lines, line = {}, ""
  for word in str:gmatch("%S+") do
    local try = line == "" and word or (line .. " " .. word)
    if UI.width(try, size) <= maxw then
      line = try
    else
      if line ~= "" then lines[#lines + 1] = line end
      line = ""
      for _, c in ipairs(chars(word)) do
        if UI.width(line .. c, size) > maxw then lines[#lines + 1] = line; line = "" end
        line = line .. c
      end
    end
  end
  lines[#lines + 1] = line
  return lines
end

function UI.text(layer, str, x, y, size, color, align, a, bold)
  size = size or 1
  a = (a or 1) * UI.alpha
  x = span(x, 0)
  x, y = x + UI.ox + UI.px, y + UI.oy
  if a <= 0.05 or str == "" then return end
  if y < UI.cy0 - 0.5 or y + 8 * size > UI.cy1 + 0.5 or y < 0 or y + 8 * size > UI.H then return end
  if x < -0.5 or x > UI.W + 0.5 then return end
  -- text can't be cut in half, so nudge it back inside the screen (long names near an edge)
  local tw = UI.width(str, size, bold)
  local lead = align == "CENTER" and tw / 2 or (align == "RIGHT" and tw or 0)
  if (UI.mask or 0) > 0 and x - lead < UI.mask - 0.5 then return end
  if tw <= UI.W then x = math.max(lead, math.min(x, UI.W - tw + lead)) end
  local L = layers[layer]
  L.nt = L.nt + 1
  local task = L.t[L.nt]
  if not task then
    task = L.part:newText("t" .. layer .. "_" .. L.nt)
    task:setLight(15, 15):setShadow(false)
    L.t[L.nt] = task
  end
  task:setText(json(str, color or "#ffffff", bold))
  task:setAlignment(align or "LEFT")
  task:setScale(size, size, 1)
  task:setPos(UI.W / 2 - x, UI.H / 2 - y, L.z - 0.01)
  task:setOpacity(a)
  task:setVisible(true)
end

-- clickable area (respects the current offset and clip)
function UI.hit(x, y, w, h, fn, id)
  x, w = span(x, w)
  x, y = x + UI.ox + UI.px, y + UI.oy
  local x0, y0 = math.max(x, UI.cx0), math.max(y, UI.cy0)
  local x1, y1 = math.min(x + w, UI.cx1), math.min(y + h, UI.cy1)
  if x1 > x0 and y1 > y0 then UI.hits[#UI.hits + 1] = { x0, y0, x1, y1, fn = fn, id = id or (x0 .. ":" .. y0) } end
end

function UI.at(x, y)
  for i = #UI.hits, 1, -1 do
    local h = UI.hits[i]
    if x >= h[1] and x <= h[3] and y >= h[2] and y <= h[4] then return h end
  end
end

return UI
