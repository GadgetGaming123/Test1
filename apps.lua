-- Lock, home, phone, calls and settings
local P = require("core")
local UI, S, cfg, Store = P.UI, P.S, P.cfg, P.Store

local function clockText()
  local d = client.getDate()
  local h = d.hour
  if not cfg.clock24 then h = (h - 1) % 12 + 1 end
  return ("%d:%02d"):format(h, d.minute), d
end

-- across the whole screen, or split between the two windows of an unfolded Duo (clock left, battery right)
function P.statusBar(colorHex)
  local c = colorHex or P.theme().text
  local t = clockText()
  local w, mid = UI.PW, UI.PW / 2
  local split = w == 120 and UI.W == 240
  local left, right = not split or UI.px == 0, not split or UI.px > 0
  if left then UI.text(10, t, 9, 6, 0.75, c) end
  if right then
    for i = 1, 3 do UI.rect(10, w - 29 + i * 3, 11 - i * 1.7, 2, i * 1.7 + 1, UI.col(c), 1, 0.5) end
    UI.rect(10, w - 15, 6.5, 11, 6, UI.col(c), 0.45, 1.5)
    UI.rect(11, w - 14, 7.5, 7, 4, UI.col(c), 1, 1)
  end
  local call = S.call
  if call and S.page ~= "call" and S.page ~= "facetime" and S.page ~= "ringing" then
    -- still in a call: the notch turns into a green button that takes you back to it
    local hot = UI.hover == "tocall"
    UI.rect(10, mid - 21, 3, 42, 13, UI.col(hot and "#2fd97a" or "#22b866"), 1, 6.5)
    UI.icon(11, "call", mid - 17, 5.5, 8, 8, UI.col("#ffffff"))
    local secs = math.floor(call.t / 20)
    local label = call.state == "connected" and ("%d:%02d"):format(math.floor(secs / 60), secs % 60) or "Calling"
    UI.text(11, label, mid + 5, 6.5, 0.65, "#ffffff", "CENTER")
    UI.hit(mid - 24, 0, 48, 18, function() P.returnToCall() end, "tocall")
  elseif not split then
    UI.rect(11, mid - 18, 4, 36, 11, UI.col("#000000"), 1, 5.5)
  end
  UI.rect(11, mid - 15, 248, 30, 2.5, UI.col(c), 0.8, 1)
  UI.hit(mid - 30, 240, 60, 16, function() if S.page ~= "lock" then if S.edit then P.editDone() end P.home() end end, "homebar")
end

function P.wallpaper(which, layer)
  local W, L = UI.PW, layer or 0
  if cfg.photoWall ~= "" and P.photoWallTex and which ~= "lock" then
    local tex = P.photoWallTex
    local size = tex:getDimensions()
    local w, h = size.x, size.y
    local rw, rh = w, h
    if w / h > W / 256 then rw = math.floor(h * W / 256) else rh = math.floor(w * 256 / W) end
    UI.image(L, tex, (w - rw) / 2, (h - rh) / 2, rw, rh, 0, 0, W, 256)
  else
    local wall = textures["phone.wall" .. (which == "lock" and cfg.lockwall or cfg.wall)]
    local v, vh = 0, 512
    if W > 120 then v, vh = 128, 256 end  -- wide screen: the middle band, not stretched
    UI.image(L, wall, 0, v, 240, vh, 0, 0, W, 256)
  end
end

P.pages.lock = {
  draw = function()
    P.wallpaper("lock")
    local t, d = clockText()
    local days = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
    local mid = UI.PW / 2
    UI.text(3, d.day .. " " .. days[d.month], mid, 34, 0.9, "#ffffff", "CENTER")
    UI.text(3, t, mid, 46, 3.2, "#ffffff", "CENTER")
    UI.icon(3, "lock", mid - 6, 212, 12, 12)
    UI.text(3, "Click to unlock", mid, 229, 0.75, "#ffffff", "CENTER", 0.8)
    UI.hit(0, 0, UI.PW, 256, P.home, "unlock")
    P.statusBar("#ffffff")
  end,
}

local apps = {
  { "Phone", "app_phone", "phone" }, { "Messages", "app_messages", "messages" }, { "Camera", "app_camera", "camera" },
  { "Photos", "app_photos", "photos" }, { "Settings", "app_settings", "settings" },
  { "Clock", "timer", "timer" }, { "Maps", "maps", "maps" }, { "Notes", "notes", "notes" }, { "Calc", "calc", "calc" },
  { "Music", "music", "music" }, { "Paint", "paint", "paint" },
}

-- icons for the apps that aren't in the picture atlas, drawn from shapes
local drawn = {
  music = function(x, y, d, L)
    UI.rect(L, x, y, d, d, UI.col("#1db954"), 1, d / 4)
    for i = 0, 2 do UI.rect(L + 1, x + 6 + i, y + 8 + i * 6, d - 12 - i * 2, 2.5, UI.col("#0b2e16"), 1, 1) end
  end,
  paint = function(x, y, d, L)
    UI.rect(L, x, y, d, d, UI.col("#f4f5f8"), 1, d / 4)
    local dots = { "#e5484d", "#f5c518", "#22b866", "#2f7cf6" }
    for i, c in ipairs(dots) do UI.rect(L + 1, x + 4 + ((i - 1) % 2) * 9, y + 4 + math.floor((i - 1) / 2) * 9, 7, 7, UI.col(c), 1, 3.5) end
    UI.rect(L + 2, x + d - 8, y + d - 15, 3, 12, UI.col("#8b5a2b"), 1, 1)
  end,
  timer = function(x, y, d, L)
    UI.rect(L, x, y, d, d, UI.col("#1b1c22"), 1, d / 4)
    UI.rect(L + 1, x + 4, y + 4, d - 8, d - 8, UI.col("#ffffff"), 1, d)
    UI.rect(L + 2, x + d / 2 - 0.5, y + 7, 1.5, d / 2 - 6, UI.col("#1b1c22"), 1, 0)
    UI.rect(L + 2, x + d / 2 - 0.5, y + d / 2 - 0.5, d / 4, 1.5, UI.col("#f08020"), 1, 0)
  end,
  maps = function(x, y, d, L)
    UI.rect(L, x, y, d, d, UI.col("#8fd18a"), 1, d / 4)
    UI.rect(L + 1, x, y + d * 0.55, d, 4, UI.col("#ffffff"), 1, 0)
    UI.rect(L + 2, x + d * 0.3, y, 4, d, UI.col("#7ab8f5"), 1, 0)
    UI.rect(L + 2, x + d * 0.48, y + 4, 12, 12, UI.col("#e5484d"), 1, 6)
    UI.rect(L + 2, x + d * 0.48 + 4.5, y + 14, 3, 6, UI.col("#e5484d"), 1, 1.5)
    UI.rect(L + 3, x + d * 0.48 + 4, y + 8, 4, 4, UI.col("#ffffff"), 1, 2)
  end,
  notes = function(x, y, d, L)
    UI.rect(L, x, y, d, d, UI.col("#fdf8e1"), 1, d / 4)
    UI.rect(L + 1, x, y, d, 8, UI.col("#f5c518"), 1, 3)
    for i = 0, 2 do UI.rect(L + 1, x + 5, y + 12 + i * 5, d - 10, 1.5, UI.col("#a8a291"), 1, 0) end
  end,
  calc = function(x, y, d, L)
    UI.rect(L, x, y, d, d, UI.col("#2a2d38"), 1, d / 4)
    UI.rect(L + 1, x + 5, y + 4, d - 10, 6, UI.col("#cfe8d5"), 1, 2)
    for r = 0, 2 do
      for c = 0, 2 do UI.rect(L + 1, x + 5 + c * 6.5, y + 13 + r * 4.5, 5, 3.5, UI.col(c == 2 and "#f08020" or "#d8dae2"), 1, 1) end
    end
  end,
}
-- home screen layout. Slots 1-3 are the dock, 4-9 the grid; hold an app to move it around
local slots = { { 25, 220 }, { 60, 220 }, { 95, 220 }, { 22, 86 }, { 60, 86 }, { 98, 86 }, { 22, 126 }, { 60, 126 }, { 98, 126 },
  { 22, 166 }, { 60, 166 }, { 98, 166 } }
-- the unfolded screen: same order, four across with more room
local wideSlots = { { 76, 220 }, { 120, 220 }, { 164, 220 }, { 36, 108 }, { 92, 108 }, { 148, 108 }, { 204, 108 },
  { 36, 160 }, { 92, 160 }, { 148, 160 }, { 204, 160 }, { 36, 108 } }
local layout = slots
local HOLD = 450  -- milliseconds
local order

local function appOrder()
  if order then return order end
  order = {}
  local byId, used = {}, {}
  for _, a in ipairs(apps) do byId[a[3]] = a end
  local function add(id) if byId[id] and not used[id] then used[id] = true; order[#order + 1] = byId[id] end end
  for id in (cfg.appOrder or ""):gmatch("%a+") do add(id) end
  for _, a in ipairs(apps) do add(a[3]) end  -- anything not in the saved layout goes at the end
  return order
end

local function indexOf(a)
  for i, b in ipairs(appOrder()) do if a == b then return i end end
end

-- while dragging, the other apps move out of the way. Between dock and grid the two swap places
local homeX = 0  -- where the home grid's pane starts (it can be the left or right screen of a Duo)
local function dragTo()
  if not (S.drag and S.cx) then return end
  local cx = S.cx - homeX
  local to, best = nil, 34 * 34  -- the nearest slot within a generous reach
  for i, p in ipairs(layout) do
    local d = (cx - p[1]) ^ 2 + (S.cy - p[2]) ^ 2
    if d < best then to, best = i, d end
  end
  local from = indexOf(S.drag)
  if not to or to == from or to > #appOrder() then return end
  local o = appOrder()
  if (to <= 3) == (from <= 3) then table.insert(o, to, table.remove(o, from))
  else o[from], o[to] = o[to], o[from] end
  P.click(2)
end

local function saveOrder()
  local ids = {}
  for i, a in ipairs(appOrder()) do ids[i] = a[3] end
  cfg.appOrder = table.concat(ids, ",")
  Store.saveCfg()
end

local function open(a) P.click(); P.go(a[3]) end

local function press(a)
  if S.edit then S.drag = a; P.click(1.4)  -- already rearranging: picks up straight away
  else S.press = { app = a, t = client.getSystemTime(), x = S.cx, y = S.cy } end
  P.redraw()
end

-- finger gestures: in from the right edge folds or unfolds a Duo, in from the left pulls out the widgets
local SWIPE = 20
function P.swipeTick()
  local s = S.swipe
  if not s or not S.cx then return end
  local dx, dy = S.cx - s.x, S.cy - s.y
  if math.abs(dx) < SWIPE or math.abs(dx) < math.abs(dy) then return end
  if s.kind == "fold" and dx < 0 and cfg.model == "duo" then
    S.swipe, S.press = nil, nil
    P.click(1.2)
    P.setUnfolded(not S.unfolded)
  elseif s.kind == "drawer" and dx > 0 and S.page == "home" then
    S.swipe, S.press = nil, nil
    S.drawer = true
    P.click(1.2); P.redraw()
  elseif s.kind == "close" and dx < 0 then
    S.swipe, S.press = nil, nil
    S.drawer = false
    P.click(1.2); P.redraw()
  end
end

-- mouse button let go (from main.lua)
function P.release()
  P.swipeTick()
  local held, swipe = S.press, S.swipe
  S.press, S.swipe = nil, nil
  if S.drag then S.drag = nil; saveOrder(); P.redraw()
  elseif held then open(held.app)
  -- a press near an edge waits until here, in case it was the start of a swipe
  elseif swipe and swipe.tap and S.cx and math.abs(S.cx - swipe.x) + math.abs(S.cy - swipe.y) <= 10 then swipe.tap() end
end

function P.editDone()
  if S.drag then saveOrder() end
  S.press, S.drag, S.edit, S.swipe = nil, nil, false, nil
  P.redraw()
end

function P.homeTick()
  if S.using then P.swipeTick() end
  local held = S.press
  if held then
    if S.page ~= "home" then S.press = nil
    elseif held.x and S.cx and math.abs(S.cx - held.x) + math.abs(S.cy - held.y) > (cfg.model == "duo" and 16 or 9) then S.press = nil  -- slid off: not a click
    elseif client.getSystemTime() - held.t >= HOLD then
      S.press, S.drag, S.edit, S.swipe = nil, held.app, true, nil
      P.click(1.2)
      P.redraw()
    end
  end
  if S.edit and P.showing("home") and S.t % 2 == 0 then P.redraw() end  -- wiggle
end

local function appIcon(a, x, y, size, label, lifted)
  local id = "app" .. a[3]
  local hot = UI.hover == id and not S.edit
  local d = lifted and size + 6 or (hot and size + 2 or size)
  local L = lifted and 8 or 5
  -- the highlight is the icon's own rounded square, a little bigger, behind it
  if hot then UI.rect(L - 1, x - d / 2 - 1.5, y - d / 2 - 1.5, d + 3, d + 3, UI.col(P.accent()), 1, d / 4 + 1.5) end
  if drawn[a[2]] then drawn[a[2]](x - d / 2, y - d / 2, d, L)
  else UI.icon(L, a[2], x - d / 2, y - d / 2, d, d) end
  if label then UI.text(lifted and 11 or 9, a[1], x, y + size / 2 + 3, 0.7, "#ffffff", "CENTER") end
  if a[3] == "messages" and P.unreadCount() > 0 then  -- red badge
    UI.rect(L + 2, x + d / 2 - 8, y - d / 2 - 3, 11, 11, UI.col("#e5484d"), 1, 5.5)
    UI.text(L + 3, tostring(P.unreadCount()), x + d / 2 - 2.5, y - d / 2 - 1, 0.7, "#ffffff", "CENTER")
  end
end

-- the menu that slides in from the left: clock, where you are, messages, music
local function widgets()
  P.wallpaper(nil, 1)
  UI.rect(2, 0, 0, 120, 256, UI.col("#000000"), 0.2, 0)
  local d = client.getDate()
  local months = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
  UI.rect(3, 8, 30, 104, 54, UI.col("#000000"), 0.3, 10)
  UI.text(4, clockText(), 60, 38, 2.6, "#ffffff", "CENTER")
  UI.text(4, d.day .. " " .. months[d.month], 60, 68, 0.85, "#ffffff", "CENTER")
  local pos = player:getPos()
  UI.rect(3, 8, 92, 104, 40, UI.col("#000000"), 0.3, 10)
  UI.text(4, player:getName(), 60, 98, 0.85, "#ffffff", "CENTER")
  UI.text(4, ("%d, %d, %d"):format(math.floor(pos.x), math.floor(pos.y), math.floor(pos.z)), 60, 112, 0.75, "#c3c7d6", "CENTER")
  UI.rect(3, 8, 140, 104, 30, UI.col("#000000"), 0.3, 10)
  local n = P.unreadCount()
  UI.text(4, n == 0 and "No new messages" or (n .. " unread"), 60, 151, 0.8, "#ffffff", "CENTER")
  UI.hit(8, 140, 104, 30, function() P.go("messages") end, "wmsg")
  if P.nowPlaying and P.nowPlaying() then
    UI.rect(3, 8, 178, 104, 30, UI.col("#1db954"), 0.85, 10)
    UI.text(4, UI.fit(P.nowPlaying(), 92, 0.75), 60, 189, 0.75, "#ffffff", "CENTER")
    UI.hit(8, 178, 104, 30, function() P.go("music") end, "wmusic")
  end
  UI.rect(4, 116, 108, 2, 40, UI.col("#ffffff"), 0.6, 1)  -- grab here to push it away
end

P.pages.home = {
  leave = function() P.editDone() end,
  draw = function()
    local W = UI.PW
    local wide, mid = W > 120, W / 2
    local size = wide and 34 or 28
    layout = wide and wideSlots or slots
    homeX = UI.px
    dragTo()
    local open01 = 1 - (1 - S.drawerT) ^ 3
    local slide = UI.ox
    if open01 > 0 then UI.mask = UI.px + 120 * open01; UI.clip() end
    P.wallpaper()
    local t, d = clockText()
    if wide then
      local days = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
      UI.text(4, t, mid, 28, 3, "#ffffff", "CENTER")
      UI.text(4, d.day .. " " .. days[d.month] .. "  -  " .. player:getName(), mid, 58, 0.8, "#ffffff", "CENTER", 0.9)
      UI.rect(3, 48, 197, 144, 46, UI.col("#ffffff"), 0.25, 16)
    else
      UI.rect(3, 8, 24, 104, 44, UI.col("#000000"), 0.28, 10)
      UI.text(4, t, 60, 30, 2.4, "#ffffff", "CENTER")
      UI.text(4, player:getName(), 60, 55, 0.75, "#ffffff", "CENTER", 0.85)
      UI.rect(3, 6, 200, 108, 40, UI.col("#ffffff"), 0.25, 14)
    end
    for i, a in ipairs(appOrder()) do
      local x, y, id = layout[i][1], layout[i][2], "app" .. a[3]
      if S.drag ~= a then
        local jx, jy = 0, 0
        if S.edit then
          local phase = math.floor(S.t / 2 + i) % 4
          jx, jy = ({ -0.5, 0, 0.5, 0 })[phase + 1], ({ 0, -0.5, 0, 0.5 })[phase + 1]
        end
        appIcon(a, x + jx, y + jy, size, i > 3, false)
      end
      UI.hit(x - size / 2 - 1, y - size / 2 - 1, size + 2, size + 8, function() open(a) end, id)
      local h = UI.hits[#UI.hits]
      if h and h.id == id then h.down = function() press(a) end; h.bare = true end
    end
    if S.drag and S.cx then
      UI.clip(-UI.px, 0, UI.W, UI.H)  -- not cut off at the fold while you carry it
      appIcon(S.drag, S.cx - homeX, S.cy, size, indexOf(S.drag) > 3, true)
      UI.clip()
    end
    if S.edit then P.button(5, "editdone", mid - 18, 184, 36, 12, "Done", P.editDone, "#202330") end
    P.statusBar("#ffffff")
    if open01 > 0 then
      -- tapping beside the menu closes it
      UI.hit(120 * open01, 0, W, 256, function() S.drawer = false; P.redraw() end, "scrim")
      if UI.hits[#UI.hits] and UI.hits[#UI.hits].id == "scrim" then UI.hits[#UI.hits].bare = true end
      UI.mask = 0; UI.clip(0, 0, 120, 256)
      UI.ox = slide - 120 * (1 - open01)
      widgets()
      P.statusBarDrawer()
      UI.ox = slide
      UI.clip()
    end
  end,
}

function P.statusBarDrawer()
  UI.text(10, clockText(), 9, 6, 0.75, "#ffffff")
end

-- Calls ------------------------------------------------------------------
local function startCall(name, video)
  if S.call and S.call.state == "connected" then
    if not P.inCall(name) then P.addToCall(name) end
    P.go(S.call.video and "facetime" or "call")
    return
  end
  S.call = { name = name, t = 0, state = "calling", video = video }
  -- /pebblegroup comes from the client mod Pebble Call: it makes an OPEN group and puts you in it
  P.cmd("pebblegroup Call " .. player:getName())
  S.call.inviteIn = 20
  P.go("ringing")
end
P.startCall = startCall

local function livePage() return S.call.video and "facetime" or "call" end

local function callPage()  -- which screen the current call belongs on
  local state = S.call.state
  if state == "calling" or state == "ringing" then return "ringing" end
  return state == "manual" and "call" or livePage()
end

function P.returnToCall()
  if S.call then P.go(callPage()) end
end

-- they picked up (or the test toggle skipped the wait)
function P.answered()
  local c = S.call
  if not c or c.state ~= "ringing" then return end
  c.state, c.t = "connected", 0
  if not P.inPane("ringing", function() P.go(livePage(), true) end) then P.toast(c.name .. " picked up") end
  P.redraw()
end

function P.invite()
  if not S.call then return end
  local c = S.call
  P.cmd("voicechat invite " .. c.name)
  c.state, c.t, c.nonce, c.polls, c.noCheck, c.ringAt = "ringing", 0, nil, 0, nil, nil
  if P.instantAnswer then P.answered()
  else
    local function ring() P.go("ringing", true) end
    if not P.inPane("call", ring) then P.inPane("facetime", ring) end
  end
  P.redraw()
end

function P.hangup()
  if S.call and S.call.state ~= "manual" then P.cmd("voicechat leave") end
  S.call = nil
  P.toast("Call ended")
  for _, page in ipairs({ "call", "facetime", "ringing", "addcall" }) do
    if P.inPane(page, P.back) then break end
  end
end

-- group calls: everyone else is invited into the same voice chat group -------------------
function P.inCall(name)
  local c = S.call
  if not c then return false end
  name = name:lower()
  if c.name:lower() == name then return true end
  for _, g in ipairs(c.guests or {}) do if g.name:lower() == name then return true end end
  return false
end

function P.watching()  -- whose video FaceTime is showing
  return S.call and (S.call.watch or S.call.name)
end

function P.addToCall(name)
  local c = S.call
  if not c or c.state ~= "connected" or P.inCall(name) then return end
  P.cmd("voicechat invite " .. name)
  c.guests = c.guests or {}
  local state = P.instantAnswer and "in" or (c.noCheck and "invited" or "ringing")
  c.guests[#c.guests + 1] = { name = name, state = state, since = c.t }
  P.toast(state == "in" and "Added" or "Inviting", name)
  P.redraw()
end

local function dropGuest(c, i, why)
  local g = table.remove(c.guests, i)
  if c.watch == g.name then c.watch = nil end
  P.toast(g.name, why)
end

-- ask about one added person each second: have they joined, or since left?
local function checkGuests(c)
  local guests = c.guests
  if not guests then return end
  for i = #guests, 1, -1 do
    local g = guests[i]
    if g.state == "ringing" and c.t - g.since >= 20 * 60 then dropGuest(c, i, "No answer") end
  end
  if c.gnonce then
    local ok, text = pcall(function()
      if file:exists("pebble_call.txt") then return file:readString("pebble_call.txt") end
    end)
    local id, who, result
    if ok and text then id, who, result = text:match("^(%S+) (%S+) (%S+)") end
    if id == c.gnonce then
      c.gnonce, c.gpolls = nil, 0
      for i = #guests, 1, -1 do
        local g = guests[i]
        if g.name == who then
          if result == "1" and g.state ~= "in" then g.state = "in"; P.toast(g.name, "joined the call")
          elseif result == "0" and g.state == "in" and not P.instantAnswer then dropGuest(c, i, "left the call")
          elseif result == "err" then c.noCheck = true end
        end
      end
      P.redraw()
    end
  end
  if c.noCheck then
    for _, g in ipairs(guests) do if g.state == "ringing" then g.state = "invited" end end
    return
  end
  if #guests == 0 or c.t % 20 ~= 0 then return end
  if (c.gpolls or 0) >= 4 then c.noCheck = true return end  -- the call mod isn't answering
  c.gturn = (c.gturn or 0) % #guests + 1
  c.gpolls = (c.gpolls or 0) + 1
  c.gnonce = ("%.0f"):format(client.getSystemTime() % 1000000000)
  P.cmd("pebblestatus " .. c.gnonce .. " " .. guests[c.gturn].name)
end

local function guestRinging(c)
  for _, g in ipairs(c.guests or {}) do if g.state == "ringing" then return true end end
  return false
end

-- ringing: the tone, and asking the call mod whether they have joined the group yet ------
local tone
pcall(function() tone = sounds["ringback"] end)
local toneOn = false
local RING_EVERY, RING_TIMEOUT = 60, 20 * 60  -- ticks

local function checkPickup(c)
  if c.nonce then
    local ok, text = pcall(function()
      if file:exists("pebble_call.txt") then return file:readString("pebble_call.txt") end
    end)
    local id, result
    if ok and text then id, result = text:match("^(%S+) %S+ (%S+)") end
    if id == c.nonce then
      c.nonce, c.polls = nil, 0
      if result == "1" then return P.answered() end
      if result == "err" then c.noCheck = true end
    end
  end
  if c.noCheck or c.t < 40 or c.t % 20 ~= 0 then return end
  if c.polls >= 4 then  -- no reply at all: the old jar is still installed
    c.noCheck = true
    P.toast("Can't detect pickup", "Install pebblecall 2.2.0")
    return
  end
  c.polls = c.polls + 1
  c.nonce = ("%.0f"):format(client.getSystemTime() % 1000000000)
  P.cmd("pebblestatus " .. c.nonce .. " " .. c.name)
end

function P.callTick()
  local c = S.call
  local ringing = c ~= nil and c.state == "ringing"
  local adding = c ~= nil and c.state == "connected" and guestRinging(c)
  -- the group couldn't be made: show the by-hand instructions instead
  if c and c.state == "manual" then P.inPane("ringing", function() P.go("call", true) end) end
  if tone then
    if (ringing or adding) and cfg.sounds then
      tone:setPos(player:getPos())
      if not c.ringAt or c.t >= c.ringAt then
        c.ringAt = c.t + RING_EVERY
        tone:stop()
        tone:setVolume(adding and 0.25 or 0.6):play()
        toneOn = true
      end
    elseif toneOn then
      tone:stop()
      toneOn = false
    end
  end
  if c and c.state == "connected" then checkGuests(c) end
  if not ringing then return end
  if c.t >= RING_TIMEOUT then
    P.hangup()
    P.toast("No answer", c.name)
    return
  end
  checkPickup(c)
end

local function status()
  local c = S.call
  if not c then return "" end
  if c.state == "calling" then return "Creating group..." end
  if c.state == "ringing" then return "Ringing" .. ("."):rep(math.floor(S.t / 10) % 3 + 1) end
  if c.state == "manual" then return "Waiting for your group" end
  local s = math.floor(c.t / 20)
  return ("Invite sent  %d:%02d"):format(math.floor(s / 60), s % 60)
end
P.callStatus = status

P.pages.phone = {
  draw = function()
    local page = P.pages.phone
    P.background()
    local names = P.onlineNames()
    page.max = math.max(0, #names * 27 - 190)
    UI.clip(0, 40, 120, 200)
    for i, n in ipairs(names) do
      local y = 42 + (i - 1) * 27 - (page.scroll or 0)
      if y > 14 and y < 240 then
        UI.rect(2, 5, y, 110, 24, P.c("card"), 1, 8)
        P.avatar(3, n, 9, y + 4, 16)
        UI.text(4, UI.fit(n, 46, 0.85), 29, y + 8, 0.85, P.theme().text)
        P.round(3, "call" .. n, 88, y + 12, 16, "#22b866", "call", function() startCall(n) end)
        P.round(3, "ft" .. n, 106, y + 12, 16, P.accent(), "video", function() startCall(n, true) end)
      end
    end
    if #names == 0 then UI.text(4, "Nobody else is online", 60, 110, 0.85, P.theme().sub, "CENTER") end
    UI.clip()
    if S.call then P.button(7, "resume", 10, 224, 100, 14, "Return to " .. UI.fit(S.call.name, 46), function() P.go(callPage()) end, "#22b866") end
    P.header("Phone")
    P.statusBar()
  end,
}

P.pages.ringing = {
  draw = function()
    local c = S.call
    UI.image(0, textures["phone.wall4"], 0, 0, 240, 512, 0, 0, 120, 256)
    if c then
      for i = 0, 1 do  -- two rings spreading out from their picture
        local p = ((S.t + i * 15) % 30) / 30
        UI.rect(1 + i, 38 - p * 18, 58 - p * 18, 44 + p * 36, 44 + p * 36, UI.col("#ffffff"), 0.22 * (1 - p), 40)
      end
      P.avatar(3, c.name, 38, 58, 44)
      UI.text(5, c.video and "FaceTime" or "Voice call", 60, 32, 0.7, "#b9bdcc", "CENTER")
      UI.text(5, UI.fit(c.name, 108, 1.3), 60, 126, 1.3, "#ffffff", "CENTER")
      UI.text(5, status(), 60, 143, 0.8, "#ffffff", "CENTER")
      if c.noCheck then
        UI.text(5, "Can't tell if they answered", 60, 160, 0.6, "#b9bdcc", "CENTER")
        P.button(5, "answered", 20, 172, 80, 14, "They answered", P.answered)
      end
      P.round(5, "hang", 60, 216, 30, "#e5484d", "hangup", P.hangup)
      UI.text(5, "Cancel", 60, 236, 0.65, "#dddddd", "CENTER")
    end
    UI.icon(8, "back", 3, 22, 12, 12)
    UI.hit(0, 18, 20, 20, P.back, "back")
    P.statusBar("#ffffff")
  end,
}

P.pages.call = {
  draw = function()
    local c = S.call
    UI.image(0, textures["phone.wall4"], 0, 0, 240, 512, 0, 0, 120, 256)
    if c then
      local pulse = c.state ~= "connected" and math.sin(S.t / 4) * 2 or 0
      UI.rect(1, 34 - pulse, 46 - pulse, 52 + 2 * pulse, 52 + 2 * pulse, UI.col(P.accent()), 0.25, 30)
      P.avatar(3, c.name, 38, 50, 44)
      local guests = c.guests or {}
      UI.text(5, UI.fit(c.name, 108, 1.3), 60, 108, 1.3, "#ffffff", "CENTER")
      UI.text(5, status(), 60, 125, 0.75, "#b9bdcc", "CENTER")
      for i = 1, math.min(#guests, 3) do
        local g, y = guests[i], 137 + (i - 1) * 15
        UI.rect(2, 12, y, 96, 13, UI.col("#000000"), 0.3, 6)
        P.avatar(3, g.name, 14, y + 1, 11)
        UI.text(5, UI.fit(g.name, 44, 0.7), 28, y + 3, 0.7, "#ffffff")
        local note = g.state == "in" and "In call" or (g.state == "ringing" and "Ringing" or "Invited")
        UI.text(5, note, 104, y + 3, 0.65, g.state == "in" and "#4ade80" or "#b9bdcc", "RIGHT")
      end
      if #guests > 3 then UI.text(5, "+" .. (#guests - 3) .. " more", 60, 183, 0.65, "#b9bdcc", "CENTER") end
      if c.state == "manual" then
        for i, l in ipairs({ "1. Press G", "2. Make an Open group", "3. Close the menu", "Invite sends itself" }) do
          UI.text(5, l, 60, 132 + i * 10, 0.7, "#ffffff", "CENTER")
        end
        P.button(5, "inv", 20, 186, 80, 15, "Send invite", P.invite)
      end
      local inCall = c.state == "connected"
      P.round(5, "ftb", inCall and 25 or 36, 220, inCall and 24 or 28, "#3a3d4a", "video", function() c.video = true; P.go("facetime") end)
      P.round(5, "hang", inCall and 60 or 84, 220, 28, "#e5484d", "hangup", P.hangup)
      if inCall then
        P.round(5, "addp", 95, 220, 24, "#3a3d4a", "plus", function() P.go("addcall") end)
        if #guests == 0 then P.button(5, "re", 30, 184, 60, 13, "Invite again", P.invite, "#3a3d4a") end
      end
    end
    UI.icon(8, "back", 3, 22, 12, 12)
    UI.hit(0, 18, 20, 20, P.back, "back")
    P.statusBar("#ffffff")
  end,
}

P.pages.addcall = {
  enter = function() P.pages.addcall.scroll, P.pages.addcall.target = 0, 0 end,
  draw = function()
    local page = P.pages.addcall
    P.background()
    local names = {}
    for _, n in ipairs(P.onlineNames()) do if not P.inCall(n) then names[#names + 1] = n end end
    page.max = math.max(0, #names * 27 - 190)
    UI.clip(0, 40, 120, 200)
    for i, n in ipairs(names) do
      local y = 42 + (i - 1) * 27 - (page.scroll or 0)
      if y > 14 and y < 240 then
        local id = "add" .. n
        UI.rect(2, 5, y, 110, 24, P.c(UI.hover == id and "card2" or "card"), 1, 8)
        P.avatar(3, n, 9, y + 4, 16)
        UI.text(4, UI.fit(n, 60, 0.85), 29, y + 8, 0.85, P.theme().text)
        P.round(5, "plus" .. n, 104, y + 12, 16, "#22b866", "plus", function() P.addToCall(n); P.back() end)
        UI.hit(5, y, 90, 24, function() P.addToCall(n); P.back() end, id)
      end
    end
    UI.clip()
    if #names == 0 then UI.text(4, "Nobody else to add", 60, 110, 0.85, P.theme().sub, "CENTER") end
    P.header("Add to call")
    P.statusBar()
  end,
}

P.pages.incoming = {
  draw = function()
    local i = S.incoming
    UI.image(0, textures["phone.wall3"], 0, 0, 240, 512, 0, 0, 120, 256)
    if i then
      local pulse = (S.t % 20) / 20
      UI.rect(1, 38 - pulse * 14, 50 - pulse * 14, 44 + pulse * 28, 44 + pulse * 28, UI.col("#ffffff"), 0.25 * (1 - pulse), 40)
      P.avatar(3, i.name, 38, 50, 44)
      UI.text(5, i.name, 60, 108, 1.3, "#ffffff", "CENTER")
      UI.text(5, "Voice chat invite", 60, 125, 0.75, "#ccffee", "CENTER")
      P.round(5, "no", 34, 216, 30, "#e5484d", "hangup", function() S.incoming = nil; P.back() end)
      P.round(5, "yes", 86, 216, 30, "#22b866", "call", function()
        P.cmd(i.join)
        S.call = { name = i.name, t = 0, state = "connected" }
        S.incoming = nil
        S.page = "phone"
        P.go("call")
      end)
    end
    P.statusBar("#ffffff")
  end,
}

-- Settings ----------------------------------------------------------------
local function cycle(key, n) cfg[key] = cfg[key] % n + 1 end
local rows = {
  { "Theme", function() return P.themes[cfg.theme].name end, function() cycle("theme", #P.themes) end },
  { "Accent", function() return P.accents[cfg.accent][1] end, function() cycle("accent", #P.accents) end },
  { "Wallpaper", function() return cfg.photoWall ~= "" and "Photo" or tostring(cfg.wall) end, function()
      if cfg.photoWall ~= "" then cfg.photoWall, P.photoWallTex = "", nil else cycle("wall", 6) end end },
  { "Lock paper", function() return tostring(cfg.lockwall) end, function() cycle("lockwall", 6) end },
  { "Font", function() return P.fonts[cfg.font][1] end, function() cycle("font", #P.fonts); UI.font = P.fonts[cfg.font][2] end },
  { "Case", function() return P.bodies[cfg.body][1] end, function() cycle("body", #P.bodies); P.applyBody() end },
  { "Lock screen", function() return cfg.lock and "On" or "Off" end, function() cfg.lock = not cfg.lock end },
  { "24h clock", function() return cfg.clock24 and "On" or "Off" end, function() cfg.clock24 = not cfg.clock24 end },
  { "Sounds", function() return cfg.sounds and "On" or "Off" end, function() cfg.sounds = not cfg.sounds end },
  { "Video rate", function() return P.rates[cfg.ftRate][1] end, function() cycle("ftRate", 3) end },
  { "Model", function() return cfg.model == "duo" and "Duo (fold)" or "Classic" end,
    function() P.setUnfolded(false); cfg.model = cfg.model == "duo" and "classic" or "duo" end },
  { "Photos", function() return cfg.photoFull and "Full size" or "Fast" end, function() cfg.photoFull = not cfg.photoFull end },
  { "Size", function() return math.floor(cfg.size * 100 + 0.5) .. "%" end, function() cfg.size = cfg.size >= 1.15 and 0.85 or cfg.size + 0.05 end },
  { "Left/right", function() return tostring(cfg.nudgeX) end, function() cfg.nudgeX = cfg.nudgeX >= 6 and -6 or cfg.nudgeX + 1 end },
  { "Up/down", function() return tostring(cfg.nudgeY) end, function() cfg.nudgeY = cfg.nudgeY >= 6 and -6 or cfg.nudgeY + 1 end },
}
P.pages.settings = {
  draw = function()
    local page = P.pages.settings
    P.background()
    page.max = math.max(0, #rows * 18 + 70 - 196)
    local sc = page.scroll or 0
    UI.clip(0, 40, 120, 204)
    for i, r in ipairs(rows) do
      local y = 42 + (i - 1) * 18 - sc
      local id = "set" .. i
      UI.rect(2, 5, y, 110, 16, P.c(UI.hover == id and "card2" or "card"), 1, 6)
      UI.text(4, r[1], 11, y + 4.5, 0.8, P.theme().text)
      UI.text(4, r[2](), 108, y + 4.5, 0.8, P.accent(), "RIGHT")
      UI.hit(5, y, 110, 16, function() r[3](); Store.saveCfg(); P.click() end, id)
    end
    local y = 46 + #rows * 18 - sc
    UI.text(4, "Folders (in figura/data)", 9, y, 0.7, P.theme().sub)
    UI.text(4, Store.SHARED, 9, y + 11, 0.7, P.theme().text)
    UI.text(4, Store.SHOTS, 9, y + 21, 0.7, P.theme().text)
    UI.text(4, "Run Setup.bat to link them", 9, y + 33, 0.7, P.theme().sub)
    UI.clip()
    P.header("Settings")
    P.statusBar()
  end,
}
