-- Tucked alerts: every building's warning icons (no power, unplugged, no fuel, out of ammo ...)
-- move from the middle to the bottom-right, the same size as Bottleneck's "!" and mirroring it
-- (Bottleneck puts its light half a tile left of centre, 0.23 tiles up from the bottom edge).
-- Set once at load, per building type, so it costs nothing in game.
if not settings.startup["tmb-tuck-alerts"].value then return end

local SIZE = 0.5   -- tiles across, like Bottleneck's "!" (64 px at scale 0.25)

-- the warning sprites' pixel size, to turn SIZE into a scale
local sprites = data.raw["utility-sprites"] and data.raw["utility-sprites"].default or {}
local icon = sprites.electricity_icon or sprites.electricity_icon_unplugged or {}
local px = icon.size or icon.width or 64
if type(px) == "table" then px = px[1] end
local scale = SIZE * 32 / px

local function corners(box)
  local a, b = box[1] or box.left_top, box[2] or box.right_bottom
  if not (a and b) then return nil end
  return a[1] or a.x, a[2] or a.y, b[1] or b.x, b[2] or b.y
end

local SKIP = {
  ["character"] = true, ["character-corpse"] = true, ["corpse"] = true, ["rail-remnants"] = true,
  ["tree"] = true, ["simple-entity"] = true, ["fish"] = true, ["cliff"] = true, ["resource"] = true,
  ["item-entity"] = true, ["entity-ghost"] = true, ["tile-ghost"] = true, ["unit"] = true,
  ["unit-spawner"] = true, ["spider-unit"] = true, ["segmented-unit"] = true, ["asteroid"] = true,
}

for type_name, list in pairs(data.raw) do
  if not SKIP[type_name] then
    for _, proto in pairs(list) do
      local box = type(proto) == "table" and proto.selection_box
      if box then
        local x1, y1, x2, y2 = corners(box)
        if x1 and x2 and y1 and y2 then
          local width = x2 - x1
          local cx = (x1 + x2) / 2
          local x = (width > 1.25) and (cx + 0.5) or cx
          proto.alert_icon_shift = {x, y2 - 0.23}
          proto.alert_icon_scale = scale
        end
      end
    end
  end
end
