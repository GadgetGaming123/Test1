Latest combined Gadget+Pebble Figura avatar, as installed and confirmed 89.60KiB in Figura (limit 100KiB).
avatar/ = contents of the uploaded avatar folder (Lua, model.bbmodel, phone.bbmodel, localspeech.bbmodel, avatar.json). avatar.png and ringback.ogg are not included: ringback and the phone textures (ui, wall1-wall6) live in figura/data/pebble_app as .b64 files on the user's PC and load from there; do not move them back into the avatar.
data/pebble_app/ = the Pebble phone Lua that lives in figura/data/pebble_app on the user's PC (not uploaded to other players), including extras.lua.
Return a zip of only the changed files, preserving avatar/ and data/pebble_app/ paths, with install steps, and keep the uploaded avatar under 100KiB.
