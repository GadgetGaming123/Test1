-- Camera and AR: two arms with your own skin, holding the big screen from the left and right.
-- The vanilla arm can't be placed that precisely, so these are copies of the arms on the selfie
-- model (models.phone.World.Person), fixed to the phone.
local phone = models.phone.LeftArm.Phone
local hands = {}
local holder, parts, failed
local shown, lastRoll, lastDx, lastSize = false, nil, nil, nil

local function bounds(part, lo, hi)
  for _, list in pairs(part:getAllVertices()) do
    for _, vertex in pairs(list) do
      local p = vertex:getPos()
      lo.x, lo.y, lo.z = math.min(lo.x, p.x), math.min(lo.y, p.y), math.min(lo.z, p.z)
      hi.x, hi.y, hi.z = math.max(hi.x, p.x), math.max(hi.y, p.y), math.max(hi.z, p.z)
    end
  end
  for _, child in pairs(part:getChildren()) do bounds(child, lo, hi) end
end

-- a copy of an arm whose pivot is the end of the hand, so it can be put exactly where it grips
local function limb(source, name)
  local lo, hi = { x = 1e9, y = 1e9, z = 1e9 }, { x = -1e9, y = -1e9, z = -1e9 }
  bounds(source, lo, hi)
  assert(hi.x > lo.x and hi.y > lo.y, "arm model has no cubes")
  local part = source:copy(name)
  holder:addChild(part)
  part:setPrimaryTexture("SKIN")
  local pivot = vectors.vec3((lo.x + hi.x) / 2, lo.y, (lo.z + hi.z) / 2)
  part:setPivot(pivot)
  return { part = part, pivot = pivot, w = hi.x - lo.x, len = hi.y - lo.y, d = hi.z - lo.z }
end

local function build()
  holder = phone:newPart("PbGrips")
  local person = models.phone.World.Person
  parts = {
    { arm = limb(person.LArm, "PbHandL"), thumb = limb(person.LArm, "PbThumbL"), side = 1 },
    { arm = limb(person.RArm, "PbHandR"), thumb = limb(person.RArm, "PbThumbR"), side = -1 },
  }
end

local function place(l, x, y, z, angle, width, length)
  l.part:setPos(x - l.pivot.x, y - l.pivot.y, z - l.pivot.z)
  l.part:setRot(0, 0, angle)
  l.part:setScale(width / l.w, length / l.len, width / l.d)
end

-- halfW, halfH: half the size of the phone as you see it, in phone units. +x is screen-left
local function grip(halfW, halfH)
  for _, h in ipairs(parts) do
    local s, y = h.side, -halfH * 0.2
    -- the palm and forearm: just outside the edge and behind it, running down and off the screen
    place(h.arm, s * (halfW + 12), y + 12, 16, 180 + s * 48, 40, 220)
    -- the thumb wraps round the front, over the rim
    place(h.thumb, s * (halfW - 7), y + 8, -10, 180 + s * 68, 13, 34)
  end
end

function hands.update(on, halfW, halfH, roll, dx)
  if failed then return end
  if not on then
    if shown then holder:setVisible(false); shown = false end
    return
  end
  if not holder then
    local ok, err = pcall(build)
    if not ok then
      failed = true
      if holder then holder:setVisible(false) end
      host:warnToLog("Pebble hands: " .. tostring(err))
      return
    end
  end
  if not shown then holder:setVisible(true); shown = true end
  -- turn and slide with the screen's layers, so left stays left
  if roll ~= lastRoll or dx ~= lastDx then lastRoll, lastDx = roll, dx; holder:setRot(0, 0, roll):setPos(dx, 0, 0) end
  if halfW * 1000 + halfH ~= lastSize then lastSize = halfW * 1000 + halfH; grip(halfW, halfH) end
end

return hands
