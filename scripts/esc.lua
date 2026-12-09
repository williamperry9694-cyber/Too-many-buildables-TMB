-- Esc closes TMB's settings panels (Buildables settings, UI Tweaks, Materials settings, the slot
-- layout panel). The game closes whatever is "opened" on Esc, so the most recently opened panel is
-- made the opened one; after Esc closes it, the one opened before it takes over, so Esc again
-- closes that. A panel rebuilt while open stays the opened one, unless the player has opened
-- something else since (inventory, a machine): that's never taken away.

local events = require("scripts.events")
local U = require("scripts.util")
local shared = require("scripts.shared")

shared.esc_closers = shared.esc_closers or {}   -- [frame name] = function(player): closes that panel

local quiet = {}    -- [player index] = true while TMB itself hands "opened" to a panel

local function stack(player)
  local d = U.pdata(player)
  d.esc_stack = d.esc_stack or {}
  return d.esc_stack
end

local function find_el(player, name)
  local s = player.gui.screen[name]
  if s and s.valid then return s end
  for _, root in pairs({player.gui.left, player.gui.top}) do
    local el = root and root[name]
    if el and el.valid then return el end
  end
end

local function hand(player, el)
  quiet[player.index] = true
  pcall(function() player.opened = el end)
  quiet[player.index] = nil
end

-- the panels still open, newest last (drops ones closed some other way, e.g. their ✕)
local function tidy(player)
  local st = stack(player)
  for i = #st, 1, -1 do
    if not find_el(player, st[i]) then table.remove(st, i) end
  end
  return st
end

-- called by a panel's builder after (re)building its frame
shared.esc_track = function(player, frame)
  if not (frame and frame.valid and shared.esc_closers[frame.name]) then return end
  local st = tidy(player)
  local name = frame.name
  local at
  for i, n in ipairs(st) do if n == name then at = i end end
  if not at then
    st[#st + 1] = name                                  -- just opened: it's the one Esc closes
    -- (but never take "opened" from something else the player has open)
    local cur = player.opened
    local ours = cur and player.opened_gui_type == defines.gui_type.custom and cur.valid and shared.esc_closers[cur.name]
    if cur == nil or ours then hand(player, frame) end
  elseif at == #st and player.opened == nil then
    hand(player, frame)                                 -- rebuilt while it was the opened one
  end
end

events.on_event(defines.events.on_gui_closed, function(e)
  if quiet[e.player_index] then return end
  local el = e.element
  if not (el and el.valid) then return end
  local close = shared.esc_closers[el.name]
  if not close then return end
  local player = game.get_player(e.player_index)
  local st = stack(player)
  for i = #st, 1, -1 do if st[i] == el.name then table.remove(st, i) end end
  close(player)
  -- the panel opened before it takes over, so Esc closes that next
  st = tidy(player)
  local top = st[#st]
  local nxt = top and find_el(player, top)
  if nxt and player.opened == nil then hand(player, nxt) end
end)

return {}
