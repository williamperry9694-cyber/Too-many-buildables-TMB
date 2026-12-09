-- Health / shield / mining bars above the buildables bar.
--
-- The game shows these just above the vanilla quickbar. With the category tabs on Top, TMB's bar
-- is taller than the quickbar and covers them, so while the bar is open TMB shows copies of them,
-- in the game's own styles, just above its collapse tab. Any other tab position: nothing changes.
-- Each bar shows only when the game would show it (hurt, shields down, mining).

local events = require("scripts.events")
local U = require("scripts.util")
local B = require("scripts.buildables")

local NAME = "tmb_vitals"
local BAR_H = 13          -- the game's health_progressbar height
local EVERY = 5           -- ticks between checks (only for players with the bar open on Top)

local function destroy(player)
  local f = player.gui.screen[NAME]
  if f then f.destroy() end
end

-- What the game would show right now: list of {style, value}.
local function wanted(player)
  local ch = player.character
  if not (ch and ch.valid) then return {} end
  local out = {}
  local max_hp = ch.max_health or 0
  if max_hp > 0 and ch.health < max_hp then
    out[#out + 1] = {"health_progressbar", ch.health / max_hp}
  end
  local grid = ch.grid
  if grid and grid.valid and (grid.max_shield or 0) > 0 and grid.shield < grid.max_shield then
    out[#out + 1] = {"shield_progressbar", grid.shield / grid.max_shield}
  end
  local mining = player.mining_state
  if mining and mining.mining and (player.character_mining_progress or 0) > 0 then
    out[#out + 1] = {"mining_progressbar", player.character_mining_progress}
  end
  return out
end

local function update(player)
  local d = U.pdata(player)
  local screen = player.gui.screen
  if not (d.open and not d.hidden and screen.tmb_bar and screen.tmb_bar.valid
          and player.controller_type == defines.controllers.character) then
    return destroy(player)
  end
  if U.ui(player, "tmb-tab-position") ~= "top" and not U.beta_on(player) then
    return destroy(player)
  end
  local bars = wanted(player)
  if #bars == 0 then return destroy(player) end
  local g = B.geometry(player)

  local f = screen[NAME]
  local sig = {}
  for i, b in ipairs(bars) do sig[i] = b[1] end
  sig = table.concat(sig, ",") .. "|" .. g.left .. "," .. g.toggle_top .. "," .. g.w
  if not (f and f.valid and f.tags.sig == sig) then
    if f then f.destroy() end
    f = screen.add{type = "flow", name = NAME, direction = "vertical", ignored_by_interaction = true, tags = {sig = sig}}
    f.style.vertical_spacing = 0
    for _, b in ipairs(bars) do
      local pb = f.add{type = "progressbar", style = b[1], value = b[2]}
      pb.style.width = g.w
    end
    local scale = player.display_scale
    -- bottom edge just above the collapse tab
    f.location = {g.left, g.toggle_top - math.floor(#bars * BAR_H * scale + 0.5)}
  else
    for i, pb in ipairs(f.children) do
      if pb.value ~= bars[i][2] then pb.value = bars[i][2] end
    end
  end
end

events.on_nth_tick(EVERY, function()
  for _, player in pairs(game.connected_players) do
    local d = storage.players and storage.players[player.index]
    if (d and d.open) or player.gui.screen[NAME] then update(player) end
  end
end)

return {update = update, destroy = destroy}
