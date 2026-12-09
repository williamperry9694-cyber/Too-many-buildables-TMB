-- Too Many Buildables (TMB)
-- A collapsible panel over the quickbar showing every buildable in your inventory,
-- sorted into the crafting menu's categories.
-- This file wires up the events; the parts live in scripts/ (util, crafting, howmany, buildables,
-- materials, and the built-in Casper).
local events = require("scripts.events")
local U = require("scripts.util")
local shared = require("scripts.shared")
local CHECK_TICKS, cur_quality, find_side, mark_dirty, pdata, quality_enabled = U.CHECK_TICKS, U.cur_quality, U.find_side, U.mark_dirty, U.pdata, U.quality_enabled
local quality_list = U.quality_list
local C = require("scripts.crafting")
local craft, find_recipe, grab_ghost, per_craft, pick = C.craft, C.find_recipe, C.grab_ghost, C.per_craft, C.pick
local H = require("scripts.howmany")
local MT = require("scripts.maintain")
local howmany_close, howmany_confirm, howmany_open, howmany_sync_from_sliders, howmany_sync_from_total = H.howmany_close, H.howmany_confirm, H.howmany_open, H.howmany_sync_from_sliders, H.howmany_sync_from_total
local B = require("scripts.buildables")
local build_frame, game_hides_quickbar, get_width, refresh, reposition, toggle = B.build_frame, B.game_hides_quickbar, B.get_width, B.refresh, B.reposition, B.toggle
local update_visibility = B.update_visibility
local M = require("scripts.materials")
local CUSTOM, add_custom, all_material_names, mat_build, mat_click, mat_defaults = M.CUSTOM, M.add_custom, M.all_material_names, M.mat_build, M.mat_click, M.mat_defaults
local mat_place = M.mat_place
local mat_mode, mat_refresh, mat_set_open, mat_toggle_place, track_build, track_place = M.mat_mode, M.mat_refresh, M.mat_set_open, M.mat_toggle_place, M.track_build, M.track_place
local track_sync_grid, gp_tick, gp_keep = M.track_sync_grid, M.gp_tick, M.gp_keep
local is_collapsed, set_collapsed, set_build, set_place, set_toggle = M.is_collapsed, M.set_collapsed, M.set_build, M.set_place, M.set_toggle

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function init_player(player)
  local d = pdata(player)
  build_frame(player)
  if d.mat_open then
    mat_build(player)
    track_build(player)
    set_build(player)
  end
  mat_toggle_place(player)
end

local function init_all()
  storage.players = storage.players or {}
  -- 0.5.1: drop the old "track what you carry" preset once; tracking is now only what you pick
  for _, d in pairs(storage.players) do
    if not d.tracked_v2 then
      d.tracked = {}
      d.tracked_v2 = true
    end
  end
  storage.unlocked = nil
  storage.dirty = storage.dirty or {}
  for _, player in pairs(game.players) do init_player(player) end
end

events.on_init(init_all)
events.on_configuration_changed(init_all)

events.on_event(defines.events.on_player_created, function(e) init_player(game.get_player(e.player_index)) end)
events.on_event(defines.events.on_player_joined_game, function(e) init_player(game.get_player(e.player_index)) end)
events.on_event(defines.events.on_player_removed, function(e)
  if storage.players then storage.players[e.player_index] = nil end
  if storage.dirty then storage.dirty[e.player_index] = nil end
end)

events.on_event({
  defines.events.on_player_display_resolution_changed,
  defines.events.on_player_display_scale_changed
}, function(e)
  local player = game.get_player(e.player_index)
  reposition(player)
  if pdata(player).mat_open then mat_build(player); track_build(player); set_build(player) end
  mat_toggle_place(player)
end)

-- Remote View adds a border; move the bar, its tab and the Materials panel inside it (and back).
events.on_event(defines.events.on_player_controller_changed, function(e)
  local player = game.get_player(e.player_index)
  if not (player and player.valid) then return end
  local was_remote = e.old_type == defines.controllers.remote
  local is_remote = player.controller_type == defines.controllers.remote
  if was_remote == is_remote then return end
  mark_dirty(player.index)   -- counts switch between your inventory and the network you're standing in
  -- Remote View has its own UI Tweaks values: lay everything out again with them
  if shared.relayout then return shared.relayout(player) end
  reposition(player)
  if pdata(player).mat_open then mat_place(player) else mat_toggle_place(player) end
end)

-- Rebuild everything after a layout setting changed (Mod settings menu or the UI Tweaks windows).
local TW = require("scripts.tweaks")
local function relayout(player)
  build_frame(player)
  local d = pdata(player)
  if d.open then refresh(player, true) end
  if d.mat_open then mat_set_open(player, true) else mat_toggle_place(player) end
  if shared.pin_place then shared.pin_place(player) end    -- the pin window follows UI Tweaks
end
TW.on_change = relayout
shared.relayout = relayout
-- after importing an Export string: everything, from the restored settings and positions
shared.full_rebuild = function(player)
  relayout(player)
  B.bset_build(player)
  if pdata(player).mat_open then mat_build(player); track_build(player); set_build(player) end
  mat_toggle_place(player)
end
-- Auto-track switched (bar button, shortcut bar or hotkey): the bar's button follows
shared.on_auto_track = function(player) if U.beta_on(player) then build_frame(player) end end

events.on_event(defines.events.on_runtime_mod_setting_changed, function(e)
  if not e.player_index or not e.setting:find("^tmb%-") then return end
  if U.seeding() then return end                         -- TMB copying its own values (mid-build)
  if e.setting:find("^tmb%-loadouts") then return end      -- loadouts: nothing to redraw
  local player = game.get_player(e.player_index)
  relayout(player)
  TW.refresh(player)
end)

-- Inventory or hand changed: refresh at most once per tick.
events.on_event({
  defines.events.on_player_main_inventory_changed,
  defines.events.on_player_cursor_stack_changed,
  defines.events.on_player_changed_surface   -- Remote View hopping to another planet or platform
}, function(e) mark_dirty(e.player_index) end)

-- Alt + wheel (the game's Increase / Decrease quality). Over the TMB panel: the panel's quality,
-- one step, stopping at the ends. Elsewhere the game changes the hand's quality, and the panel
-- follows it (the next cursor change, this tick or the next).
local function on_tmb_panel(el)
  while el and el.valid do
    if el.name == "tmb_bar" then return true end
    el = el.parent
  end
  return false
end
local function in_materials_el(el)
  while el and el.valid do
    if el.name == "tmb_mat" then return true end
    el = el.parent
  end
  return false
end
local function step_quality(e, dir)
  local player = game.get_player(e.player_index)
  if not (player and quality_enabled()) then return end
  local d = pdata(player)
  if e.in_gui and in_materials_el(e.element) then          -- Materials: its own quality
    local list, cur = quality_list(), cur_quality(d, "mat_quality")
    for i, p in ipairs(list) do
      if p.name == cur then
        local nxt = list[i + dir]
        if nxt then
          d.mat_quality = nxt.name
          mat_build(player)
        end
        return
      end
    end
    return
  end
  if e.in_gui and on_tmb_panel(e.element) then
    local list, cur = quality_list(), cur_quality(d)
    for i, p in ipairs(list) do
      if p.name == cur then
        local nxt = list[i + dir]
        if nxt then
          d.quality = nxt.name
          build_frame(player)
          if d.open then refresh(player, true) end
        end
        return
      end
    end
    return
  end
  d.q_follow = game.tick
end
events.on_event("tmb-quality-up", function(e) step_quality(e, 1) end)

-- The game's Open Factoriopedia (Alt + click by default) on a TMB, Materials, crafting queue or
-- equipment slot: that item's page (the queue: the recipe's). The slot's own click is skipped.
local function pedia_target(el)
  if not (el and el.valid and el.tags) then return nil end
  local t = el.tags
  local name = t.tmb_item or t.tmb_mat or t.tmb_bset_item
  if name and prototypes.item[name] then return prototypes.item[name] end
  if t.tmb_cq or t.tmb_eq then
    local sp = el.sprite
    if type(sp) == "string" then
      local kind, n = sp:match("^(%a+)/(.+)$")
      if kind == "recipe" and prototypes.recipe[n] then return prototypes.recipe[n] end
      if kind == "item" and prototypes.item[n] then return prototypes.item[n] end
    end
  end
  return nil
end
shared.pedia_target = pedia_target
events.on_event("tmb-factoriopedia", function(e)
  if not e.in_gui then return end
  local target = pedia_target(e.element)
  if not target then return end
  local player = game.get_player(e.player_index)
  pcall(player.open_factoriopedia_gui, target)
end)
-- the mouse wheel over the Materials rail steps through its groups
local function rail_wheel(e, dir)
  local el = e.in_gui and e.element
  if not (el and el.valid) then return end


  local on_rail = false
  while el and el.valid do
    if el.name == "tmb_rail" then on_rail = true; break end
    if el.name == "tmb_mat" then break end
    el = el.parent
  end
  if on_rail then M.rail_step(game.get_player(e.player_index), dir) end
end
events.on_event("tmb-wheel-up", function(e) rail_wheel(e, -1) end)
events.on_event("tmb-wheel-down", function(e) rail_wheel(e, 1) end)
events.on_event("tmb-quality-down", function(e) step_quality(e, -1) end)
events.on_event(defines.events.on_player_cursor_stack_changed, function(e)
  local player = game.get_player(e.player_index)
  local d = player and pdata(player)
  if not (d and d.q_follow and game.tick - d.q_follow <= 1) then return end
  d.q_follow = nil
  local name, qn
  local cursor, ghost = player.cursor_stack, player.cursor_ghost
  if cursor and cursor.valid_for_read then
    name, qn = cursor.name, cursor.quality.name
  elseif ghost and ghost.name then
    name = ghost.name.name or ghost.name
    qn = ghost.quality and (ghost.quality.name or ghost.quality) or "normal"
  end
  if not (name and U.is_buildable(name) and qn ~= cur_quality(d)) then return end
  d.quality = qn
  build_frame(player)
  if d.open then refresh(player, true) end
end)

-- Pipette over a TMB slot: the item if you have it, otherwise its ghost (like left-click).
local function slot_item(player, el, sel)
  local tags = el.tags or {}
  local d = pdata(player)
  if tags.tmb_item then return tags.tmb_item, cur_quality(d) end
  if tags.tmb_mat then return tags.tmb_mat, cur_quality(d, "mat_quality") end
  if tags.tmb_track_item then return tags.tmb_track_item, "normal" end
  if tags.tmb_casper_key and shared.casper_slot_item then
    return shared.casper_slot_item(player, tags.tmb_casper_key, tags.tmb_kind)
  end
  if sel and sel.base_type == "item" then return sel.name, sel.quality end
end

local function do_pipette(player, name, quality)
  local item = prototypes.item[name]
  if not item then return false end
  local ok, done = pcall(player.pipette, item, quality or "normal", true)
  return ok and done
end

events.on_event("tmb-pipette", function(e)
  if not e.in_gui then return end
  local el = e.element
  if not (el and el.valid and el.get_mod() == "too-many-buildables") then return end
  local player = game.get_player(e.player_index)
  if not player then return end
  local name, quality = slot_item(player, el, e.selected_prototype)
  if not name then return end
  -- already holding it (or its ghost): Q puts it away, like vanilla
  local q = quality and (type(quality) == "string" and quality or quality.name) or "normal"
  local cursor, ghost = player.cursor_stack, player.cursor_ghost
  local holding = (cursor and cursor.valid_for_read and cursor.name == name and cursor.quality.name == q)
    or (ghost and ghost.name and (ghost.name.name or ghost.name) == name
        and ((ghost.quality and (ghost.quality.name or ghost.quality)) or "normal") == q)
  if holding then
    player.clear_cursor()
    if storage.pipette_retry then storage.pipette_retry[player.index] = nil end
    return
  end
  if do_pipette(player, name, quality) then
    -- the game's own pipette runs after us and may empty the hand (nothing under the
    -- cursor in the world); if so, put it back next tick
    storage.pipette_retry = storage.pipette_retry or {}
    storage.pipette_retry[player.index] = {name = name, quality = quality, tick = e.tick}
  end
end)

local function pipette_retry(tick)
  local list = storage.pipette_retry
  if not list or next(list) == nil then return end
  for index, r in pairs(list) do
    if tick > r.tick then
      list[index] = nil
      local player = game.get_player(index)
      if player and player.valid then
        local stack = player.cursor_stack
        if not (stack and stack.valid_for_read) and not player.cursor_ghost then
          do_pipette(player, r.name, r.quality)
        end
      end
    end
  end
end

events.on_event(defines.events.on_tick, function(e)
  gp_tick(e.tick)   -- Ghost Project blink and auto-close (does nothing unless one is running)
  pipette_retry(e.tick)
  local dirty = storage.dirty
  if not dirty or next(dirty) == nil then return end
  storage.dirty = {}
  for index in pairs(dirty) do
    local player = game.get_player(index)
    if player and player.connected then
      local d = pdata(player)
      if d.open then refresh(player) end
      if d.mat_open then mat_refresh(player) end
    end
  end
end)

-- Research changes what can be crafted: refresh the force's players.
local function force_changed(force)
  if force then for _, p in pairs(force.players) do mark_dirty(p.index) end end
end
events.on_event(defines.events.on_research_finished, function(e) force_changed(e.research.force) end)
events.on_event(defines.events.on_research_reversed, function(e) force_changed(e.research.force) end)
events.on_event({defines.events.on_force_reset, defines.events.on_technology_effects_reset},
  function(e) force_changed(e.force) end)
events.on_event(defines.events.on_player_changed_force, function(e)
  local p = game.get_player(e.player_index)
  if p then mark_dirty(p.index) end
end)


-- Hide every TMB panel: the peek key (toggle), or the console key. While hidden, the game's own
-- quickbar, equipment, crafting queue and alerts are back.
local function set_peek(player, mode, seconds)
  local d = pdata(player)
  d.peek = mode
  d.peek_until = (mode == "console" and seconds and seconds > 0) and (game.tick + seconds * 60) or nil
  d.hidden = game_hides_quickbar(player) or mode ~= nil
  update_visibility(player)
end
local function console_seconds(player)
  local v = player.mod_settings["tmb-console-hide"].value
  return tonumber(v) or 10
end
events.on_event("tmb-peek", function(e)
  local player = game.get_player(e.player_index)
  if not player then return end
  set_peek(player, (pdata(player).peek == nil) and "peek" or nil)
end)
events.on_event("tmb-console", function(e)
  local player = game.get_player(e.player_index)
  if not player then return end
  local secs = console_seconds(player)
  if secs < 0 then return end                                -- switched off in the cog
  local d = pdata(player)
  if d.peek == "console" then return set_peek(player, nil) end   -- the console key again: back
  if d.peek == nil then set_peek(player, "console", secs) end
end)
-- sending a message or a command closes the console: back shortly after
local function console_used(e)
  if not e.player_index then return end
  local player = game.get_player(e.player_index)
  local d = player and storage.players and storage.players[player.index]
  if d and d.peek == "console" then d.peek_until = game.tick + 30 end
end
events.on_event(defines.events.on_console_chat, console_used)
events.on_event(defines.events.on_console_command, console_used)
-- the TMB key also ends a peek (TMB comes back, then opens / closes as usual)
events.on_event("tmb-toggle", function(e)
  local player = game.get_player(e.player_index)
  if not player then return end
  if pdata(player).peek then return set_peek(player, nil) end
  toggle(player)
end)
events.on_event("tmb-toggle-materials", function(e)
  local player = game.get_player(e.player_index)
  mat_set_open(player, not pdata(player).mat_open)
end)

-- Is this element part of the Materials panel?
local function in_materials(el)
  while el do
    if el.name == "tmb_mat" then return true end
    el = el.parent
  end
  return false
end

events.on_event(defines.events.on_gui_click, function(e)
  local el = e.element
  if not (el and el.valid) then return end
  local player = game.get_player(e.player_index)
  -- clicking an auto-opened Materials panel keeps it open
  if pdata(player).gp_auto and in_materials(el) then gp_keep(player) end

  -- Alt + click (the game's Open Factoriopedia) on a slot opens its page: nothing else
  if e.alt and pedia_target(el) then return end
  if el.tags and el.tags.tmb_mat_rail then return M.rail_select(player, el.tags.tmb_mat_rail) end
  if el.name == "tmb_mattop_strip" then return M.top_fold(player) end
  if el.tags and el.tags.tmb_matset_step then           -- Materials cog: width / height
    local t = el.tags
    local key = U.ui_key(player, t.tmb_matset_step)
    local v = player.mod_settings[key].value
    v = e.control and (t.dir < 0 and t.lo or t.hi) or (v + t.dir)
    v = math.max(t.lo, math.min(t.hi, v))
    player.mod_settings[key] = {value = v}
    mat_build(player)
    return set_build(player)
  end
  if el.name == "tmb_toggle" then return toggle(player) end
  if el.name == "tmb_howmany_close" then return howmany_close(player) end
  if el.name == "tmb_howmany_craft" then return howmany_confirm(player) end
  if el.name == "tmb_howmany_max" then return H.howmany_max_craft(player) end
  -- Ctrl + Shift + click on a TMB or Materials slot: the Maintain box (Remote View too)
  if e.control and e.shift and not e.alt and el.tags and (el.tags.tmb_item or el.tags.tmb_mat)
     and e.button == defines.mouse_button_type.left then
    return MT.open(player, el.tags.tmb_item or el.tags.tmb_mat, e.cursor_display_location)
  end
  if e.control and not e.shift and not e.alt and el.tags and (el.tags.tmb_item or el.tags.tmb_mat)
     and e.button == defines.mouse_button_type.left
     and player.controller_type ~= defines.controllers.remote then   -- no crafting in Remote View
    return howmany_open(player, el.tags.tmb_item or el.tags.tmb_mat, nil, e.cursor_display_location)
  end
  if el.name == "tmb_mat_toggle" then return mat_set_open(player, not pdata(player).mat_open) end

  local d = pdata(player)
  if el.tags and el.tags.tmb_beta then                  -- Legacy layout toggle (cog window)
    player.mod_settings["tmb-legacy"] = {value = not (player.mod_settings["tmb-legacy"].value == true)}
    relayout(player)
    return TW.refresh(player)
  end
  -- Beta bar controls
  if el.tags and el.tags.tmb_bar_cols then                -- − / +: Bar length (columns on the left)
    local key = "tmb-beta-extra-cols"
    local g = B.geometry(player)
    local v = player.mod_settings[key].value + el.tags.tmb_bar_cols * (e.control and 5 or 1)
    v = math.max(0, math.min(v, g.max_extra))
    player.mod_settings[key] = {value = v}
    relayout(player)
    return TW.refresh(player)
  end
  if el.tags and el.tags.tmb_tool then                     -- bar tools: Casper, Exorcist, Ritual, Auto-track, Reaper
    for _, tool in ipairs(B.TOOLS) do
      if tool.key == el.tags.tmb_tool then
        if tool.toggle then
          if shared.casper_auto_toggle then shared.casper_auto_toggle(player) end
        elseif prototypes.item[tool.item] then
          player.clear_cursor()
          if player.cursor_stack then player.cursor_stack.set_stack{name = tool.item, count = 1} end
        end
      end
    end
    return
  end
  if el.tags and el.tags.tmb_sc_step then                  -- ◂ / ▸: the game's shortcut bar length (columns)
    -- each panel state remembers its own value: expanded (▶, length > 0) edits the expanded columns
    local key = "tmb-beta-sc-slots"
    if d.beta_expand and player.mod_settings[key].value > 0 and not player.mod_settings["tmb-beta-sc-shared"].value then
      key = "tmb-beta-exp-cols"
    end
    local v = math.max(0, math.min(12, player.mod_settings[key].value + el.tags.tmb_sc_step))
    player.mod_settings[key] = {value = v}
    return relayout(player)
  end
  if el.name == "tmb_bar_expand" then                      -- ▶ / ◀: cover the shortcut bar, and back
    if player.mod_settings["tmb-beta-sc-slots"].value == 0 then return end   -- auto-expanded at 0
    d.beta_expand = not d.beta_expand or nil
    return relayout(player)
  end
  if el.name == "tmb_bar_source" then                      -- Beta: inventory <-> logistics network counts
    d.bar_net = not d.bar_net or nil
    build_frame(player)
    if d.open then refresh(player, true) end
    return
  end
  if el.name == "tmb_bar_layout" then
    d.layout_open = not d.layout_open or nil
    refresh(player, true)
    build_frame(player)
    if d.open then refresh(player, true) end
    return
  end
  if el.name == "tmb_layout_close" then
    d.layout_open = nil
    build_frame(player)
    if d.open then refresh(player, true) end
    return
  end
  if el.tags and (el.tags.tmb_layout_set or el.tags.tmb_sort_set) then
    -- the key the panel actually reads: Legacy / new layout, and Remote View's own copy
    local key = U.ui_key(player, el.tags.tmb_layout_set and "tmb-slot-layout" or "tmb-sort")
    player.mod_settings[key] = {value = el.tags.tmb_layout_set or el.tags.tmb_sort_set}
    relayout(player)
    return TW.refresh(player)
  end
  if el.name == "tmb_bar_settings" then
    d.bset_open = not d.bset_open
    if d.bset_open and d.bset_fresh then           -- first open since loading / joining: all folded
      d.bset_fresh = nil
      d.bset_shut = {tools = true, keys = true, ["keys-tools"] = true}
      d.debug_open, d.debug_cq_open, d.debug_panel_open = nil, nil, nil
    end
    refresh(player, true)
    return B.bset_build(player)
  elseif el.name == "tmb_barset_close" then
    d.bset_open = false
    refresh(player, true)
    return B.bset_build(player)
  elseif el.tags and el.tags.tmb_bset_fold then          -- cog: open / close a section (remembered)
    d.bset_shut = d.bset_shut or {}
    d.bset_shut[el.tags.tmb_bset_fold] = (not d.bset_shut[el.tags.tmb_bset_fold]) or nil
    return B.bset_build(player)
  elseif el.tags and el.tags.tmb_bset_item then        -- UI Tweaks → TMB panel → Remote View items
    B.bset_toggle_item(player, el.tags.tmb_bset_item)
    refresh(player, true)
    return TW.refresh(player)
  end
  if el.name == "tmb_mat_net" then                      -- Materials: Network button
    d.mat_net = not d.mat_net or nil
    mat_build(player)
    return track_build(player)
  end
  if el.name == "tmb_mat_track" then
    d.track_open = not d.track_open
    if d.track_open and d.set_open then d.set_open = false; set_build(player) end
    return track_build(player)
  elseif el.name == "tmb_mat_settings" then
    d.set_open = not d.set_open
    if d.set_open and d.track_open then d.track_open = false; track_build(player) end
    return set_build(player)
  elseif el.name == "tmb_matset_close" then
    d.set_open = false
    return set_build(player)

  elseif el.name == "tmb_track_close" then
    d.track_open = false
    return track_build(player)
  elseif el.name == "tmb_mat_lock" then
    local frame = find_side(player, "tmb_mat")
    if frame then d.mat_loc = frame.location end
    d.mat_locked = not d.mat_locked
    return mat_build(player)
  elseif el.name == "tmb_mat_collapse_all" then
    -- any section open: collapse every shown section; all collapsed: open them all
    mat_defaults(d)
    local keys = d.mat_keys or {CUSTOM}
    local any_open = false
    for _, k in ipairs(keys) do if not is_collapsed(player, d, k) then any_open = true; break end end
    for _, k in ipairs(keys) do set_collapsed(player, d, k, any_open) end
    return mat_refresh(player, true)
  end

  local tags = el.tags
  if not tags then return end
  if tags.tmb_mat_quality then
    d.mat_quality = tags.tmb_mat_quality
    return mat_build(player)
  end
  if tags.tmb_quality then
    d.quality = tags.tmb_quality
    build_frame(player)
    if d.open then refresh(player, true) end
    return
  end
  if tags.tmb_strip then
    mat_defaults(d)
    set_collapsed(player, d, tags.tmb_strip, not is_collapsed(player, d, tags.tmb_strip))
    return mat_refresh(player, true)
  elseif tags.tmb_mat then
    return mat_click(player, e, tags)
  elseif tags.tmb_track_tab then
    d.track_tab = tags.tmb_track_tab
    return track_build(player)
  elseif tags.tmb_track_item then
    local name = tags.tmb_track_item
    d.tracked = d.tracked or {}
    if e.shift then
      add_custom(player, name)                     -- shift+click: add to Custom bar
    else
      M.track_toggle(player, name, e.button == defines.mouse_button_type.right)   -- right: hide from Auto Track
      track_sync_grid(el.parent, d, player)
    end
    return mat_refresh(player, true)
  end
  if tags.tmb_fold_jump then return B.fold_jump(player, tags.tmb_fold_jump) end   -- Folding: ▲ / ▼
  -- Folding layout: a block's ‹ / › handle
  if tags.tmb_fold then
    local d = pdata(player)
    local t = B.fold_table(player, d, tags.tmb_fold_tab)
    t[tags.tmb_fold] = (not t[tags.tmb_fold]) or nil
    return refresh(player, true)
  end
  -- ★ Custom: ‹ (or ★ again) flips back to the categories; 1–4 load, Shift + click saves
  if tags.tmb_custom_back then
    local d = pdata(player)
    B.set_bar_tab(player, d, d.tab_prev or "")
    return refresh(player, true)
  end
  if tags.tmb_custom_lo then
    local d = pdata(player)
    local i = tostring(tags.tmb_custom_lo)
    d.custom_lo = d.custom_lo or {}
    if e.shift then
      d.custom_lo[i] = B.copy_slots(B.cslots(d))
      d.custom_lo_cur = tags.tmb_custom_lo
      player.create_local_flying_text{text = {"tmb.custom-lo-saved", i}, create_at_cursor = true}
    elseif d.custom_lo[i] then
      d.cslots = B.copy_slots(d.custom_lo[i])
      d.custom_lo_cur = tags.tmb_custom_lo
    end
    return refresh(player, true)
  end
  if tags.tmb_cslot and e.button == defines.mouse_button_type.middle then
    local d = pdata(player)
    B.cslots(d)[tostring(tags.tmb_cslot)] = nil
    return refresh(player, true)
  end
  if tags.tmb_tab then
    local d = pdata(player)
    if tags.tmb_tab == B.CUSTOM_TAB then
      local cur = B.bar_tab and B.bar_tab(player, d)
      if cur and cur ~= B.CUSTOM_TAB then d.tab_prev = cur end
    end
    B.set_bar_tab(player, d, tags.tmb_tab)        -- Remote View keeps its own tab
    refresh(player, true)
    local bar = player.gui.screen.tmb_bar
    local _, _, grid_scroll = B.panels(bar)
    if grid_scroll then grid_scroll.scroll_to_top() end
  elseif tags.tmb_item then
    local name = tags.tmb_item
    local q = cur_quality(pdata(player))
    local left = e.button == defines.mouse_button_type.left
    local right = e.button == defines.mouse_button_type.right
    if player.controller_type == defines.controllers.remote then
      -- Remote View: no crafting; a click puts the ghost in hand
      if left and not e.control then grab_ghost(player, name, q) end
      return
    end
    if left and e.shift then
      craft(player, name, 1, q)
    elseif right and e.shift then
      craft(player, name, 5, q)
    elseif right then
      grab_ghost(player, name, q)
    elseif left then
      pick(player, name, false, q)
    end
  end
end)

-- Ctrl + click: a recipe in the vanilla crafting menu, or an item in your own inventory,
-- opens "How many?". Clicks on TMB's own slots are handled by on_gui_click instead.
-- With a chest/machine open, Ctrl + click on items is the game's "transfer all", so
-- TMB leaves items alone then (recipes still work).
events.on_event("tmb-how-many", function(e)
  if not e.in_gui then return end
  local el = e.element
  if el and el.valid and el.tags and (el.tags.tmb_item or el.tags.tmb_mat) then return end
  if el and el.valid and el.get_mod() == "too-many-buildables" then return end
  local sel = e.selected_prototype
  if not sel then return end
  local player = game.get_player(e.player_index)
  if sel.base_type == "item" then
    if player.opened_gui_type ~= defines.gui_type.controller then return end
    howmany_open(player, sel.name, nil, e.cursor_display_location)
  elseif sel.base_type == "recipe" then
    local r = prototypes.recipe[sel.name]
    local main = r and (r.main_product or (r.products[1]))
    if main and main.type == "item" then
      howmany_open(player, main.name, sel.name, e.cursor_display_location)
    end
  end
end)

-- Hovering an auto-opened Materials panel keeps it open.
events.on_event(defines.events.on_gui_hover, function(e)
  local el = e.element
  if el and el.valid and el.tags and el.tags.tmb_mat_frame then
    local player = game.get_player(e.player_index)
    if pdata(player).gp_auto then gp_keep(player) end
  end
end)

events.on_event(defines.events.on_gui_value_changed, function(e)
  local el = e.element
  if not (el and el.valid) then return end
  if el.name == "tmb_stacks" or el.name == "tmb_singles" then
    local frame = game.get_player(e.player_index).gui.screen.tmb_howmany
    if frame then howmany_sync_from_sliders(frame) end
  end
end)

events.on_event(defines.events.on_gui_text_changed, function(e)
  local el = e.element
  if el and el.valid and el.name == "tmb_total" then
    local frame = game.get_player(e.player_index).gui.screen.tmb_howmany
    if frame then howmany_sync_from_total(frame) end
  end
end)

events.on_event(defines.events.on_gui_confirmed, function(e)
  local el = e.element
  if el and el.valid and el.name == "tmb_total" then howmany_confirm(game.get_player(e.player_index)) end
end)

events.on_event(defines.events.on_gui_closed, function(e)
  local el = e.element
  if el and el.valid and el.name == "tmb_howmany" then el.destroy(); return end
  -- the popup closes together with the inventory / crafting menu
  if e.gui_type == defines.gui_type.controller then
    howmany_close(game.get_player(e.player_index))
  end
end)

events.on_event(defines.events.on_gui_switch_state_changed, function(e)
  local el = e.element
  if not (el and el.valid and el.tags and el.tags.tmb_matset_tall) then return end
  local player = game.get_player(e.player_index)
  player.mod_settings[U.ui_key(player, "tmb-mat-height-mode")] = {value = el.switch_state == "right" and "tall" or "grow"}
  mat_build(player)
end)

events.on_event(defines.events.on_gui_selection_state_changed, function(e)
  local el = e.element
  if not (el and el.valid and el.tags and el.tags.tmb_mat_qdd) then return end
  local player = game.get_player(e.player_index)
  local q = quality_list()[el.selected_index]
  if not q then return end
  pdata(player).mat_quality = q.name
  mat_build(player)
end)

events.on_event(defines.events.on_gui_checked_state_changed, function(e)
  local el = e.element
  if not (el and el.valid and el.tags) then return end
  if el.tags.tmb_matset_opt then                  -- Materials cog: quick toggles
    local player = game.get_player(e.player_index)
    set_toggle(player, el.tags.tmb_matset_opt, el.state)
    pdata(player).mat_sig = nil
    mat_refresh(player, true)
    return TW.refresh(player)
  end
  if el.tags.tmb_bset_sc_shared then            -- UI Tweaks → TMB panel: one ◂ ▸ value for both states
    local player = game.get_player(e.player_index)
    player.mod_settings["tmb-beta-sc-shared"] = {value = el.state}
    relayout(player)
    return TW.refresh(player)
  end
  if el.tags.tmb_strip_tool then                -- Buildables settings → Tools: show / hide one tool
    local player = game.get_player(e.player_index)
    local d = pdata(player)
    d.strip_tools_off = d.strip_tools_off or {}
    d.strip_tools_off[el.tags.tmb_strip_tool] = (not el.state) or nil
    return relayout(player)
  end
  if el.tags.tmb_bset then                      -- UI Tweaks → TMB panel → Remote View toggles
    local player = game.get_player(e.player_index)
    B.bset_setting(player, el.tags.tmb_bset, el.state)
    refresh(player, true)
    return TW.refresh(player)
  end
  if el.tags.tmb_set then                       -- Materials settings (cog) toggles
    local player = game.get_player(e.player_index)
    set_toggle(player, el.tags.tmb_set, el.state)
    M.track_resync(player)
    return mat_refresh(player, true)
  end
  if not el.tags.tmb_track_sg then return end
  local player = game.get_player(e.player_index)
  local d = pdata(player)
  d.tracked = d.tracked or {}
  for _, name in ipairs(all_material_names()) do
    local p = prototypes.item[name]
    if p.subgroup.name == el.tags.tmb_track_sg and p.group.name == el.tags.tmb_track_group then
      d.tracked[name] = el.state or nil
    end
  end
  -- the grid is the element right after this checkbox's strip
  local strip, inner = el.parent, el.parent.parent
  local found = false
  for _, child in pairs(inner.children) do
    if found then track_sync_grid(child, d, player); break end
    if child == strip then found = true end
  end
  mat_refresh(player, true)
end)

events.on_event(defines.events.on_gui_elem_changed, function(e)
  local el = e.element
  if el and el.valid and el.tags and el.tags.tmb_cslot_pick then      -- ★ Custom: an empty slot picked
    local player = game.get_player(e.player_index)
    local value = el.elem_value
    if value then
      local name = type(value) == "table" and value.name or value
      B.cslots(pdata(player))[tostring(el.tags.tmb_cslot_pick)] = name
    end
    return refresh(player, true)
  end
  if not (el and el.valid and el.tags and el.tags.tmb_custom_add) then return end
  local player = game.get_player(e.player_index)
  local value = el.elem_value
  if value then
    local name = type(value) == "table" and value.name or value
    add_custom(player, name)
  end
  mat_refresh(player, true)
end)

events.on_event(defines.events.on_gui_location_changed, function(e)
  local el = e.element
  if not (el and el.valid) then return end
  local player = game.get_player(e.player_index)
  if el.name == "tmb_layout_win" then                   -- dragged: stays there; its list fits the room below
    local d = pdata(player)
    d.layout_loc = el.location
    local box = el.children[2]
    U.refit_height(player, box and box.children[1], el.location.y, 28 + 8 + 24 + 16)
    return
  end
  if el.name == "tmb_barset" then                       -- dragged: stays there; its list fits the room below
    local d = pdata(player)
    d.bset_loc = el.location
    local box = el.children[2]
    U.refit_height(player, box and box.children[1], el.location.y, 28 + 8 + 24 + 16)
    return
  end
  if el.name == "tmb_mat" and mat_mode(player) == "free" then
    local d = pdata(player)
    d.mat_loc = el.location
    d.mat_x, d.mat_y = el.location.x, el.location.y
    track_place(player)
    set_place(player)
    mat_toggle_place(player)
  end
end)

-- Periodic: hidden-by-game check and quickbar width changes.
events.on_nth_tick(CHECK_TICKS, function()
  if not storage.players then return end
  for _, player in pairs(game.connected_players) do
    local d = storage.players[player.index]
    if d then
      local hidden = game_hides_quickbar(player) or d.peek ~= nil
      if d.peek == "console" and d.peek_until and game.tick >= d.peek_until then
        d.peek, d.peek_until = nil, nil                      -- console quiet long enough: back
        hidden = game_hides_quickbar(player)
      end
      if hidden ~= d.hidden then
        d.hidden = hidden
        update_visibility(player)
      end
      if get_width(player) ~= d.width then
        build_frame(player)
        if d.open then refresh(player, true) end
      end
      -- Remote View: the network's contents change without any inventory event
      if (d.open or d.mat_open) and player.controller_type == defines.controllers.remote then
        mark_dirty(player.index)
      end
      -- Beta showing logistics: same, and moving between networks changes the counts too
      if d.open and d.bar_net then mark_dirty(player.index) end
    end
  end
end)

---------------------------------------------------------------------------------------------------
-- Casper: Ghost Tracking (built in)
---------------------------------------------------------------------------------------------------
-- If the standalone Casper mod is installed, it stays in charge and TMB's copy is left out entirely.
-- If it was just added to a save that used TMB's copy, clear TMB's copy once.
if script.active_mods["casper-ghost-tracking"] then
  events.on_configuration_changed(function()
    if not storage.casper then return end
    rendering.clear("too-many-buildables")
    for _, player in pairs(game.players) do
      local root = player.gui.top.tmb_casper_root
      if root then root.destroy() end
    end
    storage.casper = nil
  end)
else
  local shared = require("scripts.shared")
  shared.find_recipe = find_recipe
  shared.per_craft = per_craft
  shared.quality_list = quality_list
  shared.quality_enabled = quality_enabled
  shared.howmany_open = howmany_open
  require("scripts.casper")
end

-- Reaper (finder for things marked for deconstruction): always on.
require("scripts.reaper")
require("scripts.unclog")
require("scripts.whatsnew")

-- Health / shield / mining bars above the bar when the category tabs are on Top.
require("scripts.vitals")

-- Stretched bar: equipment panel and crafting queue inside TMB.
require("scripts.stretch")
-- Buildables settings starts folded the first time it's opened after loading a save or joining.
-- Single player: the first tick after a load (multiplayer: a player joining; both are the same on
-- every machine, so this can't desync).
local loaded = true          -- set again on every load; only read in single player
script.on_load(function() loaded = true end)   -- (nothing else in TMB uses on_load)
events.on_event(defines.events.on_tick, function()
  if not loaded then return end
  loaded = false
  if game.is_multiplayer() or not storage.players then return end
  for _, d in pairs(storage.players) do d.bset_fresh = true end
  for _, p in pairs(game.players) do if shared.pin_zero then shared.pin_zero(p) end end
end)
events.on_event(defines.events.on_player_joined_game, function(e)
  local d = storage.players and storage.players[e.player_index]
  if d then d.bset_fresh = true end
  local p = game.get_player(e.player_index)
  if p and shared.pin_zero then shared.pin_zero(p) end
end)

-- Esc closes the settings panels (scripts/esc.lua hands the game's "opened" to the newest one)
require("scripts.esc")
shared.esc_closers = shared.esc_closers or {}
shared.esc_closers.tmb_tw = function(player) TW.close(player) end
shared.esc_closers.tmb_barset = function(player)
  pdata(player).bset_open = false
  refresh(player, true)
  B.bset_build(player)
end
shared.esc_closers.tmb_matset = function(player)
  pdata(player).set_open = false
  set_build(player)
end
shared.esc_closers.tmb_layout_win = function(player)
  local d = pdata(player)
  d.layout_open = nil
  build_frame(player)
  if d.open then refresh(player, true) end
end
require("scripts.alerts")
require("scripts.pin")
