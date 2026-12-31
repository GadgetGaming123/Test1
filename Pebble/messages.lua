local P = require("core")
local UI, S, Store = P.UI, P.S, P.Store

local function contactAdd(name)
  for _, n in ipairs(Store.contacts) do if n:lower() == name:lower() then return n end end
  table.insert(Store.contacts, 1, name)
  Store.saveContacts()
  return name
end

local function canonical(name)  -- match the spelling already in history
  for k in pairs(Store.history) do if k:lower() == name:lower() then return k end end
  return name
end

local archived
local function isArchived(name)
  if not archived then
    archived = {}
    for n in (Store.read("archived.txt") or ""):gmatch("[%w_]+") do archived[n:lower()] = true end
  end
  return archived[name:lower()] == true
end
local function setArchived(name, on)
  if isArchived(name) == on then return end
  archived[name:lower()] = on or nil
  local out = {}
  for n in pairs(archived) do out[#out + 1] = n end
  Store.write("archived.txt", table.concat(out, "\n"))
end

local function place(text) return text:match("^%[Pebble%] location (%-?%d+) (%-?%d+) (%-?%d+) ?(%S*)") end
local function preview(text) return place(text) and "Location shared" or text end

local function shareLocation()
  if not S.peer then return end
  local p = player:getPos()
  local text = ("[Pebble] location %d %d %d %s"):format(math.floor(p.x), math.floor(p.y), math.floor(p.z), world.getDimension())
  P.cmd("msg " .. S.peer .. " " .. text)
  Store.add(S.peer, true, text)
  P.pages.chat.target = 0
  P.redraw()
end

local function openChat(name)
  S.peer = canonical(contactAdd(name))
  S.unread = S.unread or {}
  S.unread[S.peer] = nil
  P.pages.chat.scroll, P.pages.chat.target = 0, 0
  P.go("chat", S.page == "addcontact")
end

P.openChat = openChat

P.pages.messages = {
  draw = function()
    local page = P.pages.messages
    P.background()
    local shown, hidden = {}, 0
    for _, n in ipairs(Store.contacts) do
      if isArchived(n) == (page.archive or false) then shown[#shown + 1] = n end
      if isArchived(n) then hidden = hidden + 1 end
    end
    local extra = (page.archive or hidden > 0) and 1 or 0
    page.max = math.max(0, (#shown + extra) * 30 - 200)
    UI.clip(0, 40, 120, 206)
    if extra == 1 then
      local y = 42 + #shown * 30 - (page.scroll or 0)
      P.button(2, "archview", 20, y + 6, 80, 15, page.archive and "Back to chats" or ("Archived (" .. hidden .. ")"),
        function() page.archive = not page.archive; page.scroll, page.target = 0, 0 end, P.theme().card2, P.theme().text)
    end
    for i, n in ipairs(shown) do
      local y = 42 + (i - 1) * 30 - (page.scroll or 0)
      if y > 12 and y < 246 then
        local id = "c" .. n
        local list = Store.history[canonical(n)]
        local last = list and list[#list]
        UI.rect(2, 4, y, 112, 27, P.c(UI.hover == id and "card2" or "card"), 1, 8)
        P.avatar(3, n, 8, y + 4, 19)
        UI.text(4, UI.fit(n, 62, 0.85), 31, y + 5, 0.85, P.theme().text)
        UI.text(4, UI.fit(last and ((last.out and "You: " or "") .. preview(last.text)) or "No messages yet", 62, 0.7), 31, y + 16, 0.7, P.theme().sub)
        if S.unread and S.unread[canonical(n)] then UI.rect(5, 90, y + 5, 6, 6, UI.col(P.accent()), 1, 3) end
        UI.hit(4, y, 112, 27, function() openChat(n) end, id)
        -- the little box files the chat away (or brings it back)
        local aid = "arch" .. n
        UI.rect(5, 98, y + 6, 15, 15, P.c(UI.hover == aid and "sub" or "card2"), 1, 4)
        UI.rect(6, 100.5, y + 9, 10, 2.5, P.c("text"), 1, 0.5)
        UI.rect(6, 101.5, y + 12.5, 8, 5.5, P.c("text"), 1, 0.5)
        UI.rect(7, 104, y + 14, 3, 1, P.c("card2"), 1, 0)
        UI.hit(98, y + 6, 15, 15, function()
          setArchived(n, not isArchived(n))
          P.toast(isArchived(n) and "Archived" or "Moved back", n)
          P.redraw()
        end, aid)
      end
    end
    UI.clip()
    if #Store.contacts == 0 then
      UI.text(4, "No conversations", 60, 115, 0.9, P.theme().text, "CENTER")
      UI.text(4, "Tap + to add a player", 60, 128, 0.7, P.theme().sub, "CENTER")
    end
    P.header(page.archive and "Archived" or "Messages")
    P.round(8, "add", 108, 28, 14, P.accent(), "plus", function() P.go("addcontact") end)
    P.statusBar()
  end,
}

P.pages.addcontact = {
  enter = function() S.focus = true; P.pages.addcontact.scroll, P.pages.addcontact.target = 0, 0 end,
  draw = function()
    local page = P.pages.addcontact
    P.background()
    local q = S.input:lower()
    local list, seen = {}, {}
    local function add(n, note)
      if not seen[n:lower()] and n:lower():find(q, 1, true) then seen[n:lower()] = true; list[#list + 1] = { n, note } end
    end
    for _, n in ipairs(P.onlineNames()) do add(n, "online") end
    for n in pairs(Store.history) do add(n, "in history") end
    if S.input:match("^[%w_]+$") and #S.input >= 3 and not seen[q] then list[#list + 1] = { S.input, "add by name" } end
    page.first = list[1] and list[1][1]
    page.max = math.max(0, #list * 24 - 180)
    UI.clip(0, 60, 120, 186)
    for i, e in ipairs(list) do
      local y = 61 + (i - 1) * 24 - (page.scroll or 0)
      if y > 36 and y < 246 then
        local id = "a" .. e[1]
        UI.rect(2, 5, y, 110, 22, P.c(UI.hover == id and "card2" or "card"), 1, 7)
        P.avatar(3, e[1], 9, y + 3.5, 15)
        UI.text(4, UI.fit(e[1], 80, 0.8), 29, y + 3, 0.8, P.theme().text)
        UI.text(4, e[2], 29, y + 12.5, 0.6, P.theme().sub)
        UI.hit(5, y, 110, 22, function() openChat(e[1]) end, id)
      end
    end
    UI.clip()
    P.header("New chat")
    UI.rect(7, 6, 42, 108, 15, P.c("card2"), 1, 7)
    UI.icon(8, "search", 10, 45.5, 8, 8, P.c("sub"))
    UI.text(8, S.input == "" and "Search players" or S.input, 22, 46, 0.8, S.input == "" and P.theme().sub or P.theme().text)
    P.statusBar()
  end,
  enterKey = function() local f = P.pages.addcontact.first; if f then openChat(f) end end,
}

local function send()
  local text = S.input:gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" or not S.peer then return end
  P.cmd("msg " .. S.peer .. " " .. text)
  Store.add(S.peer, true, text)
  S.input = ""
  P.pages.chat.target = 0
  P.redraw()
end

local keys = { "qwertyuiop", "asdfghjkl", "zxcvbnm" }
local syms = { "1234567890", "!?.,'-:;(", "@#&*/+=" }
function P.keyboard(top)
  local set = S.symbols and syms or keys
  local mode = UI.mode
  UI.mode = "grid"
  UI.rect(7, 0, top, 120, 256 - top, P.c("card"), 1, 0)
  local function key(id, x, y, w, label, fn, icon)
    local hot = UI.hover == id or (S.pressed == id and S.pressedT > 0)
    UI.rect(8, x, y, w, 15, P.c(hot and "sub" or "card2"), 1, 3)
    if icon then UI.icon(9, icon, x + w / 2 - 4.5, y + 3, 9, 9, P.c("text"))
    else UI.text(9, label, x + w / 2, y + 4, 0.8, P.theme().text, "CENTER") end
    UI.hit(x, y, w, 15, fn, id)
  end
  for r, row in ipairs(set) do
    local n = #row
    local x = (120 - n * 11.6) / 2
    local y = top + 4 + (r - 1) * 17
    for i = 1, n do
      local ch = row:sub(i, i)
      if S.shift and not S.symbols then ch = ch:upper() end
      key("k" .. row:sub(i, i), x + (i - 1) * 11.6 + 0.6, y, 10.4, ch, function() P.type(ch) end)
    end
    if r == 3 then
      key("kshift", 2, y, 14, "", function() S.shift = not S.shift end, "shift")
      key("kback", 104, y, 14, "", function() P.backspace() end, "backspace")
    end
  end
  local y = top + 55
  key("ksym", 3, y, 24, S.symbols and "abc" or "123", function() S.symbols = not S.symbols end)
  key("kspace", 30, y, 60, "space", function() P.type(" ") end)
  local enter = S.page == "chat" and "send" or (S.page == "note" and "line" or "done")
  key("kenter", 93, y, 24, enter, function() P.enter() end)
  UI.mode = mode
end

function P.type(c)
  local page = P.pages[S.page]
  if page.typed then page.typed(c) return end
  local limit = S.page == "chat" and (250 - #(S.peer or "") - 5) or (S.page == "note" and 600 or 16)
  if #S.input + #c <= limit then
    S.input = S.input .. c
    S.pressed, S.pressedT = "k" .. (c == " " and "space" or c:lower()), 3
    if S.shift then S.shift = false end
    P.click(2)
    P.redraw()
  end
end

function P.backspace()
  local page = P.pages[S.page]
  if page.erase then page.erase() return end
  local t = UI.chars(S.input)
  t[#t] = nil
  S.input = table.concat(t)
  P.redraw()
end

function P.enter()
  if S.page == "chat" then send()
  elseif P.pages[S.page].enterKey then P.pages[S.page].enterKey() end
end

P.pages.chat = {
  enter = function() S.focus = true end,
  draw = function()
    local page = P.pages.chat
    local W = UI.PW
    UI.rect(0, 0, 0, W, 256, P.c("bg"), 1, 0)
    local kb = S.focus and 174 or 256
    local barTop = kb - 20 - (S.focus and 0 or 10)
    local list = Store.history[S.peer] or {}
    -- lay out newest first, from the input bar upwards
    local y = barTop - 4 + (page.scroll or 0)
    local i, lastDay = #list, nil
    UI.clip(0, 40, W, barTop - 40)
    while i >= 1 and y > 40 do
      local m = list[i]
      page.cache = page.cache or setmetatable({}, { __mode = "k" })
      local c = page.cache[m]
      if not c or c.font ~= UI.font then
        local x, y, z = place(m.text)
        c = { font = UI.font, lines = x and { "Location", x .. ", " .. y .. ", " .. z, " " } or UI.wrap(m.text, 76, 0.75), w = x and 60 or 0 }
        for _, l in ipairs(c.lines) do c.w = math.max(c.w, UI.width(l, 0.75)) end
        page.cache[m] = c
      end
      local h = #c.lines * 8 + 6
      y = y - h
      if y < barTop then
        local x = m.out and (W - 14 - c.w) or 5
        UI.rect(2, x, y, c.w + 9, h, m.out and UI.col(P.accent()) or P.c("card2"), 1, 6)
        for n, l in ipairs(c.lines) do UI.text(4, l, x + 4.5, y + 3.5 + (n - 1) * 8, 0.75, m.out and "#ffffff" or P.theme().text) end
        local lx, ly, lz, dim = place(m.text)
        if lx and not m.out then
          local id, peer = "go" .. i, S.peer
          UI.rect(5, x + 4, y + h - 11, c.w + 1, 9, UI.col(UI.hover == id and "#2fd97a" or "#22b866"), 1, 3)
          UI.text(6, "Directions", x + 4.5 + c.w / 2, y + h - 10, 0.7, "#ffffff", "CENTER")
          UI.hit(x + 4, y + h - 11, c.w + 1, 9, function()
            if dim ~= "" and dim ~= world.getDimension() then P.toast("Other dimension", dim) return end
            P.startNavigation(peer, { x = tonumber(lx) + 0.5, y = tonumber(ly), z = tonumber(lz) + 0.5 })
            P.go("maps")
          end, id)
        end
      end
      y = y - 3
      local day = m.t:sub(1, 10)
      if i == 1 or list[i - 1].t:sub(1, 10) ~= day then
        y = y - 10
        UI.text(4, day .. "  " .. m.t:sub(12, 16), W / 2, y + 1, 0.6, P.theme().sub, "CENTER")
      end
      i = i - 1
    end
    local hidden = math.max(0, 44 - y)
    page.max = i >= 1 and (page.scroll or 0) + 200 or (page.scroll or 0) + hidden
    if #list == 0 then UI.text(4, "Say hello", W / 2, 100, 0.8, P.theme().sub, "CENTER") end
    UI.clip()
    -- input bar
    UI.rect(6, 0, barTop, W, kb - barTop, P.c("bg"), 1, 0)
    UI.rect(7, 5, barTop + 2, W - 28, 16, P.c("card2"), 1, 8)
    local shown = UI.chars(S.input)
    while #shown > 0 and UI.width(table.concat(shown), 0.75) > W - 40 do table.remove(shown, 1) end
    local text = table.concat(shown)
    UI.text(8, S.input == "" and "Message" or text, 11, barTop + 7, 0.75, S.input == "" and P.theme().sub or P.theme().text)
    if S.focus and S.t % 20 < 10 then
      local cx = 11 + (S.input == "" and 0 or UI.width(text, 0.75) + 0.5)
      UI.rect(9, cx, barTop + 5, 1, 10, UI.col(P.accent()), 1, 0)
    end
    UI.hit(5, barTop + 2, W - 28, 16, function() S.focus = true; P.redraw() end, "input")
    P.round(8, "send", W - 12, barTop + 10, 16, P.accent(), "send", send)
    if S.focus then P.keyboard(kb) end
    UI.mode = "zone"
    P.header(S.peer and UI.fit(S.peer, 56, 1.2, true) or "Chat")
    P.round(8, "chatcall", 108, 28, 14, "#22b866", "call", function() P.startCall(S.peer) end)
    -- send where you are
    local d = UI.hover == "share" and 16 or 14
    UI.rect(8, 90 - d / 2, 28 - d / 2, d, d, UI.col(P.accent()), 1, d / 2)
    UI.rect(9, 87, 23.5, 6, 6, UI.col("#ffffff"), 1, 3)
    UI.rect(9, 89, 29.5, 2, 3.5, UI.col("#ffffff"), 1, 1)
    UI.rect(10, 89, 25.5, 2, 2, UI.col(P.accent()), 1, 1)
    UI.hit(83, 21, 14, 14, shareLocation, "share")
    P.statusBar()
  end,
}

-- incoming chat parsing -----------------------------------------------------
local patterns = {
  { "([%w_]+) whispers to you: (.*)$", false },
  { "^You whisper to ([%w_]+): (.*)$", true },
  { "^%[([%w_]+) %-> [Mm]e%]:? (.*)$", false },
  { "^%[[Mm]e %-> ([%w_]+)%]:? (.*)$", true },
}

function P.onChat(message, raw)
  if type(message) ~= "string" then return end
  if P.mapsChat and P.mapsChat(message) then return false end
  if raw and raw:find("message.voicechat.invite", 1, true) then
    local id, pass = raw:match('voicechat join ([%x%-]+) ?([^"\\]*)')
    local name = message:match("([%w_]+)%]? invited you")
    if id and name then
      if pass == "" then pass = raw:match('voicechat join [%x%-]+ \\"(.-)\\"') end
      S.incoming = { name = name, join = "voicechat join " .. id .. (pass and (' "' .. pass .. '"') or "") }
      if S.out then P.go("incoming") else P.toast("Call from " .. name, "Take out your phone") end
    end
    return
  end
  if message:sub(1, 1) == "<" then return end  -- ordinary player chat can't spoof a whisper
  if S.call and (S.call.state == "calling" or (S.call.state == "ringing" and S.call.polls == 0)) and (message:find("Unknown or incomplete command", 1, true)
      or (raw and raw:find("command.unknown.command", 1, true))) then
    S.call.state, S.call.inviteIn = "manual", nil
    host:setClipboard("Call " .. player:getName())
    P.toast("Call mod not loaded", "Make an Open group (G)")
    return
  end
  if message:find("not in a group", 1, true) and S.call then
    S.call.state = "manual"
    host:setClipboard("Call " .. player:getName())
    P.toast("Group not created", "Make an Open group (G)")
    return
  end
  for _, p in ipairs(patterns) do
    local name, text = message:match(p[1])
    if name then
      name = canonical(name)
      if Store.add(name, p[2], text) and not p[2] then
        setArchived(name, false)
        text = preview(text)
        S.unread = S.unread or {}
        if not (P.showing("chat") and S.peer == name and S.out) then
          S.unread[name] = true
          P.toast(name, text, function() openChat(name) end)
          if not S.out then  -- the phone is away: say what it was above the hotbar
            local line = ("Pebble: " .. name .. ": " .. text):gsub("[%c]", " "):gsub("\\", "\\\\"):gsub('"', '\\"')
            host:setActionbar('{"text":"' .. line .. '"}', false)
          end
          if P.cfg.sounds and player:isLoaded() then sounds:playSound("minecraft:block.note_block.bell", player:getPos(), 0.4, 1.6) end
        end
      end
      P.redraw()
      if S.out then return false end  -- the phone has it, so keep it out of the chat
      return
    end
  end
end

function P.unreadCount()
  local n = 0
  for _ in pairs(S.unread or {}) do n = n + 1 end
  return n
end

-- when the phone comes out, bring back the banner for anything that arrived while it was away
function P.showUnread()
  local first = next(S.unread or {})
  if not first then return end
  local list = Store.history[first]
  local last = list and list[#list]
  local n = P.unreadCount()
  P.toast(n > 1 and (n .. " unread chats") or first, n > 1 and "Tap to open Messages" or (last and last.text),
    function() if n > 1 then P.go("messages") else openChat(first) end end)
end
