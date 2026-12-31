-- Shared state, navigation and widgets
local UI = require("ui")
local Store = require("store")
local P = { UI = UI, Store = Store, pages = {} }
local cfg = Store.cfg
P.cfg = cfg

P.S = { out = false, using = false, page = "home", stack = {}, anim = 1, dirty = true, focus = false,
  input = "", toast = nil, toastT = 0, call = nil, t = 0, side = 2, drawer = false, drawerT = 0,
  -- the second window of an unfolded Duo. The fields above are always the one you touched last
  other = { page = "home", stack = {}, anim = 1, focus = false, input = "" } }
local S = P.S

-- split screen ----------------------------------------------------------------
local PANE = { "page", "stack", "anim", "focus", "input", "shift", "symbols" }
function P.swapPane()
  local o = S.other
  for _, k in ipairs(PANE) do S[k], o[k] = o[k], S[k] end
  S.side = 3 - S.side
end
local function twoUp() return cfg.model == "duo" and S.unfolded and S.multi end
function P.showing(name) return S.page == name or (twoUp() and S.other.page == name) or false end
-- run fn in whichever window is showing this page
function P.inPane(name, fn)
  if S.page == name then fn() return true end
  if twoUp() and S.other.page == name then P.swapPane(); fn(); P.swapPane() return true end
  return false
end
-- an app is only ever open once: close it in the other window before it opens in this one
function P.closeElsewhere(name)
  if S.other.page == name then P.swapPane(); P.home(); P.swapPane() end
end
-- split screen on or off; corner is 1 (bottom left) or 2 (bottom right)
function P.setMulti(on, corner)
  if on then
    S.side = corner          -- your app moves to that side, home opens on the other
  elseif corner ~= S.side then
    P.swapPane()             -- the window on that side fills the screen
  end
  if S.other.page ~= "home" then P.swapPane(); P.home(); P.swapPane() end
  S.multi, S.drawer, S.hl = on, false, nil
  P.redraw()
end

function P.setUnfolded(on)
  if on == (S.unfolded == true) then return end
  -- folding keeps the app you have open, even if you touched the home screen last
  if not on and S.page == "home" and S.other.page ~= "home" then P.swapPane() end
  if S.multi then S.multi = false; if S.other.page ~= "home" then P.swapPane(); P.home(); P.swapPane() end end
  S.unfolded, S.side, S.drawer, S.hl = on, 2, false, nil
  P.redraw()
end

P.themes = {
  { name = "Dark",  bg = "#101116", card = "#1d1f27", card2 = "#2a2d38", text = "#f4f5f8", sub = "#9a9eae" },
  { name = "Light", bg = "#f2f3f7", card = "#ffffff", card2 = "#e2e4ec", text = "#15161a", sub = "#6d7080" },
}
P.accents = { { "Blue", "#2f7cf6" }, { "Violet", "#8b5cf6" }, { "Pink", "#ec4899" }, { "Green", "#22b866" }, { "Orange", "#f08020" }, { "Red", "#e5484d" } }
P.fonts = { { "Default", "minecraft:default" }, { "Smooth", "minecraft:uniform" }, { "Runes", "minecraft:illageralt" } }
P.bodies = { { "Silver", "#ffffff" }, { "Graphite", "#5b5e68" }, { "Gold", "#ffdc9e" }, { "Ocean", "#86aee8" }, { "Blush", "#f7b4c8" }, { "Blue", "#2463ff" } }

function P.theme() return P.themes[cfg.theme] or P.themes[1] end
function P.accent() return (P.accents[cfg.accent] or P.accents[1])[2] end
function P.c(name) return UI.col(P.theme()[name]) end

function P.redraw() S.dirty = true end

function P.click(pitch)
  if cfg.sounds and player:isLoaded() then sounds:playSound("minecraft:ui.button.click", player:getPos(), 0.12, pitch or 1.8) end
end

function P.go(page, keep)
  S.drawer = false
  if S.page == page then return end  -- never stack a page on itself, or Back can't close it
  if page ~= "home" then P.closeElsewhere(page) end
  if not keep then S.stack[#S.stack + 1] = S.page end
  local old = P.pages[S.page]
  if old and old.leave then old.leave() end
  S.page, S.anim, S.focus, S.input = page, 0, false, ""
  local new = P.pages[page]
  if new and new.enter then new.enter() end
  P.redraw()
end

function P.back()
  local p = table.remove(S.stack) or "home"
  P.go(p, true)
end

function P.home() S.stack = {}; P.go("home", true) end

function P.toast(title, body, fn)
  S.toast, S.toastT = { title = title, body = body or "", fn = fn }, 100
  P.redraw()
  if not S.out then host:setActionbar('{"text":"Pebble: ' .. title:gsub('["\\]', "") .. '"}', false) end
end

function P.cmd(c)
  local ok = pcall(function() host:sendChatCommand(c) end)
  if not ok then P.toast("Commands blocked", "Allow Chat Messages in Figura") end
end

-- widgets ---------------------------------------------------------------
function P.background()
  UI.rect(0, 0, 0, 120, 256, P.c("bg"), 1, 0)
end

function P.header(title, noBack)
  UI.rect(6, 0, 0, 120, 40, P.c("bg"), 1, 0)
  if not noBack then
    UI.icon(8, "back", 3, 22, 12, 12, UI.col(P.accent()))
    UI.hit(0, 18, 20, 20, P.back, "back")
  end
  UI.text(8, UI.fit(title, 80, 1.2, true), 60, 23, 1.2, P.theme().text, "CENTER", 1, true)
end

function P.button(layer, id, x, y, w, h, label, fn, colorHex, textHex, r)
  local hot = UI.hover == id
  UI.rect(layer, x, y + (hot and -0.5 or 0), w, h, UI.col(colorHex or P.accent()), hot and 1 or 0.92, r or h / 2)
  UI.text(layer + 1, label, x + w / 2, y + h / 2 - 3.5 + (hot and -0.5 or 0), 0.85, textHex or "#ffffff", "CENTER")
  UI.hit(x, y, w, h, fn, id)
end

function P.round(layer, id, cx, cy, d, color, icon, fn, iconColor)
  if UI.hover == id then d = d + 2 end
  UI.rect(layer, cx - d / 2, cy - d / 2, d, d, UI.col(color), 1, d / 2)
  local i = d * 0.55
  UI.icon(layer + 1, icon, cx - i / 2, cy - i / 2, i, i, UI.col(iconColor or "#ffffff"))
  UI.hit(cx - d / 2, cy - d / 2, d, d, fn, id)
end

-- a contact's picture: a photo of their head (see heads.lua), or their initial until it's ready
function P.avatar(layer, name, x, y, d)
  local hues = { "#f87171", "#fb923c", "#eab308", "#4ade80", "#22d3ee", "#60a5fa", "#a78bfa", "#f472b6" }
  local n = 0
  for i = 1, #name do n = n + name:byte(i) end
  local head = P.heads and P.heads.get(name)
  if head then
    UI.rect(layer, x, y, d, d, UI.col("#2a2d38"), 1, d / 5)
    local size = head:getDimensions()
    UI.image(layer + 1, head, 0, 0, size.x, size.y, x, y, d, d)
    return
  end
  UI.rect(layer, x, y, d, d, UI.col(hues[n % #hues + 1]), 1, d / 2)
  local s = d / 15
  UI.text(layer + 1, name:sub(1, 1):upper(), x + d / 2 + 0.5, y + d / 2 - 3.5 * s, s, "#ffffff", "CENTER")
end

-- scrolling: page.scroll is the current offset, page.target where it glides to
function P.scrollBy(page, d, max)
  page.target = math.max(0, math.min((page.target or 0) + d, math.max(0, max or page.max or 0)))
end

function P.onlineNames()
  local names, seen = {}, {}
  local function add(n)
    if type(n) == "string" and n:match("^[%w_]+$") and not seen[n] and n ~= player:getName() then seen[n] = true; names[#names + 1] = n end
  end
  pcall(function() for _, n in pairs(client.getTabList().players) do add(n) end end)
  pcall(function() for n in pairs(world.getPlayers()) do add(n) end end)
  table.sort(names, function(a, b) return a:lower() < b:lower() end)
  return names
end

return P
