-- Pin info: Ctrl + Shift + left click on a building pins its info, laid out like the info panel under
-- the minimap but readable and clickable (the game's panel follows the mouse and mods can't freeze
-- it): picture, name, the mods behind it, status, then the stats that apply; ◆ shows what quality
-- does to a row. One window, docked below the minimap (UI Tweaks → Pin info), with up to 3 tabs:
-- a 4th pin takes tab 1, then 2, then 3. Ctrl + Shift + click a pinned building again unpins it.
-- Opening or closing the map closes the window and forgets the pins. Title bar: ⌖ go to it,
-- ↗ open its own window, ✕ unpin this tab. Live: refreshed twice a second; "gone" once removed.

local events = require("scripts.events")
local U = require("scripts.util")

local TICKS = 30
local W = 280                -- content width (GUI px), set per player when the window is built
local NAME = "tmb_pin"
local MAX = 3
-- the game's minimap (it doesn't tell mods where it is): its width and where its panel ends, at UI
-- scale 1; UI Tweaks → Pin info fine-tunes from here
local MAP_W = 258            -- (tuned in game: 264 − 6)
local MAP_RIGHT = -2         -- (tuned in game: 8 − 10)
local MAP_BOTTOM = 392       -- normal view: research, side menu, minimap (tuned in game: 416 − 24)
local MAP_BOTTOM_RV = 384    -- Remote View: the panel under the map is shorter

-- d.pin = {tabs = {[1..3] = {entity =, reg =}}, cur = slot, next = slot a full set replaces}
local function pins(player)
  local d = U.pdata(player)
  if type(d.pin) ~= "table" then d.pin = {tabs = {}, cur = nil, next = 1} end
  d.pins = nil                                   -- (the old one-window-per-pin list)
  return d.pin
end

---------------------------------------------------------------------------
-- formatting
---------------------------------------------------------------------------
local function num(v)
  if v == nil then return "?" end
  if math.abs(v - math.floor(v)) < 1e-9 then return string.format("%d", v) end
  if math.abs(v) >= 100 then return string.format("%.0f", v) end
  if math.abs(v) >= 10 then return (string.format("%.1f", v):gsub("%.0$", "")) end
  return (string.format("%.2f", v):gsub("0+$", ""):gsub("%.$", ""))
end
local function grouped(n)
  local s = string.format("%d", n)
  local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
  return (out:gsub("^ ", ""))
end
local function watts(w)
  local units = {"W", "kW", "MW", "GW", "TW"}
  local i = 1
  while math.abs(w) >= 1000 and i < #units do w = w / 1000; i = i + 1 end
  return num(w) .. " " .. units[i]
end
local function pct(v)
  local p = (v or 0) * 100
  local s = num(math.floor(p * 10 + 0.5) / 10) .. "%"
  return (p > 0 and "+" or "") .. s
end

-- qualities in order (the ones this game has)
local function qualities()
  local list = {}
  for _, q in pairs(prototypes.quality) do
    if not q.hidden then list[#list + 1] = q end
  end
  table.sort(list, function(a, b) return a.level < b.level end)
  return list
end
-- ◆: what each quality makes of one value
local function quality_tip(title, fn)
  local parts = {"", "[font=default-semibold]", title, "[/font]"}
  for _, q in ipairs(qualities()) do
    local ok, v = pcall(fn, q.name)
    if ok and v then
      parts[#parts + 1] = {"", "\n[quality=" .. q.name .. "] ", q.localised_name, ": ", v}
    end
  end
  -- (a localised string holds at most 20 parameters: nest)
  local out, cur = {""}, nil
  for i = 2, #parts do
    if not cur or #cur >= 18 then cur = {""}; out[#out + 1] = cur end
    cur[#cur + 1] = parts[i]
  end
  return out
end

local GREEN = {working = true, normal = true, fully_charged = true, charging = true, discharging = true,
  launching_rocket = true, preparing_rocket_for_launch = true, armed = true, networks_connected = true}
local RED_HINTS = {"^no_", "disabled", "broken", "frozen", "not_", "missing", "out_of", "too_", "cant_",
  "full_output", "pipeline_overextended", "recipe_not_researched"}
local function status_of(entity)
  local ok, s = pcall(function() return entity.status end)
  if not ok or not s then return nil end
  local name
  for k, v in pairs(defines.entity_status) do if v == s then name = k end end
  if not name then return nil end
  local sprite = "utility/status_yellow"
  if GREEN[name] then sprite = "utility/status_working"
  else
    for _, h in ipairs(RED_HINTS) do if name:find(h) then sprite = "utility/status_not_working"; break end end
  end
  return {"", "[img=" .. sprite .. "] ", {"entity-status." .. name:gsub("_", "-")}}
end

local function mod_chain(entity)
  local ok, h = pcall(prototypes.get_history, entity.type, entity.name)
  if not ok or not h then return nil end
  local mods = {h.created}
  for _, m in ipairs(h.changed or {}) do mods[#mods + 1] = m end
  local out = {""}
  for i, m in ipairs(mods) do
    if i > 1 then out[#out + 1] = " › " end
    out[#out + 1] = {"?", {"mod-name." .. m}, m}
    if #out >= 18 then break end
  end
  return out
end

---------------------------------------------------------------------------
-- window
---------------------------------------------------------------------------
local function add_row(parent, caption, tip_title, tip_fn)
  local f = parent.add{type = "flow", direction = "horizontal"}
  f.style.vertical_align = "center"
  local l = f.add{type = "label", caption = caption}
  l.style.single_line = false
  l.style.maximal_width = W - 40
  if tip_fn then
    local q = f.add{type = "label", caption = "[color=90,170,255]◆[/color]",
      tooltip = quality_tip(tip_title, tip_fn)}
    q.style.left_margin = 4
  end
  return f
end
local function bold(c) return {"", "[font=default-semibold]", c, "[/font] "} end

-- item / fluid icons with counts, in a row
local function add_items(parent, list)
  local t = parent.add{type = "table", column_count = 8}
  t.style.horizontal_spacing = 0
  t.style.vertical_spacing = 0
  for _, it in ipairs(list) do
    local b = t.add{type = "sprite-button", style = "transparent_slot",
      sprite = (it.fluid and "fluid/" or "item/") .. it.name, number = it.count,
      elem_tooltip = it.fluid and {type = "fluid", name = it.name}
        or {type = "item-with-quality", name = it.name, quality = it.quality or "normal"}}
    b.style.size = 32
  end
end

local function contents(entity)
  local skip = {}
  local burner = entity.burner
  if burner then
    if burner.inventory then skip[burner.inventory.index] = true end
    if burner.burnt_result_inventory then skip[burner.burnt_result_inventory.index] = true end
  end
  local mods = entity.get_module_inventory and entity.get_module_inventory()
  if mods then skip[mods.index] = true end
  local items = {}
  local ok, max = pcall(entity.get_max_inventory_index)
  for i = 1, (ok and max or 0) do
    if not skip[i] then
      local inv = entity.get_inventory(i)
      if inv and inv.valid then
        for _, c in ipairs(inv.get_contents()) do
          items[#items + 1] = {name = c.name, count = c.count, quality = c.quality}
        end
      end
    end
  end
  local ok2, fl = pcall(entity.get_fluid_contents)
  if ok2 and fl then
    for name, amount in pairs(fl) do items[#items + 1] = {name = name, count = math.floor(amount + 0.5), fluid = true} end
  end
  return items, mods
end

local function fill(player, id, body, entity)
  body.clear()
  if not (entity and entity.valid) then
    local l = body.add{type = "label", caption = {"tmb.pin-gone"}, style = "bold_label"}
    l.style.font_color = {1, 0.4, 0.4}
    body.add{type = "button", caption = {"tmb.pin-unpin"}, tags = {tmb_pin_unpin = id}}
    return
  end
  local proto, q = entity.prototype, entity.quality and entity.quality.name or "normal"
  local chain = mod_chain(entity)
  if chain then
    local l = body.add{type = "label", caption = chain}
    l.style.font_color = {0.55, 0.75, 1}
    l.style.single_line = false
    l.style.maximal_width = W - 24
  end
  local st = status_of(entity)
  if st then body.add{type = "label", caption = st} end
  local effects = (pcall(function() return entity.effects end)) and entity.effects or {}
  -- crafting machines
  local ok_r, recipe = pcall(entity.get_recipe)
  local ok_s, speed = pcall(function() return entity.crafting_speed end)
  if ok_s and speed and proto.get_crafting_speed then
    local base = proto.get_crafting_speed(q) or speed
    add_row(body, {"", bold({"tmb.pin-crafting-speed"}), num(speed),
      base > 0 and (" (" .. pct(speed / base - 1) .. ")") or ""},
      {"tmb.pin-crafting-speed"}, function(qq) return num(proto.get_crafting_speed(qq)) end)
    if ok_r and recipe then
      local prod = effects.productivity or 0
      local ins, outs = {""}, {""}
      for _, ing in ipairs(recipe.ingredients) do
        if #ins < 16 then ins[#ins + 1] = "[" .. ing.type .. "=" .. ing.name .. "]" .. num(ing.amount) .. " " end
      end
      for _, p in ipairs(recipe.products) do
        local amount = p.amount or ((p.amount_min or 0) + (p.amount_max or 0)) / 2
        local rate = speed / math.max(recipe.energy, 1e-9) * amount * (p.probability or 1) * (1 + prod)
        if #outs < 16 then outs[#outs + 1] = "[" .. p.type .. "=" .. p.name .. "]" .. num(rate) .. "/s " end
      end
      body.add{type = "label", caption = {"", ins, "→ ", outs}}
    end
    add_row(body, {"", bold({"tmb.pin-quality"}), pct(effects.quality or 0)})
    add_row(body, {"", bold({"tmb.pin-productivity"}), pct(effects.productivity or 0)})
    local ok_p, done = pcall(function() return entity.products_finished end)
    if ok_p and done then add_row(body, {"", bold({"tmb.pin-finished"}), grouped(done)}) end
  end
  -- mining drills
  if entity.type == "mining-drill" then
    add_row(body, {"", bold({"tmb.pin-mining-speed"}), num(proto.mining_speed or 0)})
    local ok_t, target = pcall(function() return entity.mining_target end)
    if ok_t and target and target.valid then
      add_row(body, {"", bold({"tmb.pin-mining"}), "[entity=" .. target.name .. "] ", target.localised_name})
    end
  end
  -- modules
  local items, mods = contents(entity)
  if mods and #mods > 0 then
    local list = {}
    for i = 1, #mods do
      local s = mods[i]
      if s.valid_for_read then list[#list + 1] = {name = s.name, count = 1, quality = s.quality and s.quality.name} end
    end
    if #list > 0 then
      body.add{type = "label", caption = bold({"tmb.pin-modules"})}
      add_items(body, list)
    end
  end
  if #items > 0 then
    body.add{type = "label", caption = bold({"tmb.pin-contents"})}
    add_items(body, items)
  end
  local ok_t, temp = pcall(function() return entity.temperature end)
  if ok_t and temp then add_row(body, {"", bold({"tmb.pin-temperature"}), num(temp), " °C"}) end
  local user = entity.last_user
  if user then add_row(body, {"", bold({"tmb.pin-last-user"}), user.name}) end
  local maxh = proto.get_max_health and proto.get_max_health(q) or 0
  if maxh and maxh > 0 and entity.health then
    add_row(body, {"", bold({"tmb.pin-health"}), num(math.floor(entity.health + 0.5)), "/", num(maxh)},
      {"tmb.pin-health"}, function(qq) return num(proto.get_max_health(qq)) end)
  end
  -- energy: electric (max consumption) or burner (what it burns, and its fuel)
  local burner = entity.burner
  local ok_e, use = pcall(proto.get_max_energy_usage, q)
  if ok_e and use and use > 0 then
    local cons = effects.consumption or 0
    local head = burner and {"tmb.pin-consumes", (function()
      local cats = {""}
      for cat in pairs(burner.fuel_categories or {}) do
        if #cats > 1 then cats[#cats + 1] = ", " end
        cats[#cats + 1] = {"fuel-category-name." .. cat}
        if #cats >= 15 then break end
      end
      return cats
    end)()} or {"tmb.pin-electric"}
    local h = body.add{type = "label", caption = {"", "[img=utility/" .. (burner and "fuel_icon" or "electricity_icon") .. "] ", head},
      style = "caption_label"}
    h.style.top_margin = 4
    add_row(body, {"", bold({"tmb.pin-max-consumption"}), watts(use * 60 * (1 + cons)),
      cons ~= 0 and (" (" .. pct(cons) .. ")") or ""},
      {"tmb.pin-max-consumption"}, function(qq) return watts(proto.get_max_energy_usage(qq) * 60) end)
    if burner and burner.inventory then
      local fuel = {}
      for _, c in ipairs(burner.inventory.get_contents()) do
        fuel[#fuel + 1] = {name = c.name, count = c.count, quality = c.quality}
      end
      if #fuel > 0 then
        body.add{type = "label", caption = bold({"tmb.pin-fuel"})}
        add_items(body, fuel)
      end
    end
  end
end

-- what the window shows that can change: refill only when this does (keeps tooltips steady)
local function sig(entity)
  if not (entity and entity.valid) then return "gone" end
  local parts = {}
  local function add(v) parts[#parts + 1] = tostring(v) end
  pcall(function() add(entity.status) end)
  add(math.floor((entity.health or 0) + 0.5))
  pcall(function() add(entity.products_finished) end)
  pcall(function() add(entity.crafting_speed) end)
  pcall(function() local r = entity.get_recipe(); add(r and r.name) end)
  pcall(function() add(math.floor(entity.temperature or 0)) end)
  local items = contents(entity)
  for _, it in ipairs(items) do add(it.name .. ":" .. it.count) end
  local b = entity.burner
  if b and b.inventory then
    for _, c in ipairs(b.inventory.get_contents()) do add("f" .. c.name .. ":" .. c.count) end
  end
  return table.concat(parts, "|")
end

local function setting(player, key) return U.ui(player, key) end

-- where the window goes: where it was dragged (until it closes, or for good with Remember dragged
-- position), else docked below the minimap
local function place(player, frame)
  local scale = player.display_scale
  local res = player.display_resolution
  local rv = U.rv_on(player)
  local d = U.pdata(player)
  local free = rv and d.pin_loc_rv or d.pin_loc
  if free then
    frame.location = free
    return
  end
  local w = (MAP_W + (setting(player, "tmb-pin-width") or 0)) * scale
  local x = res.width - math.floor((MAP_RIGHT * scale) + w + 0.5) + math.floor((setting(player, "tmb-pin-offset-x") or 0) * scale + 0.5)
  local y = math.floor(((rv and MAP_BOTTOM_RV or MAP_BOTTOM) + (setting(player, "tmb-pin-gap") or 0)) * scale + 0.5)
    + math.floor((setting(player, "tmb-pin-offset-y") or 0) * scale + 0.5)
  frame.location = {x, y}
end

local function close(player)
  local p = pins(player)
  p.tabs, p.cur, p.next = {}, nil, 1
  if not setting(player, "tmb-pin-remember") then          -- docked again next time
    local d = U.pdata(player)
    if U.rv_on(player) then d.pin_loc_rv = nil else d.pin_loc = nil end
  end
  local w = player.gui.screen[NAME]
  if w and w.valid then w.destroy() end
end

local function build(player)
  local p = pins(player)
  local screen = player.gui.screen
  local old = screen[NAME]
  if old and old.valid then old.destroy() end
  if not (p.cur and p.tabs[p.cur]) then
    p.cur = nil
    for i = 1, MAX do if p.tabs[i] then p.cur = i; break end end
  end
  if not p.cur then return end
  local tab = p.tabs[p.cur]
  local entity = tab.entity
  W = MAP_W + (setting(player, "tmb-pin-width") or 0) - 24
  local frame = screen.add{type = "frame", name = NAME, direction = "vertical", tags = {tmb_pin_win = true}}
  frame.style.width = W + 24
  -- title bar (dragging it frees the window: UI Tweaks → Pin info → Anchor)
  local bar = frame.add{type = "flow", direction = "horizontal"}
  bar.style.horizontal_spacing = 6
  bar.style.vertical_align = "center"
  bar.drag_target = frame
  local title = bar.add{type = "label", style = "frame_title", ignored_by_interaction = true,
    caption = (entity and entity.valid) and {"", "[entity=" .. entity.name .. (entity.quality and (",quality=" .. entity.quality.name) or "") .. "] ",
      entity.localised_name} or {"tmb.pin-gone"}}
  title.style.maximal_width = W - 96
  local drag = bar.add{type = "empty-widget", style = "draggable_space_header", ignored_by_interaction = true}
  drag.style.horizontally_stretchable = true
  drag.style.height = 24
  bar.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/gps_map_icon",
    tooltip = {"tmb.pin-go"}, tags = {tmb_pin_go = p.cur}}
  bar.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/search_icon",
    tooltip = {"tmb.pin-open"}, tags = {tmb_pin_open = p.cur}}
  bar.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
    tooltip = {"tmb.pin-close-all"}, tags = {tmb_pin_close = true}}
  -- tabs: one per pin
  local n = 0
  for i = 1, MAX do if p.tabs[i] then n = n + 1 end end
  if n > 1 then
    local tabs = frame.add{type = "flow", direction = "horizontal", name = "tmb_pin_tabs"}
    tabs.style.horizontal_spacing = 2
    for i = 1, MAX do
      local t = p.tabs[i]
      if t then
        local ok = t.entity and t.entity.valid
        local b = tabs.add{type = "sprite-button", style = "slot_button", toggled = i == p.cur,
          sprite = ok and ("entity/" .. t.entity.name) or "utility/warning_icon",
          tooltip = {"", ok and t.entity.localised_name or {"tmb.pin-gone"}, "\n", {"tmb.pin-tab-tip"}},
          tags = {tmb_pin_tab = i}, mouse_button_filter = {"left", "middle"}}
        b.style.size = 32
      end
    end
  end
  local inner = frame.add{type = "frame", direction = "vertical", style = "inside_shallow_frame_with_padding", name = "tmb_pin_inner"}
  local pane = inner.add{type = "scroll-pane", horizontal_scroll_policy = "never", vertical_scroll_policy = "auto"}
  pane.style.maximal_height = setting(player, "tmb-pin-max-h") or 700
  if entity and entity.valid then
    local ok, prev = pcall(pane.add, {type = "entity-preview", style = "wide_entity_button"})
    if ok and prev then
      prev.entity = entity
      prev.style.width = W - 12
      prev.style.height = setting(player, "tmb-pin-preview-h") or 140
    end
  end
  local body = pane.add{type = "flow", direction = "vertical", name = "tmb_pin_body"}
  body.style.vertical_spacing = 2
  fill(player, p.cur, body, entity)
  tab.sig = sig(entity)
  place(player, frame)
  frame.visible = not U.pdata(player).hidden
end

local function body_of(player)
  local w = player.gui.screen[NAME]
  if not (w and w.valid) then return nil end
  local found
  local function walk(el)
    for _, c in pairs(el.children) do
      if c.name == "tmb_pin_body" then found = c; return end
      walk(c)
      if found then return end
    end
  end
  walk(w)
  return found
end

local function find(player, entity)
  for i, t in pairs(pins(player).tabs) do
    if t.entity == entity then return i end
  end
end

local function unpin(player, slot)
  local p = pins(player)
  p.tabs[slot] = nil
  if p.cur == slot then p.cur = nil end
  build(player)
end

-- a free tab first; a full set replaces tab 1, then 2, then 3
local function pin(player, entity)
  local p = pins(player)
  local slot
  for i = 1, MAX do if not p.tabs[i] then slot = i; break end end
  if not slot then
    slot = p.next or 1
    p.next = slot % MAX + 1
  end
  p.tabs[slot] = {entity = entity, reg = script.register_on_object_destroyed(entity)}
  p.cur = slot
  build(player)
end

events.on_event("tmb-pin", function(e)
  local player = game.get_player(e.player_index)
  if not player then return end
  local ent = player.selected
  if not (ent and ent.valid) then return end           -- over a panel (TMB slots: Maintain) or nothing
  local slot = find(player, ent)
  if slot then return unpin(player, slot) end
  pin(player, ent)
end)

events.on_event(defines.events.on_gui_click, function(e)
  local el = e.element
  if not (el and el.valid and el.tags) then return end
  local t = el.tags
  if t.tmb_pin_close then return close(game.get_player(e.player_index)) end   -- ✕: every pin
  local slot = t.tmb_pin_unpin or t.tmb_pin_go or t.tmb_pin_open or t.tmb_pin_tab
  if not slot then return end
  local player = game.get_player(e.player_index)
  local p = pins(player)
  if t.tmb_pin_unpin then return unpin(player, slot) end
  if t.tmb_pin_tab and e.button == defines.mouse_button_type.middle then return unpin(player, slot) end
  if t.tmb_pin_tab then
    p.cur = slot
    return build(player)
  end
  local tab = p.tabs[slot]
  if not (tab and tab.entity and tab.entity.valid) then return end
  if t.tmb_pin_go then
    pcall(function() player.centered_on = tab.entity end)
  elseif t.tmb_pin_open then
    local ok = pcall(function() player.opened = tab.entity end)
    if not ok or player.opened ~= tab.entity then
      player.create_local_flying_text{text = {"tmb.pin-cant-open"}, create_at_cursor = true}
    end
  end
end)

-- dragged: it stays there while open (this set: normal or Remote View); closing docks it again,
-- unless UI Tweaks → Pin info → Remember dragged position
events.on_event(defines.events.on_gui_location_changed, function(e)
  local el = e.element
  if not (el and el.valid and el.name == NAME) then return end
  local player = game.get_player(e.player_index)
  local d = U.pdata(player)
  if U.rv_on(player) then d.pin_loc_rv = el.location else d.pin_loc = el.location end
end)

-- the map opened or closed (Remote View on / off): the window closes, the pins are forgotten
events.on_event(defines.events.on_player_controller_changed, function(e)
  local player = game.get_player(e.player_index)
  if not player then return end
  local was = e.old_type == defines.controllers.remote
  local now = player.controller_type == defines.controllers.remote
  if was ~= now then close(player) end
end)

-- removed: say so (the tab stays until unpinned)
events.on_event(defines.events.on_object_destroyed, function(e)
  for _, player in pairs(game.players) do
    local d = storage.players and storage.players[player.index]
    local p = d and d.pin
    if p and p.tabs then
      for i, t in pairs(p.tabs) do
        if t.reg == e.registration_number then
          t.entity = nil
          if p.cur == i then build(player) end
        end
      end
    end
  end
end)

events.on_nth_tick(TICKS, function()
  if not storage.players then return end
  for _, player in pairs(game.connected_players) do
    local d = storage.players[player.index]
    local p = d and d.pin
    if p and p.cur and p.tabs[p.cur] and not d.hidden then
      local tab = p.tabs[p.cur]
      local body = body_of(player)
      if not body then build(player)
      elseif tab.entity and tab.entity.valid then
        local now = sig(tab.entity)
        if now ~= tab.sig then
          tab.sig = now
          W = MAP_W + (setting(player, "tmb-pin-width") or 0) - 24
          fill(player, p.cur, body, tab.entity)
        end
      end
    end
  end
end)

-- 0.14.0 test builds: the values tuned in game are the defaults now, so those exact values go
-- back to 0 (otherwise they'd count twice)
local function zero_tuned(player)
    -- the crafting queue's Remote View offset tuned in game (−8 px) is built in now too
    pcall(function()
      local k = "tmb-rv-beta-cq-offset-y"
      if player.mod_settings[k].value == -8 then U.quietly(function() player.mod_settings[k] = {value = 0} end) end
    end)
    for _, pre in ipairs({"tmb-", "tmb-rv-"}) do
      local ms = player.mod_settings
      pcall(function()
        if ms[pre .. "pin-gap"].value == -24 and ms[pre .. "pin-offset-x"].value == 10 and ms[pre .. "pin-width"].value == -6 then
          U.quietly(function()
            ms[pre .. "pin-gap"] = {value = 0}
            ms[pre .. "pin-offset-x"] = {value = 0}
            ms[pre .. "pin-width"] = {value = 0}
          end)
        end
      end)
    end
end
events.on_configuration_changed(function()
  for _, player in pairs(game.players) do zero_tuned(player) end
end)

-- UI Tweaks changed (or anything relaid out): the window follows
require("scripts.shared").pin_place = function(player)
  local w = player.gui.screen[NAME]
  if w and w.valid then build(player) end
end

require("scripts.shared").pin_zero = zero_tuned
return {pin = pin, unpin = unpin, build = build, close = close, zero_tuned = zero_tuned}
