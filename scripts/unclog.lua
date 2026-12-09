-- Unclog: drag over buildings and construction bots empty their trash slots (shown or hidden, like
-- a lab's spoiled packs), fuel slots holding what can't be burned there (nutrients spoiled into
-- spoilage) and burnt-result slots; Shift + drag empties the output slots too, into storage. It uses the game's own removal
-- requests (an item request proxy's removal plan), so it's the same job as bots taking modules
-- out. Right-drag cancels those requests. A summary of what's pulled shows at the cursor, and each
-- building with a pending request keeps an orange outline (only for you) until it's emptied.

local events = require("scripts.events")

local TOOL = "tmb-unclog"
local ORANGE = {r = 1, g = 0.6, b = 0.15, a = 0.9}
local SHOW = 6                                   -- items listed in the summary, then "+N more"
local CHECK = 60                                 -- ticks between outline checks

-- the inventories Unclog empties: trash, fuel (only what can't burn there), burnt result; with
-- Shift the output too
local function inventories_of(entity, with_output)
  local d = defines.inventory
  local list
  if entity.type == "lab" then list = {d.lab_trash}
  elseif entity.type == "assembling-machine" or entity.type == "furnace" then list = {d.crafter_trash}
  else list = {} end
  list[#list + 1] = d.fuel
  list[#list + 1] = d.burnt_result
  if with_output and (entity.type == "assembling-machine" or entity.type == "furnace") then
    list[#list + 1] = d.crafter_output
  end
  return list
end
local OURS = {}
local function ours()
  if next(OURS) == nil then
    OURS[defines.inventory.lab_trash] = "trash"
    OURS[defines.inventory.crafter_trash] = "trash"
    OURS[defines.inventory.fuel] = "fuel"
    OURS[defines.inventory.burnt_result] = "trash"
    OURS[defines.inventory.crafter_output] = "output"
  end
  return OURS
end
-- can this item burn in this building's burner? (fuel slots: only what can't is taken)
local function burns_here(entity, name)
  local p = prototypes.item[name]
  if not (p and (p.fuel_value or 0) > 0) then return false end
  local burner = entity.burner
  local cats = burner and burner.fuel_categories
  if not cats then return true end
  local mine = p.fuel_categories or {}
  for k, v in pairs(mine) do
    local cat = type(k) == "string" and k or v
    if cats[cat] then return true end
  end
  return false
end

local function store()
  storage.unclog = storage.unclog or {}
  local s = storage.unclog
  s.marks = s.marks or {}                        -- ["unit:player"] = {entity, render, player}
  return s
end

-- a removal plan without Unclog's positions (and without entries left empty)
local function without_ours(plan)
  local out, removed = {}, false
  for _, entry in ipairs(plan or {}) do
    local keep = {}
    for _, pos in ipairs((entry.items and entry.items.in_inventory) or {}) do
      if ours()[pos.inventory] then removed = true else keep[#keep + 1] = pos end
    end
    if #keep > 0 or (entry.items and (entry.items.grid_count or 0) > 0) then
      out[#out + 1] = {id = entry.id, items = {in_inventory = keep, grid_count = entry.items.grid_count}}
    end
  end
  return out, removed
end

local function has_ours(entity)
  local proxy = entity.valid and entity.item_request_proxy
  if not (proxy and proxy.valid) then return false end
  for _, entry in ipairs(proxy.removal_plan or {}) do
    for _, pos in ipairs((entry.items and entry.items.in_inventory) or {}) do
      if ours()[pos.inventory] then return true end
    end
  end
  return false
end

local function unmark(key)
  local s = store()
  local m = s.marks[key]
  if not m then return end
  for _, r in ipairs(m.renders or {m.render}) do if r and r.valid then r.destroy() end end
  s.marks[key] = nil
end

-- orange outline, and what bots are coming for drawn on the building (up to 3, then +N)
local function mark(player, entity, items)
  local key = entity.unit_number .. ":" .. player.index
  unmark(key)
  local box = entity.selection_box
  local surface, players = entity.surface, {player}
  local renders = {rendering.draw_rectangle{color = ORANGE, width = 2, filled = false,
    left_top = box.left_top, right_bottom = box.right_bottom, surface = surface,
    players = players, draw_on_ground = false}}
  table.sort(items, function(a, b) return a.count > b.count end)
  local x0, y = box.left_top.x + 0.3, box.left_top.y + 0.35
  for i = 1, math.min(3, #items) do
    local it = items[i]
    renders[#renders + 1] = rendering.draw_sprite{sprite = "item/" .. it.name, x_scale = 0.45, y_scale = 0.45,
      target = {x0, y}, surface = surface, players = players}
    local tag = it.kind == "output" and "▲" or (it.kind == "fuel" and "[img=utility/fuel_icon]" or "")
    renders[#renders + 1] = rendering.draw_text{text = tag .. it.count, target = {x0 + 0.3, y - 0.22}, surface = surface,
      players = players, color = {1, 1, 1}, scale = 0.9, scale_with_zoom = false, use_rich_text = true,
      vertical_alignment = "top"}
    y = y + 0.5
  end
  if #items > 3 then
    renders[#renders + 1] = rendering.draw_text{text = "+" .. (#items - 3), target = {x0, y - 0.22}, surface = surface,
      players = players, color = {1, 0.75, 0.4}, scale = 0.9, vertical_alignment = "top"}
  end
  store().marks[key] = {entity = entity, renders = renders, player = player.index}
end

local function flying(player, text)
  pcall(player.create_local_flying_text, {text = text, create_at_cursor = true, time_to_live = 300})
end

-- Drag: request every trash and output stack in the box
local function unclog(player, entities, with_output)
  local totals, order = {}, {}
  local buildings, n_trash, n_output, n_fuel, fluid = 0, 0, 0, 0, 0
  for _, entity in pairs(entities) do
    if entity.valid and entity.unit_number then
      local plan, by_item = {}, {}
      local got, here, here_k = {}, {}, {}
      for _, id in ipairs(inventories_of(entity, with_output)) do
        local inv = entity.get_inventory(id)
        if inv then
          for i = 1, #inv do
            local st = inv[i]
            if st.valid_for_read and not (id == defines.inventory.fuel and burns_here(entity, st.name)) then
              local q = st.quality.name
              local k = st.name .. "\0" .. q
              local entry = by_item[k]
              if not entry then
                entry = {id = {name = st.name, quality = q}, items = {in_inventory = {}}}
                by_item[k] = entry
                plan[#plan + 1] = entry
              end
              local pos = entry.items.in_inventory
              pos[#pos + 1] = {inventory = id, stack = i - 1, count = st.count}
              if not totals[k] then totals[k] = {name = st.name, quality = q, count = 0}; order[#order + 1] = k end
              totals[k].count = totals[k].count + st.count
              local kind = ours()[id]
              got[kind] = true
              local hk = k .. "\0" .. kind
              if not here_k[hk] then here_k[hk] = {name = st.name, count = 0, kind = kind}; here[#here + 1] = here_k[hk] end
              here_k[hk].count = here_k[hk].count + st.count
            end
          end
        end
      end
      if with_output and not got.output and entity.type ~= "lab" and defines.entity_status
        and entity.status == defines.entity_status.full_output then
        fluid = fluid + 1                         -- stalled on a fluid output: bots can't carry it
      end
      if #plan > 0 then
        local proxy = entity.item_request_proxy
        local ok
        if proxy and proxy.valid then
          -- already a request (modules, say): ours is added, replacing an earlier Unclog one
          local merged = without_ours(proxy.removal_plan)
          for _, e in ipairs(plan) do merged[#merged + 1] = e end
          ok = pcall(function() proxy.removal_plan = merged end)
        else
          ok = pcall(function()
            return entity.surface.create_entity{name = "item-request-proxy", position = entity.position,
              force = entity.force, target = entity, modules = {}, removal_plan = plan}
          end)
        end
        if ok then
          buildings = buildings + 1
          if got.trash then n_trash = n_trash + 1 end
          if got.output then n_output = n_output + 1 end
          if got.fuel then n_fuel = n_fuel + 1 end
          mark(player, entity, here)
        end
      end
    end
  end
  if buildings == 0 then
    local msg = {"", {"tmb-unclog.none"}}
    if fluid > 0 then msg = {"", msg, "\n", {"tmb-unclog.fluid", fluid}} end
    return flying(player, msg)
  end
  table.sort(order, function(a, b) return totals[a].count > totals[b].count end)
  local bits = {}
  for i = 1, math.min(SHOW, #order) do
    local t = totals[order[i]]
    local icon = t.quality ~= "normal" and ("[item=" .. t.name .. ",quality=" .. t.quality .. "]") or ("[item=" .. t.name .. "]")
    bits[#bits + 1] = icon .. t.count
  end
  local head = with_output and {"tmb-unclog.summary-all", buildings, n_trash, n_output, n_fuel}
    or {"tmb-unclog.summary", buildings, n_trash, n_fuel}
  local msg = {"", head, "\n", table.concat(bits, "  ")}
  if #order > SHOW then msg = {"", msg, "  ", {"tmb-unclog.more", #order - SHOW}} end
  if fluid > 0 then msg = {"", msg, "\n", {"tmb-unclog.fluid", fluid}} end
  flying(player, msg)
end

-- Right-drag: take Unclog's positions out of the requests in the box
local function cancel(player, entities)
  local n = 0
  for _, entity in pairs(entities) do
    local proxy = entity.valid and entity.item_request_proxy
    if proxy and proxy.valid then
      local rest, removed = without_ours(proxy.removal_plan)
      if removed then
        n = n + 1
        local inserts = proxy.insert_plan or {}
        if #rest == 0 and #inserts == 0 then
          proxy.destroy()
        else
          pcall(function() proxy.removal_plan = rest end)
        end
      end
    end
    if entity.valid and entity.unit_number then
      for key, m in pairs(store().marks) do
        if m.entity == entity then unmark(key) end
      end
    end
  end
  flying(player, n > 0 and {"tmb-unclog.cancelled", n} or {"tmb-unclog.none-cancel"})
end

events.on_event(defines.events.on_player_selected_area, function(e)
  if e.item ~= TOOL then return end
  unclog(game.get_player(e.player_index), e.entities)
end)
events.on_event(defines.events.on_player_alt_selected_area, function(e)
  if e.item ~= TOOL then return end
  unclog(game.get_player(e.player_index), e.entities, true)
end)
events.on_event(defines.events.on_player_reverse_selected_area, function(e)
  if e.item ~= TOOL then return end
  cancel(game.get_player(e.player_index), e.entities)
end)
events.on_event(defines.events.on_player_alt_reverse_selected_area, function(e)
  if e.item ~= TOOL then return end
  cancel(game.get_player(e.player_index), e.entities)
end)

-- outlines go once the building is emptied, cancelled or gone
events.on_nth_tick(CHECK, function()
  local s = storage.unclog
  if not (s and s.marks and next(s.marks)) then return end
  for key, m in pairs(s.marks) do
    if not (m.entity and m.entity.valid and has_ours(m.entity)) then unmark(key) end
  end
end)

events.on_init(store)
events.on_configuration_changed(store)

return {unclog = unclog, cancel = cancel}
