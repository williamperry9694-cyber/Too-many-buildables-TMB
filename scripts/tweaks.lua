-- UI Tweaks: one window (opened from the TMB cog) for every TMB panel's position and size.
--
-- Pages on the left, grouped by what they move: TMB panel, Category & Tool bar, Alerts · Equipment panel,
-- Crafting queue · Materials (Legacy greys out the new layout's pages). [ Normal | Remote View ]
-- tabs on top pick which set you edit, without opening the map. Every control writes straight into
-- TMB's per-player mod settings. At the bottom: 4 loadouts per set (every page together, kept in a
-- hidden per-player setting so they follow the player to every save), Share (a settings string to
-- send to the author, or to import a fix) and Reset all.

local events = require("scripts.events")
local shared_mod = require("scripts.shared")
local U = require("scripts.util")
local B = require("scripts.buildables")   -- loaded up front: require only works while the mod loads
local require_rv = require("scripts.rvkeys")

local T = {}
local LOADOUTS = 4
local LABEL_W = 230

-- What each window holds. kind: drop (list), check, step (−/+; step = 10 px, Ctrl = 1, unless set)
-- {sub = ...}: a collapsible subgroup (what it moves, and how) inside a section
local SPEC = {
  bar = {
    {section = "tw-layout"},
    {key = "tmb-rows", kind = "drop"},
    {key = "tmb-width", kind = "drop"},
    {key = "tmb-tab-position", kind = "drop"},
    {key = "tmb-slot-layout", kind = "drop"},
    {key = "tmb-sort", kind = "drop"},
    {section = "tw-position"},
    {sub = "bar-anchor"},
    {key = "tmb-shortcut-gap", kind = "step"},
    {sub = "bar-move"},
    {key = "tmb-offset-x", kind = "step"},
    {key = "tmb-offset-y", kind = "step"},
    {section = "tw-size"},
    {key = "tmb-size-w", kind = "step"},
    {key = "tmb-size-h", kind = "step"},
    {key = "tmb-slot-size", kind = "drop"},
  },
  mat = {
    {section = "tw-layout"},
    {key = "tmb-mat-width", kind = "step", step = 1, unit = ""},
    {section = "tw-position"},
    {sub = "mat-anchor"},
    {key = "tmb-mat-position", kind = "drop"},
    {sub = "mat-move"},
    {key = "tmb-mat-offset-x", kind = "step"},
    {key = "tmb-mat-offset-y", kind = "step"},
    {section = "tw-size"},
    {key = "tmb-mat-size-w", kind = "step"},
    {key = "tmb-mat-max-rows", kind = "step", step = 1, unit = ""},
    {key = "tmb-mat-height-mode", kind = "drop"},
    {key = "tmb-mat-slot-size", kind = "drop"},
    {section = "tw-remote"},
    {opt = "show_net"},
    {opt = "per_planet"},
  },
}
-- Beta Panel Layout on: the bar's window edits the Beta copies of its settings instead
SPEC.beta = {}
for _, e in ipairs(SPEC.bar) do
  -- Beta: Width fine-tune isn't needed (Bar length, Slot size), Slot layout / Sort live in the
  -- bar's Layout panel, the width is the bar's own − / +, Beta is always stretched, tabs always on top
  if e.key ~= "tmb-size-w" and e.key ~= "tmb-slot-layout" and e.key ~= "tmb-sort" and e.key ~= "tmb-width"
      and e.key ~= "tmb-stretch" and e.key ~= "tmb-tab-position" and e.key ~= "tmb-slot-size" then
    local c = {}
    for k, v in pairs(e) do c[k] = v end
    if e.key and U.BETA_KEYS[e.key] then
      c.key = U.beta_key(e.key)
      c.label = e.key
    end
    SPEC.beta[#SPEC.beta + 1] = c
  end
end
-- (Bar length is on the bar itself: its − / + buttons)
-- Beta only: the top strip over the shortcut bar is its own piece, with its own offsets
-- Beta only: tab bar tile size, at the end of Size
SPEC.beta[#SPEC.beta + 1] = {key = "tmb-beta-bar-tile", kind = "drop"}
SPEC.beta[#SPEC.beta + 1] = {key = "tmb-beta-alert-size", kind = "drop"}
for i, e in ipairs(SPEC.beta) do
  if e.label == "tmb-offset-y" then
    table.insert(SPEC.beta, i + 1, {sub = "strip-move"})
    table.insert(SPEC.beta, i + 2, {key = "tmb-beta-strip-offset-x", kind = "step"})
    table.insert(SPEC.beta, i + 3, {key = "tmb-beta-strip-offset-y", kind = "step"})
    -- the alert strip (the game's alerts are off while TMB shows them)
    table.insert(SPEC.beta, i + 4, {sub = "alert-anchor"})
    table.insert(SPEC.beta, i + 5, {key = "tmb-beta-alert-anchor", kind = "drop"})
    table.insert(SPEC.beta, i + 6, {key = "tmb-beta-alert-gap", kind = "step"})
    table.insert(SPEC.beta, i + 7, {sub = "alert-move"})
    table.insert(SPEC.beta, i + 8, {key = "tmb-beta-alert-offset-x", kind = "step"})
    table.insert(SPEC.beta, i + 9, {key = "tmb-beta-alert-offset-y", kind = "step"})

    break
  end
end
-- the crafting queue's own window (its cog on the queue)
SPEC.cq = {
  {section = "tw-position"},
  {sub = "cq-anchor"},
  {key = "tmb-beta-cq-gap", kind = "step", step = 1},
  {sub = "cq-move"},
  {key = "tmb-beta-cq-offset-x", kind = "step"},
  {key = "tmb-beta-cq-offset-y", kind = "step"},
  {section = "tw-size"},
  {key = "tmb-beta-cq-rows", kind = "step", step = 1, unit = ""},
  {key = "tmb-beta-cq-cols", kind = "step", step = 1, unit = ""},
  {key = "tmb-beta-cq-slot", kind = "drop"},
}
-- the equipment panel's own window (Buildables cog → UI Tweaks)
SPEC.eq = {
  {section = "tw-layout"},
  {key = "tmb-beta-eq-rows", kind = "drop"},
  {section = "tw-position"},
  {sub = "eq-anchor"},
  {key = "tmb-beta-eq-anchor", kind = "drop"},
  {key = "tmb-beta-eq-gap", kind = "step"},
  {sub = "eq-move"},
  {key = "tmb-beta-eq-offset-x", kind = "step"},
  {key = "tmb-beta-eq-offset-y", kind = "step"},
  {section = "tw-scale"},
  {key = "tmb-beta-eq-slot", kind = "drop"},
  {section = "tw-size"},
  {key = "tmb-beta-eq-charge-h", kind = "step", step = 1},
  {key = "tmb-beta-eq-mat-btn", kind = "drop"},
}
-- The one UI Tweaks window: pages on the left, grouped by what they move
-- (the bar · the character's panels · Materials). The new layout's bar is split into three pages.
local function strip_spec(drop)
  local out, skip = {}, false
  for _, e in ipairs(SPEC.beta) do
    if e.sub then skip = drop[e.sub] == true end
    if e.section then skip = false end
    if not skip and not (e.key and drop[e.key]) then out[#out + 1] = e end
  end
  return out
end
SPEC.bar_new = strip_spec({["strip-move"] = true, ["alert-anchor"] = true, ["alert-move"] = true,
  ["tmb-beta-bar-tile"] = true, ["tmb-beta-alert-size"] = true})
-- (from the old cog) Same ◂ ▸ length, under Layout; Remote View options at the end
for i, e in ipairs(SPEC.bar_new) do
  if e.section == "tw-layout" then table.insert(SPEC.bar_new, i + 1, {extra = "sc"}); break end
end
SPEC.bar_new[#SPEC.bar_new + 1] = {section = "tw-remote"}
SPEC.bar_new[#SPEC.bar_new + 1] = {extra = "remote"}
SPEC.bar[#SPEC.bar + 1] = {section = "tw-remote"}
SPEC.bar[#SPEC.bar + 1] = {extra = "remote"}
SPEC.tab = {
  {section = "tw-position"},
  {sub = "strip-move"},
  {key = "tmb-beta-strip-offset-x", kind = "step"},
  {key = "tmb-beta-strip-offset-y", kind = "step"},
  {section = "tw-size"},
  {key = "tmb-beta-bar-tile", kind = "drop"},
}
SPEC.alerts = {
  {section = "tw-position"},
  {sub = "alert-anchor"},
  {key = "tmb-beta-alert-anchor", kind = "drop"},
  {key = "tmb-beta-alert-gap", kind = "step"},
  {sub = "alert-move"},
  {key = "tmb-beta-alert-offset-x", kind = "step"},
  {key = "tmb-beta-alert-offset-y", kind = "step"},
  {section = "tw-size"},
  {key = "tmb-beta-alert-size", kind = "drop"},
}
SPEC.pin = {
  {section = "tw-position"},
  {sub = "pin-anchor"},
  {key = "tmb-pin-remember", kind = "check"},
  {key = "tmb-pin-gap", kind = "step"},
  {sub = "pin-move"},
  {key = "tmb-pin-offset-x", kind = "step"},
  {key = "tmb-pin-offset-y", kind = "step"},
  {section = "tw-size"},
  {key = "tmb-pin-width", kind = "step"},
  {key = "tmb-pin-preview-h", kind = "step"},
  {key = "tmb-pin-max-h", kind = "step"},
}
-- page list ("|" = a divider); new_only: the current layout's pieces (greyed in Legacy)
local PAGES = {
  {id = "bar"}, {id = "tab", new_only = true}, {id = "alerts", new_only = true}, "|",
  {id = "eq", new_only = true}, {id = "cq", new_only = true}, "|",
  {id = "mat"}, {id = "pin"},
}
local PAGE_BY = {}
for _, pg in ipairs(PAGES) do if type(pg) == "table" then PAGE_BY[pg.id] = pg end end
local function page_spec(player, id)
  if id == "bar" then return U.beta_on(player) and SPEC.bar_new or SPEC.bar end
  return SPEC[id]
end
local MAIN = "tmb_tw"
local W_MAIN = 720       -- the window
local NAV_W = 150        -- the page list

local LOADOUT_KEY = {bar = "tmb-loadouts-bar", mat = "tmb-loadouts-mat", beta = "tmb-loadouts-beta", cq = "tmb-loadouts-cq",
  eq = "tmb-loadouts-eq"}

local function keys_of(kind)
  local out = {}
  for _, e in ipairs(SPEC[kind]) do if e.key then out[#out + 1] = e.key end end
  return out
end

local function proto(key) return prototypes.mod_setting[key] end
-- Which set the window edits: its Normal | Remote View tabs while it's open, else where you are
local function edit_rv(player)
  local d = U.pdata(player)
  local tw = d.tw
  if tw and tw.open and tw.open.main and tw.edit then return tw.edit == "rv" end
  return U.rv_on(player)
end
local function key_for(player, key)
  if require_rv.set[key] and edit_rv(player) then
    U.seed_rv(player)
    return require_rv.rv(key)
  end
  return key
end
local function get(player, key) return player.mod_settings[key_for(player, key)].value end

-- the cog windows' owner (control.lua) rebuilds everything after a change made here
T.on_change = function(player) end

local function set(player, key, value)
  if get(player, key) == value then return end
  player.mod_settings[key_for(player, key)] = {value = value}
end

local function clamp(key, v)
  local p = proto(key)
  if p.minimum_value and v < p.minimum_value then v = p.minimum_value end
  if p.maximum_value and v > p.maximum_value then v = p.maximum_value end
  return v
end

-- is v allowed for this setting?
local function valid(key, v)
  local p = proto(key)
  if not p then return false end
  local d = p.default_value
  if type(v) ~= type(d) then return false end
  if p.allowed_values then
    for _, a in pairs(p.allowed_values) do if a == v then return true end end
    return false
  end
  if type(v) == "number" then
    if p.minimum_value and v < p.minimum_value then return false end
    if p.maximum_value and v > p.maximum_value then return false end
  end
  return true
end

local function same(a, b)
  for k, v in pairs(a) do if b[k] ~= v then return false end end
  return true
end

-- loadouts: {"1" = {key = value}, ...} as JSON in a hidden per-player setting
local function loadouts(player, kind)
  local key = LOADOUT_KEY[kind]
  if not key then return {} end                -- pages newer than the per-window loadouts (Pin info)
  local s = get(player, key)
  if not s or s == "" then return {} end
  local ok, t = pcall(helpers.json_to_table, s)
  return (ok and type(t) == "table") and t or {}
end

-- Shared loadouts: slot 1–4 each hold every UI Tweaks window's values (TMB bar, Equipment panel,
-- Materials, Crafting queue, and the Legacy bar), saved and loaded together. Remote View has its own.
local ALL_KINDS = {"bar", "beta", "eq", "mat", "cq", "pin"}
local function all_keys()
  local out, seen = {}, {}
  for _, kind in ipairs(ALL_KINDS) do
    for _, k in ipairs(keys_of(kind)) do
      if k ~= "tmb-stretch" and not seen[k] then seen[k] = true; out[#out + 1] = k end
    end
  end
  return out
end
local function current_all(player)
  local t = {}
  for _, k in ipairs(all_keys()) do t[k] = get(player, k) end
  return t
end
local function loadouts_all(player)
  local s = get(player, "tmb-loadouts-all")
  local t = {}
  if s and s ~= "" then
    local ok, v = pcall(helpers.json_to_table, s)
    if ok and type(v) == "table" then t = v end
  end
  if not next(t) then
    -- first time: bring the old per-window loadouts together, slot by slot
    for _, kind in ipairs(ALL_KINDS) do
      for slot, vals in pairs(loadouts(player, kind)) do
        t[slot] = t[slot] or {}
        for k, v in pairs(vals) do t[slot][k] = v end
      end
    end
  end
  return t
end
local function save_all(player, t) set(player, "tmb-loadouts-all", helpers.table_to_json(t)) end
local function windows_in(values)
  local names = {}
  for _, kind in ipairs({"beta", "eq", "mat", "cq", "pin", "bar"}) do
    for _, k in ipairs(keys_of(kind)) do
      if values[k] ~= nil then names[#names + 1] = {"tmb.lo-win-" .. kind}; break end
    end
  end
  local out = {""}
  for i, n in ipairs(names) do
    if i > 1 then out[#out + 1] = ", " end
    out[#out + 1] = n
  end
  return out
end

local function apply(player, values, kind_keys)
  for _, k in ipairs(kind_keys) do
    local v = k ~= "tmb-stretch" and values[k] or nil
    if v ~= nil and valid(k, v) then set(player, k, v) end
  end
end

---------------------------------------------------------------------------
-- Share string: "tmb1:" + encoded JSON of screen info and every UI Tweaks value (both windows)
---------------------------------------------------------------------------
local PREFIX = "tmb1:"
local function share_string(player)
  local s = {}
  -- both sets: yours and Remote View's (raw setting names)
  local RVK = require_rv
  for _, kind in ipairs({"bar", "mat", "beta", "cq", "eq", "pin"}) do
    for _, k in ipairs(keys_of(kind)) do
      s[k] = player.mod_settings[k].value
      if RVK.set[k] then s[RVK.rv(k)] = player.mod_settings[RVK.rv(k)].value end
    end
  end
  local t = {
    v = 1,
    res = {player.display_resolution.width, player.display_resolution.height},
    scale = player.display_scale,
    qbw = player.quick_bar_width,
    mods = script.active_mods["too-many-buildables"],
    s = s,
  }
  return PREFIX .. helpers.encode_string(helpers.table_to_json(t))
end

local import_export_fwd
local function import_string(player, text)
  text = (text or ""):gsub("%s", "")
  if text:sub(1, #"tmbx1:") == "tmbx1:" then return import_export_fwd(player, text) end
  if text:sub(1, #PREFIX) ~= PREFIX then return false end
  local ok, json = pcall(helpers.decode_string, text:sub(#PREFIX + 1))
  if not (ok and json) then return false end
  local ok2, t = pcall(helpers.json_to_table, json)
  if not (ok2 and type(t) == "table" and type(t.s) == "table") then return false end
  for _, kind in ipairs({"bar", "mat", "beta", "cq", "eq", "pin"}) do
    for _, k in ipairs(keys_of(kind)) do
      for _, raw in ipairs({k, require_rv.set[k] and require_rv.rv(k) or nil}) do
        local v = raw ~= "tmb-stretch" and t.s[raw] or nil
        local p = proto(raw)
        if p and p.type == "int-setting" and type(v) == "number" then v = math.floor(v + 0.5) end
        if v ~= nil and valid(raw, v) then player.mod_settings[raw] = {value = v} end
      end
    end
  end
  return true
end

---------------------------------------------------------------------------
-- Export string: "tmbx1:" + encoded JSON of everything about TMB's UI: every TMB per-player
-- setting (both sets, all loadouts), cog choices, window positions, screen info, and (ticked)
-- the mods running in this save. Import settings takes it back (the mod list is never applied).
---------------------------------------------------------------------------
local XPREFIX = "tmbx1:"
-- the player data that's UI (not gameplay: Maintain targets, pins and the like stay out)
local UI_DATA = {"strip_tools_off", "bview", "rview", "bset_shut", "mat_locked",
  "bset_loc", "layout_loc", "mat_loc"}
local function export_string(player, with_mods)
  local s = {}
  for name, p in pairs(prototypes.mod_setting) do
    if name:find("^tmb%-") and p.setting_type == "runtime-per-user" then
      local ok, v = pcall(function() return player.mod_settings[name].value end)
      if ok and v ~= nil then s[name] = v end
    end
  end
  local d = U.pdata(player)
  local ui = {}
  for _, k in ipairs(UI_DATA) do ui[k] = d[k] end
  local tw = d.tw or {}
  ui.tw = {loc = tw.loc, shut = tw.shut, page = tw.page}
  local t = {
    v = 1,
    res = {player.display_resolution.width, player.display_resolution.height},
    scale = player.display_scale,
    qbw = player.quick_bar_width,
    tmb = script.active_mods["too-many-buildables"],
    s = s,
    ui = ui,
  }
  if with_mods then
    local mods = {}
    for name, ver in pairs(script.active_mods) do mods[name] = ver end
    t.mods = mods
  end
  return XPREFIX .. helpers.encode_string(helpers.table_to_json(t))
end

local function decode(text, prefix)
  if text:sub(1, #prefix) ~= prefix then return nil end
  local ok, json = pcall(helpers.decode_string, text:sub(#prefix + 1))
  if not (ok and json) then return nil end
  local ok2, t = pcall(helpers.json_to_table, json)
  if ok2 and type(t) == "table" then return t end
end

-- an Export string: every setting it holds that this TMB knows, then the UI data
local function import_export(player, t)
  if type(t.s) ~= "table" then return false end
  U.quietly(function()
    for name, v in pairs(t.s) do
      local p = prototypes.mod_setting[name]
      if p and name:find("^tmb%-") and p.setting_type == "runtime-per-user" then
        if p.type == "int-setting" and type(v) == "number" then v = math.floor(v + 0.5) end
        if valid(name, v) then pcall(function() player.mod_settings[name] = {value = v} end) end
      end
    end
  end)
  local d = U.pdata(player)
  local ui = type(t.ui) == "table" and t.ui or {}
  for _, k in ipairs(UI_DATA) do
    if ui[k] ~= nil then d[k] = ui[k] end
  end
  if type(ui.tw) == "table" then
    local st = d.tw or {open = {}, loc = {}, ask = {}, text = {}}
    d.tw = st
    if type(ui.tw.loc) == "table" then st.loc = ui.tw.loc end
    if type(ui.tw.shut) == "table" then st.shut = ui.tw.shut end
    if type(ui.tw.page) == "string" then st.page = ui.tw.page end
  end
  return true
end
import_export_fwd = function(player, text)
  local t = decode(text, XPREFIX)
  return t ~= nil and import_export(player, t)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function state(player)
  local d = U.pdata(player)
  d.tw = d.tw or {open = {}, loc = {}, ask = {}, text = {}}
  d.tw.shut = d.tw.shut or {}          -- collapsed subgroups, per window set ("beta:bar-move")
  return d.tw
end

local function drop_items(key, label)
  local p = proto(key)
  local lk = label or key
  local items, values = {}, {}
  for _, v in ipairs(p.allowed_values or {}) do
    values[#values + 1] = v
    if type(v) == "string" then
      items[#items + 1] = {"string-mod-setting." .. lk .. "-" .. v}
    else
      items[#items + 1] = tostring(v)
    end
  end
  return items, values
end

local function row(body, caption, tooltip)
  local r = body.add{type = "flow", direction = "horizontal"}
  r.style.vertical_align = "center"
  r.style.horizontal_spacing = 6
  local l = r.add{type = "label", caption = caption, tooltip = tooltip}
  l.style.width = LABEL_W
  return r
end
local function setting_row(body, e)
  local key = e.label or e.key
  return row(body, {"mod-setting-name." .. key}, {"mod-setting-description." .. key})
end


-- one page's rows (sections, collapsible subgroups, drop-downs, − / + steppers)
local function page_rows(player, body, page, spec)
  local st = state(player)
  local has_step = false
  local hidden = false                  -- inside a collapsed subgroup
  local indent = 0                      -- rows inside a subgroup sit a little in
  for _, e in ipairs(spec) do
    if e.section then
      hidden, indent = false, 0
      local h = body.add{type = "label", caption = {"tmb." .. e.section}, style = "caption_label"}
      h.style.top_margin = 4
    elseif e.sub then
      local id = page .. ":" .. e.sub
      hidden, indent = st.shut[id] == true, 16
      body.add{type = "button", style = "tmb_strip_button",
        caption = {"", "[img=" .. (hidden and "tmb-arrow-right" or "tmb-arrow-down") .. "] ", {"tmb.tw-sub-" .. e.sub}},
        tooltip = {"tmb.tw-sub-tip"}, tags = {tmb_tw_sub = id, tmb_tw_kind = page}, mouse_button_filter = {"left"}}
    elseif hidden then
      -- collapsed: skip it
    elseif e.extra then
      -- rows that live in buildables.lua (bar tools, ◂ ▸ length, the TMB panel's Remote View options)
      B.extra_rows(player, body, e.extra, W_MAIN - NAV_W - 40)
    elseif e.opt then
      -- Materials' Remote View options (player data, not mod settings: the same for both tabs)
      local r = U.pdata(player).rview or {}
      local state = r[e.opt]
      if state == nil then state = (e.opt == "show_net") end
      local c = body.add{type = "checkbox", state = state == true, caption = {"tmb.set-" .. e.opt:gsub("_", "-")},
        tooltip = {"tmb.set-" .. e.opt:gsub("_", "-") .. "-tip"}, tags = {tmb_set = e.opt}}
      c.style.left_margin = indent
    elseif e.kind == "drop" then
      local r = setting_row(body, e)
      r.style.left_margin = indent
      local items, values = drop_items(e.key, e.label)
      local sel = 1
      for i, v in ipairs(values) do if v == get(player, e.key) then sel = i end end
      local dd = r.add{type = "drop-down", items = items, selected_index = sel, tags = {tmb_tw_drop = e.key, tmb_tw_kind = page}}
      dd.style.width = 190
    elseif e.kind == "check" then
      body.add{type = "checkbox", state = get(player, e.key) == true, caption = {"mod-setting-name." .. e.key},
        tooltip = {"mod-setting-description." .. e.key}, tags = {tmb_tw_check = e.key, tmb_tw_kind = page}}.style.left_margin = indent
    elseif e.kind == "step" then
      has_step = has_step or not e.step
      local r = setting_row(body, e)
      r.style.left_margin = indent
      local v = get(player, e.key)
      local p = proto(e.key)
      local hi = p.maximum_value
      if e.max_from then hi = B.geometry(player)[e.max_from] end
      local minus = r.add{type = "button", caption = "−", style = "tool_button",
        tags = {tmb_tw_step = e.key, tmb_tw_dir = -1, tmb_tw_by = e.step or 0, tmb_tw_ctrl = e.ctrl_step, tmb_tw_kind = page},
        enabled = not (p.minimum_value and v <= p.minimum_value)}
      local val = r.add{type = "label", caption = tostring(v) .. (e.unit or " px")}
      val.style.width = 70
      val.style.horizontal_align = "center"
      local plus = r.add{type = "button", caption = "+", style = "tool_button",
        tags = {tmb_tw_step = e.key, tmb_tw_dir = 1, tmb_tw_by = e.step or 0, tmb_tw_ctrl = e.ctrl_step, tmb_tw_kind = page},
        enabled = not (hi and v >= hi)}
      minus.style.width, plus.style.width = 28, 28
    end
  end
  if has_step then
    local hint = body.add{type = "label", caption = {"tmb.tw-nudge-hint"}}
    hint.style.font_color = {0.65, 0.65, 0.65}
  end
end

local loadout_rows
local function keys_of_spec(spec)
  local out = {}
  for _, e in ipairs(spec) do if e.key and e.key ~= "tmb-stretch" then out[#out + 1] = e.key end end
  return out
end
-- every key the pages of this layout hold
local function layout_keys(player)
  local out, seen = {}, {}
  for _, pg in ipairs(PAGES) do
    if type(pg) == "table" and not (pg.new_only and not U.beta_on(player)) then
      for _, k in ipairs(keys_of_spec(page_spec(player, pg.id))) do
        if not seen[k] then seen[k] = true; out[#out + 1] = k end
      end
    end
  end
  return out
end

-- the cog's owner (Buildables settings) shows whether the window is open
local function cog_sync(player)
  local cog = player.gui.screen.tmb_barset
  if not (cog and cog.valid) then return end
  local open = U.pdata(player).tw and U.pdata(player).tw.open and U.pdata(player).tw.open.main == true
  local function walk(el)
    for _, c in pairs(el.children) do
      if c.tags and c.tags.tmb_tw_open then c.toggled = open end
      walk(c)
    end
  end
  walk(cog)
end

local function build(player)
  local screen = player.gui.screen
  if screen[MAIN] then screen[MAIN].destroy() end
  local st = state(player)
  if not st.open.main then return end
  st.page = st.page or "bar"
  local beta = U.beta_on(player)
  if PAGE_BY[st.page] and PAGE_BY[st.page].new_only and not beta then st.page = "bar" end
  if not st.edit then st.edit = U.rv_on(player) and "rv" or "normal" end
  local rv = st.edit == "rv"

  local frame = screen.add{type = "frame", name = MAIN, direction = "vertical", style = "tmb_side_frame",
    tags = {tmb_tw_kind = "main"}}
  frame.style.width = W_MAIN
  -- title bar
  local bar = frame.add{type = "flow", direction = "horizontal"}
  bar.style.horizontal_spacing = 8
  bar.style.vertical_align = "center"
  bar.add{type = "label", caption = {"tmb.tw-title"}, style = "frame_title", ignored_by_interaction = true}
  local drag = bar.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.height = 24
  drag.style.horizontally_stretchable = true
  drag.drag_target = frame
  bar.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/close",
    tooltip = {"tmb.track-close"}, tags = {tmb_tw_close = "main"}, mouse_button_filter = {"left"}}

  -- [ Normal | Remote View ]: which set you're editing (doesn't open the map)
  local tabs = frame.add{type = "flow", direction = "horizontal"}
  tabs.style.horizontal_spacing = 0
  tabs.style.vertical_align = "center"
  for _, which in ipairs({"normal", "rv"}) do
    local b = tabs.add{type = "button", caption = {"tmb.tw-set-" .. which}, tooltip = {"tmb.tw-set-" .. which .. "-tip"},
      style = "tmb_tab_button", toggled = st.edit == which, tags = {tmb_tw_set = which, tmb_tw_kind = "main"},
      mouse_button_filter = {"left"}}
    b.style.width = 130
    b.style.height = 28
  end
  if rv ~= U.rv_on(player) then
    local note = tabs.add{type = "label", caption = {rv and "tmb.tw-not-live-rv" or "tmb.tw-not-live-normal"}}
    note.style.left_margin = 10
    note.style.font_color = {1, 0.8, 0.45}
  end

  local mid = frame.add{type = "flow", direction = "horizontal"}
  mid.style.horizontal_spacing = 8
  mid.style.top_margin = 4
  -- pages
  local nav = mid.add{type = "frame", style = "inside_deep_frame", direction = "vertical"}
  nav.style.width = NAV_W
  nav.style.vertically_stretchable = true
  local navf = nav.add{type = "flow", direction = "vertical"}
  navf.style.vertical_spacing = 2
  navf.style.padding = 4
  for _, pg in ipairs(PAGES) do
    if pg == "|" then
      local l = navf.add{type = "line", direction = "horizontal"}
      l.style.top_margin, l.style.bottom_margin = 3, 3
    else
      local off = pg.new_only and not beta
      local b = navf.add{type = "button", caption = {"tmb.tw-page-" .. pg.id}, style = "tmb_strip_button",
        tooltip = off and {"tmb.bset-tw-new-only"} or nil, enabled = not off, toggled = st.page == pg.id,
        tags = {tmb_tw_page = pg.id, tmb_tw_kind = "main"}, mouse_button_filter = {"left"}}
      b.style.horizontally_stretchable = true
      if st.page == pg.id then b.style.font_color = {1, 0.75, 0.3} end
    end
  end
  -- the page
  local box = mid.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  box.style.horizontally_stretchable = true
  local pane = box.add{type = "scroll-pane", style = "tmb_scroll", horizontal_scroll_policy = "never",
    vertical_scroll_policy = "auto", name = "tmb_tw_pane"}
  local body = pane.add{type = "flow", direction = "vertical"}
  body.style.vertical_spacing = 6
  local title = (st.page == "bar" and not beta) and {"tmb.tw-page-bar-legacy"} or {"tmb.tw-page-" .. st.page}
  body.add{type = "label", caption = {"", title, rv and {"tmb.tw-rv"} or ""}, style = "bold_label"}
  page_rows(player, body, st.page, page_spec(player, st.page))
  -- Reset this page
  local ask = st.ask.main
  local pr = body.add{type = "flow", direction = "horizontal"}
  pr.style.top_margin = 6
  pr.style.vertical_align = "center"
  pr.style.horizontal_spacing = 6
  if ask and ask.reset == "page" then
    pr.add{type = "label", caption = {"tmb.tw-reset-page-ask"}, style = "bold_label"}.style.right_margin = 6
    pr.add{type = "button", caption = {"tmb.tw-yes"}, style = "red_confirm_button",
      tags = {tmb_tw_reset = "page", tmb_tw_sure = true, tmb_tw_kind = "main"}}.style.minimal_width = 0
    pr.add{type = "button", caption = {"tmb.tw-no"}, tags = {tmb_tw_cancel = true, tmb_tw_kind = "main"}}.style.minimal_width = 0
  else
    pr.add{type = "button", caption = {"tmb.tw-reset-page"}, tooltip = {"tmb.tw-reset-page-tip"},
      tags = {tmb_tw_reset = "page", tmb_tw_kind = "main"}}
  end

  -- bottom: Loadouts (this set's own four), Share, Reset all
  local foot = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  foot.style.horizontally_stretchable = true
  foot.style.top_margin = 6
  foot.add{type = "label", caption = {"", {"tmb.tw-loadouts"}, " (", {"tmb.tw-set-" .. st.edit}, ")"},
    tooltip = {"tmb.lo-tip"}, style = "caption_label"}
  loadout_rows(player, foot, W_MAIN - 60)
  local div = foot.add{type = "line", direction = "horizontal"}
  div.style.top_margin = 6
  div.style.bottom_margin = 2
  local shh = foot.add{type = "flow", direction = "horizontal"}
  shh.style.vertical_align = "center"
  shh.add{type = "label", caption = {"tmb.tw-share"}, style = "caption_label"}
  shh.add{type = "empty-widget"}.style.horizontally_stretchable = true
  for _, k in ipairs({"why", "how"}) do
    local b = shh.add{type = "button", caption = {"", "[img=info] ", {"tmb.tw-share-badge-" .. k}},
      tooltip = {"tmb.tw-share-" .. k}, style = "tmb_tab_button"}
    b.style.height = 24
    b.style.width = 56
    b.style.padding = 0
  end
  local shr = foot.add{type = "flow", direction = "horizontal"}
  shr.style.horizontal_spacing = 6
  shr.style.vertical_align = "center"
  shr.add{type = "button", caption = {"tmb.tw-copy"}, tooltip = {"tmb.tw-copy-tip"}, tags = {tmb_tw_copy = true, tmb_tw_kind = "main"}}
  shr.add{type = "button", caption = {"tmb.tw-import"}, tooltip = {"tmb.tw-import-tip"}, tags = {tmb_tw_import = true, tmb_tw_kind = "main"}}
  shr.add{type = "button", caption = {"tmb.tw-export"}, tooltip = {"tmb.tw-export-tip"}, tags = {tmb_tw_export = true, tmb_tw_kind = "main"}}
  shr.add{type = "checkbox", caption = {"tmb.tw-export-mods"}, tooltip = {"tmb.tw-export-mods-tip"},
    state = st.export_mods == true, tags = {tmb_tw_export_mods = true}}
  local tf = shr.add{type = "textfield", name = "tmb_tw_text", text = st.text.main or "", tags = {tmb_tw_text = "main"}}
  tf.style.horizontally_stretchable = true
  if st.focus == "main" then
    tf.focus()
    tf.select_all()
    st.focus = nil
  end
  local rr = foot.add{type = "flow", direction = "horizontal"}
  rr.style.top_margin = 6
  rr.style.vertical_align = "center"
  rr.style.horizontal_spacing = 6
  rr.add{type = "empty-widget"}.style.horizontally_stretchable = true
  if ask and ask.reset == "all" then
    rr.add{type = "label", caption = {"tmb.tw-reset-ask"}, style = "bold_label"}.style.right_margin = 6
    rr.add{type = "button", caption = {"tmb.tw-yes"}, style = "red_confirm_button",
      tags = {tmb_tw_reset = "all", tmb_tw_sure = true, tmb_tw_kind = "main"}}.style.minimal_width = 0
    rr.add{type = "button", caption = {"tmb.tw-no"}, tags = {tmb_tw_cancel = true, tmb_tw_kind = "main"}}.style.minimal_width = 0
  else
    rr.add{type = "button", caption = {"tmb.tw-reset"}, tooltip = {"tmb.tw-reset-tip"}, tags = {tmb_tw_reset = "all", tmb_tw_kind = "main"}}
  end

  -- where it was dragged, else centred; always on screen (the page scrolls to fit)
  local loc = st.loc.main
  if not loc then
    local cog = screen.tmb_barset
    if cog and cog.valid and cog.location then
      loc = {x = cog.location.x or cog.location[1], y = cog.location.y or cog.location[2]}   -- over Buildables settings
    else
      local res, scale = player.display_resolution, player.display_scale
      loc = {x = math.floor((res.width - W_MAIN * scale) / 2), y = math.floor(res.height * 0.1)}
    end
  end
  st.set_loc = st.set_loc or {}
  st.set_loc.main = U.fit_window(player, frame, pane, loc, 28 + 8 + 28 + 24 + 16 + 230)
  frame.visible = not U.pdata(player).hidden
  pcall(frame.bring_to_front)                                   -- over Buildables settings and the rest
  if shared_mod.esc_track then shared_mod.esc_track(player, frame) end     -- Esc closes it
end

function T.refresh(player)
  if state(player).open.main then build(player) end
end

-- open / close (the TMB cog's UI Tweaks… button); `page` opens it at that page
function T.toggle(player, page)
  local st = state(player)
  if page and page ~= "main" and PAGE_BY[page] then
    st.open.main = true
    st.page = page
  else
    st.open.main = not st.open.main or nil
  end
  if st.open.main then st.edit = U.rv_on(player) and "rv" or "normal" end   -- starts on where you are
  st.ask.main = nil
  build(player)
  cog_sync(player)
end
function T.close(player)
  local st = state(player)
  if not st.open.main then return end
  st.open.main = nil
  st.ask.main = nil
  build(player)
  cog_sync(player)
end

local function changed(player)
  T.on_change(player)
  T.refresh(player)
end

-- Loadouts: four slots, each holding every page; Normal and Remote View keep their own four
loadout_rows = function(player, parent, width)
  local st = state(player)
  local los = loadouts_all(player)
  local cur = current_all(player)
  local function line(caption, tip)
    local r = parent.add{type = "flow", direction = "horizontal"}
    r.style.vertical_align = "center"
    r.style.horizontal_spacing = 4
    local l = r.add{type = "label", caption = caption, tooltip = tip}
    l.style.width = math.max(60, math.floor((width or 260) * 0.2))
    return r
  end
  local lr = line({"tmb.tw-load"}, {"tmb.lo-load-tip"})
  for i = 1, LOADOUTS do
    local lo = los[tostring(i)]
    local on = lo and same(cur, lo)
    local b = lr.add{type = "button", caption = tostring(i), style = on and "yellow_slot_button" or "slot_button",
      tags = {tmb_tw_load = i, tmb_tw_kind = "all"}, enabled = lo ~= nil,
      tooltip = lo and {"", {"tmb.tw-load-n", i}, "\n", {"tmb.lo-has", windows_in(lo)}} or {"tmb.tw-load-empty", i}}
    b.style.size = 28
    b.style.padding = 0
  end
  local sr = line({"tmb.tw-save"}, {"tmb.lo-save-tip"})
  local ask = st.ask.all
  if ask and ask.save then
    local q = sr.add{type = "label", caption = {"tmb.tw-save-ask", ask.save}, style = "bold_label"}
    q.style.right_margin = 6
    sr.add{type = "button", caption = {"tmb.tw-yes"}, style = "confirm_button",
      tags = {tmb_tw_save = ask.save, tmb_tw_sure = true, tmb_tw_kind = "all"}}.style.minimal_width = 0
    sr.add{type = "button", caption = {"tmb.tw-no"}, tags = {tmb_tw_cancel = true, tmb_tw_kind = "all"}}.style.minimal_width = 0
  else
    for i = 1, LOADOUTS do
      local b = sr.add{type = "button", caption = tostring(i), style = "slot_button",
        tags = {tmb_tw_save = i, tmb_tw_kind = "all"}, tooltip = {"tmb.lo-save-n", i}}
      b.style.size = 28
      b.style.padding = 0
    end
  end
end

local function on_all(player, st, t)
  if t.tmb_tw_load then
    local lo = loadouts_all(player)[tostring(t.tmb_tw_load)]
    if lo then
      apply(player, lo, all_keys())
      return changed(player)
    end
  elseif t.tmb_tw_save then
    local los = loadouts_all(player)
    local key = tostring(t.tmb_tw_save)
    if los[key] and not t.tmb_tw_sure then
      st.ask.all = {save = t.tmb_tw_save}
    else
      los[key] = current_all(player)
      save_all(player, los)
      st.ask.all = nil
    end
  elseif t.tmb_tw_cancel then
    st.ask.all = nil
  end
  return build(player)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
events.on_event(defines.events.on_gui_click, function(e)
  local el = e.element
  if not (el and el.valid and el.tags) then return end
  local t = el.tags
  local kind = t.tmb_tw_kind or t.tmb_tw_close or t.tmb_tw_open
  if not kind then return end
  local player = game.get_player(e.player_index)
  if not player then return end
  local st = state(player)
  if kind == "all" then return on_all(player, st, t) end
  if t.tmb_tw_open then return T.toggle(player, t.tmb_tw_open) end
  if t.tmb_tw_close then return T.close(player) end
  if t.tmb_tw_set then                          -- Normal | Remote View
    st.edit = t.tmb_tw_set
    st.ask.main, st.ask.all = nil, nil
    return build(player)
  end
  if t.tmb_tw_page then
    st.page = t.tmb_tw_page
    st.ask.main = nil
    return build(player)
  end
  if t.tmb_tw_sub then                         -- open / close a subgroup (remembered)
    st.shut[t.tmb_tw_sub] = (not st.shut[t.tmb_tw_sub]) or nil
    return build(player)
  end
  if t.tmb_tw_step then
    local by = t.tmb_tw_by
    if by == 0 then by = e.control and 1 or 10
    elseif e.control and t.tmb_tw_ctrl then by = t.tmb_tw_ctrl end
    local v = clamp(t.tmb_tw_step, get(player, t.tmb_tw_step) + t.tmb_tw_dir * by)
    if t.tmb_tw_step == "tmb-beta-extra-cols" then
      v = math.min(v, B.geometry(player).max_extra)   -- no further than fits
    end
    set(player, t.tmb_tw_step, v)
    return changed(player)
  end
  if t.tmb_tw_cancel then
    st.ask.main = nil
    return build(player)
  end
  if t.tmb_tw_reset then
    if not t.tmb_tw_sure then
      st.ask.main = {reset = t.tmb_tw_reset}
      return build(player)
    end
    st.ask.main = nil
    local keys = t.tmb_tw_reset == "page" and keys_of_spec(page_spec(player, st.page)) or layout_keys(player)
    for _, k in ipairs(keys) do set(player, k, proto(k).default_value) end
    return changed(player)
  end
  if t.tmb_tw_copy then
    st.text.main = share_string(player)
    st.focus = "main"
    return build(player)
  end
  if t.tmb_tw_export then
    st.text.main = export_string(player, st.export_mods == true)
    st.focus = "main"
    return build(player)
  end
  if t.tmb_tw_import then
    local frame = player.gui.screen[MAIN]
    local tf
    local function find(x) for _, c in pairs(x.children) do if c.name == "tmb_tw_text" then tf = c end; find(c) end end
    if frame then find(frame) end
    local text = tf and tf.text or st.text.main
    if import_string(player, text) then
      player.create_local_flying_text{text = {"tmb.tw-import-ok"}, create_at_cursor = true}
      st = state(player)                       -- (an Export string can replace it)
      st.text = st.text or {}
      st.ask = st.ask or {}
      st.open = st.open or {}
      st.open.main = true
      st.text.main = ""
      if shared_mod.full_rebuild then shared_mod.full_rebuild(player) end
      return changed(player)
    end
    player.create_local_flying_text{text = {"tmb.tw-import-bad"}, create_at_cursor = true}
  end
end)

events.on_event(defines.events.on_gui_selection_state_changed, function(e)
  local el = e.element
  if not (el and el.valid and el.tags and el.tags.tmb_tw_drop) then return end
  local player = game.get_player(e.player_index)
  local _, values = drop_items(el.tags.tmb_tw_drop)   -- same values; captions don't matter here
  local v = values[el.selected_index]
  if v ~= nil then
    set(player, el.tags.tmb_tw_drop, v)
    changed(player)
  end
end)

events.on_event(defines.events.on_gui_checked_state_changed, function(e)
  local el = e.element
  if el and el.valid and el.tags and el.tags.tmb_tw_export_mods then   -- remembered
    state(game.get_player(e.player_index)).export_mods = el.state or nil
    return
  end
  if not (el and el.valid and el.tags and el.tags.tmb_tw_check) then return end
  local player = game.get_player(e.player_index)
  set(player, el.tags.tmb_tw_check, el.state)
  changed(player)
end)

events.on_event(defines.events.on_gui_text_changed, function(e)
  local el = e.element
  if not (el and el.valid and el.tags and el.tags.tmb_tw_text) then return end
  state(game.get_player(e.player_index)).text[el.tags.tmb_tw_text] = el.text
end)

events.on_event(defines.events.on_gui_location_changed, function(e)
  local el = e.element
  if not (el and el.valid and el.name == MAIN) then return end
  local player = game.get_player(e.player_index)
  state(player).loc.main = el.location
  local pane
  local function find(x) for _, c in pairs(x.children) do if c.name == "tmb_tw_pane" then pane = c end; find(c) end end
  find(el)
  U.refit_height(player, pane, el.location.y, 28 + 8 + 28 + 24 + 16 + 230)   -- no rebuild: keeps the drag
end)

T.share_string = share_string
T.export_string = export_string
T.import_string = import_string
T.keys_of = keys_of
T.is_open = function(player) return state(player).open.main == true end
-- entering / leaving Remote View: the "not live" note changes
events.on_event(defines.events.on_player_controller_changed, function(e)
  local player = game.get_player(e.player_index)
  if player then T.refresh(player) end
end)
shared_mod.tw_close = function(player) T.close(player) end
-- the TMB panel's network items changed (Remote View): its page lists them
shared_mod.tw_refresh = function(player)
  local st = state(player)
  if st.open.main and st.page == "bar" then build(player) end
end
-- saves from before the one window: take down the old separate windows and their open flags
function T.drop_old_windows(player)
  for _, old in ipairs({"tmb_tw_bar", "tmb_tw_mat", "tmb_tw_cq", "tmb_tw_eq"}) do
    local el = player.gui.screen[old]
    if el and el.valid then el.destroy() end
  end
  -- (and the old one-window-per-pin windows)
  for _, el in pairs(player.gui.screen.children) do
    if el.valid and el.name and el.name:find("^tmb_pin_%d") then el.destroy() end
  end
  local d = storage.players and storage.players[player.index]
  if d and d.tw and d.tw.open then
    for k in pairs(d.tw.open) do if k ~= "main" then d.tw.open[k] = nil end end
  end
end
events.on_configuration_changed(function()
  for _, player in pairs(game.players) do T.drop_old_windows(player) end
end)
return T
