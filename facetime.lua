-- FaceTime: a live view of the other player in the real world.
-- Figura can't render a second camera, so each update borrows yours for one frame:
--   frame A (end of HUD): keep a still of your own view, aim the camera at them
--   frame B (world drawn): screenshot them, put the camera back, show the still full-screen to hide the jump
local P = require("core")
local UI, S, cfg = P.UI, P.S, P.cfg

-- A life-size copy of you (your skin and armour), shown only during the frame that takes your selfie.
-- Figura draws world parts in first person, but Minecraft never draws your real body there.
local me = models.phone.World
local body = me.Person
me:setVisible(false)
body:setPrimaryTexture("SKIN")
-- No side shading, so your face doesn't dim when you look east or west: point every normal
-- on the copy straight up, which Minecraft always lights at full strength.
local function flatten(part)
  for _, list in pairs(part:getAllVertices()) do
    for _, vertex in pairs(list) do vertex:setNormal(0, 1, 0) end
  end
  for _, child in pairs(part:getChildren()) do flatten(child) end
end
flatten(me)
local SELFIE_MIN_LIGHT = 10  -- 0-15: the selfie never gets darker than this (15 = always full bright)
local gear, gearNbt

local hud = models:newPart("PebbleCover", "Hud")
local cover = hud:newSprite("cover")
cover:setRenderType("EMISSIVE_SOLID")  -- drawn with its exact colours, no GUI shading or see-through
cover:setVisible(false)

local ft = { phase = "idle", last = 0 }
P.ft = ft
-- milliseconds between frames of THEIR video: about 30, 22 and 10 fps
P.rates = { { "Smooth", 33 }, { "Normal", 45 }, { "Light", 100 } }
local SELFIE_EVERY = 8  -- one capture in this many is your selfie, the rest are them

local function restore()
  me:setVisible(false)
  renderer:setCameraPivot()
  renderer:setCameraRot()
end

local function target()
  if not P.showing("facetime") or not S.call or S.call.state ~= "connected" or not S.out then return nil end
  return world.getPlayers()[P.watching()]
end

-- how big a player is compared with normal (Pehkui resizes their hitbox, which Figura can read)
local POSE_HEIGHT = { STANDING = 1.8, CROUCHING = 1.5, SWIMMING = 0.6, FALL_FLYING = 0.6, SPIN_ATTACK = 0.6, SLEEPING = 0.2 }
local function scaleOf(p)
  local ok, s = pcall(function() return p:getBoundingBox().y / (POSE_HEIGHT[p:getPose()] or 1.8) end)
  return (ok and s and s > 0) and math.max(0.05, math.min(s, 20)) or 1
end

-- where to stand so they fill the screen, pulled in if a wall is in the way
local function viewpoint(t)
  local eye = t:getPos() + vectors.vec3(0, t:getEyeHeight(), 0)
  local yaw = t:getRot().y
  local r = math.rad(yaw)
  local forward = vectors.vec3(-math.sin(r), 0, math.cos(r))
  local s = scaleOf(t)
  local dist = 1.6 * s / math.tan(math.rad(client.getFOV()) / 2)
  local look = eye - vectors.vec3(0, 0.35 * s, 0)
  local want = look + forward * dist
  local block, hit = raycast:block(look, want, "VISUAL", "NONE")
  if block and hit and not block:isAir() then
    dist = math.max(0.7 * s, (hit - look):length() - 0.2 * s)
    want = look + forward * dist
  end
  return want, vectors.vec3(3, yaw + 180, 0)
end

local function armourNbt(pitch, turn)
  local worn = {}
  for slot = 3, 6 do  -- feet, legs, chest, head
    local entry = "{}"
    local item = player:getItem(slot)
    if item then
      local stack = item:toStackString()
      local id, tag = stack:match("^([%w_%.%-]+:[%w_%./%-]+)(.*)$")
      if id and id ~= "minecraft:air" then entry = '{id:"' .. id .. '",Count:1b' .. (tag ~= "" and (",tag:" .. tag) or "") .. "}" end
    end
    worn[#worn + 1] = entry
  end
  return ('{id:"minecraft:armor_stand",Invisible:1b,NoBasePlate:1b,Pose:{Head:[%.1ff,%.1ff,0f],LeftArm:[0f,0f,0f],RightArm:[0f,0f,0f],' ..
    'LeftLeg:[0f,0f,0f],RightLeg:[0f,0f,0f]},ArmorItems:[%s]}'):format(pitch, turn, table.concat(worn, ","))
end

-- Figura lights a world model from its origin (your feet), which is pitch black on slabs,
-- paths, farmland and so on. Light it from around your head instead.
local function lightSelfie(pos)
  local block, sky = SELFIE_MIN_LIGHT, 0
  local eye = player:getEyeHeight()
  for _, y in ipairs({ eye, eye + 0.6 * scaleOf(player), eye * 0.6 }) do
    local at = pos + vectors.vec3(0, y, 0)
    block = math.max(block, world.getBlockLightLevel(at))
    sky = math.max(sky, world.getSkyLightLevel(at))
  end
  me:setLight(block, sky)
end

-- stand the copy exactly where you are and aim at your face from arm's length
local function selfieView()
  local pos, rot = player:getPos(), player:getRot()
  local yaw, bodyYaw = rot.y, player:getBodyYaw()
  local turn = (yaw - bodyYaw + 180) % 360 - 180
  me:setPos(pos * 16)
  me:setRot(0, 180 - bodyYaw, 0)
  local s = scaleOf(player)
  me:setScale(s, s, s)  -- the copy of you is your Pehkui size too
  body:setPos(0, player:getPose() == "CROUCHING" and -3 or 0, 0)
  body.PHead:setRot(-rot.x * 0.6, -turn, 0)
  pcall(function() body.RArm:setScale(player:getModelType() == "SLIM" and 0.75 or 1, 1, 1) end)
  pcall(function() body.LArm:setScale(player:getModelType() == "SLIM" and 0.75 or 1, 1, 1) end)
  pcall(function()
    local nbt = armourNbt(rot.x * 0.6, turn)
    if not gear then gear = me:newEntity("armour"); gear:setRot(0, 180, 0) end
    if nbt ~= gearNbt then gearNbt = nbt; gear:setNbt(nbt) end
  end)
  lightSelfie(pos)
  me:setVisible(true)

  local r = math.rad(yaw)
  local forward = vectors.vec3(-math.sin(r), 0, math.cos(r))
  local face = pos + vectors.vec3(0, player:getEyeHeight(), 0)
  local dist = 1.25 * s
  local block, hit = raycast:block(face, face + forward * dist, "VISUAL", "NONE")
  if block and hit and not block:isAir() then dist = math.max(0.55 * s, (hit - face):length() - 0.1 * s) end
  return face + forward * dist, vectors.vec3(2, yaw + 180, 0)
end

local function allowed()
  return renderer:isFirstPerson() and client.isHudEnabled() and not host:getScreen() and not action_wheel:isEnabled()
end

-- runs late in every frame, after the world and hand but before the hotbar
function hud.preRender()
  if ft.phase == "cover" then ft.phase = "hide" return end     -- still shown for this one frame
  if ft.phase == "hide" then cover:setVisible(false); ft.phase = "idle" end
  if ft.phase ~= "idle" then return end
  local t = target()
  if not t or not allowed() then return end
  local now = client.getSystemTime()
  if now < (ft.next or 0) then return end
  -- shortened so their video still hits the target after selfie captures take their turns
  local step = (P.rates[cfg.ftRate] or P.rates[2])[2] * (SELFIE_EVERY - 1) / SELFIE_EVERY
  -- scheduled from the last due time, not from now, so frame timing doesn't round the rate down
  ft.next = math.max((ft.next or 0) + step, now - step)
  ft.last = now
  ft.own = host:screenshot("pb_cover")
  -- mostly them, now and then your selfie
  ft.shot = (ft.shot or 0) + 1
  ft.selfTurn = ft.shot % SELFIE_EVERY == 2
  local pos, rot
  if ft.selfTurn then pos, rot = selfieView() else pos, rot = viewpoint(t) end
  renderer:setCameraPivot(pos)
  renderer:setCameraRot(rot)
  ft.phase = "aim"
end

function ft.postWorld()  -- POST_WORLD_RENDER: their view is drawn, your hand and HUD are not
  if ft.phase ~= "aim" then return end
  local ok, err = pcall(function()
    if ft.selfTurn then
      ft.self = host:screenshot("pb_self")
    else
      ft.feed = host:screenshot("pb_feed")
      ft.name = P.watching()
    end
    local size, gui = ft.own:getDimensions(), client.getGuiScale()
    cover:setTexture(ft.own, size.x, size.y)
    cover:setRegion(size.x, size.y)
    -- exactly one screen pixel per screenshot pixel. (client.getScaledWindowSize() is rounded up,
    -- which stretched the still by a pixel or two and made the view bounce)
    cover:setSize(size.x, size.y)
    cover:setScale(1 / gui, 1 / gui, 1)
    cover:setPos(0, 0, 500)  -- behind the hotbar and the rest of the HUD (bigger = further back)
    cover:setLight(15, 15)
    cover:setVisible(true)
  end)
  restore()
  ft.phase = ok and "cover" or "idle"
  if not ok then host:warnToLog("Pebble FaceTime: " .. tostring(err)) end
  P.redraw()
end

function ft.tick()
  -- never leave the camera or the cover stuck if frames stop arriving
  if ft.phase ~= "idle" and client.getSystemTime() - ft.last > 500 then
    restore()
    cover:setVisible(false)
    ft.phase = "idle"
  end
  local t = target()
  local near = t ~= nil
  if near ~= ft.near then ft.near = near; P.redraw() end
  if not P.showing("facetime") then ft.feed, ft.own, ft.self, ft.name, ft.shot = nil, nil, nil, nil, nil end
end

function ft.render() end

local function crop(tex, aspect, cx, part)  -- centre a w:h = aspect window at cx (0..1 across the screen)
  local size = tex:getDimensions()
  local h = size.y * part
  local w = math.min(size.x, h * aspect)
  return math.max(0, math.min(size.x * cx - w / 2, size.x - w)), (size.y - h) / 2, w, h
end

local function duration()
  local c = S.call
  if not c or c.state ~= "connected" then return P.callStatus() end
  local s = math.floor(c.t / 20)
  return ("%02d:%02d"):format(math.floor(s / 60), s % 60)
end

P.pages.facetime = {
  enter = function() ft.feed, ft.own, ft.self, ft.name, ft.shot, ft.last, ft.next = nil, nil, nil, nil, nil, 0, 0 end,
  leave = function() ft.feed, ft.own, ft.self = nil, nil, nil end,
  draw = function()
    local c = S.call
    UI.image(0, textures["phone.wall4"], 0, 0, 240, 512, 0, 0, 120, 256)
    if c then
      local who = P.watching()
      local live = ft.feed and ft.name == who and ft.near
      if live then
        local u, v, w, h = crop(ft.feed, 120 / 256, 0.5, 1)
        UI.image(1, ft.feed, u, v, w, h, 0, 0, 120, 256)
        if ft.self then
          u, v, w, h = crop(ft.self, 30 / 46, 0.5, 0.68)
          UI.rect(3, 83, 44, 32, 48, UI.col("#000000"), 1, 3)
          UI.image(4, ft.self, u, v, w, h, 84, 45, 30, 46)
        end
      else
        P.avatar(3, who, 40, 80, 40)
        UI.text(5, ft.near and "Connecting video..." or "Out of range", 60, 130, 0.85, "#ffffff", "CENTER")
        if not ft.near then UI.text(5, "They must be near you", 60, 143, 0.65, "#bbbbbb", "CENTER") end
      end
      UI.rect(6, 0, 16, 120, 26, UI.col("#000000"), 0.35, 0)
      UI.text(7, UI.fit(who, 76), 60, 19, 1, "#ffffff", "CENTER")
      UI.text(7, duration(), 60, 31, 0.65, "#dddddd", "CENTER")
      if c.state == "manual" then P.button(8, "ftinv", 24, 190, 72, 14, "Send invite", P.invite) end
      UI.rect(7, 8, 209, 104, 30, UI.col("#000000"), 0.4, 15)
      P.round(8, "ftaudio", 28, 224, 20, "#3a3d4a", "call", function() c.video = false; P.go("call", true) end)
      P.round(8, "fthang", 60, 224, 24, "#e5484d", "hangup", P.hangup)
      P.round(8, "ftmsg", 92, 224, 20, "#3a3d4a", "send", function() P.openChat(who) end)
      if c.state == "connected" then
        P.round(8, "ftadd", 108, 29, 14, "#3a3d4a", "plus", function() P.go("addcall") end)
      end
      -- group call: tap a face to watch them
      local people = { c.name }
      for _, g in ipairs(c.guests or {}) do if g.state ~= "ringing" then people[#people + 1] = g.name end end
      if #people > 1 then
        local n = math.min(#people, 5)
        for i = 1, n do
          local name, x = people[i], 60 - n * 10 + (i - 1) * 20
          if name == who then UI.rect(2, x + 1, 186, 18, 18, UI.col("#ffffff"), 0.9, 4) end
          P.avatar(3, name, x + 2, 187, 16)
          UI.hit(x + 1, 186, 18, 18, function() c.watch = name; P.redraw() end, "watch" .. name)
        end
      end
    end
    UI.icon(9, "back", 3, 23, 12, 12)
    UI.hit(0, 18, 20, 22, P.back, "back")
    P.statusBar("#ffffff")
  end,
}
