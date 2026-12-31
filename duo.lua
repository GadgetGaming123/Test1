-- The Duo body: a book-style foldable. The second half swings out from behind the first, so when it is
-- closed it sits flat against the back and never covers the screen.
local phone = models.phone.LeftArm.Phone
local atlas = require("atlas")
local tex = textures["phone.ui"]
local D = {}

local HINGE_Z = 6     -- the hinge is just behind the back of the case
local built

local function quad(part, list, name, x0, x1, y0, y1, z, color, lit)
  local t = part:newSprite(name)
  local size = tex:getDimensions()
  local W = atlas.white
  t:setTexture(tex, size.x, size.y):setRegion(W[3], W[4]):setUVPixels(W[1], W[2])
  t:setSize(x1 - x0, y1 - y0):setPos(x1, y1, z)
  local c = vectors.hexToRGB(color)
  t:setColor(c)
  if lit then t:setLight(15, 15) end
  list[#list + 1] = { task = t, shade = lit }
  return t
end

-- one half, from x0 to x1 (hinge at 0). outer = which edge gets the side rim
local function half(part, x0, x1, outer, dz)
  local rim, glass, inner = {}, {}, {}
  local n = 0
  local function q(list, a, b, c, d, z, color, lit)
    n = n + 1
    quad(part, list, "d" .. n, a, b, c, d, z - dz, color, lit)
  end
  for i, z in ipairs({ -4.45, -2.5, 0, 2.5, 4.9 }) do  -- stacked slices give the rim its thickness
    local shade = (i == 1 or i == 5) and "#ffffff" or "#c8c8c8"
    q(rim, x0 + 3, x1 - 3, 128, 134, z, shade)
    q(rim, x0 + 3, x1 - 3, -134, -128, z, shade)
    local ex = outer < 0 and x0 or x1 - 7
    q(rim, ex, ex + 7, -130, 130, z, shade)
    if outer < 0 then q(rim, x0 + 1, x0 + 7, 130, 132.5, z, shade); q(rim, x0 + 1, x0 + 7, -132.5, -130, z, shade)
    else q(rim, x1 - 7, x1 - 1, 130, 132.5, z, shade); q(rim, x1 - 7, x1 - 1, -132.5, -130, z, shade) end
  end
  -- the edge along the hinge, only shown while closed
  local hx = outer < 0 and x1 - 4 or x0
  for _, z in ipairs({ -4.45, -2.5, 0, 2.5, 4.9 }) do q(inner, hx, hx + 4, -130, 130, z, "#b0b0b0") end
  q(glass, x0 + (outer < 0 and 7 or 0), x1 - (outer > 0 and 7 or 0), -128, 128, -4.4, "#08090c", true)
  q(glass, x0 + 2, x1 - 2, -131, 131, 5, "#9a9a9a")
  return { rim = rim, glass = glass, inner = inner }
end

local function build()
  local main = phone:newPart("DuoMain")
  local flap = phone:newPart("DuoFlap")
  built = { main = main, flap = flap,
    a = half(main, -127, 0, -1, 0),      -- screen-right half (the main screen)
    b = half(flap, 0, 127, 1, HINGE_Z) } -- screen-left half
end

local shown = {}
local function show(list, on)
  if shown[list] == on then return end
  shown[list] = on
  for _, q in ipairs(list) do q.task:setVisible(on) end
end

local lastColor
local function tint(color)
  if color == lastColor then return end
  lastColor = color
  local c = vectors.hexToRGB(color)
  for _, h in ipairs({ built.a, built.b }) do
    for _, list in ipairs({ h.rim, h.inner }) do
      for i, q in ipairs(list) do
        local k = (list == h.inner) and 0.7 or ((math.floor((i - 1) / 5) == 0 or i > #list - 5) and 1 or 0.8)
        q.task:setColor(c * k)
      end
    end
  end
end

-- where the hinge is (in phone units, +x is screen-left). Closed, the main screen is centred
function D.hinge(f) return 60 * (1 - f) end

function D.hide()
  if built and built.main:getVisible() then built.main:setVisible(false); built.flap:setVisible(false) end
end

-- f: 0 closed .. 1 open
function D.update(f, seeThrough, color)
  if not built then build() end
  built.main:setVisible(true); built.flap:setVisible(true)
  local hx = D.hinge(f)
  -- the halves are 127 wide: 120 of screen and a 7 wide rim
  built.main:setPos(hx, 0, 0)
  built.flap:setPos(hx, 0, HINGE_Z):setRot(0, -180 * (1 - f), 0)
  tint(color)
  show(built.a.inner, f < 0.5); show(built.b.inner, f < 0.5)
  show(built.a.glass, not seeThrough); show(built.b.glass, not seeThrough)
end

return D
