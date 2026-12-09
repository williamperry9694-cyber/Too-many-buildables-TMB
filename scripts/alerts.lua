-- Alert strip (current layout). The game draws its alerts behind mod panels, so TMB switches the
-- game's alert panel off and shows the same alerts itself, above the TMB bar, placed by
-- UI Tweaks → Alerts. Legacy, the peek / console keys and the game hiding its own panels bring the
-- game's alerts back.
--   click an icon: a list of those alerts pops up above it, like vanilla (click a row: go there in
--   Remote View; click the icon again, anywhere outside, ✕ or Esc: it closes)
--   right-click an icon: go to the newest one
-- The strip is made once and kept (icons change inside it, it hides when there are none), so
-- windows opened later always sit over it.

local events = require("scripts.events")
local U = require("scripts.util")
local shared = require("scripts.shared")
local B = require("scripts.buildables")

local NAME = "tmb_alerts"
local LIST = "tmb_alert_list"
local TICKS = 30
local LIST_W = 340
local ROW_H = 28

-- the game's own icon for each kind of alert
local ICON = {
  collector_path_blocked = "utility/asteroid_collector_path_blocked_icon",
  custom = "utility/warning_icon",
  entity_destroyed = "utility/destroyed_icon",
  entity_under_attack = "utility/danger_icon",
  expansion_base_built = "utility/expansion_base_built_icon",
  fluid_mixing = "utility/fluid_mixing_icon",
  no_material_for_construction = "utility/no_building_material_icon",
  no_platform_storage = "utility/no_platform_storage_space_icon",
  no_roboport_storage = "utility/no_roboport_storage_space_icon",
  no_storage = "utility/no_storage_space_icon",
  not_enough_construction_robots = "utility/not_enough_construction_robots_icon",
  not_enough_repair_packs = "utility/not_enough_repair_packs_icon",
  pipeline_overextended = "utility/pipeline_disabled_icon",
  platform_tile_building_blocked = "utility/warning_icon",
  train_no_path = "utility/no_path_icon",
  train_out_of_fuel = "utility/fuel_icon",
  turret_fire = "utility/danger_icon",
  turret_out_of_ammo = "utility/ammo_icon",
  unclaimed_cargo = "utility/unclaimed_cargo_icon",
}
-- most urgent first, like the game
local ORDER = {"entity_under_attack", "entity_destroyed", "turret_fire", "turret_out_of_ammo",
  "train_out_of_fuel", "train_no_path", "not_enough_repair_packs", "not_enough_construction_robots",
  "no_material_for_construction", "no_storage", "no_roboport_storage", "no_platform_storage",
  "unclaimed_cargo", "collector_path_blocked", "platform_tile_building_blocked", "fluid_mixing",
  "pipeline_overextended", "expansion_base_built", "custom"}

local function active(player)
  local d = U.pdata(player)
  return U.beta_on(player) and not d.hidden
end

-- {kind = {alert, alert, ...}} over every surface, newest first
local function collect(player)
  local by = {}
  local ok, all = pcall(player.get_alerts, {})
  if not ok or not all then return by end
  local names = {}
  for name, v in pairs(defines.alert_type) do names[v] = name end
  for surface_index, kinds in pairs(all) do
    for kind, list in pairs(kinds) do
      local name = names[kind] or tostring(kind)
      by[name] = by[name] or {}
      for _, a in ipairs(list) do
        a.surface_index = surface_index
        by[name][#by[name] + 1] = a
      end
    end
  end
  for _, list in pairs(by) do table.sort(list, function(a, b) return (a.tick or 0) > (b.tick or 0) end) end
  return by
end

local function vanilla(player, show)
  local gvs = player.game_view_settings
  if gvs.show_alert_gui ~= show then gvs.show_alert_gui = show end
end

local function label_of(kind) return {"tmb.alert-" .. kind:gsub("_", "-")} end

-- go to one alert (Remote View)
local function go_to(player, a)
  if a.target and a.target.valid then
    pcall(function() player.centered_on = a.target end)
  elseif a.position then
    pcall(player.set_controller, {type = defines.controllers.remote, position = a.position,
      surface = a.surface_index})
  end
end

---------------------------------------------------------------------------
-- the list (pops up above the strip)
---------------------------------------------------------------------------
local function close_list(player)
  local d = U.pdata(player)
  d.alert_list, d.alert_rows, d.alert_list_sig = nil, nil, nil
  local l = player.gui.screen[LIST]
  if l and l.valid then l.destroy() end
end

local function ago(tick)
  local s = math.max(0, math.floor((game.tick - (tick or game.tick)) / 60))
  if s < 60 then return {"tmb.alert-ago-s", s} end
  if s < 3600 then return {"tmb.alert-ago-m", math.floor(s / 60)} end
  return {"tmb.alert-ago-h", math.floor(s / 3600)}
end

local function where(surface_index)
  local s = game.surfaces[surface_index]
  if not s then return "?" end
  local ok, pf = pcall(function() return s.platform end)
  if ok and pf and pf.valid and pf.name then return pf.name end
  local ok2, ln = pcall(function() return s.localised_name end)
  if ok2 and ln then return ln end
  return s.name
end

local function what(a)
  if a.message then
    local icon = a.icon and ("[" .. (a.icon.type or "item") .. "=" .. a.icon.name .. "] ") or ""
    return {"", icon, a.message}
  end
  local p = a.prototype or (a.target and a.target.valid and a.target.prototype)
  if p then return {"", "[entity=" .. p.name .. "] ", p.localised_name} end
  return "?"
end

local function list_sig(list)
  local parts = {}
  for i, a in ipairs(list) do
    if i > 50 then break end
    parts[#parts + 1] = tostring(a.tick) .. ":" .. tostring(a.position and a.position.x)
  end
  return table.concat(parts, ",")
end

local function fill_list(player, kind, list)
  local d = U.pdata(player)
  local screen = player.gui.screen
  local frame = screen[LIST]
  local fresh = not frame
  if fresh then
    frame = screen.add{type = "frame", name = LIST, direction = "vertical", style = "tmb_side_frame"}
    frame.style.width = LIST_W
  else
    frame.clear()
  end
  local bar = frame.add{type = "flow", direction = "horizontal"}
  bar.style.vertical_align = "center"
  bar.add{type = "label", style = "frame_title", ignored_by_interaction = true,
    caption = {"", "[img=" .. (ICON[kind] or "utility/warning_icon") .. "] ", label_of(kind), " (", #list, ")"}}
  bar.add{type = "empty-widget"}.style.horizontally_stretchable = true
  bar.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
    tooltip = {"tmb.track-close"}, tags = {tmb_alert_close = true}}
  local pane = frame.add{type = "scroll-pane", horizontal_scroll_policy = "never", vertical_scroll_policy = "auto"}
  pane.style.maximal_height = 10 * ROW_H
  local rows = {}
  for i, a in ipairs(list) do
    if i > 100 then break end
    rows[i] = {target = a.target, position = a.position, surface_index = a.surface_index}
    local b = pane.add{type = "button", style = "list_box_item", tags = {tmb_alert_row = i},
      tooltip = {"tmb.alert-row-tip"}, mouse_button_filter = {"left"},
      caption = {"", what(a), "  [color=160,160,160]", where(a.surface_index), " · ", ago(a.tick), "[/color]"}}
    b.style.horizontally_stretchable = true
    b.style.height = ROW_H
  end
  d.alert_rows = rows
  d.alert_list_sig = list_sig(list)
  -- just above the strip, its right edge with the strip's
  local strip = screen[NAME]
  if strip and strip.valid and strip.location then
    local scale = player.display_scale
    local h = math.floor((36 + math.min(#list, 10) * ROW_H + 16) * scale + 0.5)
    local x = strip.location.x or strip.location[1]
    local y = strip.location.y or strip.location[2]
    frame.location = {math.max(0, x), math.max(0, y - h - math.floor(4 * scale))}
  end
  if fresh and shared.esc_track then shared.esc_track(player, frame) end   -- Esc closes it
end

local function open_list(player, kind)
  local by = collect(player)
  local list = by[kind]
  if not list or #list == 0 then return close_list(player) end
  local d = U.pdata(player)
  d.alert_list = kind
  fill_list(player, kind, list)
end

---------------------------------------------------------------------------
-- the strip
---------------------------------------------------------------------------
local function place(player, frame, n, size)
  local d = U.pdata(player)
  local g = B.geometry(player)
  local scale = player.display_scale
  local w = math.floor((n * size + 8) * scale + 0.5)
  local h = math.floor((size + 8) * scale + 0.5)
  local anchor = U.ui(player, "tmb-beta-alert-anchor") or "right"
  local gap = math.floor((U.ui(player, "tmb-beta-alert-gap") or 4) * scale + 0.5)
  local ox = math.floor((U.ui(player, "tmb-beta-alert-offset-x") or 0) * scale + 0.5)
  local oy = math.floor((U.ui(player, "tmb-beta-alert-offset-y") or 0) * scale + 0.5)
  local left = g.left
  local right = g.left + math.floor(g.w * scale + 0.5)
  local bottom = (d.open and g.beta and g.bar_y) or g.toggle_top_closed or g.top
  local x
  if anchor == "left" then x = left
  elseif anchor == "center" then x = math.floor((left + right - w) / 2)
  else x = right - w end
  frame.location = {x + ox, bottom - gap - h + oy}
end

-- the strip frame: made once (then kept, so later windows draw over it)
local function strip_frame(player)
  local screen = player.gui.screen
  local frame = screen[NAME]
  if frame and frame.valid then
    -- a strip from an earlier build (its row had no name): give it the named row
    if not (frame.tmb_alert_row and frame.tmb_alert_row.valid) then
      frame.clear()
      local row = frame.add{type = "flow", direction = "horizontal", name = "tmb_alert_row"}
      row.style.horizontal_spacing = 0
      U.pdata(player).alert_sig = nil
    end
    return frame
  end
  local ok
  ok, frame = pcall(screen.add, {type = "frame", name = NAME, style = "invisible_frame"})
  if not ok then frame = screen.add{type = "frame", name = NAME} end
  local row = frame.add{type = "flow", direction = "horizontal", name = "tmb_alert_row"}
  row.style.horizontal_spacing = 0
  frame.visible = false
  -- made after TMB's other windows (an older save): put those back over it
  for _, el in pairs(screen.children) do
    local n = el.name or ""
    if el.valid and n ~= NAME and n:find("^tmb_") and el.type == "frame" and el.visible then
      pcall(el.bring_to_front)
    end
  end
  return frame
end

local function refresh(player)
  if not (player and player.valid) then return end
  local d = U.pdata(player)
  if not active(player) then
    local frame = player.gui.screen[NAME]
    if frame and frame.valid then frame.visible = false end
    close_list(player)
    vanilla(player, true)
    return
  end
  vanilla(player, false)
  local frame = strip_frame(player)
  local by = collect(player)
  local kinds = {}
  for _, k in ipairs(ORDER) do if by[k] and #by[k] > 0 then kinds[#kinds + 1] = k end end
  for k, list in pairs(by) do                       -- anything a newer game version adds
    if not ICON[k] and #list > 0 then kinds[#kinds + 1] = k end
  end
  if #kinds == 0 then
    frame.visible = false
    close_list(player)
    return
  end
  local size = tonumber(U.ui(player, "tmb-beta-alert-size")) or 40
  local sig = size .. ":" .. table.concat(kinds, ",")
  local row = frame.tmb_alert_row
  if d.alert_sig == sig and #row.children == #kinds then
    for _, b in pairs(row.children) do
      local list = by[b.tags.tmb_alert]
      b.number = list and #list or 0
      b.toggled = d.alert_list == b.tags.tmb_alert
    end
  else
    row.clear()                                     -- same frame: stays behind later windows
    for _, k in ipairs(kinds) do
      local b = row.add{type = "sprite-button", style = "slot_button", sprite = ICON[k] or "utility/warning_icon",
        number = #by[k], tags = {tmb_alert = k}, mouse_button_filter = {"left", "right"},
        toggled = d.alert_list == k, tooltip = {"tmb.alert-tip", label_of(k), #by[k]}}
      b.style.size = size
    end
    d.alert_sig = sig
  end
  frame.visible = true
  place(player, frame, #kinds, size)
  -- the open list follows along (closes when its alerts are gone)
  if d.alert_list then
    local list = by[d.alert_list]
    if not list or #list == 0 then close_list(player)
    elseif list_sig(list) ~= d.alert_list_sig then fill_list(player, d.alert_list, list) end
  end
end
shared.alerts_refresh = refresh

events.on_event(defines.events.on_gui_click, function(e)
  local el = e.element
  if not (el and el.valid and el.tags) then return end
  local t = el.tags
  if not (t.tmb_alert or t.tmb_alert_row or t.tmb_alert_close) then return end
  local player = game.get_player(e.player_index)
  local d = U.pdata(player)
  if t.tmb_alert_close then return close_list(player) end
  if t.tmb_alert_row then
    local a = d.alert_rows and d.alert_rows[t.tmb_alert_row]
    if a then go_to(player, a) end                  -- the list stays open
    return
  end
  local kind = t.tmb_alert
  if e.button == defines.mouse_button_type.right then
    local list = collect(player)[kind]
    if list and list[1] then go_to(player, list[1]) end
    return
  end
  if d.alert_list == kind then close_list(player) else open_list(player, kind) end
  refresh(player)
end)

-- a click anywhere outside the list closes it (the click still does its own job)
local function inside(el)
  while el and el.valid do
    if el.name == LIST or el.name == NAME then return true end
    el = el.parent
  end
  return false
end
events.on_event({"tmb-click-left", "tmb-click-right"}, function(e)
  local player = game.get_player(e.player_index)
  if not player then return end
  local d = U.pdata(player)
  if not d.alert_list then return end
  if e.element and inside(e.element) then return end
  close_list(player)
  refresh(player)
end)

shared.esc_closers = shared.esc_closers or {}
shared.esc_closers[LIST] = function(player) close_list(player); refresh(player) end

events.on_nth_tick(TICKS, function()
  for _, player in pairs(game.connected_players) do
    if storage.players and storage.players[player.index] then refresh(player) end
  end
end)

return {refresh = refresh, open_list = open_list, close_list = close_list}
