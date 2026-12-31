-- 14x14 pixel versions of the app icons
local UI = require("ui")
local atlas = require("atlas")
local tex = textures["phone.ui"]
local N = 14
local pal = { k="#1b1c22",w="#f4f5f8",o="#f08020",g="#8fd18a",u="#7ab8f5",r="#e5484d",c="#fdf8e1",y="#f5c518",s="#a8a291",d="#2a2d38",m="#cfe8d5",l="#d8dae2",G="#1db954",e="#0b2e16",b="#8b5a2b" }
-- icons that were drawn from shapes, redrawn pixel by pixel
local art = {
  timer = "...kkkkkkkk... ..kkkkkkkkkk.. .kkkwwwwwwkkk. kkkwwwkkwwwkkk kkwwwwkkwwwwkk kkwwwwkkwwwwkk kkwwwwkkooowkk kkwwwwkkooowkk kkwwwwwwwwwwkk kkwwwwwwwwwwkk kkkwwwwwwwwkkk .kkkwwwwwwkkk. ..kkkkkkkkkk.. ...kkkkkkkk...",
  maps = "...guuggggg... ..gguugggggg.. .ggguuggrrrrg. gggguugrrrrrrg gggguugrrwwrrg gggguugrrwwrrg gggguugrrrrrrg gggguuggrrrrgg wwwwuuwwwrrwww wwwwuuwwwrrwww gggguugggggggg .ggguuggggggg. ..gguugggggg.. ...guuggggg...",
  notes = "...yyyyyyyy... ..yyyyyyyyyy.. .yyyyyyyyyyyy. yyyyyyyyyyyyyy cccccccccccccc cccccccccccccc cccssssssssccc cccccccccccccc cccssssssssccc cccccccccccccc cccssssssssccc .cccccccccccc. ..cccccccccc.. ...cccccccc...",
  calc = "...dddddddd... ..dddddddddd.. .ddmmmmmmmmdd. dddmmmmmmmmddd dddmmmmmmmmddd dddddddddddddd dddlldlldooddd dddddddddddddd dddlldlldooddd dddddddddddddd dddlldlldooddd .dddddddddddd. ..dddddddddd.. ...dddddddd...",
  music = "...GGGGGGGG... ..GGGGGGGGGG.. .GGGGGGGGGGGG. GGGGGGGGGGGGGG GGGeeeeeeeeGGG GGGGGGGGGGGGGG GGGGGGGGGGGGGG GGGGeeeeeeeGGG GGGGGGGGGGGGGG GGGGGGGGGGGGGG GGGGGeeeeeGGGG .GGGGGGGGGGGG. ..GGGGGGGGGG.. ...GGGGGGGG...",
  paint = "...wwwwwwww... ..wwwwwwwwww.. .wrrrwwyyywww. wwrrrrwyyyywww wwrrrrwyyyywww wwwrrwwwyywwww wwwwwwwwwwwwww wwgggwwuuuwbbw wwggggwuuuubbw wwggggwuuuubbw wwwggwwwuuwbbw .wwwwwwwwwwbb. ..wwwwwwwwwb.. ...wwwwwwww...",
}

-- icons that live in the picture atlas: shrink your own picture to N x N, keeping the commonest colour
local function sample(r, cx, cy)
  local count, best, most = {}, false, 0
  for j = 0, 4 do
    for i = 0, 4 do
      local c = tex:getPixel(r[1] + math.floor((cx + (i + 0.5) / 5) * r[3] / N), r[2] + math.floor((cy + (j + 0.5) / 5) * r[4] / N))
      local key = c.w >= 0.5 and ("#%02x%02x%02x"):format(math.floor(c.x * 15 + 0.5) * 17, math.floor(c.y * 15 + 0.5) * 17,
        math.floor(c.z * 15 + 0.5) * 17) or false
      count[key] = (count[key] or 0) + 1
      if count[key] > most then best, most = key, count[key] end
    end
  end
  return best
end

local cache = {}
local function runs(id)  -- merge same-colour pixels into as few rectangles as possible
  if cache[id] then return cache[id] end
  local rows, out, open = {}, {}, {}
  for row in (art[id] or ""):gmatch("%S+") do
    local t = {}
    for x = 1, N do t[x] = pal[row:sub(x, x)] or false end
    rows[#rows + 1] = t
  end
  if not art[id] then
    for y = 1, N do
      rows[y] = {}
      for x = 1, N do rows[y][x] = sample(atlas["app_" .. id], x - 1, y - 1) end
    end
  end
  for y, row in ipairs(rows) do
    local x = 1
    while x <= N do
      local c, e = row[x], x
      while e < N and row[e + 1] == c do e = e + 1 end
      if c then
        local key = c .. x .. "-" .. e
        local r = open[key]
        if r and r.y1 == y - 1 then r.y1 = y
        else r = { c = c, x0 = x - 1, x1 = e, y0 = y - 1, y1 = y }; open[key] = r; out[#out + 1] = r end
      end
      x = e + 1
    end
  end
  cache[id] = out
  return out
end

return function(id, x, y, d, L)
  -- every art pixel is a whole number of half-units (the UI's grid), so all are equal and edges meet
  local p = math.floor(d * 2 / N + 0.5) / 2
  x = math.floor((x + (d - p * N) / 2) * 2 + 0.5) / 2
  y = math.floor((y + (d - p * N) / 2) * 2 + 0.5) / 2
  for _, r in ipairs(runs(id)) do
    UI.rect(L, x + r.x0 * p, y + r.y0 * p, (r.x1 - r.x0) * p, (r.y1 - r.y0) * p, UI.col(r.c), 1, 0)
  end
end
