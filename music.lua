-- Music: every song and record your game knows about, modded ones included
local P = require("core")
local UI, S, cfg = P.UI, P.S, P.cfg

local tracks
local now, sound          -- the track playing and its sound
local state = "stopped"   -- playing | paused | stopped
local age, only = 0, "discs"
local icons, iconCount = {}, 0

local function title(s) return (s:gsub("[_%.]", " "):gsub("(%a)([%a']*)", function(a, b) return a:upper() .. b end)) end

local function loadTracks()
  if tracks then return end
  tracks = {}
  local ok, list = pcall(function() return client.getRegistry("minecraft:sound_event") end)
  for _, id in pairs(ok and list or {}) do
    local ns, path = id:match("^([^:]+):(.+)$")
    if ns then
      local disc = path:find("music_disc", 1, true) or path:find("record", 1, true)
      local music = path:match("^music[%./]") or path:find("[%./]music[%./]")
      if disc or music then
        local short = path:gsub("music_disc[%._/]?", ""):gsub("records?[%./]", ""):gsub("^music[%./]", ""):gsub("[%./]music[%./]", " ")
        if short == "" then short = path end
        tracks[#tracks + 1] = { id = id, ns = ns, path = path, short = short, name = title(short), disc = disc and true or false }
      end
    end
  end
  table.sort(tracks, function(a, b)
    if a.disc ~= b.disc then return a.disc end
    if a.ns ~= b.ns then return a.ns == "minecraft" or (b.ns ~= "minecraft" and a.ns < b.ns) end
    return a.name < b.name
  end)
end

-- the disc's own item texture, if the mod keeps it in the usual place
local function icon(t)
  if icons[t.id] ~= nil then return icons[t.id] end
  local found = false
  if t.disc then
    local names = { "music_disc_" .. t.short, t.short .. "_music_disc", "record_" .. t.short, t.short, "disc_" .. t.short }
    for _, n in ipairs(names) do
      local path = t.ns .. ":textures/item/" .. n:gsub("[%./]", "_") .. ".png"
      local ok, tex = pcall(function()
        if not client.hasResource(path) then return nil end
        iconCount = iconCount + 1
        return textures:fromVanilla("pb_disc" .. iconCount, path)
      end)
      if ok and tex then found = tex break end
    end
  end
  icons[t.id] = found
  return found
end

local hues = { "#e5484d", "#f08020", "#f5c518", "#22b866", "#22d3ee", "#2f7cf6", "#8b5cf6", "#ec4899" }
local function disc(layer, t, x, y, d)
  local tex = icon(t)
  if tex then
    local size = tex:getDimensions()
    UI.image(layer, tex, 0, 0, size.x, size.x, x, y, d, d)
    return
  end
  local n = 0
  for i = 1, #t.id do n = n + t.id:byte(i) end
  UI.rect(layer, x, y, d, d, UI.col("#17181d"), 1, d / 2)
  UI.rect(layer + 1, x + d * 0.3, y + d * 0.3, d * 0.4, d * 0.4, UI.col(hues[n % #hues + 1]), 1, d * 0.2)
end

-- playback -------------------------------------------------------------------
-- Speaker mode: other players hear it through /playsound, which needs cheats or operator. That copy
-- stays where it started; only your own copy can follow you around
local function others(cmd)
  if cfg.musicSpeaker and now then P.cmd(cmd) end
end
local function broadcast()
  others(("playsound %s record @a[name=!%s,distance=..64] ~ ~ ~ 4"):format(now.id, player:getName()))
end
local function hush() others(("stopsound @a[name=!%s] record %s"):format(player:getName(), now and now.id or "")) end

local function stop()
  if sound then pcall(function() sound:stop() end) end
  if state == "playing" then hush() end
  sound, state = nil, "stopped"
end

local function play(t)
  stop()
  now = t
  local ok = pcall(function()
    sound = sounds[t.id]
    sound:setPos(player:getPos()):setVolume(1):setAttenuation(3)
    sound:play()
  end)
  if ok then
    state, age = "playing", 0
    broadcast()
    if cfg.musicSpeaker then P.speakerPing() end
  else P.toast("Can't play that sound"); sound = nil end
  P.redraw()
end

local function toggle()
  if state == "playing" then sound:pause(); state = "paused"; hush()
  elseif state == "paused" then sound:play(); state, age = "playing", 0; broadcast()
  elseif now then play(now) end
  P.redraw()
end

local function visible()
  local out = {}
  local q = S.page == "music" and S.input:lower() or ""
  for _, t in ipairs(tracks) do
    if (only == "all" or t.disc) and (q == "" or (t.name .. " " .. t.ns):lower():find(q, 1, true)) then out[#out + 1] = t end
  end
  return out
end

local function step(by)
  local list = visible()
  if #list == 0 then return end
  local at = 0
  for i, t in ipairs(list) do if t == now then at = i end end
  play(list[(at - 1 + by) % #list + 1])
end

local function randomDisc()
  local pool = {}
  for _, t in ipairs(tracks) do if t.disc and t ~= now then pool[#pool + 1] = t end end
  if #pool == 0 then P.toast("No other discs found") return end
  S.input, S.focus = "", false
  play(pool[math.random(#pool)])
  for i, t in ipairs(visible()) do
    if t == now then  -- bring it into view
      local page = P.pages.music
      page.scroll = math.max(0, (i - 3) * 24)
      page.target = page.scroll
    end
  end
  P.redraw()
end

function P.nowPlaying() return state == "playing" and now and now.name or nil end

function P.musicTick()
  if state ~= "playing" or not sound then return end
  age = age + 1
  sound:setPos(player:getPos())  -- the music comes with you
  if age > 60 and age % 20 == 0 and not sound:isPlaying() then  -- finished
    sound, state = nil, "stopped"
    P.redraw()
  end
  if S.page == "music" and S.t % 4 == 0 then P.redraw() end
end

-- screen ---------------------------------------------------------------------
P.pages.music = {
  enter = function() loadTracks(); P.pages.music.scroll, P.pages.music.target = 0, 0 end,
  draw = function()
    loadTracks()
    local page = P.pages.music
    UI.rect(0, 0, 0, 120, 256, UI.col("#0e0f12"), 1, 0)
    local list = visible()
    local bottom = S.focus and 172 or 196
    page.max = math.max(0, #list * 24 - (bottom - 60))
    UI.clip(0, 58, 120, bottom - 58)
    local first = math.max(1, math.floor((page.scroll or 0) / 24))
    for i = first, math.min(#list, first + 8) do
      local t = list[i]
      local y = 60 + (i - 1) * 24 - (page.scroll or 0)
      local id = "song" .. t.id
      if t == now or UI.hover == id then UI.rect(2, 4, y, 112, 22, UI.col("#23252d"), 1, 6) end
      disc(3, t, 7, y + 2, 18)
      UI.text(5, UI.fit(t.name, 84, 0.8), 30, y + 3, 0.8, t == now and "#1db954" or "#ffffff")
      UI.text(5, t.ns == "minecraft" and "Minecraft" or title(t.ns), 30, y + 13, 0.6, "#9a9eae")
      UI.hit(4, y, 112, 22, function() play(t) end, id)
    end
    UI.clip()
    if #list == 0 then UI.text(4, "No songs found", 60, 100, 0.8, "#9a9eae", "CENTER") end
    UI.rect(6, 0, 0, 120, 58, UI.col("#0e0f12"), 1, 0)
    UI.icon(8, "back", 3, 22, 12, 12, UI.col("#1db954"))
    UI.hit(0, 18, 20, 20, P.back, "back")
    UI.text(8, "Music", 60, 23, 1.2, "#ffffff", "CENTER", 1, true)
    P.button(7, "songkind", 92, 23, 24, 11, only == "all" and "All" or "Discs",
      function() only = only == "all" and "discs" or "all"; page.scroll, page.target = 0, 0 end, "#2a2d38")
    UI.rect(7, 6, 40, 72, 15, UI.col("#23252d"), 1, 7)
    UI.icon(8, "search", 10, 43.5, 8, 8, UI.col("#9a9eae"))
    UI.text(8, S.input == "" and "Search songs" or UI.fit(S.input, 54, 0.8), 22, 44, 0.8, S.input == "" and "#9a9eae" or "#ffffff")
    UI.hit(6, 40, 72, 15, function() S.focus = true; page.scroll, page.target = 0, 0; P.redraw() end, "songsearch")
    P.button(7, "randisc", 81, 40, 33, 15, "Random", randomDisc, "#1db954")
    if S.focus then
      P.keyboard(174)
    else
      -- the player
      UI.rect(7, 3, 196, 114, 48, UI.col("#1c1e26"), 1, 10)
      if now then
        disc(8, now, 8, 200, 20)
        UI.text(10, UI.fit(now.name, 80, 0.8), 32, 201, 0.8, "#ffffff")
        UI.text(10, state == "playing" and "Playing" or (state == "paused" and "Paused" or "Stopped"), 32, 211, 0.6, "#9a9eae")
      else
        UI.text(10, "Pick a song", 60, 205, 0.8, "#9a9eae", "CENTER")
      end
      local function ctl(id, x, d, color, draw, fn)
        if UI.hover == id then d = d + 2 end
        UI.rect(8, x - d / 2, 231 - d / 2, d, d, UI.col(color), 1, d / 2)
        draw(x)
        UI.hit(x - d / 2, 231 - d / 2, d, d, fn, id)
      end
      local white, black = UI.col("#ffffff"), UI.col("#000000")
      local function tri(x, dir, c) for k = 0, 2 do UI.rect(9, x + dir * (k * 1.5 - 2.5), 231 - (3.5 - k), 1.5, (3.5 - k) * 2, c, 1, 0) end end
      ctl("prevsong", 22, 14, "#2a2d38", function(x) UI.rect(9, x - 4, 227.5, 1.5, 7, white, 1, 0); tri(x + 1, -1, white) end,
        function() step(-1) end)
      ctl("rewind", 41, 14, "#2a2d38", function(x) tri(x - 2, -1, white); tri(x + 3, -1, white) end,
        function() if now then play(now) end end)
      ctl("playpause", 60, 18, "#ffffff", function(x)
        if state == "playing" then UI.rect(9, x - 3.5, 227, 2.5, 8, black, 1, 0); UI.rect(9, x + 1, 227, 2.5, 8, black, 1, 0)
        else tri(x + 0.5, 1, black) end
      end, toggle)
      ctl("nextsong", 79, 14, "#2a2d38", function(x) tri(x - 1, 1, white); UI.rect(9, x + 3, 227.5, 1.5, 7, white, 1, 0) end,
        function() step(1) end)
      P.button(8, "speaker", 90, 225, 25, 12, cfg.musicSpeaker and "All" or "Me", function()
        if state == "playing" then hush() end
        cfg.musicSpeaker = not cfg.musicSpeaker
        P.Store.saveCfg()
        if cfg.musicSpeaker and state == "playing" then broadcast() end
        if cfg.musicSpeaker then P.speakerPing() end
        P.toast(cfg.musicSpeaker and "Speaker on" or "Only you", cfg.musicSpeaker and "Others hear it (needs cheats)" or "")
      end, cfg.musicSpeaker and "#1db954" or "#2a2d38")
    end
    P.statusBar("#ffffff")
  end,
  enterKey = function() S.focus = false; P.redraw() end,
}
