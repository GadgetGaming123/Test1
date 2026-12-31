-- Walking routes, block by block: round walls and houses, up steps, down small drops, through
-- doors and caves. It is an A* search that does a little work each tick
local path = {}
local floor, sqrt, abs = math.floor, math.sqrt, math.abs

local OPEN, SOLID, WATER, DANGER, TALL = 0, 1, 2, 3, 4
local RANGE, MAX_NODES = 96, 7000

local function key(x, y, z) return x .. " " .. y .. " " .. z end

local function classify(x, y, z)
  if not world.isChunkLoaded(x, y, z) then return TALL end
  local b = world.getBlockState(x, y, z)
  local id = b.id
  if id:find("lava", 1, true) or id:find("fire", 1, true) or id:find("cactus", 1, true) or id:find("magma", 1, true)
    or id:find("sweet_berry", 1, true) or id:find("powder_snow", 1, true) or id:find("cobweb", 1, true) then return DANGER end
  if id:find("water", 1, true) or id:find("seagrass", 1, true) or id:find("kelp", 1, true) then return WATER end
  if not b:hasCollision() then return OPEN end
  if (id:find("door", 1, true) and not id:find("trapdoor", 1, true) and not id:find("iron_door", 1, true))
    or id:find("fence_gate", 1, true) then return OPEN end  -- you can open these
  if id:find("fence", 1, true) or id:match("_wall$") then return TALL end
  if id:find("carpet", 1, true) or id == "minecraft:snow" then
    local shape = b:getCollisionShape()
    local top = 0
    for _, box in ipairs(shape) do top = math.max(top, box[2].y) end
    if top <= 0.2 then return OPEN end
  end
  return SOLID
end

-- a view of the world that remembers what it has looked at
function path.view()
  local seen = {}
  local V = {}
  function V.at(x, y, z)
    local k = key(x, y, z)
    local v = seen[k]
    if not v then v = classify(x, y, z); seen[k] = v end
    return v
  end
  local function room(x, y, z) local v = V.at(x, y, z); return v == OPEN or v == WATER end
  V.room = room
  -- can a player be at this block: room for feet and head, something to stand on or water to swim in
  function V.stand(x, y, z)
    if not (room(x, y, z) and room(x, y + 1, z)) then return false end
    return V.at(x, y - 1, z) == SOLID or V.at(x, y, z) == WATER
  end
  -- the height you end up at when stepping from height y onto this column (nil: you can't)
  function V.step(x, y, z, fromX, fromZ)
    if V.stand(x, y, z) then return y end
    if V.stand(x, y + 1, z) and room(fromX, y + 2, fromZ) then return y + 1 end
    if room(x, y, z) and room(x, y + 1, z) then
      for d = 1, 3 do
        if V.stand(x, y - d, z) then return y - d end
        if not room(x, y - d, z) then break end
      end
    end
  end
  return V
end

local function nearest(V, p)  -- the standable block at or just around a position
  local x, y, z = floor(p.x), floor(p.y + 0.25), floor(p.z)
  for _, dy in ipairs({ 0, 1, -1, -2, -3, 2 }) do
    if V.stand(x, y + dy, z) then return x, y + dy, z end
  end
  return x, y, z
end

local function push(heap, f, n)
  local i = #heap + 1
  while i > 1 do
    local p = floor(i / 2)
    if heap[p][1] <= f then break end
    heap[i], i = heap[p], p
  end
  heap[i] = { f, n }
end

local function pop(heap)
  local top, last = heap[1], table.remove(heap)
  local n = #heap
  if n > 0 then
    local i = 1
    while true do
      local c = i * 2
      if c > n then break end
      if c < n and heap[c + 1][1] < heap[c][1] then c = c + 1 end
      if last[1] <= heap[c][1] then break end
      heap[i], i = heap[c], c
    end
    heap[i] = last
  end
  return top and top[2]
end

function path.search(from, to)
  local V = path.view()
  local sx, sy, sz = nearest(V, from)
  local s = { V = V, sx = sx, sz = sz, gx = floor(to.x), gy = floor((to.y or from.y) + 0.25), gz = floor(to.z), to = to,
    open = {}, nodes = {}, count = 0 }
  local start = { x = sx, y = sy, z = sz, g = 0 }
  s.nodes[key(sx, sy, sz)] = start
  s.best, s.bestH = start, math.huge
  push(s.open, 0, start)
  return s
end

local around = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }

-- do some more work; true once finished
function path.advance(s, budget)
  local V = s.V
  while budget > 0 do
    local n = pop(s.open)
    if not n or s.count > MAX_NODES then return true end
    if not n.done then
      n.done = true
      s.count, budget = s.count + 1, budget - 1
      local dx, dz = abs(s.gx - n.x), abs(s.gz - n.z)
      local h = sqrt(dx * dx + dz * dz) + 0.6 * abs(s.gy - n.y)
      if h < s.bestH then s.best, s.bestH = n, h end
      if dx <= 1 and dz <= 1 and abs(s.gy - n.y) <= 2 then s.best, s.reached = n, true return true end
      for _, a in ipairs(around) do
        local x, z = n.x + a[1], n.z + a[2]
        if abs(x - s.sx) <= RANGE and abs(z - s.sz) <= RANGE then
          local y = V.step(x, n.y, z, n.x, n.z)
          local diagonal = a[1] ~= 0 and a[2] ~= 0
          if y and diagonal then  -- no squeezing between two corners
            local top = math.max(y, n.y)
            if not (V.room(x, top, n.z) and V.room(x, top + 1, n.z) and V.room(n.x, top, z) and V.room(n.x, top + 1, z)) then y = nil end
          end
          if y then
            local k = key(x, y, z)
            local m = s.nodes[k]
            local cost = diagonal and 1.414 or 1
            if y > n.y then cost = cost + 0.8 elseif y < n.y then cost = cost + 0.3 * (n.y - y) end
            if V.at(x, y, z) == WATER then cost = cost + 2.5 end
            local g = n.g + cost
            if not m or (not m.done and g < m.g) then
              m = { x = x, y = y, z = z, g = g, from = n }
              s.nodes[k] = m
              local ex, ez = abs(s.gx - x), abs(s.gz - z)
              push(s.open, g + 1.15 * (math.max(ex, ez) + 0.414 * math.min(ex, ez) + 0.6 * abs(s.gy - y)), m)
            end
          end
        end
      end
    end
  end
  return false
end

-- is there a straight walk from a to b?
function path.clear(V, a, b)
  local dx, dz = b.x - a.x, b.z - a.z
  local len = sqrt(dx * dx + dz * dz)
  if len < 0.01 then return true end
  for _, side in ipairs({ -0.3, 0.3 }) do
    local ox, oz = -dz / len * side, dx / len * side
    local x, z, y = floor(a.x + ox), floor(a.z + oz), a.y
    if not V.stand(x, y, z) then x, z = floor(a.x), floor(a.z) end
    local n = math.ceil(len * 3)
    for i = 1, n do
      local t = i / n
      local nx, nz = floor(a.x + dx * t + ox), floor(a.z + dz * t + oz)
      if nx ~= x or nz ~= z then
        y = V.step(nx, y, nz, x, z)
        if not y then return false end
        x, z = nx, nz
      end
    end
    if abs(y - b.y) > 1 then return false end
  end
  return true
end

-- the route as every block walked, and as just the bends
function path.finish(s)
  local blocks, n = {}, s.best
  while n do
    table.insert(blocks, 1, { x = n.x + 0.5, y = n.y, z = n.z + 0.5 })
    n = n.from
  end
  local bends, i = { blocks[1] }, 1
  while i < #blocks do
    local j = i + 1
    while j < #blocks and j - i < 14 and path.clear(s.V, blocks[i], blocks[j + 1]) do j = j + 1 end
    bends[#bends + 1] = blocks[j]
    i = j
  end
  return blocks, bends
end

return path
