-- Contact pictures: each player's real head, Figura model and all, photographed once into a flat image.
-- A flat image can't glitch through the phone's layers, and it is cut off exactly at the icon's edges.
-- To take one, the head is drawn for an instant on a magenta square at the left edge of your screen;
-- the next tick grabs that square and makes the magenta see-through.
local P = require("core")
local S = P.S
local phone = models.phone.LeftArm.Phone

local OUT = 48         -- size of the finished picture, in pixels
local VIEW = 12        -- how much fits in the picture, in head pixels (a normal head is 8 wide)
local LOOKUP = 100     -- ticks to wait for Minecraft to look a player up
local SETTLE = 20      -- extra ticks for their Figura avatar to load
local RETAKE = 300     -- ticks until one second photo, in case their avatar was slow to download

local heads = {}
P.heads = heads
local list, busy = {}, nil

local hud = models:newPart("PebbleHeads", "Hud")
local key = textures:newTexture("pb_key", 4, 4)
key:fill(0, 0, 4, 4, 1, 0, 1, 1)
key:update()
local back = hud:newSprite("key")
back:setTexture(key, 4, 4)
back:setRenderType("EMISSIVE_SOLID")
back:setVisible(false)
local item = hud:newItem("head")
item:setDisplayMode("NONE"):setLight(15, 15)
item:setVisible(false)

-- the picture for a player, or nil if it hasn't been taken yet (asking puts them in the queue)
function heads.get(name)
  if not name:match("^[%w_]+$") or #name > 16 then return nil end
  local h = list[name]
  if not h then
    h = { name = name, age = 0, shots = 0 }
    list[name] = h
    pcall(function()
      h.stack = world.newItem('minecraft:player_head{SkullOwner:"' .. name .. '"}')
      -- a head too small to see: drawing it makes Minecraft and Figura look the player up
      h.loader = phone.L0:newItem("load_" .. name)
      h.loader:setItem(h.stack)
      h.loader:setDisplayMode("NONE"):setScale(0.001, 0.001, 0.001)
    end)
  end
  return h.tex
end

local function ready(h)
  if not h.stack or h.shots >= 2 then return false end
  if h.shots == 1 then return h.age >= h.next end
  if not h.foundAt and (h.stack:toStackString():find("textures", 1, true) or h.age >= LOOKUP) then h.foundAt = h.age end
  return h.foundAt ~= nil and h.age >= h.foundAt + SETTLE
end

local function canShoot()
  return S.out and not P.showing("facetime") and not P.showing("camera") and client.isHudEnabled()
    and not host:getScreen() and not action_wheel:isEnabled()
end

local function show(h)
  local gui = client.getGuiScale()
  local size = math.ceil(64 / gui)                       -- square, in GUI units
  local x, y = 4, math.floor(client.getScaledWindowSize().y / 2 - size / 2)
  back:setSize(size, size)
  back:setPos(-x, -y, 100)                               -- behind the head
  back:setVisible(true)
  local k = size / VIEW
  item:setItem(h.stack)
  item:setScale(k, k, k)                                 -- full depth, so the model's layers sort properly
  item:setPos(-(x + size / 2), -(y + size / 2 - 4 * k), 0)
  item:setVisible(true)
  busy = { head = h, x = math.floor(x * gui), y = math.floor(y * gui), side = math.floor(size * gui), drawn = false, wait = 0 }
end

local function hide()
  back:setVisible(false)
  item:setVisible(false)
  busy = nil
end

function hud.preRender()
  if busy then busy.drawn = true end
end

local function grab()
  local shot = host:screenshot("pb_grab")
  local tex = textures:newTexture("pbh_" .. busy.head.name, OUT, OUT)
  local solid = 0
  for j = 0, OUT - 1 do
    for i = 0, OUT - 1 do
      local c = shot:getPixel(busy.x + math.floor((i + 0.5) * busy.side / OUT), busy.y + math.floor((j + 0.5) * busy.side / OUT))
      -- magenta, even if the screen's vignette has darkened it a little
      if c.x > 0.3 and c.z > 0.3 and c.y < c.x * 0.25 and math.abs(c.x - c.z) < 0.15 then
        tex:setPixel(i, j, 0, 0, 0, 0)
      else
        tex:setPixel(i, j, c.x, c.y, c.z, 1)
        solid = solid + 1
      end
    end
  end
  tex:update()
  return tex, solid
end

-- ticks run before the screen is cleared, so a screenshot here still shows the last frame, HUD included
function heads.tick()
  for _, h in pairs(list) do h.age = h.age + 1 end
  if busy then
    if not canShoot() then hide() return end             -- something may be covering it: try again later
    busy.wait = busy.wait + 1
    if not busy.drawn then
      if busy.wait > 20 then hide() end
      return
    end
    local h = busy.head
    local ok, tex, solid = pcall(grab)
    hide()
    h.shots = h.shots + 1
    h.next = h.age + RETAKE
    if h.loader then h.loader:remove(); h.loader = nil end
    if ok and solid > 40 then h.tex = tex; P.redraw() end
    if not ok then host:warnToLog("Pebble heads: " .. tostring(tex)) end
    return
  end
  if not canShoot() then return end
  for _, h in pairs(list) do
    if ready(h) then show(h) return end
  end
end

return heads
