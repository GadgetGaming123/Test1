-- Pebble: a clientside phone held in your left hand
models.phone:setVisible(false)

-- Speaker: the song is sent to the others as a ping, so it needs no cheats or operator.
-- Pings must exist on every client, so this sits above the host check
local heard  -- the song playing on someone else's client
local heardPaused = false
function pings.pebbleMusic(action, id)
  if host:isHost() or not player:isLoaded() then return end  -- your own copy is already playing
  heardPaused = action == "pause"
  if action == "pause" then
    if heard then pcall(function() heard:pause() end) end
  elseif action == "resume" and heard then
    pcall(function() heard:play() end)
  else
    if heard then pcall(function() heard:stop() end); heard = nil end
    if action == "stop" then return end
    local ok = pcall(function()  -- a modded song they don't have just stays silent
      heard = sounds[id]
      heard:setPos(player:getPos()):setVolume(1):setAttenuation(3)
      heard:play()
    end)
    if not ok then heard = nil end
  end
end
if not host:isHost() then
  function events.TICK()
    if heard and heardPaused then pcall(function() heard:pause() end) end
    if heard and player:isLoaded() then heard:setPos(player:getPos()) end  -- the music walks with you
  end
end

if not host:isHost() then return end

local P = require("core")
require("apps"); require("messages"); require("camera"); require("facetime"); require("heads"); require("tools"); require("maps"); require("music"); require("paint")
local UI, S, cfg, Store = P.UI, P.S, P.cfg, P.Store
local phone = models.phone.LeftArm.Phone
local Duo = require("duo")
local Hands = require("hands")

models.phone:setVisible(true)
phone:setVisible(false)
Store.load()
UI.font = (P.fonts[cfg.font] or P.fonts[1])[2]

function P.applyBody()
  local c = UI.col((P.bodies[cfg.body] or P.bodies[1])[2])
  phone.Frame:setColor(c)
  phone.Back:setColor(c)
end
P.applyBody()

-- Where the vanilla left arm puts things in first person: view = Q * bb / 16 + T
local Q = { { 0.332803, 0.368664, -0.867945 }, { -0.682725, -0.540706, -0.49145 }, { -0.650483, 0.756124, 0.071747 } }
local T = { -0.906867, -0.288446, -1.906241 }
local UNIT = 0.00219          -- blocks per phone unit
local TAN = math.tan(math.rad(35))  -- hands always render at 70 fov

-- x, y, z in view space, then size, yaw, pitch
-- (idle and away sit further back; holding Alt brings the phone up close again)
local poses = {
  away = { -0.59, -1.12, -0.73, 0.75, 35, -25 },
  idle = { -0.472, -0.254, -0.73, 0.75, 16, -6 },
  use = { -0.258, -0.062, -0.62, 1.0, 0, 0 },
  camera = { -0.205, -0.028, -0.62, 1.0, 0, 0 },
}
local cur = { -0.59, -1.12, -0.73, 0.75, 35, -25, 0 }  -- the last one is the roll (landscape)

-- how the screen is being used
local fold, foldMoved = 0, false       -- Duo: 0 closed .. 1 open
local DEPTH = 5.1                       -- the screen's front face is this far in front of the middle of the phone
local function isDuo() return cfg.model == "duo" end
local function wideApp() return S.out and (S.page == "camera" or S.page == "ar") end
local function twoScreens() return isDuo() and S.unfolded and S.multi and not wideApp() and fold > 0.97 end
local function viewMode()
  if isDuo() then return fold > 0.97 and "duo" or "portrait" end
  return wideApp() and "land" or "portrait"
end
local function canvas()
  local m = viewMode()
  if m == "land" then return 256, 120, m end
  if m == "duo" then
    if wideApp() then return 256, 240, m end  -- the camera and AR turn the open phone on its side
    return 240, 256, m
  end
  return 120, 256, m
end

-- big, centred and close to your face, as large as fits the window
local function fullscreen(w, h, fitW, fitH)
  local win = client.getWindowSize()
  local d = 0.5
  local size = math.min(fitW * 2 * TAN * d * (win.x / win.y) / (w * UNIT), fitH * 2 * TAN * d / (h * UNIT))
  return { 0, 0, -(d + DEPTH * size * UNIT), size, 0, 0 }
end

local function target()
  local p = poses.away
  if S.out then
    if wideApp() then
      -- on its side, with room left at the edges for your hands. The Duo sits a little closer
      if isDuo() then p = fullscreen(268, 254, 0.8, 0.92) else p = fullscreen(268, 136, 0.8, 0.8) end
      return { p[1], p[2], p[3], p[4], p[5], p[6], 90 }
    end
    p = S.using and poses.use or poses.idle
    if isDuo() and S.unfolded then p = S.using and { 0, -0.01, -0.68, 0.95, 0, 0 } or { -0.34, -0.22, -0.78, 0.66, 14, -5 } end
    p = { p[1] + cfg.nudgeX * 0.012, p[2] + cfg.nudgeY * 0.012, p[3], p[4] * cfg.size, p[5], p[6] }
  end
  return { p[1], p[2], p[3], p[4], p[5], p[6], 0 }
end

-- View bobbing: in first person, Figura passes the RENDER event the exact bobbing transform the game is
-- about to apply to your hands, so it can be undone for the left one
local function bobbing(matrix)
  if not matrix then return nil end
  local o = matrix:apply(0, 0, 0)
  local c = { matrix:apply(1, 0, 0) - o, matrix:apply(0, 1, 0) - o, matrix:apply(0, 0, 1) - o }
  -- bobbing is tiny. Anything bigger (the jolt when you get hurt) is left alone
  if c[1].x < 0.999 or c[2].y < 0.999 or c[3].z < 0.999 or o:length() > 0.4 then return nil end
  return { o = o, c = c }
end

-- shifts the vanilla arm and sleeve; the phone is attached to the arm, so it moves with them
local function moveArm(v)
  vanilla_model.LEFT_ARM:setPos(v)
  vanilla_model.LEFT_SLEEVE:setPos(v)
end

local function placeFirstPerson(bob)
  local x, y, z, size, yaw, pitch, roll = table.unpack(cur)
  local cy, sy = math.cos(math.rad(180 + yaw)), math.sin(math.rad(180 + yaw))
  local cp, sp = math.cos(math.rad(pitch)), math.sin(math.rad(pitch))
  local D = { { cy, sy * sp, sy * cp }, { 0, cp, -sp }, { -sy, cy * sp, cy * cp } }  -- Ry * Rx
  local cr, sr = math.cos(math.rad(roll)), math.sin(math.rad(roll))
  for j = 1, 3 do D[1][j], D[2][j] = cr * D[1][j] - sr * D[2][j], sr * D[1][j] + cr * D[2][j] end
  if bob then
    local c = bob.c
    local function undo(a, b, d) -- the reverse of the bobbing rotation
      return c[1].x * a + c[1].y * b + c[1].z * d, c[2].x * a + c[2].y * b + c[2].z * d, c[3].x * a + c[3].y * b + c[3].z * d
    end
    -- where the phone has to be so that bobbing carries it back to where we want it
    local px, py, pz = undo(x - bob.o.x, y - bob.o.y, z - bob.o.z)
    local dx, dy, dz = px - x, py - y, pz - z
    moveArm(vectors.vec3(
      16 * (Q[1][1] * dx + Q[2][1] * dy + Q[3][1] * dz),
      16 * (Q[1][2] * dx + Q[2][2] * dy + Q[3][2] * dz),
      16 * (Q[1][3] * dx + Q[2][3] * dy + Q[3][3] * dz)))
    for j = 1, 3 do D[1][j], D[2][j], D[3][j] = undo(D[1][j], D[2][j], D[3][j]) end
  else
    moveArm(nil)
  end
  local R = {}
  for i = 1, 3 do
    R[i] = {}
    for j = 1, 3 do R[i][j] = Q[1][i] * D[1][j] + Q[2][i] * D[2][j] + Q[3][i] * D[3][j] end
  end
  local ry = math.asin(math.max(-1, math.min(1, -R[3][1])))
  local rx = math.atan2(R[3][2], R[3][3])
  local rz = math.atan2(R[2][1], R[1][1])
  local d = { x - T[1], y - T[2], z - T[3] }
  phone:setPos(
    16 * (Q[1][1] * d[1] + Q[2][1] * d[2] + Q[3][1] * d[3]),
    16 * (Q[1][2] * d[1] + Q[2][2] * d[2] + Q[3][2] * d[3]),
    16 * (Q[1][3] * d[1] + Q[2][3] * d[2] + Q[3][3] * d[3]))
  phone:setRot(math.deg(rx), math.deg(ry), math.deg(rz))
  phone:setScale(size * UNIT * 16)
end

-- where the screen is on your window: its centre in pixels, and pixels per screen unit
local function screenMap()
  local win = client.getWindowSize()
  local x, y, z, size = table.unpack(cur)
  local w, h = canvas()
  local f = (win.y / 2) / TAN
  local depth = -z - DEPTH * size * UNIT
  return { w = w, h = h, sx = win.x / 2 + x * f / -z, sy = win.y / 2 - y * f / -z, ppu = size * UNIT * f / depth }
end

-- cursor position in screen units. The content is always upright, whichever way the phone is turned
local function cursor()
  local m, s = client.getMousePos(), screenMap()
  return s.w / 2 + (m.x - s.sx) / s.ppu, s.h / 2 + (m.y - s.sy) / s.ppu
end

local function setUsing(on)
  if on and not S.out then return end
  S.using = on
  if not on then S.focus = false; S.other.focus = false; UI.hover = nil; S.swipe = nil; P.editDone() end
  host:setUnlockCursor(on)
  P.redraw()
end

local function setOut(on)
  S.out, S.drawer = on, false
  if on then
    phone:setVisible(true)
    P.showUnread()
    if S.incoming then P.go("incoming") elseif cfg.lock and not S.call then S.stack = {}; P.go("lock", true) end
    if S.page == "lock" and not cfg.lock then P.home() end
  else
    setUsing(false)
    if S.page == "camera" or S.page == "ar" then P.back() end
  end
  renderer:setRenderLeftArm(on or nil)
  vanilla_model.LEFT_ITEM:setVisible(not on)
  P.redraw()
end

-- action wheel and keys
local wheel = action_wheel:newPage("pebble")
if not action_wheel:getCurrentPage() then action_wheel:setPage(wheel) end
local pull = wheel:newAction():title("Phone: take out"):item("minecraft:recovery_compass")
pull:setOnLeftClick(function() setOut(not S.out); pull:title(S.out and "Phone: put away" or "Phone: take out") end)
wheel:newAction():title("Use phone (cursor)"):item("minecraft:spyglass"):setOnLeftClick(function()
  if not S.out then setOut(true); pull:title("Phone: put away") end
  setUsing(true)
end)

keybinds:newKeybind("Pebble: use phone", "key.keyboard.up").press = function()
  if S.out then setUsing(not S.using); return true end
end
local hold = keybinds:newKeybind("Pebble: hold for cursor", "key.keyboard.left.alt")
hold.press = function()
  if not S.out then setOut(true); pull:title("Phone: put away") end
  if not S.using then S.held = true; setUsing(true) end
  return true
end
hold.release = function()
  -- in a text box the cursor stays on, because Windows sends no letters while Alt is down (Esc leaves)
  if S.held and not S.focus then setUsing(false) end
  S.held = false
end
keybinds:newKeybind("Pebble: camera shutter", "key.keyboard.down").press = function()
  if S.out and S.page == "camera" then P.shutter(); return true end
end

-- testing: skip the wait for them to pick up
local instant = wheel:newAction():title("Test: wait for pickup"):item("minecraft:bell")
instant:setOnToggle(function(on)
  P.instantAnswer = on
  instant:title(on and "Test: skipping pickup" or "Test: wait for pickup")
  if on then P.answered() end
end)

-- input -----------------------------------------------------------------
function events.KEY_PRESS(key, action, mods)
  if not S.out or host:getScreen() then return end
  if key == 256 and (S.page == "camera" or S.page == "ar") and not action_wheel:isEnabled() then
    if action == 1 then setUsing(false); P.back() end
    return true
  end
  if not S.using then return end
  if action == 0 then return end
  if key == 265 then if action == 1 then setUsing(false) end return true end
  if key == 256 then  -- escape
    if action == 1 then
      if S.focus and S.page == "chat" then S.focus = false; P.redraw() else setUsing(false) end
    end
    return true
  end
  if S.focus then
    if key == 86 and mods % 4 >= 2 then           -- ctrl+v
      for _, ch in ipairs(UI.chars((host:getClipboard() or ""):gsub("[%c]", " "))) do P.type(ch) end
    elseif key == 259 then P.backspace()
    elseif (key == 257 or key == 335) and action == 1 then P.enter()
    end
    return key < 290 or key > 301   -- swallow everything except F-keys
  end
end

function events.CHAR_TYPED(char)
  if S.out and S.using and S.focus and not host:getScreen() then P.type(char) end
end

-- which window of the open Duo is at x (the fields in S always belong to the one you touched last)
local function sideAt(x) return x < 120 and 1 or 2 end

-- start of a swipe: in from the right edge (Duo), or in from the left on a home screen
local function gesture(x, y, h)
  if S.page == "lock" or wideApp() or (h and h.id == "canvas") then return end
  local W = canvas()
  local paneX = (twoScreens() and not (S.page == "home" and S.other.page == "home") and S.side == 2) and 120 or 0
  local kind
  local _, H = canvas()
  if isDuo() and S.unfolded and not S.edit and y > H - 28 and (x < 28 or x > W - 28) then
    return { x = x, y = y, kind = "multi", corner = x < 28 and 1 or 2, tap = h and not h.down and h.fn or nil }
  end
  if isDuo() and not S.edit and x >= W - 12 then kind = "fold"
  elseif S.drawer then kind = "close"
  elseif S.page == "home" and not S.edit and x - paneX < 34 then kind = "drawer" end
  if not kind then return end
  return { x = x, y = y, kind = kind, tap = h and not h.down and h.fn or nil }
end

function events.MOUSE_PRESS(button, action)
  if not (S.out and S.using) or host:getScreen() or action_wheel:isEnabled() then return end
  if action ~= 1 then
    if action == 0 and button == 0 then P.release(); P.redraw() end
    return true
  end
  if button ~= 0 and button ~= 1 then return end
  local x, y = cursor()
  S.cx, S.cy = x, y
  if twoScreens() and S.page ~= "lock" and sideAt(x) ~= S.side then P.swapPane() end
  if button == 0 then
    local h = UI.at(x, y)
    local tx = x - (S.toastX or 0)
    if S.toast and y < 46 and tx > 0 and tx < 120 and y > 14 and S.toast.fn then
      local fn = S.toast.fn; S.toast = nil; fn()
    else
      S.swipe = gesture(x, y, h)
      if h and h.down then h.down()                  -- apps wait for the button to come back up
      elseif h and not (S.swipe and S.swipe.tap) then h.fn() end
    end
    P.redraw()
  else
    if S.drawer then S.drawer = false; P.redraw()
    elseif S.edit then P.editDone() elseif S.page == "paint" and P.paintUndo then P.paintUndo() else P.back() end
  end
  return true
end

function events.MOUSE_SCROLL(dir)
  if not S.out or host:getScreen() or action_wheel:isEnabled() then return end
  local page = P.pages[S.page]
  if S.page == "camera" then P.zoomStep(dir) return true end
  if S.page == "ar" then return true end
  if not S.using then return end
  local name = S.page
  if twoScreens() and S.cx and sideAt(S.cx) ~= S.side then name = S.other.page; page = P.pages[name] end
  local d = dir > 0 and -22 or 22
  if name == "chat" then d = -d end
  P.scrollBy(page, d)
  return true
end

function events.CHAT_RECEIVE_MESSAGE(message, raw)
  return P.onChat(message, raw)  -- false hides the message from chat
end

-- loop ------------------------------------------------------------------
local lastMinute, saveIn = -1, 0
function events.TICK()
  S.t = S.t + 1
  local c = S.call
  if c then
    c.t = c.t + 1
    if c.inviteIn then
      c.inviteIn = c.inviteIn - 1
      if c.inviteIn <= 0 then c.inviteIn = nil; if c.state == "calling" then P.invite() end end
    end
    if c.state == "manual" then  -- send the invite once the voice chat menu has been used and closed
      local scr = host:getScreen()
      if scr and scr:lower():find("voicechat", 1, true) then c.inMenu = true
      elseif not scr and c.inMenu then c.inMenu = false; P.invite() end
    end
    if S.t % 20 == 0 then P.redraw() end  -- call timer, on the call screens and the green button
  end
  if S.toastT > 0 then S.toastT = S.toastT - 1; if S.toastT == 0 then S.toast = nil; P.redraw() end end
  if S.pressedT and S.pressedT > 0 then S.pressedT = S.pressedT - 1; if S.pressedT == 0 then P.redraw() end end
  if P.cam.flash > 0 then P.cam.flash = P.cam.flash - 1; P.redraw() end
  local m = client.getDate().minute
  if m ~= lastMinute then lastMinute = m; P.redraw() end
  if (S.page == "chat" or S.page == "note") and S.focus and S.t % 10 == 0 then P.redraw() end
  if (P.showing("call") or P.showing("incoming") or P.showing("ringing")) and S.t % 2 == 0 then P.redraw() end
  if (P.showing("phone") or P.showing("addcontact")) and S.t % 40 == 0 then P.redraw() end
  if P.showing("facetime") and c and c.state == "calling" then P.redraw() end
  -- photo wallpaper is loaded late so a big image can't break startup
  if S.t == 20 then P.loadPhotoWall() end
  if Store.dirty then saveIn = saveIn + 1; if saveIn >= 40 then Store.saveHistory(); saveIn = 0 end end
  P.lib.tick()
  P.callTick()
  P.timerTick()
  P.notesTick()
  P.mapsTick()
  P.homeTick()
  P.musicTick()
  P.heads.tick()
  P.ft.tick()
  if S.using and host:getScreen() then setUsing(false) end
end

local last = client.getSystemTime()
local lastDraw = 0
-- one window: the page in S, drawn from x across w
local layouts = { phone = "zone", addcall = "zone", settings = "zone", messages = "zone", addcontact = "zone",
  notes = "zone", note = "zone", music = "zone", timer = "grid", calc = "grid",
  home = false, lock = false, chat = false, camera = false, ar = false }
local function drawPage(x, w, wide)
  UI.pane(x, w)
  UI.mode = layouts[S.page]
  if UI.mode == nil then UI.mode = "center" end
  if UI.mode == "center" and w > 120 and S.page == "paint" then UI.rect(0, 0, 0, 120, 256, UI.col("#c3c3c3"), 1, 0) end
  local e = 1 - (1 - S.anim) ^ 3
  UI.ox, UI.oy, UI.alpha = wide and 0 or (1 - e) * 14, (1 - e) * 10, 0.25 + 0.75 * e
  ;(P.pages[S.page] or P.pages.home).draw()
  UI.ox, UI.oy, UI.alpha, UI.mask, UI.mode = 0, 0, 1, 0, nil
end

local function draw()
  local w, h, mode = canvas()
  UI.begin(w, h)
  local wide = wideApp() and (mode == "land" or mode == "duo")
  local toastX = 0
  if wide then
    drawPage(0, w, true)
    toastX = math.floor(w / 2 - 60)
  elseif mode == "duo" and (S.page == "lock" or not S.multi) then
    drawPage(0, w)  -- full screen
    toastX = 60
  elseif mode == "duo" then
    -- two windows side by side, each with its own app
    local hover, mine = UI.hover, S.side
    for side = 1, 2 do
      local swapped = side ~= S.side
      if swapped then P.swapPane() end
      UI.hover = (S.cx and (S.cx < 120 and 1 or 2) == side) and hover or nil
      drawPage((side - 1) * 120, 120)
      if swapped then P.swapPane() end
    end
    UI.hover = hover
    UI.pane(0, w)
    UI.rect(9, 119.5, 0, 1, h, UI.col("#000000"), 0.8, 0)
    toastX = (mine - 1) * 120
  else
    drawPage(0, 120)
  end
  UI.pane(toastX, 120)
  S.toastX = UI.px
  if S.toast then
    local y = 17 - math.max(0, S.toastT - 94) * 4
    if y >= 0 then
      UI.rect(10, 6, y, 108, 26, UI.col("#202330"), 0.97, 9)
      UI.text(11, UI.fit(S.toast.title, 98, 0.8, true), 12, y + 4, 0.8, "#ffffff", "LEFT", 1, true)
      UI.text(11, UI.fit(S.toast.body, 98, 0.7), 12, y + 15, 0.7, "#c3c7d6")
    end
  end
  UI.pane(0, w)
  -- the little grip on the right edge of a Duo: drag it inwards to open or fold
  if isDuo() and not wide and S.page ~= "lock" then
    UI.rect(11, w - 3.5, h / 2 - 20, 2, 40, UI.col("#ffffff"), 0.6, 1)
  end
  if S.using and S.hl and S.page ~= "paint" then  -- the outline that glides to whatever you point at
    local x, y, bw, bh, a = S.hl[1], S.hl[2], S.hl[3], S.hl[4], S.hl[5]
    local c = UI.col(P.accent())
    UI.rect(11, x + 3, y - 1, bw - 6, 1, c, a, 0.5); UI.rect(11, x + 3, y + bh, bw - 6, 1, c, a, 0.5)
    UI.rect(11, x - 1, y + 3, 1, bh - 6, c, a, 0.5); UI.rect(11, x + bw, y + 3, 1, bh - 6, c, a, 0.5)
  end
  if S.using and S.cx and S.cx >= 0 and S.cx <= w and S.cy >= 0 and S.cy <= h then
    UI.rect(11, S.cx - 3, S.cy - 3, 6, 6, UI.col("#ffffff"), 0.45, 3)
  end
  UI.finish()
end

-- ease the hover outline towards the thing under the cursor
local function glide(dt)
  local h = S.using and S.cx and UI.at(S.cx, S.cy)
  local goal = h and not h.bare and h.id ~= "homebar" and h.id ~= "notebody" and h.id ~= "display" and { h[1], h[2], h[3] - h[1], h[4] - h[2], 0.9 }
  if not goal then
    if S.hl then S.hl[5] = S.hl[5] - dt * 6; S.dirty = true; if S.hl[5] <= 0 then S.hl = nil end end
    return
  end
  if not S.hl then S.hl = { goal[1], goal[2], goal[3], goal[4], 0 } end
  local k, moving = 1 - math.exp(-dt * 20), false
  for i = 1, 5 do
    local d = goal[i] - S.hl[i]
    if math.abs(d) > (i == 5 and 0.02 or 0.3) then S.hl[i] = S.hl[i] + d * k; moving = true else S.hl[i] = goal[i] end
  end
  if moving then S.dirty = true end
end

-- the body follows the mode: rolled, unfolded, or see-through for the camera and AR
local lastLook
local function setBig(on)
  if on == S.big then return end
  S.big = on
  local off
  if on then off = false end
  renderer:setRenderHUD(off)
  renderer:setRenderCrosshair(off)
  renderer:setRenderRightArm(off)
end

local noItem = models.phone:newPart("PbNoItem", "Item")  -- an empty stand-in for a held item
function events.ITEM_RENDER(item, mode)
  if S.big and mode:find("FIRST_PERSON", 1, true) then return noItem end
end

local function restoreArm()
  fold = 0
  vanilla_model.LEFT_ARM:setVisible(nil)
  vanilla_model.LEFT_SLEEVE:setVisible(nil)
end

local function dress(dt)
  local goal = (isDuo() and S.out and (S.unfolded or wideApp())) and 1 or 0
  if fold ~= goal then
    fold = fold + (goal - fold) * (1 - math.exp(-dt * 16))
    if math.abs(goal - fold) < 0.02 then fold = goal end
    S.dirty = true
  end
  local mode, wide = viewMode(), wideApp()
  local duo = isDuo()
  local see = wide and (mode == "land" or mode == "duo")
  phone.Frame:setVisible(not duo)
  phone.Back:setVisible(not duo and not see)
  if duo then Duo.update(fold, see, (P.bodies[cfg.body] or P.bodies[1])[2]) else Duo.hide() end
  -- in first person the content turns with the phone's roll, so it stays upright all the way through
  local roll = see and 90 or 0
  if renderer:isFirstPerson() then roll = math.floor(cur[7] * 2 + 0.5) / 2 end
  local dx = (duo and mode == "portrait") and Duo.hinge(fold) - 60 or 0
  UI.place(roll, dx)
  -- your hands on the camera and AR screens
  Hands.update(see and renderer:isFirstPerson(), 134, duo and 127 or 68, roll, dx)
  local look = mode .. tostring(see)
  if look ~= lastLook then lastLook = look; S.dirty = true; S.hl = nil end
  -- the arm and the game's HUD would be in the way of a big screen
  local big = see and true or false
  local noArm = big or (duo and fold > 0)
  vanilla_model.LEFT_ARM:setVisible((not noArm) and nil)
  vanilla_model.LEFT_SLEEVE:setVisible((not noArm) and nil)
  setBig(big and renderer:isFirstPerson())
end

function events.RENDER(delta, context, matrix)
  local now = client.getSystemTime()
  local dt = math.min((now - last) / 1000, 0.1)
  last = now
  -- camera zoom only changes the world view, never the hand
  local cam = P.cam
  local want = (S.out and S.page == "camera") and cam.zoom or 1
  if cam.shown ~= want then
    cam.shown = cam.shown + (want - cam.shown) * (1 - math.exp(-dt * 22))
    if math.abs(cam.shown - want) < 0.01 then cam.shown = want end
    renderer:setFOV(cam.shown ~= 1 and 1 / cam.shown or nil)
  end
  local goal = target()
  local k = 1 - math.exp(-dt * 13)
  for i = 1, 7 do cur[i] = cur[i] + (goal[i] - cur[i]) * k end
  if context ~= "FIRST_PERSON" then moveArm(nil) end
  if not phone:getVisible() then
    moveArm(nil)
    setBig(false)
    restoreArm()
    P.arRender(nil)
    return
  end
  if not S.out and cur[2] < -0.9 then phone:setVisible(false) moveArm(nil) restoreArm() return end

  if context == "FIRST_PERSON" then
    vanilla_model.LEFT_ARM:setOffsetRot(0, 0, 0)
    placeFirstPerson(bobbing(matrix))
  elseif context == "RENDER" then
    vanilla_model.LEFT_ARM:setOffsetRot(S.out and 40 or 0, 0, 0)
    phone:setPos(-6, 12, -2.5):setRot(85, 180, 0):setScale(0.032)
  end

  dress(dt)
  if S.anim < 1 then S.anim = math.min(1, S.anim + dt * 5); S.dirty = true end
  if S.other.anim < 1 then S.other.anim = math.min(1, S.other.anim + dt * 5); S.dirty = true end
  local open = S.drawer and 1 or 0
  if S.drawerT ~= open then
    S.drawerT = math.max(0, math.min(1, S.drawerT + (open == 1 and dt or -dt) * 6))
    S.dirty = true
  end
  for _, name in ipairs({ S.page, S.other.page }) do
    local page = P.pages[name]
    if page.target and page.target ~= (page.scroll or 0) then
      local s = (page.scroll or 0) + (page.target - (page.scroll or 0)) * (1 - math.exp(-dt * 18))
      page.scroll = math.abs(page.target - s) < 0.3 and page.target or s
      S.dirty = true
    end
  end
  if S.using then
    local x, y = cursor()
    if not S.cx or math.abs(x - S.cx) + math.abs(y - S.cy) > 0.6 then
      S.cx, S.cy = x, y
      local h = UI.at(x, y)
      UI.hover = h and h.id
      S.dirty = true
    end
  end
  glide(dt)
  if S.toast and S.toastT > 94 then S.dirty = true end
  -- the camera and AR screens redraw at about 30 fps, so moving the mouse doesn't cost a redraw every frame
  if S.dirty and (not wideApp() or now - lastDraw >= 33) then S.dirty, lastDraw = false, now; draw() end
  -- the AR path is drawn on the screen itself, every frame, so it stays stuck to the ground
  P.arRender((context == "FIRST_PERSON" and S.big and S.page == "ar") and screenMap() or nil)
  P.ft.render(delta)
end

function events.POST_WORLD_RENDER()
  P.ft.postWorld()
  P.capture()
end
