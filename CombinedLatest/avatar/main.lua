-- Pebble loader. The phone itself lives in figura/data/pebble_app on your PC, so it isn't uploaded
models.phone:setVisible(false)
pcall(require, "script")

-- what other players see: two flat blocks on your left arm
local fake = models.model.root.LeftArm:newPart("PbFake")
fake:newBlock("case"):setBlock("minecraft:black_concrete"):setPos(3.5, 9, -3):setScale(0.22, 0.4, 0.05)
fake:newBlock("screen"):setBlock("minecraft:light_blue_concrete"):setPos(4, 9.5, -3.2):setScale(0.16, 0.34, 0.02)
fake:setVisible(false)
function pings.phoneOut(on)
  if not host:isHost() then fake:setVisible(on) end
end

local heard
function pings.pebbleMusic(action, id)
  if host:isHost() or not player:isLoaded() then return end
  if action == "pause" then
    if heard then pcall(function() heard:pause() end) end
  elseif action == "resume" and heard then
    pcall(function() heard:play() end)
  else
    if heard then pcall(function() heard:stop() end); heard = nil end
    if action == "stop" then return end
    pcall(function()
      heard = sounds[id]
      heard:setPos(player:getPos()):setVolume(1):setAttenuation(3)
      heard:play()
    end)
  end
end

if not host:isHost() then return end

local DIR, loaded, pictures = "pebble_app/", {}, {}
if not file:exists(DIR .. "main.lua") then
  print("Pebble: copy the pebble_app folder into figura/data")
  return
end
function need(name)
  if loaded[name] == nil then
    local chunk = assert((loadstring or load)(file:readString(DIR .. name .. ".lua"), name))
    local result = chunk()
    loaded[name] = result == nil and true or result
  end
  return loaded[name]
end
function phonetex(name)
  if pictures[name] == nil then
    local path = DIR .. "textures/" .. name:gsub("^phone%.", "") .. ".b64"
    if file:exists(path) then pictures[name] = textures:read("pb_" .. name, file:readString(path))
    else pictures[name] = textures[name] or false end
  end
  return pictures[name] or nil
end
if file:exists(DIR .. "ringback.b64") then
  sounds:newSound("ringback", file:readString(DIR .. "ringback.b64"))
end
need("main")

local beat = 0
function events.TICK()  -- so players who arrive later see the phone too
  beat = beat + 1
  if beat % 100 == 0 and PHONE_OUT then pings.phoneOut(true) end
end
