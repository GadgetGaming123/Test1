local P = require("core")
local UI, S, cfg, Store = P.UI, P.S, P.cfg, P.Store

local function mat(r, g, b)  -- rows of a colour matrix
  return matrices.mat4(vectors.vec4(r[1], g[1], b[1], 0), vectors.vec4(r[2], g[2], b[2], 0),
    vectors.vec4(r[3], g[3], b[3], 0), vectors.vec4(0, 0, 0, 1))
end
local L = { 0.299, 0.587, 0.114 }
local filters = {
  { "None" },
  { "Mono", function() return mat(L, L, L) end, "#808080", 0.25 },
  { "Sepia", function() return mat({ .393, .769, .189 }, { .349, .686, .168 }, { .272, .534, .131 }) end, "#a0703c", 0.22 },
  { "Warm", function() return mat({ 1.12, 0, 0 }, { 0, 1.02, 0 }, { 0, 0, .86 }) end, "#ff9030", 0.14 },
  { "Cool", function() return mat({ .88, 0, 0 }, { 0, 1.0, 0 }, { 0, 0, 1.16 }) end, "#3080ff", 0.14 },
  { "Noir", function() return mat({ .42, .82, .16 }, { .42, .82, .16 }, { .42, .82, .16 }) end, "#000000", 0.3 },
  { "Vivid", function() return mat({ 1.28, -.22, -.06 }, { -.1, 1.2, -.1 }, { -.06, -.22, 1.28 }) end, "#ff40c0", 0.05 },
}
local zooms = { 1, 2, 4, 8 }
local cam = { zoom = 1, shown = 1, filter = 1, flash = 0 }
P.cam = cam

function P.shutter()
  if S.page ~= "camera" or cam.capture or cam.job or cam.mini then return end
  cam.capture = true
end

-- Figura streams move one byte per call, which freezes the game on big files.
-- readString/writeString move the whole file at once, and ISO-8859-1 keeps every byte intact.
local function readB64(path)
  local str = file:readString(path, "iso_8859_1")
  local buf = data:createBuffer(#str + 16)   -- sized up front: a growing buffer is very slow
  buf:writeString(str, "iso_8859_1")
  buf:setPosition(0)
  local b64 = buf:readBase64()
  buf:close()
  return b64
end

local function writeB64(b64, path)
  local buf = data:createBuffer(math.floor(#b64 * 3 / 4) + 16)
  buf:writeBase64(b64)
  buf:setPosition(0)
  file:writeString(path, buf:readString(nil, "iso_8859_1"), "iso_8859_1")
  buf:close()
end

-- 96px square preview, so Photos never has to open the big file again
local function miniJob(full, name, texName)
  local size = full:getDimensions()
  local w, h = size.x, size.y
  local side = math.min(w, h)
  local t = textures:newTexture(texName, 96, 96)
  local y = 0
  return function(rows)  -- draws some rows; true once the file is written
    for _ = 1, rows do
      for x = 0, 95 do
        local px = full:getPixel(math.floor((w - side) / 2 + (x + 0.5) * side / 96), math.floor((h - side) / 2 + (y + 0.5) * side / 96))
        t:setPixel(x, y, px.x, px.y, px.z, 1)
      end
      y = y + 1
      if y >= 96 then
        t:update()
        writeB64(t:save(), Store.SHARED .. "/mini/" .. name)
        return true
      end
    end
    return false
  end
end

local function saveMini(full, name) miniJob(full, name, "pb_mini")(96) end

local function failed(err)
  cam.job = nil
  P.toast("Couldn't save", "See the game log")
  host:warnToLog(tostring(err))
end

-- Saving a full screenshot in one go freezes the game, so it is done as one small step per tick.
-- "Fast" photos are also shrunk first: a quarter of the pixels to filter and compress
local steps = {
  function(job)
    if cfg.photoFull then return end
    local size = job.tex:getDimensions()
    if size.x <= 1000 then return end
    local ok, small = pcall(function() return job.tex:resize("pb_photo", math.floor(size.x / 2), math.floor(size.y / 2)) end)
    if ok and small then job.tex = small end  -- older Figura can't: save it full size
  end,
  function(job)
    local f = filters[job.filter]
    if not f[2] then return end
    local size = job.tex:getDimensions()
    job.tex:applyMatrix(0, 0, size.x, size.y, f[2](), true)
  end,
  function(job) job.data = job.tex:save() end,
  function(job)
    local d = client.getDate()
    local base = ("%04d-%02d-%02d_%02d.%02d.%02d"):format(d.year, d.month, d.day, d.hour, d.minute, d.second)
    local name, n = base .. ".png", 1
    while file:exists(Store.SHOTS .. "/" .. name) do name = base .. "_" .. n .. ".png"; n = n + 1 end
    writeB64(job.data, Store.SHOTS .. "/" .. name)
    job.name, cam.last = name, name
  end,
  function(job)
    cam.mini = miniJob(job.tex, job.name, "pb_mini_shot")  -- made over the next few ticks too
    P.cmd("pebblesave " .. job.name)  -- the call mod puts a copy in your normal screenshots folder
    P.toast("Photo saved")
  end,
}

local function saveStep()
  local job = cam.job
  if not job then return end
  job.step = job.step + 1
  local ok, err = pcall(steps[job.step], job)
  if not ok then return failed(err) end
  if job.step >= #steps then cam.job = nil; P.redraw() end
end

function P.capture()  -- runs in POST_WORLD_RENDER: world only, no hand and no HUD
  if not cam.capture then return end
  cam.capture = false
  local ok, tex = pcall(function() return host:screenshot("pb_capture") end)
  if not ok then return failed(tex) end
  cam.job = { tex = tex, filter = cam.filter, step = 0 }
  cam.flash = 6
  if cfg.sounds then sounds:playSound("minecraft:block.piston.extend", player:getPos(), 0.25, 2) end
  P.redraw()
end

-- used by Paint: write a picture into Photos
function P.writePhoto(tex, name)
  writeB64(tex:save(), Store.SHOTS .. "/" .. name)
  saveMini(tex, name)
  P.cmd("pebblesave " .. name)
end

function P.zoomStep(d)
  cam.zoom = math.max(1, math.min(cam.zoom * (d > 0 and 1.25 or 0.8), 10))
  P.redraw()
end

P.pages.camera = {
  leave = function() cam.zoom, cam.capture, cam.flash = 1, false, 0 end,
  draw = function()
    local W, H = UI.W, UI.H
    local f = filters[cam.filter]
    local black, white = UI.col("#000000"), UI.col("#ffffff")
    local mx = 12                                  -- clear of the rounded corners
    if f[3] then UI.rect(1, 28, 0, W - 66, H, UI.col(f[3]), f[4], 0) end
    UI.rect(3, 0, 0, 28, H, black, 0.85, 0)        -- side bars
    UI.rect(3, W - 38, 0, 38, H, black, 0.85, 0)
    local l, r, t, b = 36, W - 46, 10, H - 10
    for _, c in ipairs({ { l, t, 1, 1 }, { r, t, -1, 1 }, { l, b, 1, -1 }, { r, b, -1, -1 } }) do
      UI.rect(4, c[3] > 0 and c[1] or c[1] - 7, c[2] - 0.5, 7, 1, white, 0.8, 0)
      UI.rect(4, c[1] - 0.5, c[4] > 0 and c[2] or c[2] - 7, 1, 7, white, 0.8, 0)
    end
    local mid = (l + r) / 2
    P.button(5, "filter", mid - 22, 9, 44, 10, f[1], function() cam.filter = cam.filter % #filters + 1 end, "#2a2a30")
    UI.text(5, tostring(math.floor(cam.zoom * 10 + 0.5) / 10) .. "x", mid, 23, 0.6, "#ffd84d", "CENTER")
    for i, z in ipairs(zooms) do
      local x = mid - 25.5 + (i - 1) * 17
      local on = math.abs(cam.zoom - z) < 0.05
      P.button(5, "z" .. z, x - 7, H - 21, 14, 10, z .. "x", function() cam.zoom = z end, on and "#ffd84d" or "#2a2a30", on and "#000000" or "#ffffff")
    end
    local cx, cy, id = W - 21, math.floor(H / 2), "shutter"
    UI.rect(5, cx - 11, cy - 11, 22, 22, white, 1, 11)
    UI.rect(6, cx - 9, cy - 9, 18, 18, black, 1, 9)
    local d = UI.hover == id and 16 or 14.5
    UI.rect(7, cx - d / 2, cy - d / 2, d, d, white, 1, d / 2)
    UI.hit(cx - 11, cy - 11, 22, 22, P.shutter, id)
    P.round(5, "gallery", cx, H - mx - 9, 15, "#2a2a30", "gallery", function() P.go("photos") end)
    P.round(5, "camback", mx + 6, mx + 6, 14, "#2a2a30", "close", P.back)
    if cam.job then UI.text(5, "Saving..", cx, mx + 2, 0.55, "#ffd84d", "CENTER")
    else UI.text(5, "Down", cx, mx + 2, 0.55, "#c3c7d6", "CENTER") end
    if cam.flash > 0 then UI.rect(9, 0, 0, W, H, white, cam.flash / 6, 0) end
  end,
}

-- Photos ---------------------------------------------------------------------
local lib = { files = {}, thumbs = {}, queue = {}, n = 0 }
P.lib = lib

local function loadPng(path, texName)
  return textures:read(texName, readB64(path))
end

local function exists(path)
  local ok, yes = pcall(function() return file:exists(path) end)
  return ok and yes
end

-- the small copy made by Setup/Pebble Link if there is one, otherwise the screenshot itself
local function loadShot(name, texName, fullFirst)
  local small, full = Store.SHARED .. "/view/" .. name, Store.SHOTS .. "/" .. name
  local order = fullFirst and { full, small } or { small, full }
  for _, p in ipairs(order) do
    if exists(p) then
      local ok, tex = pcall(loadPng, p, texName)
      if ok then return tex end
    end
  end
end

function lib.refresh()
  lib.files = {}
  local ok, list = pcall(function() return file:list(Store.SHOTS) end)
  for _, n in pairs(ok and list or {}) do
    if n:lower():match("%.png$") then lib.files[#lib.files + 1] = n end
  end
  table.sort(lib.files, function(a, b) return a > b end)
end

local function slot()
  lib.n = lib.n % 48 + 1
  for k, v in pairs(lib.thumbs) do if v and v.slot == lib.n then lib.thumbs[k] = nil end end
  return lib.n
end

function lib.tick()
  if cam.job then saveStep() return end
  if cam.mini then
    local ok, done = pcall(cam.mini, 8)
    if not ok then host:warnToLog(tostring(done)) end
    if not ok or done then cam.mini = nil; P.redraw() end
  end
  if not P.showing("photos") then return end
  -- cached previews are tiny: load a few every tick
  local loaded = 0
  while loaded < 3 and #lib.queue > 0 and exists(Store.SHARED .. "/mini/" .. lib.queue[1]) do
    local name = table.remove(lib.queue, 1)
    local n = slot()
    local ok, tex = pcall(loadPng, Store.SHARED .. "/mini/" .. name, "pb_thumb" .. n)
    lib.thumbs[name] = ok and { tex = tex, slot = n } or false
    loaded = loaded + 1
    P.redraw()
  end
  -- anything without a preview gets one made slowly, one a second, only once ever
  if loaded == 0 and #lib.queue > 0 and S.t % 20 == 0 then
    local name = table.remove(lib.queue, 1)
    local ok = pcall(function()
      local full = loadShot(name, "pb_full", true)
      saveMini(full, name)
    end)
    if ok then table.insert(lib.queue, 1, name) else lib.thumbs[name] = false end
    P.redraw()
  end
end

local function open(i)
  lib.index = i
  lib.current = lib.files[i]
  lib.tex = lib.current and loadShot(lib.current, "pb_view")
  lib.confirm = false
  P.redraw()
end

P.pages.photos = {
  enter = function() lib.refresh() end,
  draw = function()
    local page = P.pages.photos
    P.background()
    page.max = math.max(0, math.ceil(#lib.files / 3) * 37 - 195)
    UI.clip(0, 40, 120, 204)
    lib.queue = {}
    for i, name in ipairs(lib.files) do
      local x = 6 + ((i - 1) % 3) * 37
      local y = 42 + math.floor((i - 1) / 3) * 37 - (page.scroll or 0)
      if y > 6 and y < 244 then
        local t = lib.thumbs[name]
        local hot = UI.hover == name
        if t then UI.image(2, t.tex, 0, 0, 96, 96, x - (hot and 1 or 0), y - (hot and 1 or 0), 34 + (hot and 2 or 0), 34 + (hot and 2 or 0))
        else
          UI.rect(2, x, y, 34, 34, P.c("card2"), 1, 4)
          if t == false then UI.icon(3, "gallery", x + 10, y + 10, 14, 14, P.c("sub")) else lib.queue[#lib.queue + 1] = name end
        end
        UI.hit(x, y, 34, 34, function() open(i); P.go("viewer") end, name)
      end
    end
    UI.clip()
    if #lib.files == 0 then
      UI.text(4, "No screenshots found", 60, 112, 0.85, P.theme().text, "CENTER")
      UI.text(4, "Run Setup.bat once", 60, 126, 0.7, P.theme().sub, "CENTER")
    end
    P.header("Photos (" .. #lib.files .. ")")
    P.statusBar()
  end,
}

local function copy()
  if not lib.current then return end
  pcall(function() file:writeString(Store.SHARED .. "/clip_request.txt", lib.current) end)
  host:setClipboard(lib.current)
  P.toast("Sent to clipboard", "Needs Pebble Link running")
end

P.pages.viewer = {
  draw = function()
    UI.rect(0, 0, 0, 120, 256, UI.col("#000000"), 1, 0)
    local t = lib.tex
    if t then
      local size = t:getDimensions()
      local w, h = size.x, size.y
      local s = math.min(120 / w, 170 / h)
      UI.image(2, t, 0, 0, w, h, 60 - w * s / 2, 118 - h * s / 2, w * s, h * s)
    else
      UI.text(3, "Can't open this image", 60, 110, 0.8, "#ffffff", "CENTER")
      UI.text(3, "(run Setup.bat again)", 60, 122, 0.65, "#999999", "CENTER")
    end
    UI.text(4, UI.fit(lib.current or "", 112, 0.65), 60, 22, 0.65, "#bbbbbb", "CENTER")
    UI.icon(8, "back", 3, 32, 12, 12)
    UI.hit(0, 28, 20, 20, P.back, "back")
    UI.text(4, (lib.index or 0) .. " / " .. #lib.files, 60, 196, 0.65, "#999999", "CENTER")
    if lib.index and lib.index > 1 then P.round(5, "prev", 14, 196, 15, "#2a2a30", "back", function() open(lib.index - 1) end) end
    if lib.index and lib.index < #lib.files then P.round(5, "next", 106, 196, 15, "#2a2a30", "chevron", function() open(lib.index + 1) end) end
    P.round(5, "copy", 28, 222, 24, "#2a2a30", "copy", copy)
    P.round(5, "asWall", 60, 222, 24, "#2a2a30", "gallery", function()
      if t then cfg.photoWall, P.photoWallTex = lib.current, loadShot(lib.current, "pb_wall", true); Store.saveCfg(); P.toast("Wallpaper set") end
    end)
    P.round(5, "del", 92, 222, 24, lib.confirm and "#e5484d" or "#2a2a30", "trash", function()
      if not lib.confirm then lib.confirm = true; P.toast("Tap again to delete") return end
      pcall(function() file:delete(Store.SHOTS .. "/" .. lib.current) end)
      pcall(function() file:delete(Store.SHARED .. "/mini/" .. lib.current) end)
      pcall(function() file:delete(Store.SHARED .. "/view/" .. lib.current) end)
      lib.refresh()
      if #lib.files == 0 then P.back() else open(math.min(lib.index, #lib.files)) end
    end)
    P.statusBar("#ffffff")
  end,
}

function P.loadPhotoWall()
  if cfg.photoWall ~= "" then P.photoWallTex = loadShot(cfg.photoWall, "pb_wall", true) end
end
