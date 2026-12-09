-- Too Many Buildables (TMB): the Materials side panel and its Track menu.
local U = require("scripts.util")
local QBTN, SCROLLBAR, SLOT, TAB, TOGGLE_H, TOGGLE_W = U.QBTN, U.SCROLLBAR, U.SLOT, U.TAB, U.TOGGLE_H, U.TOGGLE_W
local add_item_slot, before, cur_quality, destroy_side, find_side, group_sprite = U.add_item_slot, U.before, U.cur_quality, U.destroy_side, U.find_side, U.group_sprite
local is_buildable, main_inventory, pdata, quality_enabled, quality_list = U.is_buildable, U.main_inventory, U.pdata, U.quality_enabled, U.quality_list
local remote_border = U.remote_border
local C = require("scripts.crafting")
local craft, pick = C.craft, C.pick
local mod_gui = require("mod-gui")
local shared = require("scripts.shared")
local events = require("scripts.events")
---------------------------------------------------------------------------
-- Materials side panel (intermediates and crafting materials)
---------------------------------------------------------------------------
-- Everything that isn't a buildable counts as a material, except tools like
-- blueprints and planners.
local NOT_MATERIAL = {
  ["blueprint"] = true, ["blueprint-book"] = true, ["deconstruction-item"] = true,
  ["upgrade-item"] = true, ["selection-tool"] = true, ["copy-paste-tool"] = true,
  ["spidertron-remote"] = true
}
local material_cache = {}
local function is_material(name)
  local c = material_cache[name]
  if c ~= nil then return c end
  local p = prototypes.item[name]
  local ok = p ~= nil and not p.hidden and not p.parameter and not is_buildable(name) and not NOT_MATERIAL[p.type]
  material_cache[name] = ok
  return ok
end

local all_materials = nil
local function all_material_names()
  if all_materials then return all_materials end
  all_materials = {}
  for name in pairs(prototypes.item) do
    if is_material(name) then all_materials[#all_materials + 1] = name end
  end
  table.sort(all_materials, before)
  return all_materials
end

-- every crafting-menu group that has materials, in crafting-menu order (the rail)
local mat_groups = nil
local function material_groups()
  if mat_groups then return mat_groups end
  local ok, names = pcall(all_material_names)
  if not ok then all_materials = nil; return {} end
  mat_groups = {}
  local seen = {}
  for _, name in ipairs(names) do
    local g = prototypes.item[name].group
    if g and not seen[g.name] then seen[g.name] = true; mat_groups[#mat_groups + 1] = g end
  end
  return mat_groups
end

-- Counts every item you carry (any type), so whatever you put in the Custom bar
-- -- pipes, buildings, ammo -- shows its real count.
-- Also every quality's count ({name = {quality = count}}, the slot tooltips) and whether these
-- are a network's items (Remote View).
local function collect_materials(player, quality)
  local counts, byq = {}, {}
  local contents, remote = U.count_contents(player)
  -- the Network button (normal view): the network you're standing in (empty outside one)
  if not remote and U.pdata(player).mat_net then
    local net = U.standing_network(player)
    contents = (net and net.valid) and net.get_contents() or {}
    remote = true
  end
  local function add(name, qn, n)
    local t = byq[name]
    if not t then t = {}; byq[name] = t end
    t[qn] = (t[qn] or 0) + n
    if qn == quality then counts[name] = (counts[name] or 0) + n end
  end
  for _, entry in pairs(contents) do
    local qn = entry.quality or "normal"
    if type(qn) ~= "string" then qn = qn.name end
    add(entry.name, qn, entry.count)
  end
  if remote then return counts, byq, true end   -- Remote View: the network's items only
  local cursor = player.cursor_stack
  if cursor and cursor.valid_for_read then add(cursor.name, cursor.quality.name, cursor.count) end
  return counts, byq, false
end

local CUSTOM = "__custom__"

-- Sorting by item type inside each Materials section. The type is read from the item's
-- internal name: the first word that names a kind of item (iron-PLATE, angels-PLATE-iron,
-- angels-WIRE-coil-gold, processing-UNIT ...). Works the same for any mod.
local TYPE_WORDS = {}
for _, w in ipairs({
  "ore", "chunk", "crushed", "crystal", "dust", "powder", "pellet", "slag", "sand", "slurry",
  "plate", "sheet", "ingot", "bar", "brick", "block", "billet",
  "rod", "stick", "beam", "pipe", "tube",
  "wire", "cable", "coil", "roll", "foil",
  "gear", "bearing", "ball", "spring", "bolt",
  "circuit", "board", "chip", "processor", "transistor", "resistor", "capacitor",
  "unit", "frame", "motor", "battery", "cell",
  "pack", "fuel", "glass", "catalyst", "filter", "canister", "barrel", "seed", "sapling"
}) do TYPE_WORDS[w] = true end

local item_type_cache = {}
local function item_type(name)
  local t = item_type_cache[name]
  if t then return t end
  t = false
  for token in name:gmatch("[^%-]+") do
    if TYPE_WORDS[token] then t = token; break end
  end
  item_type_cache[name] = t
  return t
end

-- Reorder a list that is already in crafting order: same-type items are pulled together,
-- types appear in the order they first show up, and inside a type crafting order is kept.
-- Items with no type word stay where they are, on their own.
local function sort_by_type(list)
  return U.group_by(list, item_type)
end
local EQUIP_H = 96        -- vanilla armour/weapons panel height (GUI px), measured
local SIDE_CHROME_H = 40  -- frame padding top 4 + title bar 24 + gap 4 + padding bottom 8 (GUI px)
local SIDE_CHROME_W = 16  -- frame padding left + right (GUI px)
local STRIP_H = 24
-- the rail on the panel's left edge: All / Custom / Ghost Project / Missing / each group / Waste
local RAIL_BTN = 28
local RAIL_W = RAIL_BTN + 4                 -- the rail and its gap to the slots (GUI px)
local MAT_PAD_L = 8                         -- the frame's left padding, cut: the rail sits on the border
local FOLD_H = 14                           -- the top panel's fold strip
local TOP_ROWS = 3                          -- the top panel grows to this many rows, then scrolls
local TOP_CHROME_H = 12                     -- the top panel's frame padding (no title bar)
local ALL = "__all__"
local WASTE = "__waste__"
-- Waste group (cog toggle, on by default): pollution and spoilage items, pulled out of their
-- crafting-menu group so they're easy to spot and get rid of. Read from the item's internal name.
local WASTE_WORDS = {spoilage = true, spoiled = true, pollution = true, polluted = true, waste = true,
  sludge = true, toxic = true, contaminated = true}
local waste_cache = {}
local function is_waste(name)
  local w = waste_cache[name]
  if w ~= nil then return w end
  w = false
  for token in name:gmatch("[^%-]+") do
    if WASTE_WORDS[token] then w = true; break end
  end
  waste_cache[name] = w
  return w
end
-- the body's scroll pane (Materials: beside the rail; Track menu: right under the title bar)
local function scroll_of(frame)
  return frame.tmb_scroll or (frame.tmb_body and frame.tmb_body.tmb_scroll)
end

local function mat_mode(player)
  local v = U.ui(player, "tmb-mat-position")
  return (v == "center" or v == "free") and v or "equipment"     -- (Below GUI Unifier was removed)
end

local function mat_defaults(d)
  d.custom = d.custom or {}
  d.collapsed = d.collapsed or {}
  if d.mat_locked == nil then d.mat_locked = true end
end

-- Remote View keeps its own open/closed groups and its own toggles (cog window).
-- d.rview = {show_net = true, per_planet = false, shared = {}, planets = {[surface name] = {}}}
-- Remote tables store true/false; a group never set there starts collapsed.
local function rview(d)
  local r = d.rview
  if not r then
    r = {show_net = true, per_planet = false, shared = {}, planets = {}}
    d.rview = r
  end
  return r
end

local function view_surface_name(player)
  local s = player.surface
  return (s and s.valid) and s.name or "?"
end

local function coll_table(player, d)
  if not U.is_remote(player) then return d.collapsed, false end
  local r = rview(d)
  if not r.per_planet then return r.shared, true end
  local key = view_surface_name(player)
  local t = r.planets[key]
  if not t then
    t = {}
    for k, v in pairs(r.shared) do t[k] = v end   -- a planet seen for the first time starts from the shared layout
    r.planets[key] = t
  end
  return t, true
end

-- Network items you've switched off in the Track menu, kept the same way as the open groups:
-- one list for all of Remote View, or one per planet/platform.
local function hidden_table(player, d)
  local r = rview(d)
  r.hidden = r.hidden or {}
  r.hidden_planets = r.hidden_planets or {}
  if not r.per_planet then return r.hidden end
  local key = view_surface_name(player)
  local t = r.hidden_planets[key]
  if not t then
    t = {}
    for k, v in pairs(r.hidden) do t[k] = v end
    r.hidden_planets[key] = t
  end
  return t
end

local track_resync   -- defined after track_sync_grid
local track_build    -- defined below (the rail opens it on its group)
local mat_build      -- defined below (folding the top panel rebuilds)

-- What the viewed network holds right now (Remote View, "Show logistics items" on), by name.
local net_now = {}
-- Is the panel reading a network? Remote View (the viewed one), or the Network button.
local function on_network(player, d)
  return U.is_remote(player) or (d.mat_net and true or false)
end
-- What that network holds right now, by name ({} when the panel reads your inventory).
local function network_names(player, d)
  if not on_network(player, d) then return {} end
  local set = {}
  local contents = U.count_contents(player)
  if not U.is_remote(player) then
    local net = U.standing_network(player)
    contents = (net and net.valid) and net.get_contents() or {}
  end
  for _, e in pairs(contents) do
    if e.count > 0 then set[e.name] = true end
  end
  return set
end

-- How an item shows in the Track menu: "tracked_net" (lit green: tracked, in the network),
-- "net" (faded green: in the network, not tracked), "tracked" (normal) or "off" (greyed).
-- An item hidden from Auto Track (right-click) is greyed.
local function track_state(d, name, net, hidden)
  if d.tracked[name] then return net[name] and "tracked_net" or "tracked" end
  if net[name] and not hidden[name] then return "net" end
  return "off"
end

local TRACK_STYLE = {tracked_net = "tmb_track_green", net = "tmb_track_green_faded"}
local function style_track_slot(b, state)
  local want = TRACK_STYLE[state] or "slot_button"
  if b.style.name ~= want then
    local size = b.style.minimal_width
    b.style = want
    if size and size ~= SLOT and size > 0 then b.style.size = size end
  end
  b.children[2].visible = state == "off"          -- dim layer
end

local function is_collapsed(player, d, key)
  local t, remote = coll_table(player, d)
  local v = t[key]
  if remote and v == nil then return key:sub(1, 2) == "g:" end
  return v and true or false
end

local function set_collapsed(player, d, key, value)
  local t, remote = coll_table(player, d)
  if remote then t[key] = value and true or false else t[key] = value or nil end
end

-- cog toggles
local function set_per_planet(player, d, on)
  local r = rview(d)
  if r.per_planet == on then return end
  if on then
    coll_table(player, d)                  -- not yet per planet: nothing to copy
    r.per_planet = true
    local key = view_surface_name(player)
    if not r.planets[key] then
      local t = {}
      for k, v in pairs(r.shared) do t[k] = v end
      r.planets[key] = t
    end
    hidden_table(player, d)
  else
    -- the layout you're looking at becomes the one for everywhere; each planet's own is kept
    local key = view_surface_name(player)
    local cur = r.planets[key]
    if cur then
      local t = {}
      for k, v in pairs(cur) do t[k] = v end
      r.shared = t
    end
    local hcur = r.hidden_planets and r.hidden_planets[key]
    if hcur then
      local t = {}
      for k, v in pairs(hcur) do t[k] = v end
      r.hidden = t
    end
    r.per_planet = false
  end
end

-- Beta, "Above equipment panel": the panel sits right on TMB's equipment frame, squeezed to its width
local function on_equip(player)
  if not U.beta_on(player) then return nil end
  if mat_mode(player) ~= "equipment" then return nil end
  local d = pdata(player)
  local eq = player.gui.screen.tmb_equip_win
  if not (eq and eq.valid and eq.visible and d.eq_top and d.eq_w) then return nil end
  return d
end
-- Width: UI Tweaks → Materials → width (slots) and its fine-tune, in every position. Above the
-- equipment panel it starts at the equipment frame's left edge and may run past its right edge
-- (over the crafting queue).
local function mat_width(player)
  return U.ui(player, "tmb-mat-width")
end
local function mat_size_w(player)
  return U.ui(player, "tmb-mat-size-w")
end

-- "raw-resource" -> "Raw resource" (subgroups have no translated names in most mods)
local function pretty(sg_name)
  local t = sg_name:gsub("-", " ")
  return t:sub(1, 1):upper() .. t:sub(2)
end

-- Offsets from the settings, plus the Remote View border: x already moved in from the
-- left; the third value is for modes anchored to the bottom edge.
local function mat_offsets(player)
  local b = remote_border(player)
  return U.ui(player, "tmb-mat-offset-x") + b, U.ui(player, "tmb-mat-offset-y"), b
end

-- How much body height (GUI px) a side window may use in the current mode.
local MAX_ROWS = 10      -- default: side windows stop growing at 10 rows, then scroll (UI Tweaks: Max height)
-- UI Tweaks (0.12.0): slot size, max rows, width fine-tune
local function mslot(player) return tonumber(U.ui(player, "tmb-mat-slot-size")) or SLOT end
local function mat_max_rows(player) return U.ui(player, "tmb-mat-max-rows") or MAX_ROWS end
local function side_body_cap(player)
  local screen_h = player.display_resolution.height / player.display_scale
  local room = screen_h - SIDE_CHROME_H - 16
  if mat_mode(player) == "equipment" then room = room - EQUIP_H end
  local ms = mslot(player)
  return math.max(ms * 2, math.min(mat_max_rows(player) * ms, room))
end

-- Put the Track menu next to the Materials panel (screen modes).
-- Side windows get an exact size set on them (not estimated), so anchoring and the
-- attached tab line up precisely. Returns width/height in GUI px.
local function side_size(frame, player, content_h, extra_h, rail)
  -- quality buttons that wrap onto extra title-bar rows make the title bar taller
  local tb = frame.tmb_titlebar
  if tb then
    for _, child in pairs(tb.children) do
      if child.type == "table" then
        local rows = math.ceil(#child.children / child.column_count)
        if rows > 1 then extra_h = (extra_h or 0) + (rows * QBTN - 24) end
      end
    end
  end
  local cap = side_body_cap(player) - (extra_h or 0)
  local body = math.max(0, math.min(content_h or 0, cap))
  local scrolls = (content_h or 0) > cap
  local rw = rail and (RAIL_W - MAT_PAD_L) or 0
  local w = mat_width(player) * mslot(player) + SIDE_CHROME_W + SCROLLBAR + mat_size_w(player) + rw
  local h = body + SIDE_CHROME_H + (extra_h or 0)
  frame.style.width = w
  frame.style.height = h
  local scroll = scroll_of(frame)
  scroll.style.width = w - SIDE_CHROME_W - rw
  scroll.style.height = body
  if rail and frame.tmb_body and frame.tmb_body.tmb_rail then
    frame.tmb_body.tmb_rail.style.height = body
  end
  if rail then frame.tmb_body.style.left_margin = 0 end
  scroll.vertical_scroll_policy = scrolls and "always" or "auto-and-reserve-space"
  return w, h
end

local function track_place(player)
  local track = find_side(player, "tmb_track")
  if not track then return end
  local d = pdata(player)
  local w, h = side_size(track, player, d.track_content_h, d.track_tabs_h)
  if not (track.parent == player.gui.screen and d.mat_x) then return end
  local scale, res = player.display_scale, player.display_resolution
  local h_px = h * scale
  local x = d.mat_x + d.mat_w_px + math.floor(8 * scale)
  local y
  if mat_mode(player) == "equipment" then
    y = d.mat_y + d.mat_h_px - h_px          -- bottoms line up, grows upward
  else
    y = d.mat_y                              -- tops line up
  end
  y = math.max(0, math.min(y, res.height - h_px))
  track.location = {math.floor(x + 0.5), math.floor(y + 0.5)}
end

-- Materials settings (cog): on/off toggles, in the Track menu's spot beside the panel.
local SET_W = 300
local function set_place(player)
  local frame = find_side(player, "tmb_matset")
  if not (frame and frame.parent == player.gui.screen) then return end
  local d = pdata(player)
  if not d.mat_x then return end
  local scale, res = player.display_scale, player.display_resolution
  local x = d.mat_x + d.mat_w_px + math.floor(8 * scale)
  local y = d.mat_y
  if mat_mode(player) == "equipment" then y = d.mat_y + d.mat_h_px - (d.set_h or 150) * scale end
  y = math.max(0, math.min(y, res.height - (d.set_h or 150) * scale))
  frame.location = {math.floor(x + 0.5), math.floor(y + 0.5)}
end

local mat_toggle_place   -- defined below; mat_place moves the tab along with the panel

-- The top panel (Custom, Ghost Project, Missing, Waste) and its fold strip sit right on top of the
-- Materials panel, the same width; folded, only the strip stays.
local function top_place(player)
  local d = pdata(player)
  local screen = player.gui.screen
  local strip, top = screen.tmb_mattop_strip, screen.tmb_mattop
  if not (strip and d.mat_x) then return end
  local scale = player.display_scale
  local base = d.mat_y
  -- (Legacy: the show / hide tab sits on top of the panel in these modes)
  local mode = mat_mode(player)
  if not U.beta_on(player) and (mode == "equipment" or mode == "free") then base = base - TOGGLE_H * scale end
  local w = d.mat_w_px / scale
  strip.style.width = w
  local sh = FOLD_H * scale
  strip.location = {d.mat_x, math.floor(base - sh + 0.5)}
  if top then
    local h = (d.mattop_h or 0) + TOP_CHROME_H
    top.style.width = w
    top.style.height = h
    top.tmb_scroll.style.width = w - SIDE_CHROME_W
    top.location = {d.mat_x, math.max(0, math.floor(base - sh - h * scale + 0.5))}
  end
end

-- Anchor the Materials panel for the selected mode, using its computed height.
local function mat_place(player)
  local frame = find_side(player, "tmb_mat")
  if not frame then return end
  local d = pdata(player)
  local w, h = side_size(frame, player, d.mat_content_h, nil, true)
  if frame.parent ~= player.gui.screen then       -- "below GUI Unifier": the game places it
    track_place(player)
    return
  end
  local scale, res = player.display_scale, player.display_resolution
  local mode = mat_mode(player)
  local h_px, w_px = h * scale, w * scale
  local off_x, off_y, border = mat_offsets(player)
  local x, y
  if mode == "equipment" then
    x = off_x
    y = res.height - EQUIP_H * scale - h_px + off_y - border
    -- Beta: right on top of TMB's equipment frame (squeezed to its width, see mat_width)
    local de = on_equip(player)
    if de then
      x = de.eq_x
      y = de.eq_top - h_px + off_y                     -- attached: no gap, like the tab bar on the TMB panel
    end
  elseif mode == "center" then
    -- centred on the screen's middle, where the arrow tab sits: grows up and down evenly
    x = off_x
    y = (res.height - h_px) / 2 + off_y
  else -- free
    local loc = d.mat_loc or {x = 0, y = math.floor(res.height * 0.25)}
    x, y = loc.x or loc[1], loc.y or loc[2]
  end
  x = math.max(0, math.min(x, res.width - w_px))
  y = math.max(0, math.min(y, res.height - h_px))
  x, y = math.floor(x + 0.5), math.floor(y + 0.5)
  frame.location = {x, y}
  d.mat_x, d.mat_y, d.mat_w_px, d.mat_h_px = x, y, w_px, h_px
  track_place(player)
  set_place(player)
  mat_toggle_place(player)
  top_place(player)
end

-- The Materials panel collapses like the toolbelt: a small arrow tab stays attached
-- to it. In "below GUI Unifier" mode the toggle is a button in the mod button bar.
function mat_toggle_place(player)
  local d = pdata(player)
  local screen = player.gui.screen
  local mode = mat_mode(player)
  -- remove the old button from the mod button bar if an older version put it there,
  -- without creating the bar (mod-gui would add an empty frame otherwise)
  local top = player.gui.top
  local bflow = top.mod_gui_button_flow
    or (top.mod_gui_top_frame and top.mod_gui_top_frame.mod_gui_inner_frame)
  if bflow and bflow.tmb_mat_toggle then bflow.tmb_mat_toggle.destroy() end
  -- Beta: the show / hide button lives in TMB's equipment frame, above the armour, in every position
  if U.beta_on(player) then
    if screen.tmb_mat_toggle then screen.tmb_mat_toggle.destroy() end
    if shared.equip_refresh then shared.equip_refresh(player) end
    return
  end

  local upright = (mode == "center")
  local style = upright and "tmb_toggle_button_v" or "tmb_toggle_button"
  local tab = screen.tmb_mat_toggle
  if tab and tab.style.name ~= style then tab.destroy(); tab = nil end
  if not tab then
    tab = screen.add{type = "sprite-button", name = "tmb_mat_toggle", style = style, tooltip = {"tmb.mat-toggle"}}
  end
  local scale, res = player.display_scale, player.display_resolution
  local off_x, off_y, border = mat_offsets(player)
  local tw = (upright and TOGGLE_H or TOGGLE_W) * scale
  local th = (upright and TOGGLE_W or TOGGLE_H) * scale
  local open = d.mat_open and d.mat_x ~= nil
  local x, y, sprite
  if mode == "equipment" then
    -- rests on the equipment panel; on top of the Materials panel when open
    x = open and d.mat_x or off_x
    y = open and (d.mat_y - th) or (res.height - EQUIP_H * scale - th + off_y - border)
    sprite = open and "tmb-arrow-down" or "tmb-arrow-up"
  elseif mode == "center" then
    -- on the left edge mid-screen; against the panel's right side when open
    x = open and (d.mat_x + d.mat_w_px) or off_x
    y = (res.height - th) / 2 + off_y
    sprite = open and "tmb-arrow-left" or "tmb-arrow-right"
  else -- free: on top of the panel
    local loc = d.mat_loc or {x = 0, y = math.floor(res.height * 0.25)}
    x = open and d.mat_x or (loc.x or loc[1])
    y = (open and d.mat_y or (loc.y or loc[2])) - th
    sprite = open and "tmb-arrow-up" or "tmb-arrow-down"
  end
  x = math.max(0, math.min(x, res.width - tw))
  y = math.max(0, math.min(y, res.height - th))
  tab.location = {math.floor(x + 0.5), math.floor(y + 0.5)}
  tab.sprite = sprite
  tab.tooltip = open and {"tmb.mat-close"} or {"tmb.mat-toggle"}
  tab.visible = not d.hidden
end


-- Vanilla-style title bar: title, drag area, small icon buttons.
local function add_titlebar(frame, caption, draggable, buttons, quality, lead, caption_tip)
  local bar = frame.add{type = "flow", name = "tmb_titlebar", direction = "horizontal"}
  bar.style.horizontal_spacing = 8
  bar.style.vertical_align = "center"
  if caption then
    bar.add{type = "label", caption = caption, style = "frame_title", tooltip = caption_tip,
      ignored_by_interaction = caption_tip == nil}
  end
  local drag = bar.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.height = 24
  drag.style.horizontally_stretchable = true
  drag.style.right_margin = 4
  if draggable then
    bar.drag_target = frame
    drag.drag_target = frame
  end
  if lead then
    local b = bar.add{type = "sprite-button", name = lead.name, style = "frame_action_button", sprite = lead.sprite,
      tooltip = lead.tooltip, toggled = lead.toggled, enabled = lead.enabled ~= false, mouse_button_filter = {"left"}}
  end
  if quality then
    -- one drop-down (one row whatever the width): click for the list; Alt + wheel over the panel steps it
    local items, sel = {}, 1
    for i, q in ipairs(quality_list()) do
      items[i] = "[quality=" .. q.name .. "]"
      if q.name == quality.selected then sel = i end
    end
    local dd = bar.add{type = "drop-down", name = "tmb_mat_qdd", items = items, selected_index = sel,
      tooltip = {"tmb.mat-quality-tip"}, tags = {tmb_mat_qdd = true}}
    dd.style.width = 52
    dd.style.height = 24
  end
  for _, b in ipairs(buttons) do
    bar.add{type = "sprite-button", name = b.name, style = "frame_action_button", sprite = b.sprite,
      tooltip = b.tooltip, mouse_button_filter = {"left"}}
  end
end

-- A collapsible section: a clickable strip, then a grid (unless collapsed).
local function add_section(parent, key, caption, collapsed, width, count)
  local strip = parent.add{type = "frame", style = "tmb_strip_frame", direction = "horizontal"}
  local arrow = collapsed and "tmb-arrow-right" or "tmb-arrow-down"
  local tail = (collapsed and count and count > 0) and ("  [color=150,150,150]" .. count .. "[/color]") or ""
  strip.add{type = "button", style = "tmb_strip_button", caption = {"", "[img=" .. arrow .. "] ", caption, tail},
    tags = {tmb_strip = key}, mouse_button_filter = {"left"}}
  if collapsed then return nil end
  return parent.add{type = "table", column_count = width, style = "slot_table"}
end

---------------------------------------------------------------------------
-- Ghost Project section (filled by the built-in Casper when a craft for its ghosts comes up short)
---------------------------------------------------------------------------
local GP = "__ghost_project__"
local MISSING = "__maintain_missing__"   -- Items Missing to Maintain (fills itself)
-- Plain game ticks. Mods can't read real time (multiplayer must stay in sync), and the game speed
-- setting can be far from the speed the game actually reaches, so timing doesn't try to follow it.
local GP_HOLD_TICKS = 240       -- an auto-opened panel stays this long (4 s at normal speed)
local GP_BLINK_TICKS = 15       -- one red or plain phase of a blink
local GP_BLINK_PHASES = 6       -- red, plain, red, plain, red, plain
local GP_USES_SHOWN = 8         -- per-building lines in the tooltip before "and N more"

local function item_name(name)
  local p = prototypes.item[name]
  return p and p.localised_name or name
end

local function machine_line(entry)
  local m = entry.machine and prototypes.entity[entry.machine]
  if not m then return "" end
  return {"", "\n", {"tmb.gp-machine", entry.machine, m.localised_name}}
end

-- Marks over a Ghost Project slot: part of a part (top-left), can't be hand-crafted (top-right).
-- Drawn as children of the slot that ignore the mouse, so clicks still reach the slot.
local function gp_marks(button, entry)
  if not (entry.deeper or entry.machine) then return end
  local ok = pcall(function()
    local f = button.add{type = "flow", direction = "horizontal", ignored_by_interaction = true}
    f.style.width = 32
    f.style.height = 32
    f.style.padding = 0
    f.style.horizontal_spacing = 0
    if entry.deeper then
      local sp = f.add{type = "sprite", sprite = "tmb-gp-deeper", ignored_by_interaction = true}
      sp.style.size = 12
      sp.style.stretch_image_to_widget_size = true
    end
    local gap = f.add{type = "empty-widget", ignored_by_interaction = true}
    gap.style.horizontally_stretchable = true
    if entry.machine then
      local sp = f.add{type = "sprite", sprite = "tmb-gp-machine", ignored_by_interaction = true}
      sp.style.size = 12
      sp.style.stretch_image_to_widget_size = true
    end
  end)
  return ok
end

local function gp_tooltip(entry, player)
  local lines = {""}
  local uses = entry.uses or {}
  for i, u in ipairs(uses) do
    if i > GP_USES_SHOWN then
      lines[#lines + 1] = {"", "\n", {"tmb.gp-more", #uses - GP_USES_SHOWN}}
      break
    end
    if u.via then
      lines[#lines + 1] = {"", "\n", {"tmb.gp-use-via", u.count, item_name(u.name), u.amount, item_name(u.via)}}
    else
      lines[#lines + 1] = {"", "\n", {"tmb.gp-use", u.count, item_name(u.name), u.amount}}
    end
  end
  -- down the chain to raw: what's still missing at each step, using what you have
  local chain = ""
  if player and (entry.missing or 0) > 0 and shared.raw_chain then
    local cl, raw = shared.raw_chain(player, entry.name, entry.missing)
    if #cl > 1 then chain = {"", "\n", {"tmb.raw-chain"}, shared.chain_text(cl, raw)} end
  end
  return {"", "[font=default-bold]", item_name(entry.name), "[/font]\n",
    {"tmb.gp-need", entry.need, entry.have, entry.missing}, lines, chain, machine_line(entry), "\n", {"tmb.gp-clears"},
    "\n", {"tmb.divider"}, "\n", {"tmb.gp-shortcuts"}}
end

-- Is this Ghost Project slot red right now (mid-blink)?
local function gp_red(d, name)
  local b = d.gp_blink
  if not (b and b.names[name]) then return false end
  local phase = math.floor((game.tick - b.start) / b.step)
  return phase < GP_BLINK_PHASES and phase % 2 == 0
end

local function mat_refresh(player, force)
  local frame = find_side(player, "tmb_mat")
  if not (frame and frame.valid) then return end
  local d = pdata(player)
  mat_defaults(d)
  local q = cur_quality(d, "mat_quality")
  local ms = mslot(player)
  local counts, byq, net_items = collect_materials(player, q)
  -- nothing is tracked until you pick it in the Track menu
  d.tracked = d.tracked or {}
  local width = mat_width(player)

  -- tracked items, in crafting-menu order: one section per crafting-menu tab (item group),
  -- packed into full rows (subgroups don't start new rows here; the Track menu keeps them)
  local names, net = {}, {}
  for name in pairs(d.tracked) do
    if prototypes.item[name] and is_material(name) then names[#names + 1] = name end
  end
  -- Remote View: everything else the viewed network holds (no buildings), lit blue
  local remote = U.is_remote(player)
  if on_network(player, d) and rview(d).show_net then        -- Auto Track
    local hidden = hidden_table(player, d)
    for name, n in pairs(counts) do
      if n > 0 and not d.tracked[name] and not hidden[name] and prototypes.item[name] and is_material(name) then
        names[#names + 1] = name
        net[name] = true
      end
    end
  end
  table.sort(names, before)
  -- one section per crafting-menu tab: your tracked items first, then the network's
  local sections, by_key = {}, {}
  for _, name in ipairs(names) do
    local g = prototypes.item[name].group
    local key = "g:" .. g.name
    local sec = by_key[key]
    if not sec then
      sec = {key = key, group = g, rows = {{}, {}}}
      by_key[key] = sec
      sections[#sections + 1] = sec
    end
    local row = sec.rows[net[name] and 2 or 1]
    row[#row + 1] = name
  end
  -- Waste (cog toggle, on by default): pollution / spoilage items, pulled out to the top panel
  local waste = {}
  if d.mat_waste ~= false then
    local kept = {}
    for _, sec in ipairs(sections) do
      local rows = {{}, {}}
      for i, row in ipairs(sec.rows) do
        for _, name in ipairs(row) do
          if is_waste(name) then waste[#waste + 1] = {name = name, net = i == 2}
          else rows[i][#rows[i] + 1] = name end
        end
      end
      sec.rows = rows
      if #rows[1] + #rows[2] > 0 then kept[#kept + 1] = sec end
    end
    sections = kept
  end
  local custom = {}
  for _, name in ipairs(d.custom) do
    if prototypes.item[name] then custom[#custom + 1] = name end
  end
  local gp = shared.ghost_project and shared.ghost_project(player) or {}
  -- Items Missing to Maintain: maintained items TMB can't craft right now, and why
  local missing = {}
  for n, info in pairs(d.maint_missing or {}) do
    if prototypes.item[n] and d.maintain and d.maintain[n] then missing[#missing + 1] = {name = n, reason = info.reason} end
  end
  table.sort(missing, function(a, b) return a.name < b.name end)

  -- the top panel's rows: Custom (always, for its [+]), Ghost Project, Missing, Waste
  local tops = {}
  tops[#tops + 1] = {key = CUSTOM, kind = "custom", n = #custom + 1, sprite = "utility/custom_tag_icon",
    caption = {"", "[color=255,200,120]", {"tmb.custom"}, "[/color]"}}
  if #gp > 0 then
    tops[#tops + 1] = {key = GP, kind = "gp", n = #gp,
      sprite = prototypes.item["tmb-casper-tool"] and "item/tmb-casper-tool" or "utility/warning_icon",
      caption = {"", "[color=140,255,140]", {"tmb.gp-title"}, "[/color]"}}
  end
  if #missing > 0 then
    tops[#tops + 1] = {key = MISSING, kind = "missing", n = #missing, sprite = "utility/warning_icon",
      caption = {"", "[color=255,150,120]", {"tmb.maint-missing-title"}, "[/color]"}}
  end
  if #waste > 0 then
    local rows = {{}, {}}
    for _, w in ipairs(waste) do local r = rows[w.net and 2 or 1]; r[#r + 1] = w.name end
    tops[#tops + 1] = {key = WASTE, kind = "items", rows = rows, n = #waste,
      sprite = prototypes.item["spoilage"] and "item/spoilage" or "utility/trash",
      caption = {"", "[color=200,170,120]", {"tmb.mat-waste"}, "[/color]"}}
  end
  -- the panel's groups (what's shown), and the rail: every crafting-menu group with materials
  local groups, shown = {}, {}
  for _, sec in ipairs(sections) do
    local g = {key = sec.key, kind = "items", rows = sec.rows, n = #sec.rows[1] + #sec.rows[2],
      sprite = U.group_sprite(sec.group.name), caption = sec.group.localised_name}
    groups[#groups + 1] = g
    shown[sec.key] = g
  end
  local rail_groups = {}
  for _, g in ipairs(material_groups()) do
    rail_groups[#rail_groups + 1] = {key = "g:" .. g.name, sprite = U.group_sprite(g.name),
      caption = g.localised_name, n = shown["g:" .. g.name] and shown["g:" .. g.name].n or 0}
  end
  local filter = d.mat_filter or ALL
  if filter ~= ALL then
    local ok = false
    for _, g in ipairs(rail_groups) do if g.key == filter then ok = true end end
    if not ok then filter = ALL; d.mat_filter = nil end
  end

  -- rebuild only when something other than a count changed
  local parts = {width, q, filter, d.mat_waste == false and "W" or "w", d.mat_rail_top or 0, d.mattop_folded and "F" or "f",
    on_network(player, d) and "N" or "n"}
  for _, name in ipairs(custom) do parts[#parts + 1] = name .. (counts[name] and "+" or "-") end
  for n, t in pairs(d.maintain or {}) do parts[#parts + 1] = "M" .. n .. t end
  for _, e in ipairs(gp) do parts[#parts + 1] = e.name .. (e.deeper and "^" or "") .. (e.machine and "*" or "") end
  for _, m in ipairs(missing) do parts[#parts + 1] = "X" .. m.name end
  for _, list in ipairs({tops, groups}) do
    for _, g in ipairs(list) do
      parts[#parts + 1] = "|" .. g.key .. (is_collapsed(player, d, g.key) and "C" or "c")
      for _, row in ipairs(g.rows or {}) do
        parts[#parts + 1] = "/"
        for _, name in ipairs(row) do parts[#parts + 1] = name .. (counts[name] and "+" or "-") end
      end
    end
  end
  local sig = table.concat(parts, ",")
  local inner = scroll_of(frame).tmb_inner
  local top = player.gui.screen.tmb_mattop
  local top_inner = top and top.tmb_scroll.tmb_inner

  if not force and sig == d.mat_sig then
    for _, box in ipairs({inner, top_inner}) do
      for _, child in pairs(box and box.children or {}) do
        if child.type == "table" then
          for _, el in pairs(child.children) do
            local name = el.tags and el.tags.tmb_mat
            if name and el.tags.tmb_gp then
              for _, e in ipairs(gp) do
                if e.name == name then
                  if el.number ~= e.missing then el.number = e.missing end
                  el.tooltip = gp_tooltip(e, player)
                end
              end
            elseif name and not el.tags.tmb_maint_missing then
              if not el.tags.tmb_zero and el.number ~= counts[name] then el.number = counts[name] end
              U.set_qtip(el, U.quality_tip(byq, name, q, net_items))
            end
            if name and not el.tags.tmb_gp and shared.maint_badge then
              shared.maint_badge(el, player, name, counts[name] or 0, ms)
            end
          end
        end
      end
    end
    return
  end
  d.mat_sig = sig
  track_resync(player)
  inner.clear()
  local content_h = 0

  -- Network on (or Remote View): what the network holds is lit green, like the Track menu
  local net_on = on_network(player, d)
  local function lit(b, name)
    if net_on and counts[name] and b.valid then
      b.style = "tmb_track_green"
      if ms ~= SLOT then b.style.size = ms end
    end
  end
  -- the slots of one group
  local function add_slots(grid, g)
    if g.kind == "custom" then
      for i, name in ipairs(custom) do
        local cb = add_item_slot(grid, name, counts[name], {tmb_mat = name, tmb_custom = i}, q, ms)
        lit(cb, name)
        U.set_qtip(cb, U.quality_tip(byq, name, q, net_items))
        if shared.maint_badge then shared.maint_badge(cb, player, name, counts[name] or 0, ms) end
      end
      local add = grid.add{type = "choose-elem-button", elem_type = "item", style = "slot_button",
        tooltip = {"tmb.custom-add"}, tags = {tmb_custom_add = true}}
      if ms ~= SLOT then add.style.size = ms end
    elseif g.kind == "gp" then
      for _, e in ipairs(gp) do
        local b = grid.add{type = "sprite-button", style = gp_red(d, e.name) and "red_slot_button" or "slot_button",
          sprite = "item/" .. e.name, number = e.missing, tooltip = gp_tooltip(e, player),
          tags = {tmb_mat = e.name, tmb_gp = true}, mouse_button_filter = {"left", "right"}}
        if ms ~= SLOT then b.style.size = ms end
        gp_marks(b, e)
      end
    elseif g.kind == "missing" then
      for _, m in ipairs(missing) do
        local have = counts[m.name] or 0
        local target = d.maintain[m.name]
        local tip = {"", "[font=default-bold]", item_name(m.name), "[/font]\n", {"tmb.maint-why-" .. m.reason}}
        if m.reason == "ingredients" and shared.raw_chain then
          local lines, raw = shared.raw_chain(player, m.name, math.max(0, target - have))
          tip = {"", tip, "\n", {"tmb.raw-chain"}, shared.chain_text(lines, raw)}
        end
        tip = {"", tip, "\n", {"tmb.divider"}, "\n", {"tmb.gp-shortcuts"}}
        local b = grid.add{type = "sprite-button", style = "red_slot_button", sprite = "item/" .. m.name,
          tooltip = tip, tags = {tmb_mat = m.name, tmb_maint_missing = true}, mouse_button_filter = {"left", "right"}}
        if ms ~= SLOT then b.style.size = ms end
        if shared.maint_badge then shared.maint_badge(b, player, m.name, have, ms) end
      end
    else
      for ri, row in ipairs(g.rows) do
        for _, name in ipairs(row) do
          local b = add_item_slot(grid, name, counts[name], {tmb_mat = name}, q, ms)
          lit(b, name)
          U.set_qtip(b, U.quality_tip(byq, name, q, net_items))
          if shared.maint_badge then shared.maint_badge(b, player, name, counts[name] or 0, ms) end
          -- (ri == 2: added by Auto Track; they look like the rest)
        end
      end
    end
  end
  -- compact rows: each group starts with its icon (click it to fold the group), slots follow
  local function compact(box, list, cols)
    local h = 0
    for _, g in ipairs(list) do
      local folded = is_collapsed(player, d, g.key)
      local grid = box.add{type = "table", column_count = cols, style = "slot_table"}
      local cell = grid.add{type = "sprite-button", style = "tmb_mat_group_cell", sprite = g.sprite,
        number = folded and g.n or nil, tags = {tmb_strip = g.key}, mouse_button_filter = {"left"},
        tooltip = {"", "[font=default-bold]", g.caption, "[/font]  ", g.n, "\n",
          {folded and "tmb.mat-group-open" or "tmb.mat-group-fold"}}}
      cell.style.size = ms
      if not folded then add_slots(grid, g) end
      h = h + math.ceil((1 + (folded and 0 or g.n)) / cols) * ms
    end
    return h
  end

  local keys = {}
  for _, g in ipairs(tops) do keys[#keys + 1] = g.key end
  if filter == ALL then
    for _, g in ipairs(groups) do keys[#keys + 1] = g.key end
    content_h = compact(inner, groups, width)
    if #groups == 0 then
      local hint = inner.add{type = "label", caption = {"tmb.mat-empty"}}
      hint.style.single_line = false
      hint.style.width = width * ms - 16
      hint.style.margin = 8
      content_h = content_h + 72 + 16
    end
  else
    local g = shown[filter]
    if g then
      local grid = inner.add{type = "table", column_count = width, style = "slot_table"}
      add_slots(grid, g)
      content_h = math.max(1, math.ceil(g.n / width)) * ms
    else
      -- a group with nothing tracked yet: point to the Track menu (it opens on this group)
      local hint = inner.add{type = "label", caption = {"tmb.mat-group-empty"}}
      hint.style.single_line = false
      hint.style.width = width * ms - 16
      hint.style.margin = 8
      content_h = 2 * ms
    end
  end
  d.mat_keys = keys

  -- folded with something missing: the strip stays red (Ghost Project blinks it, gp_set_styles)
  local strip = player.gui.screen.tmb_mattop_strip
  if strip then
    local want = (d.mattop_folded and #missing > 0) and "tmb_fold_strip_red" or "tmb_fold_strip"
    if strip.style.name ~= want then strip.style = want end      -- (its width: top_place, below)
  end
  -- the top panel
  if top_inner then
    top_inner.clear()
    local cols = width + math.floor((RAIL_W - MAT_PAD_L) / ms)
    d.mattop_cols = cols
    local th = compact(top_inner, tops, cols)
    d.mattop_h = math.min(th, TOP_ROWS * ms)
    top.tmb_scroll.style.height = d.mattop_h
    top.tmb_scroll.vertical_scroll_policy = th > d.mattop_h and "always" or "never"
  end

  -- the rail: All, then every group with materials (dimmed: nothing shown there yet); it shows
  -- as many as fit, the wheel over it scrolls the rest into view
  local cap = side_body_cap(player)
  local body_h = math.min(math.max(content_h, 4 * RAIL_BTN), cap)
  -- "Make as tall" (cog / UI Tweaks): always the max rows tall, whatever's in it
  if U.ui(player, "tmb-mat-height-mode") == "tall" then body_h = cap end
  local fit = math.max(2, math.floor(body_h / RAIL_BTN))
  local entries = {{key = ALL, sprite = "utility/grid_view", tip = {"tmb.mat-rail-all"}, n = 1}}
  for _, g in ipairs(rail_groups) do
    entries[#entries + 1] = {key = g.key, sprite = g.sprite, n = g.n,
      tip = {"", "[font=default-bold]", g.caption, "[/font]  ", g.n, "\n", {"tmb.mat-rail-tip"}}}
  end
  local first = math.max(0, math.min(d.mat_rail_top or 0, #entries - fit))
  -- keep the picked group in view (unless you scrolled the rail away from it)
  for i, en in ipairs(entries) do
    if en.key == filter and not d.mat_rail_free then
      if i - 1 < first then first = i - 1 elseif i > first + fit then first = i - fit end
    end
  end
  d.mat_rail_top = first
  d.mat_rail_n = #entries
  d.mat_rail_fit = fit
  local rf = frame.tmb_body.tmb_rail.tmb_rail_flow
  rf.clear()
  for i = first + 1, math.min(#entries, first + fit) do
    local en = entries[i]
    local b = rf.add{type = "sprite-button", style = "tmb_rail_button", sprite = en.sprite,
      toggled = filter == en.key, tooltip = en.tip, tags = {tmb_mat_rail = en.key}, mouse_button_filter = {"left"}}
    if en.n == 0 then
      local dim = b.add{type = "sprite", sprite = "tmb-dim", resize_to_sprite = false, ignored_by_interaction = true}
      dim.style.size = RAIL_BTN - 4
      dim.style.stretch_image_to_widget_size = true
    end
  end
  d.mat_content_h = body_h
  mat_place(player)
end

-- The rail: pick a group (the picked one again, or ★: All); the Track menu follows it
local function rail_select(player, key)
  local d = pdata(player)
  if key ~= ALL and d.mat_filter == key then key = ALL end
  d.mat_filter = (key ~= ALL) and key or nil
  d.mat_rail_free = nil
  mat_refresh(player, true)
  if d.track_open then track_build(player) end
end
-- the wheel over the rail scrolls it, one button a step
local function rail_step(player, dir)
  local d = pdata(player)
  local top = math.max(0, math.min((d.mat_rail_top or 0) + dir, (d.mat_rail_n or 1) - (d.mat_rail_fit or 1)))
  if top == (d.mat_rail_top or 0) then return end
  d.mat_rail_top = top
  d.mat_rail_free = true          -- scrolled: don't pull the picked group back into view
  mat_refresh(player, true)
end

-- fold / open the top panel
local function top_fold(player)
  local d = pdata(player)
  d.mattop_folded = not d.mattop_folded or nil
  mat_build(player)
end

mat_build = function(player)
  destroy_side(player, "tmb_mat")
  local d = pdata(player)
  mat_defaults(d)
  local mode = mat_mode(player)
  local parent = player.gui.screen
  local frame = parent.add{type = "frame", name = "tmb_mat", direction = "vertical", style = "tmb_side_frame",
    raise_hover_events = true, tags = {tmb_mat_frame = true}}
  local free = (mode == "free")
  local buttons = {{name = "tmb_mat_track", sprite = "tmb-list", tooltip = {"tmb.track-open"}}}
  if free then
    buttons[#buttons + 1] = {name = "tmb_mat_lock", sprite = d.mat_locked and "tmb-lock" or "tmb-unlock",
      tooltip = d.mat_locked and {"tmb.unlock"} or {"tmb.lock"}}
  end
  buttons[#buttons + 1] = {name = "tmb_mat_settings", sprite = "tmb-cog", tooltip = {"tmb.mat-settings"}}
  buttons[#buttons + 1] = {name = "tmb_mat_collapse_all", sprite = "tmb-arrow-up", tooltip = {"tmb.collapse-all"}}
  -- one title-bar row: quality drop-down and buttons; the "Materials" title only if it fits
  local caption, quality = {"tmb.materials"}, nil
  local avail = mat_width(player) * mslot(player) + SCROLLBAR + mat_size_w(player) + RAIL_W
  local used = #buttons * (24 + 8)
  if quality_enabled() then
    quality = {selected = cur_quality(d, "mat_quality")}
    used = used + 52 + 8
  end
  -- the Network button, left of the quality: counts from the network you're standing in
  local rv = U.is_remote(player)
  local lead = {name = "tmb_mat_net", sprite = "item/logistic-robot", toggled = rv or d.mat_net or false,
    enabled = not rv,
    tooltip = rv and {"tmb.mat-net-rv"} or {d.mat_net and "tmb.mat-net-on" or "tmb.mat-net-off"}}
  used = used + 24 + 8
  if avail - used < 90 then caption = nil end
  add_titlebar(frame, caption, free and not d.mat_locked and parent == player.gui.screen, buttons, quality, lead)
  local body = frame.add{type = "flow", name = "tmb_body", direction = "horizontal"}
  body.style.horizontal_spacing = RAIL_W - RAIL_BTN
  -- the rail: a plain column (no scroll pane, so no scroll bar over it); the wheel scrolls it
  local rail = body.add{type = "flow", name = "tmb_rail", direction = "vertical"}
  rail.style.width = RAIL_BTN
  rail.style.vertical_spacing = 0
  local rf = rail.add{type = "flow", name = "tmb_rail_flow", direction = "vertical"}
  rf.style.vertical_spacing = 0
  local scroll = body.add{type = "scroll-pane", name = "tmb_scroll", style = "tmb_scroll",
    horizontal_scroll_policy = "never", vertical_scroll_policy = "auto"}
  scroll.style.maximal_height = side_body_cap(player)
  scroll.add{type = "frame", name = "tmb_inner", style = "inside_deep_frame", direction = "vertical"}
  frame.style.left_padding = 0
  -- the top panel (Custom, Ghost Project, Missing, Waste) and its fold strip, right on top
  if parent.tmb_mattop then parent.tmb_mattop.destroy() end
  if parent.tmb_mattop_strip then parent.tmb_mattop_strip.destroy() end
  local top = parent.add{type = "frame", name = "tmb_mattop", direction = "vertical", style = "tmb_side_frame"}
  local tscroll = top.add{type = "scroll-pane", name = "tmb_scroll", style = "tmb_scroll",
    horizontal_scroll_policy = "never", vertical_scroll_policy = "auto"}
  tscroll.add{type = "frame", name = "tmb_inner", style = "inside_deep_frame", direction = "vertical"}
  top.visible = not d.hidden and not d.mattop_folded
  local strip = parent.add{type = "sprite-button", name = "tmb_mattop_strip", style = "tmb_fold_strip",
    sprite = d.mattop_folded and "tmb-arrow-up" or "tmb-arrow-down", mouse_button_filter = {"left"},
    tooltip = {d.mattop_folded and "tmb.mattop-open" or "tmb.mattop-fold"}}
  strip.visible = not d.hidden
  d.mat_sig = nil
  frame.visible = not d.hidden
  mat_refresh(player, true)
end

local function set_build(player)
  destroy_side(player, "tmb_matset")
  local d = pdata(player)
  if not (d.mat_open and d.set_open) then return end
  local in_flow = false
  local parent = player.gui.screen
  local frame = parent.add{type = "frame", name = "tmb_matset", direction = "vertical", style = "tmb_side_frame"}
  frame.style.width = SET_W
  add_titlebar(frame, {"tmb.mat-settings-title"}, not in_flow, {
    {name = "tmb_matset_close", sprite = "utility/close", tooltip = {"tmb.track-close"}}
  })
  local box = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  box.style.horizontally_stretchable = true
  local body = box.add{type = "flow", direction = "vertical"}   -- spacing is set on a flow, not a frame
  body.style.vertical_spacing = 8
  -- width and height (the same settings as UI Tweaks → Materials, for the view you're in)
  local function stepper(key, caption, tip, lo, hi)
    local v = U.ui(player, key)
    local row = body.add{type = "flow", direction = "horizontal"}
    row.style.vertical_align = "center"
    local l = row.add{type = "label", caption = caption, tooltip = tip}
    l.style.width = SET_W - 40 - 3 * 32
    local minus = row.add{type = "button", caption = "−", style = "tool_button", enabled = v > lo,
      tags = {tmb_matset_step = key, dir = -1, lo = lo, hi = hi}, tooltip = {"tmb.matset-step-tip"}, mouse_button_filter = {"left"}}
    minus.style.width = 28
    local n = row.add{type = "label", caption = tostring(v)}
    n.style.width = 32
    n.style.horizontal_align = "center"
    local plus = row.add{type = "button", caption = "+", style = "tool_button", enabled = v < hi,
      tags = {tmb_matset_step = key, dir = 1, lo = lo, hi = hi}, tooltip = {"tmb.matset-step-tip"}, mouse_button_filter = {"left"}}
    plus.style.width = 28
  end
  stepper("tmb-mat-width", {"tmb.matset-width"}, {"mod-setting-description.tmb-mat-width"}, 4, 7)
  stepper("tmb-mat-max-rows", {"tmb.matset-rows"}, {"mod-setting-description.tmb-mat-max-rows"}, 3, 10)
  local tall = U.ui(player, "tmb-mat-height-mode") == "tall"
  local sw = body.add{type = "switch", switch_state = tall and "right" or "left",
    left_label_caption = {"string-mod-setting.tmb-mat-height-mode-grow"},
    right_label_caption = {"string-mod-setting.tmb-mat-height-mode-tall"},
    tooltip = {"mod-setting-description.tmb-mat-height-mode"}, tags = {tmb_matset_tall = true}}
  body.add{type = "line", direction = "horizontal"}
  -- quick toggles (the same Remote View ones as UI Tweaks → Materials; position and size live there)
  local r = rview(d)
  local opts = {
    {key = "waste", state = d.mat_waste ~= false},
    {key = "show_net", state = r.show_net ~= false},      -- (Auto Track)
    {key = "per_planet", state = r.per_planet == true},
  }
  for _, o in ipairs(opts) do
    local cb = body.add{type = "checkbox", state = o.state, caption = {"tmb.matset-" .. o.key},
      tooltip = {"tmb.matset-" .. o.key .. "-tip"}, tags = {tmb_matset_opt = o.key}}
    cb.style.maximal_width = SET_W - 40
  end
  d.set_h = 24 + 40 + #opts * 28 + 3 * 32 + 12
  frame.visible = not d.hidden
  set_place(player)
  if shared.esc_track then shared.esc_track(player, frame) end     -- Esc closes it
end

local function set_toggle(player, key, state)
  local d = pdata(player)
  if key == "waste" then
    d.mat_waste = state and nil or false
  elseif key == "show_net" then
    rview(d).show_net = state
  elseif key == "per_planet" then
    set_per_planet(player, d, state)
  end
end

-- Track menu: every material, by group tab and subgroup; click to track/untrack.
track_build = function(player)
  destroy_side(player, "tmb_track")
  local screen = player.gui.screen
  local d = pdata(player)
  if not (d.mat_open and d.track_open) then return end
  mat_defaults(d)
  local width = mat_width(player)
  d.tracked = d.tracked or {}

  -- groups and subgroups of all materials
  local groups, by_group = {}, {}
  for _, name in ipairs(all_material_names()) do
    local p = prototypes.item[name]
    local g = p.group
    if not by_group[g.name] then
      by_group[g.name] = {}
      groups[#groups + 1] = g
    end
    local list = by_group[g.name]
    local sg = p.subgroup.name
    if not (list[#list] and list[#list].key == sg) then list[#list + 1] = {key = sg, names = {}} end
    local sec = list[#list]
    sec.names[#sec.names + 1] = name
  end
  if #groups == 0 then return end
  -- the Materials rail's group; All: every group, stacked under its name
  local pick = d.mat_filter and d.mat_filter:match("^g:(.+)$")
  local show = {}
  if pick and by_group[pick] then
    for _, g in ipairs(groups) do if g.name == pick then show[1] = g end end
  else
    show = groups
  end

  local in_flow = false
  local parent = screen
  local frame = parent.add{type = "frame", name = "tmb_track", direction = "vertical", style = "tmb_side_frame"}
  -- (the group's icon, not its name: a long name doesn't fit a narrow window; the name is its tooltip)
  local title = #show == 1 and {"", {"tmb.track"}, "  [img=" .. group_sprite(show[1].name) .. "]"} or {"tmb.track"}
  add_titlebar(frame, title, not in_flow, {
    {name = "tmb_track_close", sprite = "utility/close", tooltip = {"tmb.track-close"}}
  }, nil, nil, #show == 1 and show[1].localised_name or nil)

  local net = network_names(player, d)
  net_now[player.index] = net
  local hidden = hidden_table(player, d)
  local ms = mslot(player)
  d.track_tabs_h = 0          -- (no tabs: the Materials rail picks the group)

  local scroll = frame.add{type = "scroll-pane", name = "tmb_scroll", style = "tmb_scroll",
    horizontal_scroll_policy = "never", vertical_scroll_policy = "auto"}
  scroll.style.maximal_height = side_body_cap(player)
  local inner = scroll.add{type = "frame", style = "inside_deep_frame", direction = "vertical"}
  local content_h = 0

  for _, g in ipairs(show) do
  if #show > 1 then
    local head = inner.add{type = "label", caption = {"", "[img=" .. group_sprite(g.name) .. "] ", g.localised_name},
      style = "caption_label"}
    head.style.left_padding = 4
    content_h = content_h + 24
  end
  local tab = g.name
  for _, sec in ipairs(by_group[tab]) do
    local all_on = true
    for _, name in ipairs(sec.names) do if not d.tracked[name] then all_on = false; break end end
    local strip = inner.add{type = "frame", style = "tmb_strip_frame", direction = "horizontal"}
    local label = strip.add{type = "label", caption = pretty(sec.key), style = "subheader_caption_label"}
    label.style.left_padding = 4
    local push = strip.add{type = "empty-widget"}
    push.style.horizontally_stretchable = true
    strip.add{type = "checkbox", state = all_on, tooltip = {"tmb.track-subgroup"},
      tags = {tmb_track_sg = sec.key, tmb_track_group = tab}}
    local grid = inner.add{type = "table", column_count = width, style = "slot_table"}
    content_h = content_h + STRIP_H + math.ceil(#sec.names / width) * ms
    for _, name in ipairs(sec.names) do
      local b = add_item_slot(grid, name, nil, {tmb_track_item = name}, nil, ms)
      b.tooltip = {"tmb.track-slot-tip"}
      style_track_slot(b, track_state(d, name, net, hidden))
    end
  end
  end
  d.track_content_h = content_h
  frame.visible = not d.hidden
  track_place(player)
end

-- Update the Track menu in place (no rebuild), so its scroll position is kept.
local function track_sync_grid(grid, d, player)
  local net = player and net_now[player.index] or {}
  local hidden = player and hidden_table(player, d) or {}
  local all_on = true
  for _, b in pairs(grid.children) do
    local name = b.tags and b.tags.tmb_track_item
    if name then
      style_track_slot(b, track_state(d, name, net, hidden))
      if not d.tracked[name] then all_on = false end
    end
  end
  -- the subgroup's strip sits right before its grid; its checkbox is the last child
  local inner, prev = grid.parent, nil
  for _, child in pairs(inner.children) do
    if child == grid then break end
    prev = child
  end
  if prev then
    local kids = prev.children
    local box = kids[#kids]
    if box and box.type == "checkbox" then box.state = all_on end
  end
end

-- Click: track / untrack. Right-click a network item: hide it from Auto Track (and back).
local function track_toggle(player, name, right)
  local d = pdata(player)
  d.tracked = d.tracked or {}
  local net = net_now[player.index] or {}
  if right then
    if net[name] then
      local hidden = hidden_table(player, d)
      hidden[name] = (not hidden[name]) or nil
    end
    return
  end
  d.tracked[name] = (not d.tracked[name]) or nil
end

-- Remote View: the network changed (panned, other planet): recolour the Track menu in place.
track_resync = function(player)
  local frame = find_side(player, "tmb_track")
  if not (frame and frame.valid) then return end
  local d = pdata(player)
  net_now[player.index] = network_names(player, d)
  local inner = frame.tmb_scroll.children[1]
  if not inner then return end
  for _, child in pairs(inner.children) do
    if child.type == "table" then track_sync_grid(child, d, player) end
  end
end

local function mat_set_open(player, open)
  local d = pdata(player)
  d.mat_open = open
  d.gp_auto = nil
  local screen = player.gui.screen
  if open then
    mat_build(player)
    track_build(player)
    set_build(player)
  else
    destroy_side(player, "tmb_mat")
    destroy_side(player, "tmb_track")
    destroy_side(player, "tmb_matset")
    destroy_side(player, "tmb_mattop")
    destroy_side(player, "tmb_mattop_strip")
    d.mat_x = nil
  end
  mat_toggle_place(player)
end

local function mat_click(player, e, tags)
  local d = pdata(player)
  local name = tags.tmb_mat
  local q = cur_quality(d, "mat_quality")
  local left = e.button == defines.mouse_button_type.left
  local right = e.button == defines.mouse_button_type.right
  if e.button == defines.mouse_button_type.middle then
    if tags.tmb_custom then
      table.remove(d.custom, tags.tmb_custom)     -- middle-click removes from the Custom bar
      mat_refresh(player, true)
    end
    return
  end
  if player.controller_type == defines.controllers.remote then
    -- Remote View: no crafting; a click puts the ghost in hand
    if left and not e.control then return C.grab_ghost(player, name, q) end
    return
  end
  if left and e.shift then
    craft(player, name, 1, q)
  elseif right and e.shift then
    craft(player, name, 5, q)
  elseif left then
    pick(player, name, true, q)
  elseif right and not e.control then
    -- like the TMB panel: its ghost in hand (only for things that can be placed)
    local p = prototypes.item[name]
    if p and (p.place_result or p.place_as_tile_result) then C.grab_ghost(player, name, q) end
  end
end

local function add_custom(player, name)
  local d = pdata(player)
  mat_defaults(d)
  for _, n in ipairs(d.custom) do if n == name then return end end
  d.custom[#d.custom + 1] = name
end

-- A craft for the Casper job came up short: blink the missing Ghost Project slots red and, if the
-- Materials panel was closed, open it for a few seconds. Repeated fails restart the blink and the timer.
local function gp_alert(player, names)
  local d = pdata(player)
  local set = {}
  for _, n in pairs(names) do set[n] = true end
  d.gp_blink = {names = set, start = game.tick, step = GP_BLINK_TICKS, phase = -1}
  if not d.mat_open then
    mat_set_open(player, true)
    d.gp_auto = true
  end
  if d.gp_auto then d.gp_close_at = game.tick + GP_HOLD_TICKS end
  mat_refresh(player, true)
  storage.gp_active = storage.gp_active or {}
  storage.gp_active[player.index] = true
end
shared.gp_alert = gp_alert
shared.mat_force_refresh = function(player) mat_refresh(player, true) end

-- TMB's equipment frame moved or resized: the Materials panel resting on it follows
shared.mat_relayout = function(player)
  if pdata(player).mat_open and on_equip(player) then mat_refresh(player, true) end
end

-- Hovering or clicking an auto-opened panel keeps it open (it's yours to close from then on).
local function gp_keep(player)
  local d = pdata(player)
  d.gp_auto = nil
end

local function gp_set_styles(player, d, red)
  local frame = find_side(player, "tmb_mat")
  if not (frame and frame.valid) then return end
  local top = player.gui.screen.tmb_mattop
  if not top then return end
  for _, child in pairs(top.tmb_scroll.tmb_inner.children) do
    if child.type == "table" then
      for _, el in pairs(child.children) do
        local t = el.tags
        if t and t.tmb_gp and d.gp_blink.names[t.tmb_mat] then
          el.style = red and "red_slot_button" or "slot_button"
          local ms = mslot(player)
          if ms ~= SLOT then el.style.size = ms end
        end
      end
    end
  end
  -- folded: the fold strip blinks along
  local strip = player.gui.screen.tmb_mattop_strip
  if strip and d.mattop_folded then
    local want = red and "tmb_fold_strip_red" or "tmb_fold_strip"
    if strip.style.name ~= want then strip.style = want; top_place(player) end
  end
end

-- Every tick, only for players with a blink or an auto-open running.
local function gp_tick(tick)
  local active = storage.gp_active
  if not (active and next(active)) then return end
  for index in pairs(active) do
    local player = game.get_player(index)
    local d = player and storage.players and storage.players[index]
    if not (d and player.valid) then
      active[index] = nil
    else
      local b = d.gp_blink
      -- timers saved by 0.9.4/0.9.5 followed the game speed setting and could be minutes long
      if b and b.step > GP_BLINK_TICKS then b.step = GP_BLINK_TICKS end
      if d.gp_close_at and d.gp_close_at > tick + GP_HOLD_TICKS then d.gp_close_at = tick + GP_HOLD_TICKS end
      if b then
        local phase = math.floor((tick - b.start) / b.step)
        if phase ~= b.phase then
          b.phase = phase
          if phase >= GP_BLINK_PHASES then
            gp_set_styles(player, d, false)
            d.gp_blink = nil
          else
            gp_set_styles(player, d, phase % 2 == 0)
          end
        end
      end
      if d.gp_auto and tick >= (d.gp_close_at or 0) then
        mat_set_open(player, false)
      end
      if not d.gp_blink and not d.gp_auto then active[index] = nil end
    end
  end
end

return {
  gp_alert = gp_alert,
  gp_keep = gp_keep,
  gp_tick = gp_tick,
  mod_gui = mod_gui,
  NOT_MATERIAL = NOT_MATERIAL,
  material_cache = material_cache,
  is_material = is_material,
  all_materials = all_materials,
  all_material_names = all_material_names,
  collect_materials = collect_materials,
  CUSTOM = CUSTOM,
  TYPE_WORDS = TYPE_WORDS,
  item_type_cache = item_type_cache,
  item_type = item_type,
  sort_by_type = sort_by_type,
  EQUIP_H = EQUIP_H,
  SIDE_CHROME_H = SIDE_CHROME_H,
  SIDE_CHROME_W = SIDE_CHROME_W,
  STRIP_H = STRIP_H,
  mat_mode = mat_mode,
  mat_defaults = mat_defaults,
  mat_width = mat_width,
  pretty = pretty,
  mat_offsets = mat_offsets,
  MAX_ROWS = MAX_ROWS,
  side_body_cap = side_body_cap,
  side_size = side_size,
  track_place = track_place,
  mat_toggle_place = mat_toggle_place,
  mat_place = mat_place,
  add_titlebar = add_titlebar,
  add_section = add_section,
  mat_refresh = mat_refresh,
  mat_build = mat_build,
  track_build = track_build,
  track_sync_grid = track_sync_grid,
  mat_set_open = mat_set_open,
  mat_click = mat_click,
  add_custom = add_custom,
  is_collapsed = is_collapsed,
  set_collapsed = set_collapsed,
  set_build = set_build,
  set_place = set_place,
  set_toggle = set_toggle,
  track_toggle = track_toggle,
  track_resync = track_resync,
  hidden_table = hidden_table,
  rview = rview,
  rail_select = rail_select,
  top_fold = top_fold,
  material_groups = material_groups,
  rail_step = rail_step,
  scroll_of = scroll_of,
  is_waste = is_waste,
}
