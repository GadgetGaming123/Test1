-- Persistent data. pebble_shared and pebble_shots are junctions made by Setup (plain folders otherwise)
local Store = { SHARED = "pebble_shared", SHOTS = "pebble_shots" }
Store.cfg = { theme = 1, accent = 1, wall = 1, lockwall = 2, font = 1, clock24 = true, sounds = true,
  lock = true, ftRate = 2, size = 1, nudgeX = 0, nudgeY = 0, body = 1, photoWall = "", appOrder = "", model = "classic", musicSpeaker = false, photoFull = false }
Store.history, Store.contacts, Store.dirty = {}, {}, false

local function path(n) return Store.SHARED .. "/" .. n end
local function read(n)
  local ok, s = pcall(function()
    if file:exists(path(n)) then return file:readString(path(n)) end
  end)
  return ok and s or nil
end
local function write(n, s) pcall(function() file:writeString(path(n), s) end) end
local function clean(s) return (s:gsub("[\t\r\n]", " ")) end

function Store.now()
  local d = client.getDate()
  return ("%04d-%02d-%02d %02d:%02d:%02d"):format(d.year, d.month, d.day, d.hour, d.minute, d.second)
end

local function secs(t) local h, m, s = t:match(" (%d+):(%d+):(%d+)"); return h and (h * 3600 + m * 60 + s) or 0 end

function Store.add(peer, out, text, t)
  t = t or Store.now()
  local list = Store.history[peer]
  if not list then list = {}; Store.history[peer] = list end
  for i = #list, math.max(1, #list - 30), -1 do
    local m = list[i]
    if m.out == out and m.text == text and m.t:sub(1, 10) == t:sub(1, 10) and math.abs(secs(m.t) - secs(t)) <= 5 then return false end
  end
  list[#list + 1] = { t = t, out = out, text = text }
  Store.dirty = true
  return true
end

local function parseHistory(s)
  for line in (s or ""):gmatch("[^\r\n]+") do
    local t, dir, peer, text = line:match("^([^\t]+)\t([<>])\t([^\t]+)\t(.*)$")
    if t then
      local list = Store.history[peer] or {}
      Store.history[peer] = list
      list[#list + 1] = { t = t, out = dir == ">", text = text }
    end
  end
end

local function tidy()  -- sort and drop near-identical duplicates after an import
  for peer, list in pairs(Store.history) do
    table.sort(list, function(a, b) return a.t < b.t end)
    local out = {}
    for _, m in ipairs(list) do
      local dup = false
      for i = #out, math.max(1, #out - 8), -1 do
        local o = out[i]
        if o.out == m.out and o.text == m.text and o.t:sub(1, 10) == m.t:sub(1, 10) and math.abs(secs(o.t) - secs(m.t)) <= 5 then dup = true end
      end
      if not dup then out[#out + 1] = m end
    end
    Store.history[peer] = out
  end
end

function Store.saveHistory()
  local out = {}
  for peer, list in pairs(Store.history) do
    for _, m in ipairs(list) do out[#out + 1] = m.t .. "\t" .. (m.out and ">" or "<") .. "\t" .. peer .. "\t" .. clean(m.text) end
  end
  write("history.tsv", table.concat(out, "\n"))
  Store.dirty = false
end

Store.read, Store.write = read, write

function Store.saveContacts() write("contacts.txt", table.concat(Store.contacts, "\n")) end

function Store.saveCfg()
  local out = {}
  for k, v in pairs(Store.cfg) do out[#out + 1] = k .. "=" .. tostring(v) end
  write("settings.txt", table.concat(out, "\n"))
end

function Store.load()
  pcall(function()
    file:mkdirs(Store.SHARED); file:mkdirs(Store.SHOTS)
    file:mkdirs(Store.SHARED .. "/mini"); file:mkdirs(Store.SHARED .. "/view")
  end)
  for k, v in (read("settings.txt") or ""):gmatch("([%w_]+)=([^\r\n]*)") do
    local d = Store.cfg[k]
    if type(d) == "number" then Store.cfg[k] = tonumber(v) or d
    elseif type(d) == "boolean" then Store.cfg[k] = v == "true"
    elseif d ~= nil then Store.cfg[k] = v end
  end
  for name in (read("contacts.txt") or ""):gmatch("[%w_]+") do Store.contacts[#Store.contacts + 1] = name end
  parseHistory(read("history.tsv"))
  local imp = read("import.tsv")
  if imp then
    parseHistory(imp)
    tidy()
    Store.saveHistory()
    pcall(function() file:delete(path("import.tsv")) end)
  end
end

return Store
