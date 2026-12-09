-- Too Many Buildables (TMB): Maintain. Keep an amount of an item on hand: TMB hand-crafts it back
-- up when you drop below (through your character, so it also works from Remote View). When it
-- can't craft (missing ingredients, machine-only) it falls back to a personal logistic request and
-- lists the item under "Items Missing to Maintain" in the Materials panel.
-- Ctrl + Shift + click on a Materials or TMB slot opens the Maintain box.
local events = require("scripts.events")
local U = require("scripts.util")
local C = require("scripts.crafting")
local shared = require("scripts.shared")
local pdata, say, recipe_index = U.pdata, U.say, U.recipe_index
local short = require("scripts.howmany").short_count

local EVERY = 60                 -- ticks between top-ups
local SECTION = "TMB Maintain: "  -- logistic section group, per player

local function mdata(player)
  local d = pdata(player)
  d.maintain = d.maintain or {}          -- [item] = target
  d.maint_missing = d.maint_missing or {} -- [item] = {reason = "ingredients" | "machine" | "locked"}
  d.maint_fallback = d.maint_fallback or {} -- [item] = true: a request TMB set (cleared when topped up)
  return d
end

local function target_of(player, name)
  local d = pdata(player)
  return d.maintain and d.maintain[name]
end

---------------------------------------------------------------------------
-- Recipes and counts (through the character, so Remote View works too)
---------------------------------------------------------------------------
local function hand_recipe(player, name)
  local ch = player.character
  if not (ch and ch.valid) then return nil, "nochar" end
  local cats = ch.prototype.crafting_categories or {}
  local recipes = player.force.recipes
  local list = recipe_index()[name]
  if not list then return nil, "machine" end
  local ordered = {}
  for _, rname in ipairs(list) do
    if rname == name then table.insert(ordered, 1, rname) else ordered[#ordered + 1] = rname end
  end
  local any = false
  for _, rname in ipairs(ordered) do
    local r = recipes[rname]
    if r and r.enabled then
      any = true
      local rp = r.prototype or prototypes.recipe[rname]
      for _, cat in pairs(rp and rp.categories or {}) do
        if cats[cat] then return rname end
      end
    end
  end
  return nil, any and "machine" or "locked"
end

local function main_inv(player)
  local ch = player.character
  if not (ch and ch.valid) then return nil end
  local ok, inv = pcall(ch.get_inventory, defines.inventory.character_main)
  if ok and inv then return inv end
  return U.main_inventory(player)
end

-- everything you have of `name`: the main inventory plus the stack in your hand (building with it
-- takes the stack out of the inventory, so 19 in hand used to count as 0 and craft a full batch)
local function have_of(player, name)
  local inv = main_inv(player)
  local n = inv and inv.get_item_count({name = name, quality = "normal"}) or 0
  local cs = player.cursor_stack
  if cs and cs.valid_for_read and cs.name == name then
    local q = cs.quality
    if not q or q.name == "normal" then n = n + cs.count end
  end
  return n
end

-- items of `name` already queued with `recipe`
local function queued(player, recipe, name)
  local ch = player.character
  if not (ch and ch.valid) then return 0 end
  local n = 0
  for _, q in ipairs(U.craft_queue(ch) or {}) do
    if q.recipe == recipe and not q.prerequisite then n = n + q.count * C.per_craft(recipe, name) end
  end
  return n
end

-- recipes Maintain crafts with (Cancel all leaves these alone)
local function maint_recipes(player)
  local set = {}
  for name in pairs(pdata(player).maintain or {}) do
    local r = hand_recipe(player, name)
    if r then set[r] = true end
  end
  return set
end

---------------------------------------------------------------------------
-- Personal logistic requests: one section of TMB's own, per player
---------------------------------------------------------------------------
local function section(player, create)
  local ch = player.character
  if not (ch and ch.valid) then return nil end
  local ok, point = pcall(ch.get_requester_point)
  if not (ok and point) then return nil end
  local group = SECTION .. player.name
  for _, s in pairs(point.sections) do
    if s.group == group then return s end
  end
  if not create then return nil end
  local ok2, s = pcall(point.add_section, group)
  return ok2 and s or nil
end

local function set_request(player, name, count)
  local s = section(player, count and count > 0)
  if not s then return false end
  local slot
  for i = 1, s.filters_count do
    local f = s.get_slot(i)
    if f and f.value and f.value.name == name then slot = i; break end
  end
  if not (count and count > 0) then
    if slot then s.clear_slot(slot) end
    return true
  end
  slot = slot or (s.filters_count + 1)
  return pcall(s.set_slot, slot, {value = {type = "item", name = name, quality = "normal"}, min = count}) and true or false
end

---------------------------------------------------------------------------
-- Down the chain to raw: what crafting `amount` of `name` needs, using what you have
---------------------------------------------------------------------------
local function raw_chain(player, name, amount)
  local inv = main_inv(player)
  local avail = {}
  local function take(n, want)
    if avail[n] == nil then avail[n] = inv and inv.get_item_count({name = n, quality = "normal"}) or 0 end
    local t = math.min(avail[n], want)
    avail[n] = avail[n] - t
    return t
  end
  local lines, raw = {}, {}
  -- (callers pass the amount still missing, so the top item's own stock is already counted)
  local function walk(n, want, depth)
    local got = depth > 0 and take(n, want) or 0
    local rest = want - got
    local recipe = (rest > 0 and depth < 8) and hand_recipe(player, n) or nil
    lines[#lines + 1] = {depth = depth, name = n, need = want, have = got, missing = rest, raw = rest > 0 and not recipe}
    if rest <= 0 then return end
    if not recipe then
      raw[n] = (raw[n] or 0) + rest
      return
    end
    local crafts = math.ceil(rest / C.per_craft(recipe, n))
    for _, ing in pairs(prototypes.recipe[recipe].ingredients or {}) do
      if ing.type == "item" then walk(ing.name, ing.amount * crafts, depth + 1) end
    end
  end
  walk(name, amount, 0)
  return lines, raw
end

-- A localised string takes at most 20 parameters: nest long lists in chunks
local function nest(list)
  while #list > 19 do
    local out = {}
    for i = 1, #list, 19 do
      local chunk = {""}
      for j = i, math.min(i + 18, #list) do chunk[#chunk + 1] = list[j] end
      out[#out + 1] = chunk
    end
    list = out
  end
  local t = {""}
  for _, v in ipairs(list) do t[#t + 1] = v end
  return t
end

-- tooltip text for a chain (lines limited so it stays readable)
local MAX_LINES = 14
local function chain_text(lines, raw)
  local out = {}
  for i, l in ipairs(lines) do
    if i > MAX_LINES then out[#out + 1] = {"", "\n", {"tmb.gp-more", #lines - MAX_LINES}}; break end
    local color = l.missing <= 0 and "140,255,140" or (l.raw and "255,150,140" or "255,230,190")
    out[#out + 1] = {"", "\n", string.rep("    ", l.depth), "[img=item/", l.name, "] [color=", color, "]",
      l.missing <= 0 and tostring(l.need) or (tostring(l.have) .. " / " .. tostring(l.need)), "[/color]"}
  end
  local missing = {}
  for n, c in pairs(raw) do missing[#missing + 1] = {"", "  [img=item/", n, "] ", tostring(c)} end
  if #missing > 0 then
    out[#out + 1] = {"", "\n", {"tmb.raw-missing"}}
    for _, m in ipairs(missing) do out[#out + 1] = m end
  end
  return nest(out)
end

---------------------------------------------------------------------------
-- Top-up
---------------------------------------------------------------------------
local function paused(player)
  local d = pdata(player)
  if d.maint_paused then return true end
  if d.cq_cancel_job then return true end            -- Cancel all running
  local ch = player.character
  return not (ch and ch.valid)                       -- no character (editor, god mode, dead)
end

local function top_up(player)
  local d = mdata(player)
  if not next(d.maintain) then return end
  local changed = false
  if paused(player) then return end
  local ch = player.character
  for name, target in pairs(d.maintain) do
    local have = have_of(player, name)
    local before = d.maint_missing[name]
    if have >= target then
      if d.maint_missing[name] then d.maint_missing[name] = nil end
      if d.maint_fallback[name] then set_request(player, name, nil); d.maint_fallback[name] = nil end
    else
      local recipe, why = hand_recipe(player, name)
      local short = target - have
      if recipe then
        short = short - queued(player, recipe, name)
        if short > 0 then
          local each = C.per_craft(recipe, name)
          local want = math.ceil(short / each)
          local can = U.craftable(ch, recipe)
          local n = math.min(want, can)
          if n > 0 then pcall(ch.begin_crafting, {count = n, recipe = recipe, silent = true}) end
          if n < want then why = "ingredients" else why = nil end
        else
          why = nil
        end
      end
      if why then
        d.maint_missing[name] = {reason = why}
        if not d.maint_fallback[name] and set_request(player, name, target) then d.maint_fallback[name] = true end
      else
        d.maint_missing[name] = nil
      end
    end
    if (before == nil) ~= (d.maint_missing[name] == nil) then changed = true end
  end
  if changed and shared.mat_force_refresh then shared.mat_force_refresh(player) end
end

events.on_nth_tick(EVERY, function()
  for _, player in pairs(game.connected_players) do
    local d = storage.players and storage.players[player.index]
    if d and d.maintain and next(d.maintain) then top_up(player) end
  end
end)

---------------------------------------------------------------------------
-- Badge: the maintained amount in the upper left (red below it, green at or above), the actual
-- count stays in the lower right like the game's; both in the tooltip too
---------------------------------------------------------------------------
local function badge(el, player, name, have, size)
  if not (el and el.valid) then return end
  local target = target_of(player, name)
  local lbl, cnt = el.tmb_maint, el.tmb_maint_have
  local own_tip = el.tags and (el.tags.tmb_maint_missing or el.tags.tmb_gp)
  if not target then
    if lbl then lbl.destroy() end
    if cnt then cnt.destroy() end
    if not own_tip and el.tags and el.tags.tmb_maint_tip then
      el.tooltip = el.tags.tmb_qtip or ""            -- the slot's quality line, if it has one
      local t = el.tags; t.tmb_maint_tip = nil; el.tags = t
    end
    return
  end
  size = size or U.SLOT
  have = have or 0
  local zero = el.tags and el.tags.tmb_zero
  local isz = math.min(32, size - 4)
  if not lbl then
    lbl = el.add{type = "label", name = "tmb_maint", style = "count_label", ignored_by_interaction = true}
    lbl.style.top_margin = -2
    -- a zero slot's icon layers sit side by side: pull back over the button
    lbl.style.left_margin = zero and -isz or 0
  end
  local color = have >= target and "140,255,140" or "255,120,110"
  lbl.caption = "[color=" .. color .. "]" .. short(target) .. "[/color]"
  -- zero slots have no count of their own: show 0 in the lower right
  if zero then
    if not cnt then
      cnt = el.add{type = "label", name = "tmb_maint_have", style = "count_label", caption = "0",
        ignored_by_interaction = true}
      cnt.style.width = isz
      cnt.style.horizontal_align = "right"
      cnt.style.top_margin = isz - 16
    end
    -- line it up under the target label's start
    cnt.style.left_margin = -(isz)
  elseif cnt then
    cnt.destroy()
  end
  if not own_tip then
    local mt = {"tmb.maint-slot-tip", short(target), short(have)}
    local qt = el.tags and el.tags.tmb_qtip
    el.tooltip = qt and {"", mt, "\n", qt} or mt
    local t = el.tags; t.tmb_maint_tip = true; el.tags = t
  end
end

---------------------------------------------------------------------------
-- The Maintain box
---------------------------------------------------------------------------
local function close(player)
  local f = player.gui.screen.tmb_maint
  if f then f.destroy() end
end

local function amount_of(frame)
  local tf = frame and frame.tmb_body_frame.tmb_body.tmb_right.tmb_amount_row.tmb_maint_amount
  return tf and math.max(0, math.floor(tonumber(tf.text) or 0)) or 0
end

local function open(player, name, location)
  close(player)
  local proto = prototypes.item[name]
  if not proto then return end
  local d = mdata(player)
  local target = d.maintain[name]
  local frame = player.gui.screen.add{type = "frame", name = "tmb_maint", direction = "vertical", tags = {item = name}}
  local bar = frame.add{type = "flow", direction = "horizontal"}
  bar.style.horizontal_spacing = 8
  bar.add{type = "label", caption = {"tmb.maint-title"}, style = "frame_title", ignored_by_interaction = true}
  local drag = bar.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.height = 24
  drag.style.horizontally_stretchable = true
  drag.drag_target = frame
  bar.add{type = "sprite-button", name = "tmb_maint_close", style = "frame_action_button",
    sprite = "utility/close", tooltip = {"tmb.close-window"}}

  local body_frame = frame.add{type = "frame", name = "tmb_body_frame", style = "inside_shallow_frame_with_padding",
    direction = "horizontal"}
  local body = body_frame.add{type = "flow", name = "tmb_body", direction = "horizontal"}
  body.style.horizontal_spacing = 10

  -- left: what it crafts (the game's recipe tooltip: ingredients and product), and how many you have
  local left = body.add{type = "flow", direction = "vertical"}
  left.style.horizontal_align = "center"
  left.style.width = 56
  local recipe, why = hand_recipe(player, name)
  if recipe then
    left.add{type = "sprite-button", style = "slot_button", sprite = "recipe/" .. recipe,
      elem_tooltip = {type = "recipe", name = recipe}}
  else
    left.add{type = "sprite-button", style = "red_slot_button", sprite = "item/" .. name,
      elem_tooltip = {type = "item", name = name}, tooltip = {"tmb.maint-no-craft-" .. (why or "machine")}}
  end
  left.add{type = "label", caption = {"tmb.on-hand"}}
  left.add{type = "label", caption = short(have_of(player, name))}

  local right = body.add{type = "flow", name = "tmb_right", direction = "vertical"}
  right.style.vertical_spacing = 6
  local r1 = right.add{type = "flow", name = "tmb_amount_row", direction = "horizontal"}
  r1.style.vertical_align = "center"
  r1.add{type = "label", caption = {"tmb.maint-keep"}}
  r1.add{type = "sprite-button", style = "tool_button", sprite = "tmb-minus", tags = {tmb_maint_step = -1},
    tooltip = {"tmb.maint-step-tip", proto.stack_size}}
  local tf = r1.add{type = "textfield", name = "tmb_maint_amount", text = tostring(target or proto.stack_size),
    numeric = true, lose_focus_on_confirm = true}
  tf.style.width = 64
  r1.add{type = "sprite-button", style = "tool_button", sprite = "tmb-plus", tags = {tmb_maint_step = 1},
    tooltip = {"tmb.maint-step-tip", proto.stack_size}}

  local r2 = right.add{type = "flow", direction = "horizontal"}
  r2.style.horizontal_spacing = 6
  r2.add{type = "button", name = "tmb_maint_set", style = "green_button", caption = {"tmb.maint-set"},
    tooltip = {"tmb.maint-set-tip"}}
  r2.add{type = "button", name = "tmb_maint_stop", caption = {"tmb.maint-stop"}, tooltip = {"tmb.maint-stop-tip"},
    enabled = target ~= nil}

  right.add{type = "line", direction = "horizontal"}
  local r3 = right.add{type = "flow", direction = "horizontal"}
  r3.style.horizontal_spacing = 6
  r3.add{type = "sprite-button", name = "tmb_maint_request", style = "tool_button", sprite = "item/logistic-robot",
    tooltip = {"tmb.maint-request-tip"}}
  r3.add{type = "sprite-button", name = "tmb_maint_trash", style = "tool_button", sprite = "utility/trash",
    tooltip = {"tmb.maint-trash-tip"}}
  r3.add{type = "sprite-button", name = "tmb_maint_drop", style = "tool_button", sprite = "tmb-arrow-down",
    tooltip = {"tmb.maint-drop-tip"}}

  local res, scale = player.display_resolution, player.display_scale
  local w, h, gap = 300 * scale, 190 * scale, 12 * scale
  local cx = location and location.x or res.width / 2
  local cy = location and location.y or res.height / 2
  local x = cx + gap
  if x + w > res.width then x = cx - gap - w end
  local y = cy + gap
  if y + h > res.height then y = cy - gap - h end
  frame.location = {math.floor(math.max(0, math.min(x, res.width - w))), math.floor(math.max(0, math.min(y, res.height - h)))}
  frame.bring_to_front()
  tf.focus()
  tf.select_all()
end

local function refresh_all(player)
  if shared.bar_force_refresh then shared.bar_force_refresh(player) end
  if shared.mat_force_refresh then shared.mat_force_refresh(player) end
end

local function set_target(player, name, n)
  local d = mdata(player)
  if n and n > 0 then
    d.maintain[name] = n
  else
    d.maintain[name] = nil
    d.maint_missing[name] = nil
    if d.maint_fallback[name] then set_request(player, name, nil); d.maint_fallback[name] = nil end
  end
  top_up(player)
  refresh_all(player)
end

-- move `n` of `name` out of the main inventory: to the trash slots, or onto the ground
local function move_out(player, name, n, where)
  local inv = main_inv(player)
  if not inv or n < 1 then return 0 end
  n = math.min(n, inv.get_item_count({name = name, quality = "normal"}))
  if n < 1 then return 0 end
  local ch = player.character
  local moved = 0
  if where == "trash" then
    local trash = ch.get_inventory(defines.inventory.character_trash)
    if not trash then return 0 end
    moved = trash.insert({name = name, count = n, quality = "normal"})
  else
    ch.surface.spill_item_stack{position = ch.position, stack = {name = name, count = n, quality = "normal"},
      enable_looted = true, allow_belts = false}
    moved = n
  end
  if moved > 0 then inv.remove({name = name, count = moved, quality = "normal"}) end
  return moved
end

local function on_click(e)
  local el = e.element
  if not (el and el.valid) then return end
  local player = game.get_player(e.player_index)
  if not player then return end
  local frame = player.gui.screen.tmb_maint
  if el.name == "tmb_maint_close" then return close(player) end
  if not (frame and el.get_mod() == "too-many-buildables") then return end
  local inside = false
  local p = el
  while p do if p == frame then inside = true break end p = p.parent end
  if not inside then return end
  local name = frame.tags.item
  if el.tags and el.tags.tmb_maint_step then
    local tf = frame.tmb_body_frame.tmb_body.tmb_right.tmb_amount_row.tmb_maint_amount
    local by = e.control and prototypes.item[name].stack_size or (e.shift and 10 or 1)
    tf.text = tostring(math.max(0, amount_of(frame) + el.tags.tmb_maint_step * by))
    return
  end
  local n = amount_of(frame)
  if el.name == "tmb_maint_set" then
    set_target(player, name, n)
    return close(player)
  elseif el.name == "tmb_maint_stop" then
    set_target(player, name, nil)
    return close(player)
  elseif el.name == "tmb_maint_request" then
    if set_request(player, name, n) then
      say(player, {"tmb.maint-requested", n, prototypes.item[name].localised_name})
    else
      say(player, {"tmb.maint-no-requests"})
    end
  elseif el.name == "tmb_maint_trash" then
    local moved = move_out(player, name, n, "trash")
    if moved < n then say(player, {"tmb.maint-trash-partial", moved, n}) end
  elseif el.name == "tmb_maint_drop" then
    move_out(player, name, n, "drop")
  end
end
events.on_event(defines.events.on_gui_click, on_click)
events.on_event(defines.events.on_gui_confirmed, function(e)
  local el = e.element
  if not (el and el.valid and el.name == "tmb_maint_amount") then return end
  local player = game.get_player(e.player_index)
  local frame = player and player.gui.screen.tmb_maint
  if frame then set_target(player, frame.tags.item, amount_of(frame)); close(player) end
end)

shared.maint_badge = badge
shared.maint_recipes = maint_recipes
shared.maint_paused = function(player) return pdata(player).maint_paused == true end
shared.maint_toggle_pause = function(player)
  local d = pdata(player)
  d.maint_paused = not d.maint_paused or nil
  if not d.maint_paused then top_up(player) end
end
shared.maint_any = function(player) local m = pdata(player).maintain; return m and next(m) ~= nil end
shared.maint_missing = function(player) return mdata(player).maint_missing end
shared.maint_target = target_of
shared.maint_open = open
shared.raw_chain = raw_chain
shared.chain_text = chain_text

return {
  open = open,
  close = close,
  top_up = top_up,
  badge = badge,
  hand_recipe = hand_recipe,
  raw_chain = raw_chain,
  chain_text = chain_text,
  set_target = set_target,
  set_request = set_request,
  move_out = move_out,
}
