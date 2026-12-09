-- Stretched bar (UI Tweaks, "Stretch to the left screen edge").
--
-- The bar reaches the left edge of the screen and its right edge stays against the game's shortcut
-- bar. The game's own equipment panel (armour, guns, ammo) and crafting queue are hidden for that
-- player, and TMB shows its own versions in the space on the left:
--   equipment: click / right-click work like the game's slots (cursor_transfer / cursor_split);
--              right-click on armour with an empty hand opens its equipment grid
--   crafting queue: click cancels 1, right-click cancels 5, like the game's queue
-- Turning the option off, closing the bar or the game hiding it brings the game's panels back.

local events = require("scripts.events")
local U = require("scripts.util")
local B = require("scripts.buildables")
local shared = require("scripts.shared")

local EVERY = 10      -- ticks between checks (only for players with the stretched bar open)

local function active(player)
  local d = U.pdata(player)
  return d.open and not d.hidden and U.beta_on(player)
end

-- TMB's equipment frame and crafting queue: always on in the current layout, open or collapsed
-- (only Legacy, or the game hiding its own panels, brings the game's back)
local function pieces_on(player)
  return not U.pdata(player).hidden and U.beta_on(player)
end

-- Hide / show the game's panels. Only undoes what TMB did.
local function sync_vanilla(player)
  local d = U.pdata(player)
  local want = active(player)
  local want_pieces = pieces_on(player)
  local gvs = player.game_view_settings
  -- the game's quickbar (toolbelt): hidden while the TMB bar is open, back when it's collapsed.
  -- The shortcut bar has its own switch and stays.
  -- (Debug tools can force it hidden). The game's equipment and crafting queue stay hidden either
  -- way: TMB's own replace them, open or collapsed.
  local want_qb = want or d.dbg_hide_qb == true
  if want_qb and not d.qb_hidden then
    d.qb_hidden = true
    gvs.show_quickbar = false
  elseif not want_qb and d.qb_hidden then
    gvs.show_quickbar = true
    d.qb_hidden = nil
  end
  if want_pieces and not d.vanilla_hidden then
    gvs.show_tool_bar = false
    gvs.show_crafting_queue = false
    d.vanilla_hidden = true
  elseif not want_pieces and d.vanilla_hidden then
    d.cq_preview = nil                       -- the preview ends with the Beta layout
    gvs.show_tool_bar = true
    gvs.show_crafting_queue = true
    d.vanilla_hidden = nil
  end
end

local EQ, CQ = "tmb_equip_win", "tmb_cq_win"
local CQ_GAP = 4          -- crafting queue: gap to the equipment frame and to the screen bottom (GUI px)
local EQ_EDGE = 12        -- the equipment frame's drawn edge reaches this far past its layout width (GUI px, measured)

local function destroy_pieces(player)
  local screen = player.gui.screen
  if screen[EQ] then screen[EQ].destroy() end
  if screen[CQ] then screen[CQ].destroy() end
end

local function inventories(player)
  local ch = player.character
  if not (ch and ch.valid) then return nil end
  return ch.get_inventory(defines.inventory.character_guns), ch.get_inventory(defines.inventory.character_ammo),
    ch.get_inventory(defines.inventory.character_armor), ch
end

local EMPTY = {guns = "utility/empty_gun_slot", ammo = "utility/empty_ammo_slot", armor = "utility/empty_armor_slot"}

-- Debug tools (cog window): a fake crafting queue to check the layout. Nothing is crafted.
local function preview_queue(player)
  local n = U.pdata(player).cq_preview
  if not n then U.pdata(player).cq_fake = nil; return nil end
  local d = U.pdata(player)
  -- the fake queue is kept, so the queue's clicks and buttons can cancel from it like a real one
  if d.cq_fake and d.cq_fake_n == n then return d.cq_fake end
  local out, k = {}, 0
  local names = {}
  for name, r in pairs(player.force.recipes) do
    if r.enabled and not r.hidden then names[#names + 1] = name end
  end
  table.sort(names)
  if #names == 0 then names = {"inserter"} end
  for i = 1, n do
    k = k + 1
    out[i] = {index = i, recipe = names[(i * 7) % #names + 1], count = (i * 13) % 49 + 1, prerequisite = false, preview = true}
  end
  d.cq_fake, d.cq_fake_n = out, n
  return out
end

-- cancel from the fake queue (Debug tools): same rules as the game's queue
local function fake_cancel(player, index, count)
  local d = U.pdata(player)
  local q = d.cq_fake
  if not q then return end
  for i, e in ipairs(q) do
    if e.index == index then
      e.count = e.count - count
      if e.count <= 0 then table.remove(q, i) end
      break
    end
  end
  for i, e in ipairs(q) do e.index = i end
  d.cq_preview = #q > 0 and #q or nil
  d.cq_fake_n = d.cq_preview
  if not d.cq_preview then d.cq_fake = nil end
end
-- the crafting slot's animation frame for a progress (0..1)
local FRAMES = 64
local function anim_frame(anim, p)
  local i = math.max(0, math.min(FRAMES - 1, math.floor((p or 0) * FRAMES)))
  return "tmb-craft-" .. anim .. "-" .. i
end

local function set_progress(player, d, first)
  if not (first and first.valid) then return end
  local p = d.cq_preview and ((game.tick % 120) / 120) or U.craft_progress(player)   -- preview keeps moving
  local pb = first.tmb_cq_progress
  if pb then pb.value = p end
  local sp = first.tmb_cq_anim
  if sp and sp.tags and sp.tags.anim then
    local want = anim_frame(sp.tags.anim, p)
    if sp.sprite ~= want then sp.sprite = want end
  end
end

-- Crafting queue settings (the queue's cog): how the crafting slot shows progress, as pictures
local ANIMS = {"clock", "fill", "bar"}
local cq_set_build
cq_set_build = function(player)
  local screen = player.gui.screen
  if screen.tmb_cq_set then screen.tmb_cq_set.destroy() end
  local d = U.pdata(player)
  if not d.cq_set_open then return end
  local frame = screen.add{type = "frame", name = "tmb_cq_set", direction = "vertical", style = "tmb_side_frame"}
  local bar = frame.add{type = "flow", direction = "horizontal"}
  bar.style.horizontal_spacing = 8
  bar.style.vertical_align = "center"
  bar.add{type = "label", caption = {"tmb.cq-set-title"}, style = "frame_title", ignored_by_interaction = true}
  local drag = bar.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.height = 24
  drag.style.horizontally_stretchable = true
  drag.drag_target = frame
  bar.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
    tooltip = {"tmb.track-close"}, tags = {tmb_cq_set_close = true}, mouse_button_filter = {"left"}}
  local box = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  box.add{type = "label", caption = {"tmb.cq-anim"}, tooltip = {"tmb.cq-anim-tip"}, style = "caption_label"}
  local row = box.add{type = "flow", direction = "horizontal"}
  row.style.horizontal_spacing = 16
  row.style.top_margin = 6
  local cur = U.ui(player, "tmb-cq-anim") or "clock"
  for _, a in ipairs(ANIMS) do
    local cell = row.add{type = "flow", direction = "vertical"}
    cell.style.horizontal_align = "center"
    local b = cell.add{type = "sprite-button", style = "slot_button", sprite = "tmb-craft-preview-" .. a,
      toggled = a == cur, tags = {tmb_cq_anim = a}, tooltip = {"tmb.cq-anim-" .. a .. "-tip"}, mouse_button_filter = {"left"}}
    b.style.size = 56
    cell.add{type = "label", caption = {"tmb.cq-anim-" .. a}}
  end
  -- Slot / Button opacity: slider (5 % steps) and − / + (1 %, Ctrl 10 %), the queue updates live
  for _, o in ipairs({{key = "tmb-cq-slot-opacity", id = "slot"}, {key = "tmb-cq-btn-opacity", id = "btn"}}) do
    local h = box.add{type = "label", caption = {"tmb.cq-op-" .. o.id}, tooltip = {"tmb.cq-op-" .. o.id .. "-tip"},
      style = "caption_label"}
    h.style.top_margin = 10
    local r = box.add{type = "flow", direction = "horizontal"}
    r.style.vertical_align = "center"
    r.style.horizontal_spacing = 6
    local v = U.ui(player, o.key) or 100
    local sl = r.add{type = "slider", minimum_value = 0, maximum_value = 100, value = v, value_step = 5,
      tags = {tmb_cq_op = o.key}, tooltip = {"tmb.cq-op-" .. o.id .. "-tip"}}
    sl.style.width = 140
    r.add{type = "button", caption = "−", style = "tool_button", tags = {tmb_cq_op_step = o.key, dir = -1},
      enabled = v > 0, tooltip = {"tmb.cq-op-step-tip"}, mouse_button_filter = {"left"}}.style.width = 28
    local l = r.add{type = "label", name = "tmb_cq_op_val_" .. o.id, caption = v .. "%"}
    l.style.width = 40
    l.style.horizontal_align = "center"
    r.add{type = "button", caption = "+", style = "tool_button", tags = {tmb_cq_op_step = o.key, dir = 1},
      enabled = v < 100, tooltip = {"tmb.cq-op-step-tip"}, mouse_button_filter = {"left"}}.style.width = 28
  end
  -- just above the crafting queue
  local cq = screen[CQ]
  if d.cq_set_loc then
    frame.location = d.cq_set_loc
  elseif cq and cq.valid and cq.location then
    local scale = player.display_scale
    local x = cq.location.x or cq.location[1]
    local y = cq.location.y or cq.location[2]
    frame.location = {x, math.max(0, y - math.floor(150 * scale))}
  end
  frame.visible = not d.hidden
  if shared.esc_track then shared.esc_track(player, frame) end     -- Esc closes it
end
shared.esc_closers = shared.esc_closers or {}
shared.esc_closers.tmb_cq_set = function(player)
  U.pdata(player).cq_set_open = nil
  cq_set_build(player)
end

local function queue_of(player)
  return preview_queue(player) or U.craft_queue(player) or {}
end

local function stack_sig(inv, i)
  local s = inv and inv[i]
  if not (s and s.valid_for_read) then return "-" end
  return s.name .. ":" .. s.quality.name .. ":" .. s.count
end

-- room in the inventory for what cancelling one craft of this recipe gives back
local function room_for(player, recipe_name)
  local inv = U.main_inventory and U.main_inventory(player) or player.get_main_inventory()
  local r = player.force.recipes[recipe_name]
  if not (inv and r) then return true end
  for _, ing in ipairs(r.ingredients or {}) do
    if ing.type == "item" and not inv.can_insert{name = ing.name, count = ing.amount} then return false end
  end
  return true
end


-- Everything that changes what's drawn (progress aside).
local function signature(player, g)
  local guns, ammo, armor, ch = inventories(player)
  local parts = {g.eq_x, g.gap_x, g.gap_w, g.top, g.h, g.gs, g.rows, g.tabs_at,
    U.pdata(player).mat_open and "M" or "m"}
  if guns then
    for i = 1, #guns do parts[#parts + 1] = stack_sig(guns, i) end
    for i = 1, #ammo do parts[#parts + 1] = stack_sig(ammo, i) end
    parts[#parts + 1] = stack_sig(armor, 1)
    parts[#parts + 1] = "s" .. tostring(ch.selected_gun_index)
  end
  parts[#parts + 1] = "|"
  parts[#parts + 1] = "p" .. tostring(U.pdata(player).cq_preview)
  parts[#parts + 1] = U.pdata(player).cq_stalled and "stalled" or (U.pdata(player).cq_cancel_job and "job" or "-")
  parts[#parts + 1] = (shared.maint_paused and shared.maint_paused(player)) and "MP" or "mp"
  parts[#parts + 1] = (shared.maint_any and shared.maint_any(player)) and "MA" or "ma"
  parts[#parts + 1] = U.pdata(player).cq_collapsed and "F" or "f"
  parts[#parts + 1] = U.pdata(player).cq_idle_open and "I" or "i"
  for _, e in ipairs(U.pdata(player).cq_fake or {}) do parts[#parts + 1] = e.count end
  local E = g.eq or {}
  parts[#parts + 1] = tostring(E.two) .. "/" .. tostring(E.es) .. "/" .. tostring(E.mat) .. "/" .. tostring(E.charge)
    .. "/" .. tostring(E.anchor) .. "/" .. tostring(E.oy)
  parts[#parts + 1] = U.ui(player, "tmb-beta-cq-cols") .. "/" .. U.ui(player, "tmb-beta-cq-rows")
    .. "/" .. U.ui(player, "tmb-beta-cq-slot")
  for _, q in ipairs(queue_of(player)) do parts[#parts + 1] = q.recipe .. "x" .. q.count end
  return table.concat(parts, ",")
end

-- the armour's stored energy (personal batteries), or nil when it has no grid or no batteries
local function armor_charge(stack)
  if not (stack and stack.valid_for_read) then return nil end
  local ok, grid = pcall(function() return stack.grid end)
  if not (ok and grid) then return nil end
  local cap = grid.battery_capacity or 0
  if cap <= 0 then return nil end
  return (grid.available_in_batteries or 0) / cap, grid.available_in_batteries or 0, cap
end
local function joules(j)
  local units = {"J", "kJ", "MJ", "GJ", "TJ"}
  local i = 1
  while j >= 1000 and i < #units do j = j / 1000; i = i + 1 end
  return string.format(j >= 100 and "%.0f %s" or "%.1f %s", j, units[i])
end

local function add_slot(parent, gs, kind, i, stack, selected, charge_h)
  local has = stack and stack.valid_for_read
  local b = parent.add{type = "sprite-button", style = selected and "yellow_slot_button" or "slot_button",
    sprite = has and ("item/" .. stack.name) or EMPTY[kind],
    number = (has and kind == "ammo") and stack.count or nil,
    quality = has and U.badge(stack.quality.name) or nil,
    elem_tooltip = has and {type = "item-with-quality", name = stack.name, quality = stack.quality.name} or nil,
    tags = {tmb_eq = kind, tmb_eq_i = i}, mouse_button_filter = {"left", "right"}}
  if gs ~= U.SLOT then b.style.size = gs end
  -- armour: a charge bar along the bottom for the energy in its batteries
  if kind == "armor" then
    local frac, have, cap = armor_charge(stack)
    local ch = charge_h or 4                                -- UI Tweaks — Equipment panel; 0 = no bar
    if frac and ch > 0 then
      local pb = b.add{type = "progressbar", name = "tmb_armor_charge", value = frac, ignored_by_interaction = true}
      pb.style.width = gs - 6
      pb.style.top_margin = gs - 5 - ch
      pb.style.left_margin = 3
      pb.style.color = {0.95, 0.8, 0.2}
      pcall(function() pb.style.bar_width = ch end)
      -- (the game shows elem_tooltip over tooltip: put the armour's name in ours instead)
      b.elem_tooltip = nil
      b.tooltip = {"tmb.armor-charge", joules(have), joules(cap), math.floor(frac * 100 + 0.5),
        prototypes.item[stack.name].localised_name}
    end
  end
  return b
end

local filling = {}   -- [player index]: fill is running (it can be asked again from inside itself)
local fill_inner
local function fill(player)
  if filling[player.index] then filling[player.index] = "again"; return end
  filling[player.index] = true
  local ok, err = pcall(fill_inner, player)
  local again = filling[player.index] == "again"
  filling[player.index] = nil
  if not ok then error(err, 0) end
  if again then return fill(player) end
end
fill_inner = function(player)
  destroy_pieces(player)
  if not pieces_on(player) then return end
  local screen = player.gui.screen
  if not (screen.tmb_bar and screen.tmb_bar.valid) then return end
  local d = U.pdata(player)
  local g = B.geometry(player)
  d.stretch_sig = signature(player, g)
  local gs, scale = g.gs, player.display_scale

  -- equipment: its own frame in the lower-left corner like the game's, just big enough for the slots:
  -- armour on the left (centred), 3 guns over 3 ammo beside it. Bottom lined up with the bar's.
  local guns, ammo, armor, ch = inventories(player)
  local E = g.eq or {}
  local two = E.two
  if two == nil then two = g.rows >= 2 or g.tabs_at == "top" end
  local es = E.es or gs                                -- equipment slot size (UI Tweaks — Equipment panel)
  local mbtn = E.mat or "above"
  local chh = E.charge
  local ng = guns and #guns or 3
  local sel = ch and ch.selected_gun_index
  -- Materials show / hide (Beta: it lives here, in every Materials position)
  local function mat_button(parent, size)
    local open = U.pdata(player).mat_open and true or false
    local b = parent.add{type = "sprite-button", name = "tmb_mat_toggle", style = "slot_button", sprite = "tmb-list",
      tooltip = {open and "tmb.mat-close" or "tmb.mat-toggle"}, toggled = open}
    b.style.size = size
  end
  local eqf = screen.add{type = "frame", name = EQ, style = "tmb_bar_frame", direction = "horizontal"}
  local inner = eqf.add{type = "frame", style = "quick_bar_inner_panel", direction = "horizontal"}
  local eq_h
  local function column()                               -- 2 slots tall, its content centred
    local f = inner.add{type = "flow", direction = "vertical"}
    f.style.vertical_spacing = 0
    f.style.height = 2 * es
    f.style.right_margin = 4
    f.style.vertical_align = "center"
    return f
  end
  if two then
    if mbtn == "left" then mat_button(column(), es) end  -- Materials show / hide, left of the armour
    local af = column()
    if mbtn == "above" then
      af.style.vertical_align = "top"
      mat_button(af, es)                                 -- Materials show / hide, above the armour
    end
    add_slot(af, es, "armor", 1, armor and armor[1], false, chh)
    local t = inner.add{type = "table", column_count = ng, style = "slot_table"}
    for i = 1, ng do add_slot(t, es, "guns", i, guns and guns[i], sel == i) end
    for i = 1, ng do add_slot(t, es, "ammo", i, ammo and ammo[i], sel == i) end
    eq_h = 2 * es + 16                                   -- frame padding: top 5, bottom 11
  else
    local t = inner.add{type = "table", column_count = (mbtn == "hidden" and 1 or 2) + 2 * ng, style = "slot_table"}
    if mbtn ~= "hidden" then mat_button(t, es) end       -- one row: Materials show / hide left of the armour
    add_slot(t, es, "armor", 1, armor and armor[1], false, chh)
    for i = 1, ng do
      add_slot(t, es, "guns", i, guns and guns[i], sel == i)
      add_slot(t, es, "ammo", i, ammo and ammo[i], sel == i)
    end
    eq_h = es + 16
  end
  local bar_bottom = g.top + math.floor(g.h * scale + 0.5) + (E.oy or 0)
  eqf.location = {g.eq_x, bar_bottom - math.floor(eq_h * scale + 0.5)}
  -- for the Materials panel ("Above equipment panel" sits right on this frame, as wide as it)
  do
    local d = U.pdata(player)
    local top, w = bar_bottom - math.floor(eq_h * scale + 0.5), g.eq_w + EQ_EDGE
    if d.eq_top ~= top or d.eq_w ~= w or d.eq_x ~= g.eq_x then
      d.eq_top, d.eq_w, d.eq_x = top, w, g.eq_x
      if shared.mat_relayout then shared.mat_relayout(player) end
    end
  end

  -- crafting queue: no background, along the bottom of the gap between the equipment frame and the
  -- bar. Only the items take clicks; the rest of the gap belongs to the game.
  local queue = queue_of(player)
  -- idle (nothing queued): only ▾ and ⚙ show; ▾ opens the rest of the buttons
  local idle = #queue == 0
  local idle_open = idle and d.cq_idle_open
  local pad = math.floor(8 * scale)
  -- like vanilla: right next to the equipment frame with a thin gap, and the same thin gap
  -- above the bottom of the screen; UI Tweaks : Beta → Crafting queue — move nudges it
  local thin = math.floor((U.ui(player, "tmb-beta-cq-gap") or CQ_GAP) * scale + 0.5)
  -- queue slot size (Debug tools → Crafting queue), "bar" = the bar's
  local qs = tonumber(U.ui(player, "tmb-beta-cq-slot")) or gs
  local want_cols = U.ui(player, "tmb-beta-cq-cols")
  local want_rows = U.ui(player, "tmb-beta-cq-rows")
  local fit_rows = math.max(1, math.floor((g.h - 16) / qs))
  local max_rows = want_rows > 0 and math.min(want_rows, fit_rows) or fit_rows
  local function cols_for(usable)
    local c = math.max(1, math.floor(usable / (qs * scale)))
    if want_cols > 0 then c = math.min(c, want_cols) end
    return c
  end
  local usable = g.gap_w - thin - pad
  local per_row = cols_for(usable)
  -- collapsed: only the current craft (with +N waiting), then the buttons
  local collapsed = d.cq_collapsed and #queue > 1
  local waiting = collapsed and (#queue - 1) or 0
  if collapsed then queue = {queue[1]} end
  local nbtn = (idle and not idle_open) and 2 or 5
  local nslots = #queue + nbtn                    -- the crafts, then ⏸ ⟲ ✕ ▾ ⚙ (idle: ▾ ⚙)
  local need = math.ceil(nslots / per_row)
  local scrolls = need > max_rows
  if scrolls then
    -- the (hidden) scrollbar still takes its width inside the pane: leave room so no slot is cut off
    per_row = cols_for(usable - U.SCROLLBAR * scale)
    need = math.ceil(nslots / per_row)
  end
  local nrows = math.min(need, max_rows)
  local cq = screen.add{type = "flow", name = CQ, direction = "vertical"}
  local holder = cq
  if scrolls then
    holder = cq.add{type = "scroll-pane", name = "tmb_cq_pane", style = "tmb_scroll",
      horizontal_scroll_policy = "never", vertical_scroll_policy = "dont-show-but-allow-scrolling"}
    holder.style.height = max_rows * qs
    holder.style.width = per_row * qs + U.SCROLLBAR
  end
  local qt = holder.add{type = "table", name = "tmb_cq_table", column_count = math.min(per_row, nslots), style = "slot_table"}
  -- Slot / Button opacity (the queue's cog): faded copies of the vanilla styles (data.lua)
  local sop, bop = U.ui(player, "tmb-cq-slot-opacity") or 100, U.ui(player, "tmb-cq-btn-opacity") or 100
  local slot_style = sop < 100 and ("tmb_cq_slot_" .. sop) or "slot_button"
  local tool_style = bop < 100 and ("tmb_cq_tool_" .. bop) or "tool_button"
  for k, q in ipairs(queue) do
    local b
    if q.preview then
      b = qt.add{type = "sprite-button", style = slot_style, sprite = "recipe/" .. q.recipe, number = q.count,
        tooltip = {"", {"tmb.cq-preview-tip"}, "\n", {"tmb.cq-slot-tip"}}, tags = {tmb_cq = q.index, tmb_cq_fake = true},
        mouse_button_filter = {"left", "right"}}
    else
      b = qt.add{type = "sprite-button", style = slot_style, sprite = "recipe/" .. q.recipe, number = q.count,
        elem_tooltip = {type = "recipe", name = q.recipe}, tooltip = {"tmb.cq-slot-tip"},
        tags = {tmb_cq = q.index}, mouse_button_filter = {"left", "right"}}
    end
    if qs ~= U.SLOT then b.style.size = qs end
    if k == 1 then
      -- the crafting slot shows its progress: Clock (radial wipe) / Fill (bottom to top) / Bar
      local anim = U.ui(player, "tmb-cq-anim") or "clock"
      if anim == "bar" then
        local pb = b.add{type = "progressbar", name = "tmb_cq_progress", value = U.craft_progress(player),
          ignored_by_interaction = true}
        pb.style.width = qs - 6
        pb.style.top_margin = qs - 9
        pb.style.left_margin = 3
        pcall(function() pb.style.bar_width = 4 end)
      else
        local sp = b.add{type = "sprite", name = "tmb_cq_anim", ignored_by_interaction = true,
          sprite = anim_frame(anim, U.craft_progress(player)), tags = {anim = anim}}
        -- (a button's children start inside its padding: no padding on this slot, so the
        -- animation covers it exactly, edge to edge)
        b.style.padding = 0
        -- 10 px smaller than the slot: measured in game, this sits exactly on the slot
        sp.style.width, sp.style.height = qs - 10, qs - 10
        sp.style.stretch_image_to_widget_size = true
        sp.style.margin = 0
        sp.style.padding = 0
      end
    end
  end
  if waiting > 0 and qt.children[1] then
    local plus = qt.children[1].add{type = "label", style = "count_label", caption = "+" .. waiting,
      ignored_by_interaction = true}
    plus.style.top_margin = -2
  end
  -- at the back of the queue: ⤺ Cancel last (the game's clicks), ✕ Cancel all (click twice)
  local d = U.pdata(player)
  local arm = d.cq_cancel_all_tick and (game.tick - d.cq_cancel_all_tick) < 120
  local job, stalled = d.cq_cancel_job, d.cq_stalled
  local mp = shared.maint_paused and shared.maint_paused(player)
  for _, spec in ipairs({
    {sprite = mp and "utility/play" or "utility/pause", tag = "pause", lit = mp,
     tip = {mp and "tmb.cq-maint-resume-tip" or "tmb.cq-maint-pause-tip"}},
    {sprite = "utility/reset", tip = {"tmb.cq-cancel-last-tip"}, tag = "last"},
    {sprite = "utility/close_black", tag = "all",
     style = stalled and "red_slot_button" or (job and "yellow_slot_button" or nil),
     tip = stalled and {"", {"tmb.cq-cancel-all-stalled"}, d.cq_cancel_pause and {"", "\n", {"tmb.cq-paused"}} or ""}
       or job and {"", {"tmb.cq-cancel-all-running"}, d.cq_cancel_pause and {"", "\n", {"tmb.cq-paused"}} or ""}
       or {arm and "tmb.cq-cancel-all-confirm" or "tmb.cq-cancel-all-tip"}},
    {sprite = (idle and not idle_open or (not idle and d.cq_collapsed)) and "tmb-arrow-up" or "tmb-arrow-down",
     tag = "fold",
     tip = {idle and (idle_open and "tmb.cq-idle-close-tip" or "tmb.cq-idle-open-tip")
       or (d.cq_collapsed and "tmb.cq-expand-tip" or "tmb.cq-collapse-tip")}},
    {sprite = "tmb-cog", tag = "cog", tip = {"tmb.cq-cog-tip"}},
  }) do
    if not (idle and not idle_open and spec.tag ~= "fold" and spec.tag ~= "cog") then
    -- light grey like the game's tool buttons; yellow while cancelling, red while waiting for room
    local b = qt.add{type = "sprite-button", style = spec.style or tool_style, sprite = spec.sprite, tooltip = spec.tip,
      tags = {tmb_cq_btn = spec.tag}, mouse_button_filter = {"left", "right"},
      toggled = ((spec.tag == "all" and arm and not job) or spec.lit) and true or false}
    b.style.size = qs                                    -- tool_button is smaller: match the slots
    b.style.padding = math.floor(qs / 5)
    end
  end
  local bottom = player.display_resolution.height - thin
  local ox = math.floor(U.ui(player, "tmb-beta-cq-offset-x") * scale + 0.5)
  local oy = math.floor(U.ui(player, "tmb-beta-cq-offset-y") * scale + 0.5)
  local qx
  if E.anchor == "bar" then
    -- equipment right next to the bar: the queue sits on its left, its right edge a thin gap away
    local qw = math.min(per_row, nslots) * qs + (scrolls and U.SCROLLBAR or 0)
    qx = g.eq_x - thin - math.floor(qw * scale + 0.5)
  else
    qx = g.gap_x + math.floor(EQ_EDGE * scale + 0.5) + thin
  end
  -- Remote View: 8 px higher (tuned in game: its bottom edge sits lower than on foot)
  local rv_y = U.rv_on(player) and math.floor(8 * scale + 0.5) or 0
  cq.location = {qx + ox, bottom - math.floor(nrows * qs * scale + 0.5) + oy - rv_y}
end

-- Cancel all as a job: cancels from the back of the queue while the inventory has room, stalls
-- (button red) when it's full and carries on by itself once there's room, until the queue is empty.
-- The Debug tools fake queue uses a pretend inventory that frees up over time.
local FAKE_ROOM, FAKE_REFILL = 20, 1   -- fake: crafts of room to start, and per check (EVERY ticks)
local CANCEL_STEP = 5                  -- crafts cancelled per check, so the job can be stopped any time
-- Right-click start: crafting is paused while cancelling, and the speed is put back when the job
-- ends, is stopped, or is found gone. Crafting speed = 1 + force bonus (research) + character
-- bonus, so the character bonus is set to cancel out the rest, read again at every check: research
-- or another mod boosting speed while it's paused is cancelled out too, and a change another mod
-- makes to the character bonus meanwhile is kept when it's put back.
local function zero_mod(player)
  local ok, f = pcall(function() return player.force.manual_crafting_speed_modifier end)
  return -(1 + (ok and f or 0))
end
local function hold_pause(player)
  local d = U.pdata(player)
  if d.cq_paused_mod == nil then return end
  local ok, cur = pcall(function() return player.character_crafting_speed_modifier end)
  if not ok then return end
  if d.cq_paused_set and math.abs(cur - d.cq_paused_set) > 1e-9 then
    d.cq_paused_mod = d.cq_paused_mod + (cur - d.cq_paused_set)   -- someone else changed it: keep that
  end
  -- anything else still adding speed (equipment, a mod's own boost): watch the current craft's
  -- progress, and if it moved, push the bonus lower until it stops
  local pr = U.craft_progress(player)
  if d.cq_paused_prog and pr > d.cq_paused_prog + 1e-6 then
    d.cq_paused_extra = (d.cq_paused_extra or 0) + 1
  end
  d.cq_paused_prog = pr
  local want = zero_mod(player) - (d.cq_paused_extra or 0)
  if math.abs(cur - want) > 1e-9 then pcall(function() player.character_crafting_speed_modifier = want end) end
  d.cq_paused_set = want
end
local function pause_crafting(player)
  local d = U.pdata(player)
  if d.cq_paused_mod ~= nil or d.cq_preview then return end
  local ok, v = pcall(function() return player.character_crafting_speed_modifier end)
  if not ok then return end
  d.cq_paused_mod, d.cq_paused_set, d.cq_paused_prog, d.cq_paused_extra = v, nil, nil, nil
  hold_pause(player)
end
local function resume_crafting(player)
  local d = U.pdata(player)
  if d.cq_paused_mod == nil then return end
  hold_pause(player)                                     -- pick up any outside change first
  local v = d.cq_paused_mod
  d.cq_paused_mod, d.cq_paused_set, d.cq_paused_prog, d.cq_paused_extra = nil, nil, nil, nil
  pcall(function() player.character_crafting_speed_modifier = v end)
end

local function run_cancel(player)
  local d = U.pdata(player)
  if not d.cq_cancel_job then return end
  local fake = d.cq_preview ~= nil
  local was = d.cq_stalled
  d.cq_stalled = nil
  -- crafts Maintain queued (by recipe) are left alone
  local keep = (not fake and shared.maint_recipes) and shared.maint_recipes(player) or {}
  for _ = 1, CANCEL_STEP do
    local queue = queue_of(player)
    local q
    for i = #queue, 1, -1 do
      if not keep[queue[i].recipe] then q = queue[i]; break end
    end
    if not q then d.cq_cancel_job, d.cq_fake_room = nil, nil; resume_crafting(player); break end
    if fake then
      if (d.cq_fake_room or 0) <= 0 then d.cq_stalled = true; break end
      d.cq_fake_room = d.cq_fake_room - 1
      fake_cancel(player, q.index, 1)
    else
      if not room_for(player, q.recipe) then d.cq_stalled = true; break end
      if not pcall(player.cancel_crafting, {index = q.index, count = 1}) then
        d.cq_cancel_job = nil; resume_crafting(player); break
      end
    end
  end
  return was ~= d.cq_stalled
end

local function update(player)
  if not pieces_on(player) then return destroy_pieces(player) end
  local screen = player.gui.screen
  if not screen.tmb_bar then return end
  local d = U.pdata(player)
  local g = B.geometry(player)
  if not screen[EQ] or signature(player, g) ~= d.stretch_sig then return fill(player) end
  -- same contents: the armour's charge and the current craft's progress move
  local eqw = screen[EQ]
  if eqw then
    local _, _, armor = inventories(player)
    local frac, have, cap = armor_charge(armor and armor[1])
    if (U.ui(player, "tmb-beta-eq-charge-h") or 4) <= 0 then frac = nil end   -- charge bar switched off
    local function find_pb(el)
      if el.name == "tmb_armor_charge" then return el end
      for _, c in pairs(el.children) do local r = find_pb(c); if r then return r end end
    end
    local pb = find_pb(eqw)
    if (pb ~= nil) ~= (frac ~= nil) then return fill(player) end   -- batteries added / removed
    if pb then
      pb.value = frac
      pb.parent.tooltip = {"tmb.armor-charge", joules(have), joules(cap), math.floor(frac * 100 + 0.5),
        prototypes.item[armor[1].name].localised_name}
    end
  end
  local cq = screen[CQ]
  local tbl = cq and (cq.tmb_cq_table or (cq.tmb_cq_pane and cq.tmb_cq_pane.tmb_cq_table))
  local first = tbl and tbl.children[1]
  set_progress(player, d, first)
end

-- after the bar is (re)built
local function after_build(player)
  sync_vanilla(player)
  fill(player)
end

local function on_click(e)
  local el = e.element
  if not (el and el.valid and el.tags) then return end
  local tags = el.tags
  local player = game.get_player(e.player_index)
  if not player then return end
  local right = e.button == defines.mouse_button_type.right
  if e.alt and shared.pedia_target and shared.pedia_target(el) then return end   -- Alt + click: Factoriopedia
  if tags.tmb_eq then
    local guns, ammo, armor = inventories(player)
    local inv = (tags.tmb_eq == "guns" and guns) or (tags.tmb_eq == "ammo" and ammo) or armor
    if not inv then return end
    local i = tags.tmb_eq_i
    local cursor = player.cursor_stack
    local empty_hand = not (cursor and cursor.valid_for_read)
    if tags.tmb_eq == "armor" and right and empty_hand then
      local s = inv[1]
      if s and s.valid_for_read and s.grid then player.opened = s end   -- the armour's equipment grid
    elseif right then
      player.cursor_split(inv, i)
    else
      player.cursor_transfer(inv, i)
    end
    fill(player)
  elseif tags.tmb_cq then
    -- the game's clicks: left 1, right 5, Shift + left the whole entry
    if tags.tmb_cq_fake then
      for _, q in ipairs(queue_of(player)) do
        if q.index == tags.tmb_cq then
          fake_cancel(player, q.index, (e.shift and not right) and q.count or math.min(q.count, right and 5 or 1))
          break
        end
      end
      return fill(player)
    end
    local queue = U.craft_queue(player) or {}
    for _, q in ipairs(queue) do
      if q.index == tags.tmb_cq then
        local count = (e.shift and not right) and q.count or math.min(q.count, right and 5 or 1)
        pcall(player.cancel_crafting, {index = q.index, count = count})
      end
    end
    fill(player)
  elseif tags.tmb_cq_btn then
    local d = U.pdata(player)
    local fake = d.cq_preview ~= nil                     -- Debug tools fake queue: same buttons
    local queue = fake and queue_of(player) or (U.craft_queue(player) or {})
    local function cancel(q, count)
      if fake then fake_cancel(player, q.index, count)
      else pcall(player.cancel_crafting, {index = q.index, count = count}) end
    end
    if tags.tmb_cq_btn == "fold" then
      if #(queue_of(player)) == 0 then d.cq_idle_open = not d.cq_idle_open or nil   -- idle: show / hide the rest
      else d.cq_collapsed = not d.cq_collapsed or nil end
    elseif tags.tmb_cq_btn == "cog" then
      d.cq_set_open = not d.cq_set_open or nil                -- Crafting queue settings
      return cq_set_build(player)
    elseif tags.tmb_cq_btn == "pause" then
      if shared.maint_toggle_pause then shared.maint_toggle_pause(player) end
    elseif tags.tmb_cq_btn == "last" then
      -- the craft at the back (not a prerequisite the game added for another craft)
      local last
      for i = #queue, 1, -1 do if not queue[i].prerequisite then last = queue[i]; break end end
      last = last or queue[#queue]
      if last then
        cancel(last, (e.shift and not right) and last.count or math.min(last.count, right and 5 or 1))
      end
    elseif tags.tmb_cq_btn == "all" then
      if d.cq_cancel_job then
        d.cq_cancel_job, d.cq_stalled, d.cq_fake_room = nil, nil, nil   -- running or stalled: cancel the cancel
        resume_crafting(player)
      elseif d.cq_cancel_all_tick and (game.tick - d.cq_cancel_all_tick) < 120 then
        d.cq_cancel_all_tick = nil
        d.cq_cancel_job = true
        if fake then d.cq_fake_room = FAKE_ROOM end
        d.cq_cancel_pause = right or nil                 -- right-click: pause crafting while cancelling
        if right then pause_crafting(player) end
        run_cancel(player)
      else
        d.cq_cancel_all_tick = game.tick                 -- first click arms it; click again within 2 s
      end
    end
    fill(player)
  end
end

events.on_event(defines.events.on_gui_click, on_click)
-- Crafting queue settings: pick an animation (the queue redraws), close
events.on_event(defines.events.on_gui_click, function(e)
  local el = e.element
  if not (el and el.valid and el.tags) then return end
  local t = el.tags
  if not (t.tmb_cq_anim or t.tmb_cq_set_close) then return end
  local player = game.get_player(e.player_index)
  local d = U.pdata(player)
  if t.tmb_cq_set_close then
    d.cq_set_open = nil
    return cq_set_build(player)
  end
  player.mod_settings["tmb-cq-anim"] = {value = t.tmb_cq_anim}
  fill(player)
  cq_set_build(player)
end)
-- opacity: write the setting for the view in use (Normal / Remote View keep their own)
local function set_opacity(player, key, v)
  v = math.max(0, math.min(100, math.floor(v + 0.5)))
  U.quietly(function() player.mod_settings[U.ui_key(player, key)] = {value = v} end)
  fill(player)
  return v
end
events.on_event(defines.events.on_gui_click, function(e)
  local el = e.element
  if not (el and el.valid and el.tags and el.tags.tmb_cq_op_step) then return end
  local player = game.get_player(e.player_index)
  local key = el.tags.tmb_cq_op_step
  set_opacity(player, key, (U.ui(player, key) or 100) + el.tags.dir * (e.control and 10 or 1))
  cq_set_build(player)
end)
events.on_event(defines.events.on_gui_value_changed, function(e)
  local el = e.element
  if not (el and el.valid and el.tags and el.tags.tmb_cq_op) then return end
  local player = game.get_player(e.player_index)
  local v = set_opacity(player, el.tags.tmb_cq_op, el.slider_value)
  -- (no rebuild while dragging: only the number and the − / + follow)
  local id = el.tags.tmb_cq_op == "tmb-cq-slot-opacity" and "slot" or "btn"
  local row = el.parent
  local l = row["tmb_cq_op_val_" .. id]
  if l then l.caption = v .. "%" end
  for _, c in pairs(row.children) do
    if c.tags and c.tags.tmb_cq_op_step then c.enabled = (c.tags.dir < 0 and v > 0) or (c.tags.dir > 0 and v < 100) end
  end
end)
events.on_event(defines.events.on_gui_location_changed, function(e)
  local el = e.element
  if el and el.valid and el.name == "tmb_cq_set" then U.pdata(game.get_player(e.player_index)).cq_set_loc = el.location end
end)

events.on_event({
  defines.events.on_player_gun_inventory_changed,
  defines.events.on_player_ammo_inventory_changed,
  defines.events.on_player_armor_inventory_changed,
  defines.events.on_player_crafted_item,
  defines.events.on_player_cancelled_crafting,
}, function(e)
  local player = game.get_player(e.player_index)
  if player and pieces_on(player) then update(player) end
end)

-- while crafting: the animation steps every 2 ticks (only the crafting slot changes)
events.on_nth_tick(2, function(e)
  if e.tick % EVERY == 0 then return end                       -- (the EVERY tick does it too)
  for _, player in pairs(game.connected_players) do
    local d = storage.players and storage.players[player.index]
    if d and pieces_on(player) then
      local cq = player.gui.screen[CQ]
      local tbl = cq and cq.valid and (cq.tmb_cq_table or (cq.tmb_cq_pane and cq.tmb_cq_pane.tmb_cq_table))
      if tbl and tbl.children[1] then set_progress(player, d, tbl.children[1]) end
    end
  end
end)

events.on_nth_tick(EVERY, function()
  for _, player in pairs(game.connected_players) do
    local d = storage.players and storage.players[player.index]
    if d and d.cq_paused_mod ~= nil and not d.cq_cancel_job then resume_crafting(player) end   -- never left paused
    if d and d.cq_cancel_job then
      hold_pause(player)                                 -- crafting speed stays at zero while paused
      if d.cq_preview and d.cq_stalled then d.cq_fake_room = (d.cq_fake_room or 0) + FAKE_REFILL end
      local job_was = d.cq_cancel_job
      local changed = run_cancel(player)
      if changed or not d.cq_stalled or job_was ~= d.cq_cancel_job then fill(player) end   -- counts moved
    end
    if d and (d.vanilla_hidden or d.qb_hidden or d.dbg_hide_qb or d.open or pieces_on(player)) then
      sync_vanilla(player)
      update(player)
    end
  end
end)

shared.after_bar_build = after_build
shared.equip_refresh = function(player) if pieces_on(player) then fill(player) end end
shared.bar_visibility = function(player)
  sync_vanilla(player)
  if not pieces_on(player) then destroy_pieces(player)
  elseif not player.gui.screen[EQ] then fill(player) end
end

-- Debug tools buttons (cog window)
events.on_event(defines.events.on_gui_click, function(e)
  local el = e.element
  if not (el and el.valid and el.tags) then return end
  local t = el.tags
  if t.tmb_dbg_cq == nil and not t.tmb_dbg_toggle and not t.tmb_dbg_cq_toggle and not t.tmb_dbg_step
    and not t.tmb_dbg_panel_toggle then return end
  local player = game.get_player(e.player_index)
  local d = U.pdata(player)
  if t.tmb_dbg_cq_toggle then
    d.debug_cq_open = not d.debug_cq_open or nil
  elseif t.tmb_dbg_panel_toggle then
    d.debug_panel_open = not d.debug_panel_open or nil
  elseif t.tmb_dbg_step == "count" then
    local by = e.control and 10 or 1
    local n = math.max(0, math.min(200, (d.cq_preview or 0) + t.tmb_dbg_dir * by))
    d.cq_preview = n > 0 and n or nil
    fill(player)
  elseif t.tmb_dbg_step then
    local key = t.tmb_dbg_step
    local p = prototypes.mod_setting[key]
    local v = player.mod_settings[key].value + t.tmb_dbg_dir * (e.control and 5 or 1)
    v = math.max(p.minimum_value or 0, math.min(p.maximum_value or 60, v))
    player.mod_settings[key] = {value = v}
    if key == "tmb-beta-sc-slots" and shared.relayout then shared.relayout(player) end   -- the bar's size changes
    fill(player)
  elseif t.tmb_dbg_toggle then
    d.debug_open = not d.debug_open or nil
  else
    d.cq_preview = (t.tmb_dbg_cq > 0) and t.tmb_dbg_cq or nil
    fill(player)
  end
  B.bset_build(player)
end)

-- Debug tools → TMB panel: hide the TMB panel while it's open, to see the game's toolbelt and
-- shortcut bar underneath (checking alignment)
events.on_event(defines.events.on_gui_checked_state_changed, function(e)
  local el = e.element
  if not (el and el.valid and el.tags) then return end
  if el.tags.tmb_dbg_hide_qb then
    local player = game.get_player(e.player_index)
    U.pdata(player).dbg_hide_qb = el.state or nil
    return sync_vanilla(player)
  end
  if not el.tags.tmb_dbg_hide_panel then return end
  local player = game.get_player(e.player_index)
  U.pdata(player).dbg_hide_panel = el.state or nil
  B.update_visibility(player)
end)

events.on_event(defines.events.on_gui_selection_state_changed, function(e)
  local el = e.element
  if not (el and el.valid and el.tags and el.tags.tmb_dbg_drop) then return end
  local player = game.get_player(e.player_index)
  local vals = {"bar", "40", "36", "32"}
  local v = vals[el.selected_index]
  if v then
    player.mod_settings[el.tags.tmb_dbg_drop] = {value = v}
    fill(player)
    B.bset_build(player)
  end
end)

return {
  after_build = after_build,
  sync_vanilla = sync_vanilla,
  fill = fill,
  active = active,
}
