-- Timer, Notes and Calculator
local P = require("core")
local UI, S, cfg, Store = P.UI, P.S, P.cfg, P.Store

-- Timer ---------------------------------------------------------------------
-- real time, not ticks, so lag doesn't stretch it
local timer = { set = 300, left = 300, running = false, ends = 0, ringing = 0, stopwatch = false,
  swBase = 0, swStart = 0, swRunning = false }
P.timer = timer

local function now() return client.getSystemTime() end
local function remaining()
  if timer.running then return math.max(0, (timer.ends - now()) / 1000) end
  return timer.left
end
local function elapsed() return (timer.swBase + (timer.swRunning and now() - timer.swStart or 0)) / 1000 end

local function clock(s, tenths)
  if tenths then  -- whole numbers only: Figura's Lua can't format decimals
    local t = math.floor(s * 10)
    return ("%02d:%02d.%d"):format(math.floor(t / 600), math.floor(t / 10) % 60, t % 10)
  end
  s = math.ceil(s)
  return ("%02d:%02d"):format(math.floor(s / 60), s % 60)
end

local function adjust(by)
  if timer.running then return end
  timer.set = math.max(5, math.min(99 * 60, timer.set + by))
  timer.left = timer.set
end

local function startStop()
  if timer.ringing > 0 then timer.ringing = 0; timer.left = timer.set
  elseif timer.running then timer.left, timer.running = remaining(), false
  else
    if timer.left <= 0 then timer.left = timer.set end
    timer.ends, timer.running = now() + timer.left * 1000, true
  end
  P.redraw()
end

function P.timerTick()
  if timer.running and now() >= timer.ends then
    timer.running, timer.left, timer.ringing = false, 0, 20 * 30
    P.toast("Timer done", "Tap to stop", function() timer.ringing = 0; timer.left = timer.set; P.go("timer") end)
  end
  if timer.ringing > 0 then
    if timer.ringing % 12 == 0 and cfg.sounds and player:isLoaded() then
      sounds:playSound("minecraft:block.note_block.bell", player:getPos(), 0.7, 1.6)
    end
    timer.ringing = timer.ringing - 1
    if timer.ringing == 0 then timer.left = timer.set; P.redraw() end
  end
  if P.showing("timer") and (timer.running or timer.swRunning or timer.ringing > 0) and S.t % 2 == 0 then P.redraw() end
end

P.pages.timer = {
  draw = function()
    P.background()
    local th = P.theme()
    P.button(2, "tmT", 8, 42, 50, 14, "Timer", function() timer.stopwatch = false end, not timer.stopwatch and P.accent() or th.card2,
      not timer.stopwatch and "#ffffff" or th.text)
    P.button(2, "tmS", 62, 42, 50, 14, "Stopwatch", function() timer.stopwatch = true end, timer.stopwatch and P.accent() or th.card2,
      timer.stopwatch and "#ffffff" or th.text)
    UI.rect(2, 8, 66, 104, 56, P.c("card"), 1, 14)
    if timer.stopwatch then
      UI.text(4, clock(elapsed(), true), 60, 85, 2.3, th.text, "CENTER")
      P.button(5, "swgo", 14, 150, 92, 20, timer.swRunning and "Stop" or "Start", function()
        if timer.swRunning then timer.swBase = timer.swBase + now() - timer.swStart else timer.swStart = now() end
        timer.swRunning = not timer.swRunning
      end, timer.swRunning and "#e5484d" or "#22b866")
      P.button(5, "swreset", 34, 178, 52, 16, "Reset", function() timer.swBase, timer.swStart, timer.swRunning = 0, now(), false end,
        th.card2, th.text)
    else
      local left = remaining()
      UI.text(4, clock(left), 60, 82, 2.8, timer.ringing > 0 and "#e5484d" or th.text, "CENTER")
      UI.rect(4, 18, 112, 84, 3, P.c("card2"), 1, 1.5)
      if left > 0 then UI.rect(5, 18, 112, 84 * math.min(1, left / timer.set), 3, UI.col(P.accent()), 1, 1.5) end
      local steps = { { "-1m", -60 }, { "-10s", -10 }, { "+10s", 10 }, { "+1m", 60 } }
      for i, s in ipairs(steps) do
        P.button(2, "adj" .. i, 8 + (i - 1) * 26.5, 128, 24, 14, s[1], function() adjust(s[2]) end, th.card2, th.text)
      end
      for i, m in ipairs({ 1, 5, 10, 30 }) do
        P.button(2, "pre" .. i, 8 + (i - 1) * 26.5, 146, 24, 14, m .. "m", function()
          timer.set, timer.left, timer.running, timer.ringing = m * 60, m * 60, false, 0
        end, th.card, th.text)
      end
      local label = timer.ringing > 0 and "Stop alarm" or (timer.running and "Pause" or "Start")
      P.button(5, "tmgo", 14, 172, 92, 20, label, startStop, (timer.running or timer.ringing > 0) and "#e5484d" or "#22b866")
      P.button(5, "tmreset", 34, 200, 52, 16, "Reset", function() timer.running, timer.ringing, timer.left = false, 0, timer.set end,
        th.card2, th.text)
    end
    P.header("Clock")
    P.statusBar()
  end,
}

-- Notes ---------------------------------------------------------------------
local notes, loaded = {}, false
P.notes = notes

local function load()
  if loaded then return end
  loaded = true
  for line in (Store.read("notes.txt") or ""):gmatch("[^\r\n]+") do
    notes[#notes + 1] = (line:gsub("\\(.)", function(c) return c == "n" and "\n" or c end))
  end
end

local function save()
  local out = {}
  for _, n in ipairs(notes) do
    if n:match("%S") then out[#out + 1] = (n:gsub("\\", "\\\\"):gsub("\n", "\\n"):gsub("\r", "")) end
  end
  Store.write("notes.txt", table.concat(out, "\n"))
end

local open = 1
local function openNote(i) P.closeElsewhere("note"); open = i; P.go("note") end

P.pages.notes = {
  draw = function()
    load()
    local page = P.pages.notes
    P.background()
    page.max = math.max(0, #notes * 30 - 196)
    UI.clip(0, 40, 120, 204)
    for i, n in ipairs(notes) do
      local y = 42 + (i - 1) * 30 - (page.scroll or 0)
      if y > 12 and y < 244 then
        local id = "note" .. i
        local first, rest = n:match("^%s*([^\n]*)\n?(.*)$")
        UI.rect(2, 5, y, 110, 27, P.c(UI.hover == id and "card2" or "card"), 1, 8)
        UI.text(4, UI.fit(first ~= "" and first or "New note", 98, 0.85), 11, y + 5, 0.85, P.theme().text)
        UI.text(4, UI.fit((rest or ""):gsub("\n", " "), 98, 0.7), 11, y + 16, 0.7, P.theme().sub)
        UI.hit(5, y, 110, 27, function() openNote(i) end, id)
      end
    end
    UI.clip()
    if #notes == 0 then UI.text(4, "Tap + to write a note", 60, 115, 0.8, P.theme().sub, "CENTER") end
    P.header("Notes")
    P.round(8, "newnote", 108, 28, 14, P.accent(), "plus", function() P.closeElsewhere("note"); table.insert(notes, 1, ""); openNote(1) end)
    P.statusBar()
  end,
}

P.pages.note = {
  enter = function()
    S.focus, S.input = true, notes[open] or ""
    P.pages.note.scroll, P.pages.note.target, P.pages.note.sure = 0, 0, false
  end,
  leave = function()
    if notes[open] then
      notes[open] = S.input
      if not S.input:match("%S") then table.remove(notes, open) end
      save()
    end
  end,
  enterKey = function() P.type("\n") end,
  draw = function()
    local page = P.pages.note
    if notes[open] and notes[open] ~= S.input then notes[open] = S.input; page.dirty = true end
    P.background()
    local bottom = S.focus and 172 or 238
    local lines = {}
    for part in (S.input .. "\n"):gmatch("([^\n]*)\n") do
      for _, l in ipairs(UI.wrap(part, 102, 0.8)) do lines[#lines + 1] = l end
    end
    local room = math.floor((bottom - 44) / 10)
    page.max = math.max(0, (#lines - room) * 10)
    local first = math.max(1, #lines - room + 1 - math.floor((page.scroll or 0) / 10))  -- newest lines stay in view
    local y = 44
    for i = first, math.min(#lines, first + room - 1) do
      UI.text(4, lines[i], 9, y, 0.8, P.theme().text)
      if i == #lines and S.focus and S.t % 20 < 10 then UI.mode = nil; UI.rect(5, 9.5 + UI.width(lines[i], 0.8), y - 1, 1, 10, UI.col(P.accent()), 1, 0); UI.mode = "zone" end
      y = y + 10
    end
    UI.hit(0, 40, 120, bottom - 40, function() S.focus = true end, "notebody")
    if S.focus then P.keyboard(174)
    else UI.text(4, "Click to type", 60, 242, 0.6, P.theme().sub, "CENTER") end
    P.header("Note")
    P.button(8, "delnote", 90, 22, 26, 12, page.sure and "Sure?" or "Delete", function()
      if not page.sure then page.sure = true return end
      table.remove(notes, open); open = 0; save(); P.back()
    end, "#e5484d")
    P.statusBar()
  end,
}

-- save while typing too, in case the game closes with a note open
function P.notesTick()
  if S.t % 40 == 0 and P.pages.note.dirty then P.pages.note.dirty = false; save() end
end

-- Calculator ----------------------------------------------------------------
local calc = { expr = "", result = nil }

-- up to 10 significant digits, written out by hand because Figura's Lua ignores "%.10g"
local function number(v)
  local a, sign = math.abs(v), v < 0 and "-" or ""
  if a >= 1e15 then return tostring(v) end
  local places, p = 9, 10
  while a >= p and places > 0 do places, p = places - 1, p * 10 end
  local unit = math.floor(10 ^ places)
  local n = math.floor(a * unit + 0.5)
  if n == 0 then return "0" end
  local whole = math.floor(n / unit)
  local frac = math.floor(n - whole * unit)
  local out = sign .. ("%d"):format(whole)
  if frac > 0 then out = out .. "." .. tostring(math.floor(unit + frac)):sub(2):gsub("0+$", "") end
  return out
end

local function evaluate(e)
  local nums, ops = {}, {}
  local i, expectNumber = 1, true
  while i <= #e do
    local c = e:sub(i, i)
    if expectNumber then
      local sign = 1
      if c == "-" then sign = -1; i = i + 1 end
      local n = e:match("^%d*%.?%d*", i)
      if not n or not tonumber(n) then break end
      i = i + #n
      local v = sign * tonumber(n)
      if e:sub(i, i) == "%" then v, i = v / 100, i + 1 end
      nums[#nums + 1], expectNumber = v, false
    else
      ops[#ops + 1], expectNumber, i = c, true, i + 1
    end
  end
  if #nums == 0 then return nil end
  while #ops >= #nums do ops[#ops] = nil end  -- ignore a trailing operator
  local terms, plus = { nums[1] }, {}
  for k, op in ipairs(ops) do  -- times and divide first
    local v = nums[k + 1]
    if op == "*" then terms[#terms] = terms[#terms] * v
    elseif op == "/" then
      if v == 0 then return "Error" end
      terms[#terms] = terms[#terms] / v
    else plus[#plus + 1] = op; terms[#terms + 1] = v end
  end
  local total = terms[1]
  for k, op in ipairs(plus) do total = op == "+" and total + terms[k + 1] or total - terms[k + 1] end
  if total ~= total or total == math.huge or total == -math.huge then return "Error" end
  return number(total)
end
P.evaluate = evaluate

local function press(k)
  if k == "C" then calc.expr, calc.result = "", nil
  elseif k == "back" then
    if calc.result then calc.result = nil else calc.expr = calc.expr:sub(1, -2) end
  elseif k == "=" then
    calc.result = evaluate(calc.expr)
  elseif k == "neg" then
    if calc.result and calc.result ~= "Error" then calc.expr, calc.result = calc.result, nil end
    local head, last = calc.expr:match("^(.-)(%-?[%d%.]+%%?)$")
    if last then
      if last:sub(1, 1) == "-" and (head == "" or head:match("[%+%-%*/]$")) then last = last:sub(2)
      elseif last:sub(1, 1) == "-" then head, last = head .. "-", "-" .. last:sub(2)
      else last = "-" .. last end
      calc.expr = head .. last
    end
  else
    local op = k:match("^[%+%-%*/%%]$")
    if calc.result then  -- carry on from the answer, or start fresh with a new number
      calc.expr = (op and calc.result ~= "Error") and calc.result or ""
      calc.result = nil
    end
    if #calc.expr >= 40 then return end
    if k == "%" then
      if not calc.expr:match("[%d%.]$") then return end
    elseif op then
      if calc.expr == "" then if k ~= "-" then return end
      elseif calc.expr:match("[%+%*/%-]$") then calc.expr = calc.expr:sub(1, -2) end
    elseif k == "." then
      if calc.expr:match("%d*%.%d*$") or calc.expr:match("%%$") then return end
      if not calc.expr:match("%d$") then calc.expr = calc.expr .. "0" end
    elseif calc.expr:match("%%$") then return end
    calc.expr = calc.expr .. k
  end
  P.redraw()
end
P.calcPress, P.calcState = press, calc

local layout = {
  { "C", "neg", "%", "/" }, { "7", "8", "9", "*" }, { "4", "5", "6", "-" }, { "1", "2", "3", "+" }, { "0", ".", "back", "=" },
}
local labels = { neg = "+/-", back = "del", ["*"] = "x", ["/"] = "÷" }

P.pages.calc = {
  enter = function() S.focus = true end,  -- so the real keyboard works too
  typed = function(c)
    c = (c == "x" or c == "X") and "*" or c
    if c:match("^[%d%.%+%-%*/%%=]$") then press(c) elseif c == "c" then press("C") end
  end,
  erase = function() press("back") end,
  enterKey = function() press("=") end,
  draw = function()
    P.background()
    local th = P.theme()
    local shown = calc.expr:gsub("%*", "x")
    local chars = UI.chars(shown)
    while #chars > 0 and UI.width(table.concat(chars), 1) > 104 do table.remove(chars, 1) end
    UI.text(4, table.concat(chars), 112, 52, 1, th.sub, "RIGHT")
    local big = calc.result or ""
    UI.hit(0, 40, 120, 54, function() S.focus = true end, "display")  -- turns the real keyboard back on
    UI.text(4, big, 112, 70, #big > 9 and 1.3 or 2.2, th.text, "RIGHT")
    for r, row in ipairs(layout) do
      for c, k in ipairs(row) do
        local x, y = 6 + (c - 1) * 27.5, 96 + (r - 1) * 29
        local colour = c == 4 and P.accent() or (r == 1 and th.card2 or th.card)
        P.button(2, "calc" .. k, x, y, 25.5, 26, labels[k] or k, function() press(k) end, colour, c == 4 and "#ffffff" or th.text, 9)
      end
    end
    P.header("Calculator")
    P.statusBar()
  end,
}
