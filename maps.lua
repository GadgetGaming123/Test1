-- Maps: a top-down map of the land around you, other players on it, and walking directions to them.
-- Minecraft only sends your game the players near you. Others show where they were last seen, unless
-- you switch on the /data lookup (needs cheats or operator).
local P = require("core")
local Path = require("path")
local UI, S = P.UI, P.S

local CELL = 2            -- blocks per map square
local N = 96              -- map is N x N squares (192 x 192 blocks)
local SCAN = 96           -- work done per tick, to stay within Figura's limits
local floor, sqrt, abs = math.floor, math.sqrt, math.abs

local cache, cacheCount, dimension = {}, 0, nil
local front, back, frontAt, backAt, scan
local zoom, zooms = 2, { 1, 2, 3.5 }  -- screen units per block
local seen = {}           -- name -> { x, y, z, live, t }
local nav                 -- { name, path, at, search, arrived }
local exact = false       -- use /data get entity for players out of range
local pending             -- name we are waiting for /data to answer about

local function key(cx, cz) return cx * 100000 + cz end

-- what is at the top of this square --------------------------------------------
local function sample(cx, cz, py)
  local x, z = cx * CELL + 1, cz * CELL + 1
  if not world.isChunkLoaded(x, py, z) then return nil end
  local y
  if dimension == "minecraft:the_nether" then  -- under the roof: find the floor near your height
    y = floor(py) + 4
    while y > py - 24 and world.getBlockState(x, y, z):isAir() do y = y - 1 end
  else
    -- the tallest of the square's four blocks, so a thin wall or fence line can't slip between samples
    y = -1000
    for dx = 0, CELL - 1 do
      for dz = 0, CELL - 1 do
        local h = world.getHeight(cx * CELL + dx, cz * CELL + dz, "MOTION_BLOCKING") - 1
        if h > y then y, x, z = h, cx * CELL + dx, cz * CELL + dz end
      end
    end
  end
  local block = world.getBlockState(x, y, z)
  local colour = block:getMapColor()
  local id, forest = block.id, false
  local ground = y
  for _ = 1, 12 do  -- look through tree tops to the ground you would walk on
    if not (id:find("leaves", 1, true) or id:find("_log", 1, true) or block:isAir()) then break end
    forest = true
    ground = ground - 1
    block = world.getBlockState(x, ground, z)
    id = block.id
  end
  local kind = (id:find("water", 1, true) or id:find("seagrass", 1, true) or id:find("kelp", 1, true)) and "water"
    or (id:find("lava", 1, true) and "lava") or (forest and "forest") or "land"
  return { h = ground, top = y, kind = kind, r = colour.x, g = colour.y, b = colour.z }
end

local function cell(cx, cz) return cache[key(cx, cz)] end

local function startScan()
  if cacheCount > 30000 then cache, cacheCount = {}, 0 end
  local pos = player:getPos()
  local ox, oz = floor(pos.x / CELL) - N / 2, floor(pos.z / CELL) - N / 2
  backAt = { ox = ox, oz = oz }
  back = back or textures:newTexture("pb_map_" .. (front and front:getName() == "pb_map_a" and "b" or "a"), N * CELL, N * CELL)
  back:fill(0, 0, N * CELL, N * CELL, 0.12, 0.13, 0.16, 1)
  scan = { i = 0, row = 0, col = 0 }
end

local function scanStep()
  if not scan then return end
  local pos = player:getPos()
  local work = 0
  while work < SCAN and scan.row < N do
    -- rows from the middle outwards, so the part around you appears first
    local row = N / 2 + ((scan.row % 2 == 0) and floor(scan.row / 2) or -floor(scan.row / 2) - 1)
    local cx, cz = backAt.ox + scan.col, backAt.oz + row
    local c = cell(cx, cz)
    if c then work = work + 0.25
    else
      work = work + 1
      c = sample(cx, cz, pos.y)
      if c then cache[key(cx, cz)] = c; cacheCount = cacheCount + 1 end
    end
    if c then
      local north = cell(cx, cz - 1)  -- shade slopes like a real map
      local shade = (north and c.top > north.top) and 1.08 or ((north and c.top < north.top) and 0.82 or 0.95)
      back:fill(scan.col * CELL, row * CELL, CELL, CELL, math.min(1, c.r * shade), math.min(1, c.g * shade), math.min(1, c.b * shade), 1)
    end
    scan.col = scan.col + 1
    if scan.col >= N then scan.col, scan.row = 0, scan.row + 1 end
  end
  local done = scan.row >= N
  if done or S.t % 8 == 0 then
    back:update()
    if done then
      front, back, frontAt, scan = back, front, backAt, nil
      P.redraw()
    elseif not front then P.redraw() end
  end
end

-- players --------------------------------------------------------------------
local function refresh()
  local mine = player:getName()
  local live = {}
  for name, e in pairs(world.getPlayers()) do
    if name ~= mine then
      local p = e:getPos()
      seen[name] = { x = p.x, y = p.y, z = p.z, live = true, t = S.t }
      live[name] = true
    end
  end
  for name, s in pairs(seen) do if not live[name] then s.live = false end end
end

local function distance(s)
  local p = player:getPos()
  return sqrt((s.x - p.x) ^ 2 + (s.z - p.z) ^ 2)
end

local function metres(d)
  if d < 1000 then return ("%d m"):format(floor(d + 0.5)) end
  local t = floor(d / 100 + 0.5)
  return ("%d.%d km"):format(floor(t / 10), t % 10)
end

local function bearing(ax, az, bx, bz) return math.deg(math.atan2(-(bx - ax), bz - az)) end
local function wrap(a) return (a + 180) % 360 - 180 end
local function compass(b)
  local names = { "south", "south-west", "west", "north-west", "north", "north-east", "east", "south-east" }
  return names[floor((b % 360) / 45 + 0.5) % 8 + 1]
end
local function turnName(a)
  local side = a > 0 and "right" or "left"
  if abs(a) < 30 then return "Continue straight" end
  if abs(a) < 60 then return "Bear " .. side end
  if abs(a) < 135 then return "Turn " .. side end
  return "Sharp " .. side
end

-- the current instruction: { angle (to draw), title, detail, total }
local function guidance()
  local s = nav and (nav.point or seen[nav.name])
  if not s then return { angle = 0, title = "Looking for " .. (nav and nav.name or "?"), detail = "Not seen yet", total = 0 } end
  local p, yaw = player:getPos(), player:getRot().y
  local direct = distance(s)
  if direct < 6 and abs(s.y - p.y) < 8 then return { angle = 0, title = "You have arrived", detail = nav.name, total = direct, arrived = true } end
  local path = nav.path
  if not path then
    local b = bearing(p.x, p.z, s.x, s.z)
    return { angle = wrap(b - yaw), title = "Head " .. compass(b), detail = "Finding a route...", total = direct }
  end
  -- move on to the next bend once you reach (or pass) this one
  while nav.at < #path do
    local w, v = path[nav.at], path[nav.at + 1]
    local d = sqrt((w.x - p.x) ^ 2 + (w.z - p.z) ^ 2)
    local past = (p.x - w.x) * (v.x - w.x) + (p.z - w.z) * (v.z - w.z) > 0
    -- close enough to cut the corner, but never if that would point you into a wall
    if d < 0.6 or ((d < 4 or (past and d < 10)) and Path.clear(nav.view, { x = p.x, y = floor(p.y + 0.25), z = p.z }, v)) then nav.at = nav.at + 1
    else break end
  end
  local w = path[nav.at]
  local toNext = sqrt((w.x - p.x) ^ 2 + (w.z - p.z) ^ 2)
  local total, prev = toNext, w
  for i = nav.at + 1, #path do
    total = total + sqrt((path[i].x - prev.x) ^ 2 + (path[i].z - prev.z) ^ 2)
    prev = path[i]
  end
  total = total + sqrt((s.x - prev.x) ^ 2 + (s.z - prev.z) ^ 2)
  local b = bearing(p.x, p.z, w.x, w.z)
  local rel = wrap(b - yaw)
  if abs(rel) > 135 then return { angle = rel, title = "Turn around", detail = "Head " .. compass(b), total = total } end
  if abs(rel) > 45 then return { angle = rel, title = turnName(rel), detail = "Then " .. metres(toNext), total = total } end
  local after = path[nav.at + 1]
  if after then
    local a = wrap(bearing(w.x, w.z, after.x, after.z) - bearing(p.x, p.z, w.x, w.z))
    if abs(a) >= 30 then return { angle = a, title = turnName(a), detail = "In " .. metres(toNext), total = total } end
  end
  return { angle = rel, title = "Head " .. compass(b), detail = "For " .. metres(toNext), total = total }
end

function P.startNavigation(name, point)  -- point: a shared location rather than a player
  refresh()
  nav = { name = name, point = point, at = 1, age = 0 }
  if not front and not scan then startScan() end
  P.redraw()
end

local function stop() nav, pending = nil, nil; P.redraw() end

local function navTick()
  nav.age = nav.age + 1
  local s = nav.point or seen[nav.name]
  if exact and not nav.point and (not s or not s.live) and nav.age % 100 == 1 then
    pending = nav.name
    P.cmd("data get entity " .. nav.name .. " Pos")
  end
  if not s then return end
  if nav.search then
    if Path.advance(nav.search, 90) then
      local search = nav.search
      nav.blocks, nav.path = Path.finish(search)
      nav.goal, nav.view, nav.at, nav.on, nav.search = search.to, search.V, 1, 1, nil
      nav.partial = not search.reached
      P.redraw()
    end
  elseif nav.age % 15 == 1 then
    -- re-plan if they moved, you left the route, or you are near the end of what was planned
    local p = player:getPos()
    local stale = not nav.blocks or sqrt((s.x - nav.goal.x) ^ 2 + (s.z - nav.goal.z) ^ 2) > 6
    if nav.blocks and not stale then
      local best, at = 1e9, nav.on
      for i = math.max(1, nav.on - 6), math.min(#nav.blocks, nav.on + 24) do
        local d = sqrt((nav.blocks[i].x - p.x) ^ 2 + (nav.blocks[i].z - p.z) ^ 2)
        if d < best then best, at = d, i end
      end
      nav.on = at
      stale = best > 5 or (nav.partial and at > #nav.blocks - 6)
    end
    if stale and distance(s) >= 4 then nav.search = Path.search(p, s) end
  end
  if nav.blocks and nav.age % 3 == 0 then
    local p, best, at = player:getPos(), 1e9, nav.on
    for i = math.max(1, nav.on - 3), math.min(#nav.blocks, nav.on + 8) do
      local d = sqrt((nav.blocks[i].x - p.x) ^ 2 + (nav.blocks[i].z - p.z) ^ 2)
      if d < best then best, at = d, i end
    end
    nav.on = at
  end
  local g = guidance()
  if g.arrived and not nav.arrived then
    nav.arrived = true
    P.toast("You have arrived", nav.name)
    if P.cfg.sounds then sounds:playSound("minecraft:entity.experience_orb.pickup", player:getPos(), 0.5, 1) end
  elseif not g.arrived then nav.arrived = false end
  if not S.out and nav.age % 20 == 0 then  -- phone put away: directions above the hotbar
    host:setActionbar('{"text":"Maps: ' .. g.title .. " - " .. g.detail .. "  (" .. metres(g.total) .. ')"}', false)
  end
end

function P.mapsTick()
  local function onScreen() return P.showing("maps") or P.showing("mapsearch") or P.showing("ar") end
  if not (onScreen() and S.out) and not nav then return end
  local dim = world.getDimension()
  if dimension and dim ~= dimension then cache, cacheCount, front, back, scan, seen, nav = {}, 0, nil, nil, nil, {}, nil end
  dimension = dim
  if S.t % 5 == 0 then refresh() end
  if not scan then
    local p = player:getPos()
    if not front or abs(p.x / CELL - (frontAt.ox + N / 2)) > 10 or abs(p.z / CELL - (frontAt.oz + N / 2)) > 10 then startScan() end
  end
  scanStep()
  if nav then navTick() end
  if onScreen() and S.t % 4 == 0 then P.redraw() end
end

-- /data get entity <name> Pos answers in chat; take the answer and keep it out of chat
function P.mapsChat(message)
  if not pending then return false end
  local name, x, y, z = message:match("^([%w_]+) has the following entity data: %[(%-?[%d%.E]+)d, (%-?[%d%.E]+)d, (%-?[%d%.E]+)d%]")
  if name and name:lower() == pending:lower() then
    seen[pending] = { x = tonumber(x), y = tonumber(y), z = tonumber(z), live = false, t = S.t, looked = true }
    pending = nil
    P.redraw()
    return true
  end
  if message:find("Unknown or incomplete command", 1, true) or message:find("No entity was found", 1, true) then
    exact, pending = false, nil
    P.toast("Lookup not available", "Needs cheats or operator")
  end
  return false
end

-- drawing --------------------------------------------------------------------
local TOP, BOTTOM, MX, MY = 0, 256, 60, 138

local function dot(layer, x, y, d, colour)
  if x > -d and x < 120 + d and y > -d and y < 256 + d then UI.rect(layer, x - d / 2, y - d / 2, d, d, UI.col(colour), 1, d / 2) end
end

-- an arrow made of dots, pointing `angle` degrees clockwise from up
local function arrow(layer, cx, cy, r, angle, colour, d)
  local s, c = math.sin(math.rad(angle)), math.cos(math.rad(angle))
  local function at(px, py) dot(layer, cx + px * c - py * s, cy + px * s + py * c, d, colour) end
  for i = -3, 3 do at(0, i * r / 3) end
  for i = 1, 3 do at(i * r / 4, -r + i * r / 4); at(-i * r / 4, -r + i * r / 4) end
end

local function line(ax, ay, bx, by, budget)
  local ripple = floor(S.t / 4)
  local len = sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
  local steps = math.min(budget, floor(len / 3.5))
  for i = 0, steps do
    local t = steps == 0 and 0 or i / steps
    local x, y = ax + (bx - ax) * t, ay + (by - ay) * t
    if x >= 0 and x <= 120 and y >= 40 and y <= 232 then
      local lit = (budget + ripple) % 5 == 0  -- a light running along the route
      dot(2, x, y, lit and 5.5 or 4, lit and "#ffd84d" or "#2f7cf6")
      budget = budget - 1
    end
  end
  return budget
end

P.pages.maps = {
  enter = function() cache, cacheCount = {}, 0; refresh(); startScan() end,
  draw = function()
    local p = player:getPos()
    local z = zooms[zoom]
    local function sx(x) return MX + (x - p.x) * z end
    local function sy(zz) return MY + (zz - p.z) * z end
    UI.rect(0, 0, 0, 120, 256, UI.col("#1f2229"), 1, 0)
    local tex, at = front, frontAt
    if not tex then tex, at = back, backAt end
    if tex then UI.image(1, tex, 0, 0, N * CELL, N * CELL, sx(at.ox * CELL), sy(at.oz * CELL), N * CELL * z, N * CELL * z) end
    if nav and nav.path then
      local budget, px, py = 70, MX, MY
      for i = nav.at, #nav.path do
        local w = nav.path[i]
        budget = line(px, py, sx(w.x), sy(w.z), budget)
        px, py = sx(w.x), sy(w.z)
      end
      local s = seen[nav.name]
      if s then line(px, py, sx(s.x), sy(s.z), budget) end
    end
    local function halo(x, y, d)  -- a pulsing gold glow under whatever you're heading for
      local beat = (math.sin(S.t / 4) + 1) / 2
      local big, small = d + 6 + beat * 8, d + 3
      UI.rect(2, x - big / 2, y - big / 2, big, big, UI.col("#ffd84d"), 0.45 - beat * 0.2, big / 2)
      UI.rect(3, x - small / 2, y - small / 2, small, small, UI.col("#ffd84d"), 1, small / 2)
    end
    if nav and nav.point then  -- a shared location gets a pin of its own
      local x = math.max(8, math.min(90, sx(nav.point.x)))
      local y = math.max(70, math.min(188, sy(nav.point.z)))
      halo(x, y, 10)
      dot(4, x, y, 8, "#e5484d")
    end
    local shown = 0
    for name, s in pairs(seen) do
      local x, y = sx(s.x), sy(s.z)
      local target = nav and nav.name == name
      if target then x, y = math.max(8, math.min(90, x)), math.max(70, math.min(188, y)) end  -- stays on screen, clear of the panels
      if x > 2 and x < 118 and y > 42 and y < 230 and (shown < 12 or target) then
        shown = shown + 1
        local hot = UI.hover == "pin" .. name
        if target then halo(x, y, 17); dot(4, x, y, 15, "#e5484d")
        else dot(3, x, y, hot and 17 or 14, hot and "#ffd84d" or (s.live and "#ffffff" or "#8a8d99")) end
        P.avatar(5, name, x - 6, y - 6, 12)
        UI.text(6, UI.fit(name, 50, 0.6), x, y + 9, 0.6, "#ffffff", "CENTER")
        UI.hit(x - 9, y - 9, 18, 18, function() P.startNavigation(name) end, "pin" .. name)
      end
    end
    -- you
    dot(5, MX, MY, 10, "#ffffff"); dot(6, MX, MY, 7, "#2f7cf6")
    local yaw = player:getRot().y
    local hx, hz = -math.sin(math.rad(yaw)), math.cos(math.rad(yaw))
    dot(6, MX + hx * 7.5, MY + hz * 7.5, 4, "#2f7cf6"); dot(6, MX + hx * 11, MY + hz * 11, 2.5, "#2f7cf6")

    if nav then
      local g = guidance()
      UI.rect(7, 3, 20, 114, 40, UI.col("#0f7a45"), 1, 9)
      arrow(9, 18, 40, 10, g.angle, "#ffffff", 3)
      UI.text(9, UI.fit(g.title, 80, 0.9, true), 34, 27, 0.9, "#ffffff", "LEFT", 1, true)
      UI.text(9, UI.fit(g.detail, 80, 0.75), 34, 43, 0.75, "#d6ffe6")
      local s = nav.point or seen[nav.name]
      UI.rect(7, 3, 201, 114, 34, UI.col("#202330"), 0.97, 9)
      UI.text(9, metres(g.total) .. "  " .. ("%d"):format(math.ceil(g.total / 4.3 / 60)) .. " min", 9, 206, 0.85, "#4ade80")
      local note = nav.point and "Shared location" or (not s and "Position unknown" or (s.live and "Live" or (s.looked and "From /data" or "Last seen here")))
      UI.text(9, UI.fit(nav.name .. " - " .. note, 74, 0.65), 9, 221, 0.65, "#c3c7d6")
      P.button(9, "endnav", 90, 219, 23, 13, "End", stop, "#e5484d")
      P.button(9, "goar", 90, 204, 23, 13, "AR", function() P.go("ar") end, "#2f7cf6")
    else
      UI.rect(7, 5, 21, 110, 18, UI.col("#ffffff"), 0.97, 9)
      UI.icon(8, "search", 11, 26, 8, 8, UI.col("#555866"))
      UI.text(8, "Search players", 23, 26.5, 0.8, "#555866")
      UI.hit(5, 21, 110, 18, function() P.go("mapsearch") end, "mapsearch")
      UI.text(8, "N", 108, 46, 0.9, "#ffffff", "CENTER")
    end
    local y = nav and 164 or 190
    P.button(7, "zin", 100, y, 15, 15, "+", function() zoom = math.min(#zooms, zoom + 1) end, "#202330")
    P.button(7, "zout", 100, y + 17, 15, 15, "-", function() zoom = math.max(1, zoom - 1) end, "#202330")
    if not front then UI.text(8, "Drawing map...", 60, nav and 66 or 58, 0.65, "#ffffff", "CENTER") end
    UI.icon(9, "back", 3, 5 + 236, 10, 10)
    UI.hit(0, 236, 20, 20, P.back, "back")
    P.statusBar("#ffffff")
  end,
}

P.pages.mapsearch = {
  enter = function() S.focus = true; refresh(); P.pages.mapsearch.scroll, P.pages.mapsearch.target = 0, 0 end,
  enterKey = function() local f = P.pages.mapsearch.first; if f then P.startNavigation(f); P.back() end end,
  draw = function()
    local page = P.pages.mapsearch
    P.background()
    local q, names, have = S.input:lower(), {}, {}
    local function add(n) if not have[n] and n:lower():find(q, 1, true) then have[n] = true; names[#names + 1] = n end end
    for _, n in ipairs(P.onlineNames()) do add(n) end
    for n in pairs(seen) do add(n) end
    table.sort(names, function(a, b)
      local x, y = seen[a], seen[b]
      if x and y then return distance(x) < distance(y) end
      if x or y then return x ~= nil end
      return a:lower() < b:lower()
    end)
    page.first = names[1]
    page.max = math.max(0, #names * 26 - 158)
    UI.clip(0, 60, 120, 162)
    for i, n in ipairs(names) do
      local y = 61 + (i - 1) * 26 - (page.scroll or 0)
      if y > 34 and y < 222 then
        local id, s = "go" .. n, seen[n]
        if nav and nav.name == n then UI.rect(1, 3.5, y - 1.5, 113, 27, UI.col("#ffd84d"), 1, 8) end
        UI.rect(2, 5, y, 110, 24, P.c(UI.hover == id and "card2" or "card"), 1, 7)
        P.avatar(3, n, 9, y + 4, 16)
        UI.text(4, UI.fit(n, 80, 0.8), 29, y + 4, 0.8, P.theme().text)
        local note = not s and "Out of range" or (metres(distance(s)) .. (s.live and " away" or " (last seen)"))
        UI.text(4, note, 29, y + 14, 0.6, P.theme().sub)
        UI.hit(5, y, 110, 24, function() P.startNavigation(n); P.back() end, id)
      end
    end
    UI.clip()
    if #names == 0 then UI.text(4, "No players found", 60, 110, 0.8, P.theme().sub, "CENTER") end
    UI.rect(2, 5, 228, 110, 16, P.c(UI.hover == "exact" and "card2" or "card"), 1, 7)
    UI.text(4, "/data lookup (cheats)", 10, 232.5, 0.65, P.theme().text)
    UI.text(4, exact and "On" or "Off", 110, 232.5, 0.65, exact and "#22b866" or P.theme().sub, "RIGHT")
    UI.hit(5, 228, 110, 16, function() exact = not exact; P.click() end, "exact")
    P.header("Find player")
    UI.rect(7, 6, 42, 108, 15, P.c("card2"), 1, 7)
    UI.icon(8, "search", 10, 45.5, 8, 8, P.c("sub"))
    UI.text(8, S.input == "" and "Type a name" or S.input, 22, 46, 0.8, S.input == "" and P.theme().sub or P.theme().text)
    P.statusBar()
  end,
}

-- AR: a glowing blue path over the ground. It is drawn on the phone's screen (each point of the route
-- is worked out as you would see it through the glass), so nothing ever shows outside the phone
local SEGMENTS = 32
local EDGE = 3            -- keep this far inside the screen's rim
local NEAR = 0.2          -- blocks in front of the eye
local pool, used, shownCount = {}, 0, 0

local function sprite()
  used = used + 1
  local t = pool[used]
  if not t then
    local atlas = require("atlas")
    local tex = textures["phone.ui"]
    local size, W = tex:getDimensions(), atlas.white
    local part = models.phone.LeftArm.Phone.L2
    t = part:newSprite("ar" .. used)
    t:setTexture(tex, size.x, size.y):setRegion(W[3], W[4]):setUVPixels(W[1], W[2])
    t:setRenderType("TRANSLUCENT"):setLight(15, 15)
    pool[used] = t
  end
  return t
end

-- keep the part of a polygon where inside(point) >= 0
local function clip(poly, inside)
  local out = {}
  for i = 1, #poly do
    local a, b = poly[i], poly[i % #poly + 1]
    local da, db = inside(a), inside(b)
    if da >= 0 then out[#out + 1] = a end
    if (da >= 0) ~= (db >= 0) then
      local t = da / (da - db)
      out[#out + 1] = { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] and a[3] + (b[3] - a[3]) * t }
    end
  end
  return out
end

-- four world points -> a shape on the screen, cut off at its edges
local function face(view, corners, colour, z)
  local poly = {}
  for i = 1, 4 do
    local d = corners[i] - view.eye
    poly[i] = { d:dot(view.right), d:dot(view.up), d:dot(view.forward) }
  end
  poly = clip(poly, function(p) return p[3] - NEAR end)
  if #poly < 3 then return end
  local m = view.map
  for i, p in ipairs(poly) do  -- to window pixels, then to screen units
    local px = view.cx + p[1] / p[3] * view.f
    local py = view.cy - p[2] / p[3] * view.f
    poly[i] = { m.w / 2 + (px - m.sx) / m.ppu, m.h / 2 + (py - m.sy) / m.ppu }
  end
  poly = clip(poly, function(p) return p[1] - EDGE end)
  poly = clip(poly, function(p) return m.w - EDGE - p[1] end)
  poly = clip(poly, function(p) return p[2] - EDGE end)
  poly = clip(poly, function(p) return m.h - EDGE - p[2] end)
  local n = #poly
  if n < 3 then return end
  local area = 0
  for i = 1, n do
    local a, b = poly[i], poly[i % n + 1]
    area = area + a[1] * b[2] - b[1] * a[2]
  end
  if area > 0 then  -- sprites only show from one side
    local r = {}
    for i = n, 1, -1 do r[#r + 1] = poly[i] end
    poly = r
  end
  for i = 2, n - 1, 2 do
    local t = sprite()
    local v = t:getVertices()
    local pts = { poly[1], poly[i], poly[i + 1], poly[math.min(i + 2, n)] }
    for k = 1, 4 do v[k]:setPos(pts[k][1], pts[k][2], 0) end
    t:setPos(m.w / 2, m.h / 2, z):setColor(colour):setVisible(true)
  end
end

local function lay(view, a, b, width, lift, colour, z)
  local dx, dz = b.x - a.x, b.z - a.z
  local len = sqrt(dx * dx + dz * dz)
  if len < 0.01 then return end
  local nx, nz = -dz / len * width / 2, dx / len * width / 2
  local ya, yb = a.y + lift, b.y + lift
  face(view, { vectors.vec3(a.x + nx, ya, a.z + nz), vectors.vec3(b.x + nx, yb, b.z + nz),
    vectors.vec3(b.x - nx, yb, b.z - nz), vectors.vec3(a.x - nx, ya, a.z - nz) }, colour, z)
end

local function finish()
  for i = used + 1, shownCount do pool[i]:setVisible(false) end
  shownCount = used
end

-- map: where the screen is on the window (from main.lua), or nil when AR isn't showing
function P.arRender(map)
  used = 0
  if not (map and nav and nav.blocks) then
    if shownCount > 0 then finish() end
    return
  end
  local win = client.getWindowSize()
  local ok, fov = pcall(function() return client.getFOV(true) end)
  if not ok or not fov or fov <= 0 then fov = client.getFOV() end
  local forward = client.getCameraDir()
  local yaw = math.rad(player:getRot().y)
  local right = vectors.vec3(-math.cos(yaw), 0, -math.sin(yaw))
  local view = { eye = client.getCameraPos(), forward = forward, right = right, up = right:crossed(forward),
    cx = win.x / 2, cy = win.y / 2, f = (win.y / 2) / math.tan(math.rad(fov) / 2), map = map }
  local b = nav.blocks
  local t = client.getSystemTime() / 50
  local s = nav.point or seen[nav.name]
  for i = 1, SEGMENTS do
    local a, c = b[nav.on + i - 1], b[nav.on + i]
    if not (a and c) then break end
    local pulse = 1 + 0.25 * math.max(0, math.sin((i - t * 0.35) * 0.8))  -- a ripple running ahead of you
    lay(view, a, c, 0.75 * pulse, 0.04, vectors.vec4(0.16, 0.55, 1, 0.3), -4.71)
    lay(view, a, c, 0.3 * pulse, 0.06, vectors.vec4(0.16, 0.55, 1, 0.9), -4.74)
  end
  if s then  -- a pillar of light over where you are going, turned to face you
    local side = right * 0.18
    local base = vectors.vec3(s.x, s.y, s.z)
    local top = base + vectors.vec3(0, 20, 0)
    face(view, { base - side, top - side, top + side, base + side }, vectors.vec4(0.16, 0.55, 1, 0.55), -4.76)
  end
  finish()
end

P.pages.ar = {
  enter = function() refresh() end,
  draw = function()
    local W, H = UI.W, UI.H
    local mx, my = 14, 11  -- clear of the rounded corners
    local dark = UI.col("#10131c")
    P.round(5, "arback", mx + 7, my + 7, 14, "#10131c", "close", P.back)
    if not nav then
      local nw = math.min(124, W - 2 * mx)
      UI.rect(6, W / 2 - nw / 2, my + 18, nw, 18, dark, 0.82, 9)
      UI.text(8, UI.fit("Pick someone in Maps first", nw - 10, 0.7), W / 2, my + 24, 0.7, "#ffffff", "CENTER")
      return
    end
    local g = guidance()
    local narrow = W < 200  -- a Duo still unfolding
    local bw = math.min(120, W - 2 * mx)
    local x = math.floor(W / 2 - bw / 2)
    local top = narrow and my + 18 or my  -- below the close button when there's no room beside it
    UI.rect(6, x, top, bw, 23, UI.col("#1466d8"), 0.92, 10)
    arrow(8, x + 13, top + 11.5, 6.5, g.angle, "#ffffff", 2)
    UI.text(8, UI.fit(g.title, bw - 31, 0.75, true), x + 26, top + 3.5, 0.75, "#ffffff", "LEFT", 1, true)
    UI.text(8, UI.fit(g.detail, bw - 31, 0.6), x + 26, top + 14, 0.6, "#dbeafe")
    UI.rect(6, mx, H - my - 19, 76, 19, dark, 0.82, 7)
    UI.text(8, UI.fit(metres(g.total) .. "  " .. ("%d"):format(math.ceil(g.total / 4.3 / 60)) .. " min", 66, 0.7), mx + 6, H - my - 16, 0.7, "#60a5fa")
    UI.text(8, UI.fit(nav.name .. (nav.blocks and "" or " - finding route"), 66, 0.55), mx + 6, H - my - 7, 0.55, "#e5e7eb")
    local by = narrow and H - my - 34 or H - my - 12
    P.button(6, "armap", W - mx - 52, by, 24, 12, "Map", P.back, "#10131c")
    P.button(6, "arend", W - mx - 24, by, 24, 12, "End", function() stop(); P.back() end, "#e5484d")
  end,
}
