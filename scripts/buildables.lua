-- Too Many Buildables (TMB): the buildables panel over the quickbar.
local U = require("scripts.util")
local ALL, BLOCK_COL, CENTER_OFFSET, FIXED_H, FIXED_W, GROUP = U.ALL, U.BLOCK_COL, U.CENTER_OFFSET, U.FIXED_H, U.FIXED_W, U.GROUP
local GROUP_GAP, QBTN, SCROLLBAR, SLOT, TAB, TAB_COLS = U.GROUP_GAP, U.QBTN, U.SCROLLBAR, U.SLOT, U.TAB, U.TAB_COLS
local TOGGLE_H, TOGGLE_W, all_buildable_names, badge, before, cur_quality = U.TOGGLE_H, U.TOGGLE_W, U.all_buildable_names, U.badge, U.before, U.cur_quality
local find_side, group_sprite, is_buildable, main_inventory, pdata, quality_enabled = U.find_side, U.group_sprite, U.is_buildable, U.main_inventory, U.pdata, U.quality_enabled
local quality_list, remote_border, group_by, building_type = U.quality_list, U.remote_border, U.group_by, U.building_type
local shared = require("scripts.shared")   -- hooks: the stretched bar (scripts/stretch.lua)
---------------------------------------------------------------------------
-- Settings and geometry
---------------------------------------------------------------------------
local function get_rows(player) return U.ui(player, "tmb-rows") end
local function tab_position(player)
  if U.beta_on(player) then return "top" end   -- Beta: one layout, tabs on top
  return U.ui(player, "tmb-tab-position")
end
local function slot_layout(player) return U.ui(player, "tmb-slot-layout") end
local function sort_mode(player)
  if U.beta_on(player) then return "crafting" end   -- Beta: always the crafting menu's order
  return U.ui(player, "tmb-sort")
end
local TAB_STRIP_GAP = 4   -- space between the tab strip (Top) and the slots
-- UI Tweaks (0.12.0)
-- the current layout always uses the game's slot size (40); only Legacy can change it
local function slot_size(player)
  if U.beta_on(player) then return SLOT end
  return tonumber(U.ui(player, "tmb-slot-size")) or SLOT
end
local function stretched(player) return U.beta_on(player) end
local SHORTCUT_GAP = 10   -- the game's shortcut bar starts this far right of the quickbar (GUI px, measured)
local EQ_EDGE = 12        -- the equipment frame's drawn edge reaches this far past its layout width (GUI px)
local MIN_GAP = 4         -- Beta: the crafting queue's gap never gets narrower than this many slots
local BTNS = 7            -- Beta: Layout, source (inventory / logistics), −, +, cog, ◂ ▸ (shortcut bar length) at the bar's right end
local ARROW_W = 16        -- Beta: the expand arrow beside the scrollbar
local SC_FRAME = 15       -- the game's shortcut bar: frame + handle beyond its slots (GUI px, measured)
local SC_EMPTY = 5        -- the game's shortcut bar with no columns: only its ⋮ handle (GUI px, measured)
-- the game's shortcut bar width in GUI px for a number of columns (mods can't read it: ◂ ▸ set it)
-- Beta: Casper / Reaper tools on the bar, left of the slot layout button (cog → Strip tools)
local TOOLS = {
  {key = "casper",   shortcut = "tmb-casper-give-tool",     item = "tmb-casper-tool"},
  {key = "exorcist", shortcut = "tmb-casper-give-exorcist", item = "tmb-exorcist"},
  {key = "ritual",   shortcut = "tmb-casper-give-ritual",   item = "tmb-ritual-tool"},
  {key = "auto",     shortcut = "tmb-casper-auto-track",    sprite = "tmb-auto-track", toggle = true},
  {key = "reaper",   shortcut = "tmb-reaper-give",          item = "tmb-reaper"},
  {key = "unclog",   shortcut = "tmb-unclog-give",          item = "tmb-unclog"},
}
-- the tools this game has (the standalone Casper mod leaves TMB's copies out)
local function tools_available()
  local list = {}
  for _, t in ipairs(TOOLS) do
    if prototypes.shortcut and prototypes.shortcut[t.shortcut] and (not t.item or prototypes.item[t.item]) then list[#list + 1] = t end
  end
  return list
end
-- the tools shown on the bar (all on until switched off in the cog window)
local function tools_shown(player)
  local off = (pdata(player).strip_tools_off) or {}
  local list = {}
  for _, t in ipairs(tools_available()) do if not off[t.key] then list[#list + 1] = t end end
  return list
end
local STRIP_PAD = 16       -- the strip around its buttons: frame border + padding, with room to spare (GUI px)
-- Beta: tab bar tile size (UI Tweaks : Beta → Size): 28 (default), 40 (a shortcut bar button)
-- while expanded over the shortcut bar (▶, or length 0), or 40 always
local function bar_tile(player)
  if not U.beta_on(player) then return 28 end
  local rule = U.ui(player, "tmb-beta-bar-tile")
  if rule == "40-always" then return 40 end
  if rule ~= "40-expanded" then return 28 end
  local sc = player.mod_settings["tmb-beta-sc-slots"].value
  return (pdata(player).beta_expand or sc == 0) and 40 or 28
end
local TOOLS_GAP = 8          -- between the tools and the panel buttons (GUI px)
local function sc_px(cols) return cols > 0 and (cols * SLOT + SC_FRAME) or SC_EMPTY end

local function get_width(player)
  local v = U.ui(player, "tmb-width")
  if v == "auto" then
    local w = player.quick_bar_width
    if not w or w < 1 then w = 10 end
    return w
  end
  return tonumber(v) or 10
end

local function geometry(player)
  local rows, width = get_rows(player), get_width(player)
  if stretched(player) then width = 10 end   -- Beta: 10 slots, plus the bar's own − / + columns
  local gs = slot_size(player)
  local groups = math.ceil(width / GROUP)
  local BT = bar_tile(player)
  local BARH = BT + 8
  local gaps = GROUP_GAP * (groups - 1)
  local inner_w = gs * width + gaps
  -- vanilla quickbar size (what we line up with): always 40 px slots.
  -- Beta: the game's quickbar is hidden while the bar is open, and the game then puts the shortcut
  -- bar where a 10-wide quickbar would end (its frame keeps a 468 px minimum), so anchor to that.
  local anchor_w = stretched(player) and 10 or width
  local van_w = SLOT * anchor_w + GROUP_GAP * (math.ceil(anchor_w / GROUP) - 1) + FIXED_W
  local van_h = SLOT * rows + FIXED_H
  -- Folding layout: a label strip over the blocks makes the grid a little taller
  local fold_h = (slot_layout(player) == "folding") and 16 or 0
  local h = gs * rows + FIXED_H + fold_h
  -- our frame: tabs (+ their scrollbar) | grid (+ its scrollbar); grows to the left.
  -- Tabs on top: a strip above the grid instead. The frame is exactly as wide as the
  -- vanilla quickbar (so it covers it and no more); the tab strip lines up with the grid,
  -- the quality buttons sit right next to them, and what's spare is on the far left.
  local tabs_at = tab_position(player)
  local tab_w = TAB * TAB_COLS + SCROLLBAR
  local top_gap = 0
  local tab_strip_cols
  local q_per_col, q_cols, q_w = 0, 0, 0
  if quality_enabled() then
    -- Tabs on top: the quality buttons run the full height, beside the tab strip too, so a
    -- short bar needs fewer columns and stays as wide as the vanilla quickbar.
    local q_h = gs * rows + fold_h
    if tabs_at == "top" and not stretched(player) then q_h = q_h + TAB + TAB_STRIP_GAP end
    q_per_col = math.max(1, math.floor(q_h / QBTN))
    q_cols = math.ceil(#quality_list() / q_per_col)
    q_w = q_cols * QBTN + 8   -- + the row's spacing
  end
  local beta = stretched(player)
  -- Beta: the tabs and the bar's buttons are their own tab bar on top of the panel (built below)
  local btn_cols, btn_w = 0, 0
  local extra_w = 0
  if beta then extra_w = ARROW_W + 8 end
  local w = 4 + q_w + tab_w + 8 + inner_w + SCROLLBAR + 4 + extra_w
  local content_w = w
  local spacing = 8
  if tabs_at == "top" then
    -- frame padding 4 + quality + row spacing 4 + grid + frame padding 4 (row spacing is 4 here,
    -- so q_w's extra 4 is what's left of the left padding)
    local narrow = 4 + (q_w - 4) + inner_w + SCROLLBAR + 4 + (beta and (ARROW_W + 4) or 0)
    content_w = narrow
    spacing = 4
    -- +3: the vanilla frame's outer edge reaches a little past van_w (measured in-game)
    w = math.max(narrow, van_w + 3)
    h = h + (beta and BARH or (TAB + TAB_STRIP_GAP))
  end
  local size_w = U.ui(player, "tmb-size-w")
  local size_h = U.ui(player, "tmb-size-h")
  local gap = U.ui(player, "tmb-shortcut-gap")
  h = h + size_h
  local function strip_cols(iw)
    return math.max(1, math.floor(iw / TAB))
  end
  tab_strip_cols = strip_cols(inner_w)
  local scale, res = player.display_scale, player.display_resolution
  local off_x = U.ui(player, "tmb-offset-x")
  local off_y = U.ui(player, "tmb-offset-y")
  local border = remote_border(player)
  local center_x = res.width / 2 + CENTER_OFFSET * scale + off_x
  local van_left = center_x - (van_w * scale) / 2
  -- keep the right edge where vanilla's is: the shortcut bar starts SHORTCUT_GAP further right
  local right = van_left + van_w * scale + (SHORTCUT_GAP - gap) * scale
  local stretch = stretched(player)
  local left_w = 0
  local eq_x, eq_w, gap_x, gap_w = 0, 0, 0, 0
  local eq = {}                        -- equipment panel layout (UI Tweaks — Equipment panel)
  local extra_cols, max_extra = 0, 0
  local expanded = false
  local exp_base                       -- expanded: slot columns before the ones over the shortcut bar
  if stretch then
    -- Beta Panel Layout: three pieces that share this geometry: the equipment frame at the left
    -- screen edge (Width fine-tune pulls it in), a transparent gap with the crafting queue along its
    -- bottom, and the bar's own frame (just its contents) with its right edge on the shortcut bar.
    w = content_w
    top_gap = 0
    -- equipment: armour beside 3 guns over 3 ammo (one row: armour, gun, ammo ...). UI Tweaks —
    -- Equipment panel: rows, slot size, where the Materials button goes, and the anchor: the
    -- lower-left corner (like vanilla) or right next to the bar (the crafting queue then on its left)
    local er = U.ui(player, "tmb-beta-eq-rows") or "bar"
    local two = (er == "2") or (er == "bar" and (rows >= 2 or tabs_at == "top"))
    local es = tonumber(U.ui(player, "tmb-beta-eq-slot")) or gs
    local mat = U.ui(player, "tmb-beta-eq-mat-btn") or "above"
    if mat == "above" and not two then mat = "left" end         -- one row: there's no "above"
    local cols = two and (4 + (mat == "left" and 1 or 0)) or (7 - (mat == "hidden" and 1 or 0))
    eq_w = cols * es + 8 + (two and 4 or 0) + ((two and mat == "left") and 4 or 0)   -- padding 4 + 4, armour gap
    eq.two, eq.es, eq.mat = two, es, mat
    eq.anchor = U.ui(player, "tmb-beta-eq-anchor") or "corner"
    eq.gap = math.floor((U.ui(player, "tmb-beta-eq-gap") or 0) * scale + 0.5)
    eq.ox = math.floor((U.ui(player, "tmb-beta-eq-offset-x") or 0) * scale + 0.5)
    eq.oy = math.floor((U.ui(player, "tmb-beta-eq-offset-y") or 0) * scale + 0.5)
    eq.charge = U.ui(player, "tmb-beta-eq-charge-h") or 4
    local eq_span = math.floor((eq_w + EQ_EDGE) * scale + 0.5)
    local reserve                                                 -- screen px the bar can't grow into
    if eq.anchor == "bar" then
      eq_x = border                                               -- set once the bar's left edge is known
      gap_x = border
      reserve = border + eq_span + eq.gap
    else
      eq_x = border + eq.gap + eq.ox
      gap_x = eq_x + math.floor(eq_w * scale + 0.5)
      reserve = gap_x
    end
    -- Bar length: extra slot columns on the left, eating into the gap, which keeps at least
    -- MIN_GAP slots (+ its padding) for the crafting queue. The anchor above still uses the
    -- real quickbar width.
    local want = U.ui(player, "tmb-beta-extra-cols") or 0
    local base = content_w - inner_w
    local function inner_for(c) return gs * c + GROUP_GAP * (math.ceil(c / GROUP) - 1) end
    local limit = right - reserve - (MIN_GAP * gs + 16) * scale
    local extra = math.max(0, want)
    while extra > 0 and (base + inner_for(width + extra)) * scale > limit do extra = extra - 1 end
    max_extra = extra
    while (base + inner_for(width + max_extra + 1)) * scale <= limit and max_extra < 200 do max_extra = max_extra + 1 end
    if extra > 0 then
      width = width + extra
      groups = math.ceil(width / GROUP)
      inner_w = inner_for(width)
      content_w = base + inner_w
      tab_strip_cols = strip_cols(inner_w)
    end
    extra_cols = extra
    w = content_w
    -- expand arrow pressed: more columns on the right, the frame's right edge exactly on the
    -- shortcut bar's end (◂ ▸ length), where the tab bar ends too
    local d = pdata(player)
    -- ◂ ▸ at 0 (no shortcut bar): always expanded, as if ▶ were pressed
    if d.beta_expand or (U.ui(player, "tmb-beta-sc-slots") or 12) == 0 then
      local cur_left = right - content_w * scale
      local sc = U.ui(player, "tmb-beta-sc-slots") or 12
      -- the columns over the shortcut bar are one shortcut button each, with no 5-slot group gaps,
      -- so they step exactly like the shortcut buttons
      exp_base = width
      local function inner_exp(c) return inner_for(exp_base) + gs * (c - exp_base) end
      -- expanded: its own steps. Each ◂ ▸ click adds or removes exactly one slot column over the
      -- shortcut bar, and the panel and tab bar end right after it (no leftover space)
      -- expanded keeps its own count (◂ ▸ remembers each state); auto-expanded at 0 adds none
      local shared = player.mod_settings["tmb-beta-sc-shared"].value == true
      local add = (sc > 0) and (shared and sc or (U.ui(player, "tmb-beta-exp-cols") or 5)) or 0
      width = width + add
      groups = math.ceil(exp_base / GROUP)           -- spacer columns only among the normal slots
      inner_w = inner_exp(width)
      content_w = base + inner_w
      tab_strip_cols = strip_cols(inner_w)
      w = content_w
      top_gap = 0
      right = cur_left + content_w * scale
      expanded = true
    end
  else
    -- never narrower than the vanilla quickbar (smaller slots), plus Width fine-tune
    w = math.max(content_w, math.max(w, van_w + 3) + size_w)
    top_gap = w - content_w        -- the spare width goes on the far left
  end
  w = math.max(content_w, w)
  local left = math.floor(right - w * scale + 0.5)
  local top = res.height - math.floor(h * scale + 0.5) + off_y - border
  if stretch and eq.anchor == "bar" then
    -- right next to the bar: the queue gets the room from the screen edge to the frame
    eq_x = left - math.floor((eq_w + EQ_EDGE) * scale + 0.5) - eq.gap + eq.ox
    gap_x = border
    gap_w = math.max(0, eq_x - border)
  elseif stretch then gap_w = math.max(0, left - gap_x) end       -- screen px
  -- Beta tab bar: from the panel's left edge to the shortcut bar's end (◂ ▸), on top of the panel;
  -- the tabs take what the buttons leave. Its own offsets (UI Tweaks → Category & Tool bar).
  local bar = {}
  if beta then
    local sc_end = expanded and right or (right + (gap + sc_px(U.ui(player, "tmb-beta-sc-slots") or 12)) * scale)
    -- Folding (a taller panel): the strip between the panel's top and the shortcut bar's, to fill
    if fold_h > 0 and sc_end > right then bar.fill_x, bar.fill_w = math.floor(right + 0.5), (sc_end - right) / scale end
    local ox = U.ui(player, "tmb-beta-strip-offset-x") * scale
    -- Squeeze: when tabs and tools don't both fit, a tile is tucked from each side in turn
    -- (tabs off their right end, tools off their left end); each tucked side scrolls.
    local n_tools = #tools_shown(player)
    local n_tabs = math.max(1, pdata(player).tab_count or 1)
    local fixed = STRIP_PAD + BTNS * BT + 8 + (n_tools > 0 and TOOLS_GAP or 0)
    -- a tucked side's scroll-pane keeps room for its (hidden) scrollbar: count it, or the edge tile gets cut
    local min_tools = math.min(2, n_tools)                -- at least 2 tools always show
    local min_w = fixed + BT + (n_tabs > 1 and SCROLLBAR or 0)
      + (n_tools > 0 and (min_tools * BT + (min_tools < n_tools and SCROLLBAR or 0)) or 0)
    bar.w = math.max(min_w, math.floor((sc_end - left) / scale + 0.5))
    bar.x = math.floor(left + ox + 0.5)
    bar.y = top + math.floor(U.ui(player, "tmb-beta-strip-offset-y") * scale + 0.5)
    local room = bar.w - fixed
    local tabs_vis, tools_vis = n_tabs, n_tools
    local function used()
      return (tabs_vis + tools_vis) * BT + (tabs_vis < n_tabs and SCROLLBAR or 0)
        + (tools_vis < n_tools and SCROLLBAR or 0)
    end
    while used() > room do
      if (n_tabs - tabs_vis) <= (n_tools - tools_vis) and tabs_vis > 1 then tabs_vis = tabs_vis - 1
      elseif tools_vis > min_tools then tools_vis = tools_vis - 1
      elseif tabs_vis > 1 then tabs_vis = tabs_vis - 1
      else break end
    end
    bar.tabs_tucked = tabs_vis < n_tabs
    bar.tools_vis, bar.tools_tucked = tools_vis, tools_vis < n_tools
    bar.tools_w = n_tools > 0 and (tools_vis * BT + (bar.tools_tucked and SCROLLBAR or 0)) or 0
    -- the tabs panel takes everything else (spare room shows as empty tab area, never a hole)
    bar.tab_w = room - bar.tools_w
    tab_strip_cols = tabs_vis
  end
  return {
    fill_x = bar.fill_x, fill_w = bar.fill_w,
    bar_x = bar.x, bar_y = bar.y, bar_w = bar.w, bar_tab_w = bar.tab_w, tabs_tucked = bar.tabs_tucked,
    tools_vis = bar.tools_vis, tools_tucked = bar.tools_tucked, tools_w = bar.tools_w,
    panel_top = beta and (top + math.floor(BARH * scale + 0.5)) or top, bt = BT, barh = BARH,
    gs = gs, stretch = stretch, left_w = left_w, size_h = size_h,
    eq_x = eq_x, eq_w = eq_w, eq = eq, gap_x = gap_x, gap_w = gap_w, extra_cols = extra_cols, max_extra = max_extra,
    beta = beta, btn_cols = btn_cols, btn_w = btn_w, expanded = expanded, exp_base = exp_base,
    rows = rows, width = width, groups = groups, w = w, h = h, inner_w = inner_w, tab_w = tab_w,
    tabs_at = tabs_at, tab_strip_cols = tab_strip_cols, top_gap = top_gap, fold_h = fold_h,
    q_per_col = q_per_col, q_cols = q_cols,
    left = left, top = top,
    toggle_left = math.floor(center_x - (TOGGLE_W * scale) / 2 + 0.5),
    toggle_top = top - math.floor(TOGGLE_H * scale + 0.5),
    -- closed: the tab rests on the vanilla quickbar, which is lower than our bar with tabs on top
    toggle_top_closed = res.height - math.floor(van_h * scale + 0.5) + off_y - border
      - math.floor(TOGGLE_H * scale + 0.5),
    mat_toggle_left = math.floor(center_x + (TOGGLE_W / 2 + 4) * scale + 0.5)
  }
end

-- {name = count} of buildables at this quality, plus {name = {quality = count}} for every
-- quality (the slot tooltips) and whether it's a network's items (logistics / Remote View).
-- What's in your hand counts too, so a slot doesn't vanish while you hold it.
local function collect(player, quality)
  local counts, byq = {}, {}
  local contents, remote = U.count_contents(player)
  -- Beta: "show what's in logistics" — the network you're standing in (empty outside one)
  local d = pdata(player)
  local net_items = remote
  if not remote and d.bar_net and U.beta_on(player) then
    local net = U.standing_network(player)
    contents = (net and net.valid) and net.get_contents() or {}
    remote, net_items = true, true      -- (no hand count added below)
  end
  local function add(name, qn, n)
    if not is_buildable(name) then return end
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
  if not remote then
    local cursor = player.cursor_stack
    if cursor and cursor.valid_for_read then add(cursor.name, cursor.quality.name, cursor.count) end
  end
  return counts, byq, net_items
end

local quality_tip = U.quality_tip


---------------------------------------------------------------------------
-- Remote View state for the bar (cog window): its own tab, blue network slots,
-- network items you've switched off. Kept like the Materials panel's:
-- one set for all of Remote View, or one per planet/platform.
-- d.bview = {show_net, per_planet, tab, tabs = {[surface] = tab}, off = {}, off_planets = {[surface] = {}}}
---------------------------------------------------------------------------
local function bview(d)
  local v = d.bview
  if not v then
    v = {show_net = true, per_planet = false, tabs = {}, off = {}, off_planets = {}}
    d.bview = v
  end
  return v
end

local function surface_key(player)
  local s = player.surface
  return (s and s.valid) and s.name or "?"
end

local function bar_tab(player, d)
  if not U.is_remote(player) then return d.tab end
  local v = bview(d)
  if v.per_planet then
    local t = v.tabs[surface_key(player)]
    if t == nil then t = v.tab end
    return t
  end
  return v.tab
end

local function set_bar_tab(player, d, tab)
  if not U.is_remote(player) then d.tab = tab; return end
  local v = bview(d)
  if v.per_planet then v.tabs[surface_key(player)] = tab else v.tab = tab end
end

local function bar_off(player, d)
  local v = bview(d)
  if not v.per_planet then return v.off end
  local key = surface_key(player)
  local t = v.off_planets[key]
  if not t then
    t = {}
    for k, x in pairs(v.off) do t[k] = x end    -- first visit starts from the shared list
    v.off_planets[key] = t
  end
  return t
end

local function bar_set_per_planet(player, d, on)
  local v = bview(d)
  if v.per_planet == on then return end
  local key = surface_key(player)
  if on then
    v.per_planet = true
    if v.tabs[key] == nil then v.tabs[key] = v.tab end
    bar_off(player, d)
  else
    -- what you're looking at becomes the one for everywhere; each planet's own is kept
    if v.tabs[key] ~= nil then v.tab = v.tabs[key] end
    local cur = v.off_planets[key]
    if cur then
      local t = {}
      for k, x in pairs(cur) do t[k] = x end
      v.off = t
    end
    v.per_planet = false
  end
end

-- the network buildables in the open tab, for the cog window (set by refresh)
local net_shown = {}
local BSET_COLS = 10
local B_bset_build   -- the cog window, defined after geometry

-- Rows that used to be in the cog, now on UI Tweaks pages (tweaks.lua calls these):
--   "tools"  Category & Tool bar → Bar tools: which tools sit on the bar
--   "sc"     TMB panel → Same ◂ ▸ length when expanded
--   "remote" TMB panel → Remote View: logistics items, tab per planet, network items to switch off
local function extra_rows(player, body, which, w)
  local d = pdata(player)
  if which == "tools" then
    local avail = U.beta_on(player) and tools_available() or {}
    local off = d.strip_tools_off or {}
    local tt = body.add{type = "table", column_count = 2}
    tt.style.horizontal_spacing = 16
    tt.style.left_margin = 16
    for _, tool in ipairs(avail) do
      tt.add{type = "checkbox", state = not off[tool.key], caption = {"tmb.tool-name-" .. tool.key},
        tooltip = {"tmb.bset-tools-tip"}, tags = {tmb_strip_tool = tool.key}}
    end
  elseif which == "sc" then
    local cb = body.add{type = "checkbox", state = player.mod_settings["tmb-beta-sc-shared"].value == true,
      caption = {"tmb.bset-sc-shared"}, tooltip = {"tmb.bset-sc-shared-tip"}, tags = {tmb_bset_sc_shared = true}}
    cb.style.left_margin = 16
  elseif which == "remote" then
    local v = bview(d)
    local c1 = body.add{type = "checkbox", state = v.show_net, caption = {"tmb.set-show-net"},
      tooltip = {"tmb.bset-show-net-tip"}, tags = {tmb_bset = "show_net"}}
    local c2 = body.add{type = "checkbox", state = v.per_planet, caption = {"tmb.bset-per-planet"},
      tooltip = {"tmb.bset-per-planet-tip"}, tags = {tmb_bset = "per_planet"}}
    c1.style.left_margin, c2.style.left_margin = 16, 16
    if not U.is_remote(player) then
      local l = body.add{type = "label", caption = {"tmb.bset-remote-only"}}
      l.style.single_line = false
      l.style.maximal_width = w - 40
      l.style.font_color = {0.65, 0.65, 0.65}
      l.style.left_margin = 16
    elseif v.show_net then
      local names = net_shown[player.index] or {}
      local off = bar_off(player, d)
      local h = body.add{type = "label", caption = {"tmb.bset-items", #names}, style = "bold_label"}
      h.style.left_margin = 16
      if #names > 0 then
        local pane = body.add{type = "scroll-pane", horizontal_scroll_policy = "never", vertical_scroll_policy = "auto"}
        pane.style.maximal_height = 4 * SLOT
        pane.style.left_margin = 16
        local inner = pane.add{type = "frame", style = "inside_deep_frame"}
        local grid = inner.add{type = "table", column_count = BSET_COLS, style = "slot_table"}
        for _, name in ipairs(names) do
          local b = U.add_item_slot(grid, name, nil, {tmb_bset_item = name})
          if off[name] then
            b.children[2].visible = true
          else
            b.style = "tmb_net_slot_button"
            b.children[2].visible = false
          end
        end
      end
    end
  end
end

-- Keybinds in the cog: groups under plain headings, each row the action and its current binding
-- (the game fills in __CONTROL__ only inside locale text: one tmb.bind-* entry per key).
-- A row: {input name[, bind key]} or {label = locale key, bind = locale key} for fixed ones.
local function key_groups(body, w, groups)
  local n = 0
  for _, grp in ipairs(groups) do
    local h = body.add{type = "label", caption = {grp[1]}, style = "caption_label"}
    h.style.left_margin = 16
    h.style.top_margin = 4
    local t = body.add{type = "table", column_count = 2}
    t.style.horizontal_spacing = 12
    t.style.vertical_spacing = 2
    t.style.left_margin = 28
    for _, r in ipairs(grp[2]) do
      local label, tip, bind
      if r.label then
        label, bind = {r.label}, {r.bind}
      else
        label, tip = {"controls." .. r[1]}, {"?", {"controls-description." .. r[1]}, ""}
        bind = {r[2] or ("tmb.bind-" .. r[1])}
      end
      local l = t.add{type = "label", caption = label, tooltip = tip}
      l.style.maximal_width = math.floor((w - 40) * 0.55)
      t.add{type = "label", caption = {"", "[font=default-semibold][color=255,230,190]", bind, "[/color][/font]"}}
      n = n + 1
    end
    n = n + 1
  end
  local note = body.add{type = "label", caption = {"tmb.keybinds-note"}}
  note.style.left_margin = 16
  note.style.font_color = {0.65, 0.65, 0.65}
  note.style.single_line = false
  note.style.maximal_width = w - 40
  return n + 2
end
local layout_build   -- the Layout panel (Beta), defined after the cog window

---------------------------------------------------------------------------
-- GUI
---------------------------------------------------------------------------
local function destroy_gui(player)
  local screen = player.gui.screen
  if screen.tmb_bar then screen.tmb_bar.destroy() end
  if screen.tmb_toggle then screen.tmb_toggle.destroy() end
  if screen.tmb_barset then screen.tmb_barset.destroy() end
  if screen.tmb_equip_win then screen.tmb_equip_win.destroy() end
  if screen.tmb_cq_win then screen.tmb_cq_win.destroy() end
  if screen.tmb_layout_win then screen.tmb_layout_win.destroy() end
  if screen.tmb_strip_win then screen.tmb_strip_win.destroy() end
  if screen.tmb_fold_filler then screen.tmb_fold_filler.destroy() end
end

local function update_visibility(player)
  local d = pdata(player)
  local screen = player.gui.screen
  if screen.tmb_toggle then
    screen.tmb_toggle.visible = not d.hidden
    screen.tmb_toggle.sprite = d.open and "tmb-arrow-up" or "tmb-arrow-down"
    screen.tmb_toggle.tooltip = d.open and {"tmb.close"} or {"tmb.open"}
    local g = geometry(player)
    screen.tmb_toggle.location = {g.toggle_left, d.open and g.toggle_top or g.toggle_top_closed}
  end
  if screen.tmb_bar then
    screen.tmb_bar.visible = d.open and not d.hidden and not d.dbg_hide_panel   -- Debug tools can hide it
  end
  if screen.tmb_barset then screen.tmb_barset.visible = not d.hidden end   -- stays when the bar is collapsed
  if screen.tmb_strip_win then screen.tmb_strip_win.visible = d.open and not d.hidden and not d.dbg_hide_panel end
  if screen.tmb_fold_filler then screen.tmb_fold_filler.visible = d.open and not d.hidden and not d.dbg_hide_panel end
  if screen.tmb_mat_toggle then screen.tmb_mat_toggle.visible = not d.hidden end
  local mat, track = find_side(player, "tmb_mat"), find_side(player, "tmb_track")
  if mat then mat.visible = not d.hidden end
  if track then track.visible = not d.hidden end
  local set = find_side(player, "tmb_matset")
  if set then set.visible = not d.hidden end
  if screen.tmb_mattop_strip then screen.tmb_mattop_strip.visible = not d.hidden end
  if screen.tmb_mattop then screen.tmb_mattop.visible = not d.hidden and not d.mattop_folded end
  -- every other TMB window too (UI Tweaks, pins, Maintain, How many?) — the console / peek keys
  for _, el in pairs(screen.children) do
    local n = el.name or ""
    if n:find("^tmb_tw") or n:find("^tmb_pin") or n == "tmb_maint" or n == "tmb_howmany" or n == "tmb_whatsnew" then
      el.visible = not d.hidden
    end
  end
  if shared.bar_visibility then shared.bar_visibility(player) end
  if shared.alerts_refresh then shared.alerts_refresh(player) end
end

-- Re-entry guard (like the crafting queue's fill): anything that asks for a rebuild while the bar
-- is being built gets one more full build afterwards instead of a second, overlapping one.
local building = {}
local build_frame_inner
local function build_frame(player)
  local i = player.index
  if building[i] then building[i] = "again"; return end
  building[i] = true
  local ok, err = pcall(build_frame_inner, player)
  local again = building[i] == "again"
  building[i] = nil
  if not ok then error(err, 0) end
  if again then return build_frame(player) end
end
build_frame_inner = function(player)
  if U.beta_on(player) then U.seed_beta(player) end   -- Beta Panel Layout starts from the normal bar's values
  destroy_gui(player)
  local d = pdata(player)
  local g = geometry(player)
  d.width = get_width(player)   -- the quickbar width (Beta extra columns are added on top)
  d.list_sig = nil
  local screen = player.gui.screen

  local bar = screen.add{type = "frame", name = "tmb_bar", style = "tmb_bar_frame", direction = "horizontal"}
  bar.style.width = g.w
  bar.style.height = g.beta and (g.h - g.barh) or g.h     -- Beta: the tab bar sits on top
  bar.location = {g.left, g.panel_top}

  local row = bar.add{type = "flow", name = "tmb_row", direction = "horizontal"}
  row.style.horizontal_spacing = 8
  -- tabs on top: everything sits flush against the right (quality | strip over grid);
  -- the spare width goes on the far left
  if g.tabs_at == "top" then
    row.style.horizontal_spacing = 4                -- quality buttons closer to the slots
  end
  if g.top_gap > 0 then row.style.left_padding = g.top_gap end
  if g.size_h > 0 then row.style.top_padding = g.size_h end  -- Height fine-tune: room on top



  -- Quality buttons: no box, stacked top to bottom; extra columns grow to the left
  if g.q_cols > 0 then
    local d_q = cur_quality(d)
    local qflow = row.add{type = "flow", name = "tmb_quality", direction = "horizontal"}
    qflow.style.horizontal_spacing = 0
    local list = quality_list()
    for c = g.q_cols, 1, -1 do
      local col = qflow.add{type = "flow", direction = "vertical"}
      col.style.vertical_spacing = 0
      for i = (c - 1) * g.q_per_col + 1, math.min(c * g.q_per_col, #list) do
        local q = list[i]
        col.add{type = "sprite-button", style = "tmb_quality_button", sprite = "quality/" .. q.name,
          tooltip = q.localised_name, tags = {tmb_quality = q.name}, toggled = (q.name == d_q)}
      end
    end
  end

  -- Category tabs: a column left or right of the grid, or a strip above it.
  -- Scrollbar space is reserved so nothing gets covered.
  local holder = row
  if g.tabs_at == "top" and not g.beta then
    holder = row.add{type = "flow", name = "tmb_col", direction = "vertical"}
    holder.style.vertical_spacing = TAB_STRIP_GAP
  end

  -- Beta: the tools (Casper, Exorcist, Ritual, Auto-track, Reaper), then Layout, source, −, +, cog, ◂ ▸.
  -- In a row (strip / tabs on Top) the tools get a small gap before the panel buttons.
  local function add_tools(t, list)
    for _, tool in ipairs(list or tools_shown(player)) do
      local on = tool.toggle and (function() local ok, v = pcall(player.is_shortcut_toggled, tool.shortcut); return ok and v end)()
      t.add{type = "sprite-button", style = (g.beta and g.bt == 40) and "tmb_bar_tile" or "tmb_tab_button", sprite = tool.sprite or ("item/" .. tool.item),
        tooltip = {"tmb.tool-" .. tool.key}, tags = {tmb_tool = tool.key}, toggled = on and true or false}
    end
  end
  local function add_buttons(parent, cols)
    local tools = tools_shown(player)
    local t
    if cols >= BTNS and #tools > 0 then                 -- one row: tools | gap | buttons
      local row_flow = parent.add{type = "flow", name = "tmb_barbtns_row", direction = "horizontal"}
      row_flow.style.horizontal_spacing = 0
      -- tools tucked from their left end: the first row shows the last ones, the tucked ones
      -- wrap below and scroll into view
      local vis = math.max(1, math.min(#tools, g.tools_vis or #tools))
      local pane = row_flow.add{type = "scroll-pane", name = "tmb_tools_scroll", style = "tmb_scroll",
        horizontal_scroll_policy = "never", vertical_scroll_policy = g.tools_tucked and "dont-show-but-allow-scrolling" or "never"}
      pane.style.width = g.tools_w or (#tools * g.bt)
      pane.style.height = g.bt
      local tt = pane.add{type = "table", name = "tmb_bartools", column_count = vis, style = "slot_table"}
      local order = {}
      for i = #tools - vis + 1, #tools do order[#order + 1] = tools[i] end
      for i = 1, #tools - vis do order[#order + 1] = tools[i] end
      add_tools(tt, order)
      row_flow.add{type = "empty-widget"}.style.width = TOOLS_GAP
      t = row_flow.add{type = "table", name = "tmb_barbtns", column_count = BTNS, style = "slot_table"}
    else                                                 -- a column (tabs Left / Right): tools first
      t = parent.add{type = "table", name = "tmb_barbtns", column_count = cols, style = "slot_table"}
      add_tools(t)
    end
    local big = g.bt == 40
    t.add{type = "sprite-button", name = "tmb_bar_layout", style = big and "tmb_bar_tile" or "tmb_tab_button", sprite = "tmb-layout",
      tooltip = {"tmb.bar-layout"}, toggled = d.layout_open and true or false}
    t.add{type = "sprite-button", name = "tmb_bar_source", style = big and "tmb_bar_tile" or "tmb_tab_button", sprite = "item/logistic-robot",
      tooltip = {d.bar_net and "tmb.bar-source-net" or "tmb.bar-source-inv"}, toggled = d.bar_net and true or false}
    t.add{type = "sprite-button", style = big and "tmb_bar_tile" or "tmb_tab_button", sprite = "tmb-minus", tooltip = {"tmb.bar-minus"},
      tags = {tmb_bar_cols = -1}, enabled = g.extra_cols > 0}
    t.add{type = "sprite-button", style = big and "tmb_bar_tile" or "tmb_tab_button", sprite = "tmb-plus", tooltip = {"tmb.bar-plus"},
      tags = {tmb_bar_cols = 1}, enabled = g.extra_cols < g.max_extra}
    t.add{type = "sprite-button", name = "tmb_bar_settings", style = big and "tmb_bar_tile" or "tmb_tab_button", sprite = "tmb-cog",
      tooltip = {"tmb.bar-settings"}, toggled = d.bset_open and true or false}
    -- ◂ ▸: the game's shortcut bar length, one column per click (sets the strip and the expand arrow)
    -- ◂ ▸ edit the value of the current state: shortcut bar length (normal, and at 0) or
    -- expanded columns (▶ pressed); each state remembers its own
    local sc_len = player.mod_settings["tmb-beta-sc-slots"].value
    local exp_state = g.expanded and sc_len > 0 and not player.mod_settings["tmb-beta-sc-shared"].value
    local scv = exp_state and player.mod_settings["tmb-beta-exp-cols"].value or sc_len
    -- tooltip: what this click does now, then how ◂ ▸ works in each panel state (current one highlighted)
    local function sc_tip(dir)
      local exp = exp_state
      local hi, lo = "[color=255,230,192]", "[color=150,150,150]"
      return {"",
        {exp and "tmb.bar-sc-head-exp" or "tmb.bar-sc-head", scv},
        "\n", {dir < 0 and (exp and "tmb.bar-sc-less-exp" or "tmb.bar-sc-less-norm")
                         or (exp and "tmb.bar-sc-more-exp" or "tmb.bar-sc-more-norm")},
        "\n\n", exp and lo or hi, {"tmb.bar-sc-rule-norm"}, "[/color]",
        "\n", exp and hi or lo, {"tmb.bar-sc-rule-exp"}, "[/color]"}
    end
    t.add{type = "sprite-button", name = "tmb_sc_less", style = big and "tmb_bar_sc_tile" or "tmb_sc_button", sprite = "tmb-arrow-left",
      tooltip = sc_tip(-1), tags = {tmb_sc_step = -1}, enabled = scv > 0}
    t.add{type = "sprite-button", name = "tmb_sc_more", style = big and "tmb_bar_sc_tile" or "tmb_sc_button", sprite = "tmb-arrow-right",
      tooltip = sc_tip(1), tags = {tmb_sc_step = 1}, enabled = scv < 12}
  end

  local function add_tabs(tab_parent)
    tab_parent = tab_parent or holder
    local tab_panel = tab_parent.add{type = "frame", name = "tmb_tab_panel", style = "quick_bar_inner_panel"}
    local tab_scroll = tab_panel.add{type = "scroll-pane", name = "tmb_scroll", style = "tmb_scroll",
      horizontal_scroll_policy = "never",
      vertical_scroll_policy = g.beta and (g.tabs_tucked and "dont-show-but-allow-scrolling" or "never")
        or "auto-and-reserve-space"}
    if g.tabs_at == "top" then
      local tw = g.beta and g.bar_tab_w or (g.inner_w + SCROLLBAR)
      tab_panel.style.width = tw
      local th = g.beta and g.bt or TAB
      tab_panel.style.height = th
      tab_scroll.style.width = tw
      tab_scroll.style.height = th
      -- (one more column for the divider after the categories, unless they're tucked)
      local cols = g.tab_strip_cols + ((g.beta and not g.tabs_tucked) and 1 or 0)
      tab_scroll.add{type = "table", name = "tmb_tabs", column_count = cols, style = "slot_table"}
    else
      tab_panel.style.width = g.tab_w
      tab_panel.style.height = g.gs * g.rows + g.fold_h
      tab_scroll.style.width = g.tab_w
      tab_scroll.style.height = g.gs * g.rows + g.fold_h
      tab_scroll.add{type = "table", name = "tmb_tabs", column_count = TAB_COLS, style = "slot_table"}
    end
  end

  local function add_grid()
    -- Item grid, with its scrollbar in its own space on the right
    local grid_panel = holder.add{type = "frame", name = "tmb_grid_panel", style = "quick_bar_inner_panel"}
    grid_panel.style.width = g.inner_w + SCROLLBAR
    grid_panel.style.height = g.gs * g.rows + g.fold_h
    local grid_scroll = grid_panel.add{type = "scroll-pane", name = "tmb_scroll", style = "tmb_scroll",
      horizontal_scroll_policy = "never", vertical_scroll_policy = "auto-and-reserve-space"}
    grid_scroll.style.width = g.inner_w + SCROLLBAR
    grid_scroll.style.height = g.gs * g.rows + g.fold_h
    -- one extra spacer column between each group of 5, like the vanilla quickbar
    grid_scroll.add{type = "table", name = "tmb_grid", column_count = g.width + g.groups - 1, style = "slot_table"}
  end

  -- Beta tab bar: tabs on the left, the bar's buttons on the right, its own frame on top of the panel
  if g.beta then
    local sf = screen.add{type = "frame", name = "tmb_strip_win", style = "tmb_bar_frame", direction = "horizontal"}
    sf.style.width = g.bar_w
    sf.style.height = g.barh
    sf.style.top_padding = 4
    sf.style.bottom_padding = 4
    sf.style.left_padding = 4
    sf.style.right_padding = 6
    -- frames take no spacing / alignment: an inner flow carries them
    local inner = sf.add{type = "flow", name = "tmb_inner", direction = "horizontal"}
    inner.style.vertical_align = "center"
    inner.style.horizontal_spacing = 4
    inner.style.horizontally_stretchable = true
    add_tabs(inner)
    local push = inner.add{type = "empty-widget"}
    push.style.horizontally_stretchable = true
    add_buttons(inner, BTNS)
    sf.location = {g.bar_x, g.bar_y}
    -- Folding: fill the gap the taller panel leaves above the shortcut bar
    if g.fill_x then
      local ff = screen.add{type = "frame", name = "tmb_fold_filler", style = "tmb_bar_frame", ignored_by_interaction = true}
      ff.style.width = g.fill_w
      ff.style.height = g.fold_h
      ff.style.padding = 0
      ff.location = {g.fill_x, g.panel_top}
    end
  end
  if g.beta then
    add_grid()
  elseif g.tabs_at == "right" then
    add_grid(); add_tabs()
  else
    add_tabs(); add_grid()
  end
  if g.beta then
    -- expand arrow: covers the game's shortcut bar with more slots, and back
    local arrow = row.add{type = "sprite-button", name = "tmb_bar_expand", style = "tmb_expand_button",
      sprite = g.expanded and "tmb-arrow-left" or "tmb-arrow-right", tooltip = {g.expanded and "tmb.bar-retract" or "tmb.bar-expand"}}
    if (U.ui(player, "tmb-beta-sc-slots") or 12) == 0 then         -- no shortcut bar: always expanded
      arrow.enabled = false
      arrow.tooltip = {"tmb.bar-expand-auto"}
    end
    arrow.style.height = g.gs * g.rows + g.fold_h + ((g.tabs_at == "top" and not g.beta) and (TAB + TAB_STRIP_GAP) or 0)
  end

  local toggle = screen.add{type = "sprite-button", name = "tmb_toggle", style = "tmb_toggle_button",
    sprite = "tmb-arrow-down"}
  toggle.location = {g.toggle_left, g.toggle_top}


  update_visibility(player)
  if shared.after_bar_build then shared.after_bar_build(player) end
  if d.bset_open then B_bset_build(player) end      -- the cog window survives rebuilds (and a collapsed bar)
  if d.layout_open then layout_build(player) end
end


---------------------------------------------------------------------------
-- Buildables settings (cog on the tab strip): Remote View toggles, and the open tab's
-- network buildables to switch on/off (blue = on). Sits above the bar.
---------------------------------------------------------------------------
-- the cog buttons on the bar light up while Buildables settings is open
local function sync_cog_buttons(player, on)
  local function walk(el)
    for _, c in pairs(el.children) do
      if c.name == "tmb_bar_settings" then c.toggled = on end
      walk(c)
    end
  end
  for _, n in ipairs({"tmb_strip_win", "tmb_bar"}) do
    local el = player.gui.screen[n]
    if el and el.valid then walk(el) end
  end
end

shared.bset_build = function(player) return B_bset_build(player) end
B_bset_build = function(player)
  local screen = player.gui.screen
  if screen.tmb_barset then screen.tmb_barset.destroy() end
  local d = pdata(player)
  sync_cog_buttons(player, d.bset_open == true)
  if not d.bset_open then return end            -- stays open when the bar is collapsed
  local v = bview(d)
  local frame = screen.add{type = "frame", name = "tmb_barset", direction = "vertical", style = "tmb_side_frame"}
  local w = BSET_COLS * SLOT + 16 + 24
  frame.style.width = w
  local bar = frame.add{type = "flow", direction = "horizontal"}
  bar.style.horizontal_spacing = 8
  bar.style.vertical_align = "center"
  bar.add{type = "label", caption = {"tmb.bar-settings"}, style = "frame_title", ignored_by_interaction = true}
  local drag = bar.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.height = 24
  drag.style.horizontally_stretchable = true
  drag.drag_target = frame
  bar.add{type = "sprite-button", name = "tmb_barset_close", style = "frame_action_button", sprite = "utility/close",
    tooltip = {"tmb.track-close"}, mouse_button_filter = {"left"}}

  local box = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  box.style.horizontally_stretchable = true
  local pane = box.add{type = "scroll-pane", style = "tmb_scroll", horizontal_scroll_policy = "never",
    vertical_scroll_policy = "auto"}
  local body = pane.add{type = "flow", direction = "vertical"}
  body.style.vertical_spacing = 8
  body.style.right_padding = 8
  -- What's New: its own window (lit until opened once on this version)
  do
    local WN = shared.whatsnew                     -- (set by scripts/whatsnew.lua)
    if WN then
      local open = d.wn and d.wn.open
      local fresh = WN.unseen(player)
      local b = body.add{type = "button", caption = {"tmb-new.button", fresh and "✦ " or "", WN.current()},
        tooltip = {"tmb-new.button-tip"}, tags = {tmb_wn_open = true}, toggled = (open or fresh) and true or false,
        mouse_button_filter = {"left"}}
      b.style.horizontally_stretchable = true
    end
  end
  -- Legacy layout: the old quickbar-style panel, one click (same as Mod settings → Legacy layout)
  local on = U.beta_on(player)
  local beta = body.add{type = "button", caption = {"tmb.legacy-layout", on and {"tmb.beta-off"} or {"tmb.beta-on"}},
    tooltip = {"mod-setting-description.tmb-legacy"}, tags = {tmb_beta = true}, toggled = not on}
  beta.style.horizontally_stretchable = true
  local rows = 0
  -- collapsible section header (open by default; closed ones are remembered)
  d.bset_shut = d.bset_shut or {}
  local function fold(key, caption, tooltip, indent)
    local shut = d.bset_shut[key] == true
    local b = body.add{type = "button", style = "tmb_strip_button", tooltip = tooltip,
      caption = {"", "[img=" .. (shut and "tmb-arrow-right" or "tmb-arrow-down") .. "] ", caption},
      tags = {tmb_bset_fold = key}, mouse_button_filter = {"left"}}
    b.style.top_margin = 4
    if indent then b.style.left_margin = indent end
    return not shut
  end
  -- Tools: show / hide each tool on the Category & Tool bar (more tools will join this list)
  if on and #tools_available() > 0 then
    rows = rows + 1
    if fold("tools", {"tmb.bset-tools-fold"}, {"tmb.bset-tools-tip"}) then
      extra_rows(player, body, "tools", w)
      rows = rows + math.ceil(#tools_available() / 2)
    end
  end
  -- Keybinds (shown; changed in Settings → Controls)
  rows = rows + 1
  if fold("keys", {"tmb.keybinds"}) then
    rows = rows + key_groups(body, w, {
      {"tmb.kg-panel", {{"tmb-toggle"}, {"tmb-peek"}, {"tmb-console", "tmb.bind-console"}, {"tmb-pipette", "tmb.bind-pipette"},
        {label = "tmb.key-esc", bind = "tmb.bind-esc"}}},
      {"tmb.kg-crafting", {{"tmb-how-many"}, {label = "tmb.key-maintain", bind = "tmb.bind-maintain"}}},
      {"tmb.kg-materials", {{"tmb-toggle-materials"}}},
      {"tmb.kg-pin", {{"tmb-pin"}}},
      {"tmb.kg-mouse", {{label = "tmb.key-click", bind = "tmb.bind-click"}, {label = "tmb.key-rclick", bind = "tmb.bind-rclick"},
        {label = "tmb.key-shift-click", bind = "tmb.bind-shift-click"}, {label = "tmb.key-shift-rclick", bind = "tmb.bind-shift-rclick"},
        {label = "tmb.key-alt-click", bind = "tmb.bind-alt-click"}, {label = "tmb.key-alt-wheel", bind = "tmb.bind-alt-wheel"}}},
    })
  end
  -- Tool keybinds: Casper, Ritual, Reaper (their own fold)
  local have = function(n) return prototypes.custom_input and prototypes.custom_input[n] ~= nil end
  if have("tmb-casper-give-tool") or have("tmb-reaper-give") or have("tmb-unclog-give") then
    rows = rows + 1
    if fold("keys-tools", {"tmb.keybinds-tools"}, {"tmb.keybinds-tools-tip"}) then
      local groups = {}
      local function g(head, names)
        local list = {}
        for _, n in ipairs(names) do if have(n) then list[#list + 1] = {n} end end
        if #list > 0 then groups[#groups + 1] = {head, list} end
      end
      g("tmb.kg-casper", {"tmb-casper-give-tool", "tmb-casper-give-exorcist", "tmb-casper-auto-track", "tmb-casper-cancel-job"})
      g("tmb.kg-ritual", {"tmb-casper-give-ritual"})
      g("tmb.kg-reaper", {"tmb-reaper-give", "tmb-reaper-clear"})
      g("tmb.kg-unclog", {"tmb-unclog-give"})
      rows = rows + key_groups(body, w, groups)
    end
  end
  -- UI Tweaks: every window opens from here (click again to close it)
  rows = rows + 1
  do
    local open = d.tw and d.tw.open and d.tw.open.main == true
    local b = body.add{type = "button", caption = {"tmb.tw-open"}, tooltip = {"tmb.bset-tw-tip"},
      tags = {tmb_tw_open = "main"}, toggled = open, mouse_button_filter = {"left"}}
    b.style.horizontally_stretchable = true
    b.style.top_margin = 6
    rows = rows + 1
  end
  -- Debug tools (collapsed by default), set apart by a divider
  local div = body.add{type = "line", direction = "horizontal"}
  div.style.top_margin = 6
  local dt = body.add{type = "button", style = "tmb_strip_button",
    caption = {"", "[img=" .. (d.debug_open and "tmb-arrow-down" or "tmb-arrow-right") .. "] ", {"tmb.dbg-title"}},
    tags = {tmb_dbg_toggle = true}, mouse_button_filter = {"left"}}
  dt.style.top_margin = 4
  rows = rows + 1
  if d.debug_open then
    -- subgroup: TMB panel (collapsible)
    body.add{type = "button", style = "tmb_strip_button",
      caption = {"", "    [img=" .. (d.debug_panel_open and "tmb-arrow-down" or "tmb-arrow-right") .. "] ", {"tmb.dbg-panel"}},
      tags = {tmb_dbg_panel_toggle = true}, mouse_button_filter = {"left"}}
    rows = rows + 1
    if d.debug_panel_open then
      local cb = body.add{type = "checkbox", state = d.dbg_hide_panel == true, caption = {"tmb.dbg-hide-panel"},
        tooltip = {"tmb.dbg-hide-panel-tip"}, tags = {tmb_dbg_hide_panel = true}}
      cb.style.left_margin = 24
      local cb2 = body.add{type = "checkbox", state = d.dbg_hide_qb == true, caption = {"tmb.dbg-hide-qb"},
        tooltip = {"tmb.dbg-hide-qb-tip"}, tags = {tmb_dbg_hide_qb = true}}
      cb2.style.left_margin = 24
      rows = rows + 2
    end
    -- subgroup: Crafting queue (collapsible)
    local sg = body.add{type = "button", style = "tmb_strip_button",
      caption = {"", "    [img=" .. (d.debug_cq_open and "tmb-arrow-down" or "tmb-arrow-right") .. "] ", {"tmb.dbg-cq"}},
      tooltip = {"tmb.dbg-cq-tip"}, tags = {tmb_dbg_cq_toggle = true}, mouse_button_filter = {"left"}}
    rows = rows + 1
    if d.debug_cq_open then
      if not U.beta_on(player) then
        local n = body.add{type = "label", caption = {"tmb.dbg-cq-beta"}}
        n.style.font_color = {0.65, 0.65, 0.65}
        n.style.left_margin = 24
      else
        local function step_row(caption, tip, key, value_caption, can_dec, can_inc)
          local r = body.add{type = "flow", direction = "horizontal"}
          r.style.vertical_align = "center"
          r.style.horizontal_spacing = 6
          r.style.left_margin = 24
          local l = r.add{type = "label", caption = caption, tooltip = tip}
          l.style.width = 150
          r.add{type = "button", caption = "−", style = "tool_button", tags = {tmb_dbg_step = key, tmb_dbg_dir = -1},
            enabled = can_dec}.style.width = 28
          local v = r.add{type = "label", caption = value_caption}
          v.style.width = 60
          v.style.horizontal_align = "center"
          r.add{type = "button", caption = "+", style = "tool_button", tags = {tmb_dbg_step = key, tmb_dbg_dir = 1},
            enabled = can_inc}.style.width = 28
          return r
        end
        local n = d.cq_preview or 0
        local r1 = step_row({"tmb.dbg-cq-count"}, {"tmb.dbg-cq-count-tip"}, "count",
          n > 0 and tostring(n) or {"tmb.dbg-off"}, n > 0, n < 200)
        local c = r1.add{type = "button", caption = {"tmb.dbg-cq-clear"}, tags = {tmb_dbg_cq = 0}, enabled = n > 0}
        c.style.minimal_width = 0
        -- (columns, rows and slot size: the crafting queue's own cog → UI Tweaks — Crafting queue)
        rows = rows + 1
      end
    end
  end
  -- above the bar (left edges lined up), or where it was dragged; always fully on screen
  local g = geometry(player)
  local scale = player.display_scale
  local chrome = 28 + 8 + 24 + 16
  if d.bset_loc then
    d.bset_set_loc = U.fit_window(player, frame, pane, d.bset_loc, chrome)
  else
    local h = (chrome + 4 * 28 + 24 + rows * SLOT) * scale
    local loc = {x = g.left, y = math.max(0, g.top - h - math.floor(8 * scale))}
    d.bset_set_loc = U.fit_window(player, frame, pane, loc, chrome, g.top - math.floor(8 * scale))
  end
  if shared.esc_track then shared.esc_track(player, frame) end     -- Esc closes it
end

---------------------------------------------------------------------------
-- Layout panel (Beta, the grid button at the bar's right end): slot layout and sort order
---------------------------------------------------------------------------
local LAYOUTS = {"rows", "compact", "columns", "dense", "folding"}
layout_build = function(player)
  local screen = player.gui.screen
  if screen.tmb_layout_win then screen.tmb_layout_win.destroy() end
  local d = pdata(player)
  if not (d.layout_open and U.beta_on(player) and d.open) then return end
  local frame = screen.add{type = "frame", name = "tmb_layout_win", direction = "vertical", style = "tmb_side_frame"}
  local bar = frame.add{type = "flow", direction = "horizontal"}
  bar.style.horizontal_spacing = 8
  bar.style.vertical_align = "center"
  bar.add{type = "label", caption = {"tmb.layout-title"}, style = "frame_title", ignored_by_interaction = true}
  local drag = bar.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.height = 24
  drag.style.horizontally_stretchable = true
  drag.drag_target = frame
  bar.add{type = "sprite-button", name = "tmb_layout_close", style = "frame_action_button", sprite = "utility/close",
    tooltip = {"tmb.track-close"}, mouse_button_filter = {"left"}}
  local box = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  local pane = box.add{type = "scroll-pane", style = "tmb_scroll", horizontal_scroll_policy = "never",
    vertical_scroll_policy = "auto"}
  local body = pane.add{type = "flow", direction = "vertical"}
  body.style.vertical_spacing = 8
  body.add{type = "label", caption = {"mod-setting-name.tmb-slot-layout"}, tooltip = {"mod-setting-description.tmb-slot-layout"},
    style = "caption_label"}
  local cur = U.ui(player, "tmb-slot-layout")
  local t = body.add{type = "table", column_count = #LAYOUTS, style = "slot_table"}
  t.style.horizontal_spacing = 6
  for _, v in ipairs(LAYOUTS) do
    local cell = t.add{type = "flow", direction = "vertical"}
    cell.style.horizontal_align = "center"
    local b = cell.add{type = "sprite-button", style = (v == cur) and "yellow_slot_button" or "slot_button",
      sprite = "tmb-layout-" .. v, tags = {tmb_layout_set = v}, tooltip = {"string-mod-setting.tmb-slot-layout-" .. v}}
    b.style.width = 80
    b.style.height = 64
    local l = cell.add{type = "label", caption = {"string-mod-setting.tmb-slot-layout-" .. v}}
    l.style.font = (v == cur) and "default-bold" or "default"
  end
  -- above the bar's right end; always fully on screen
  local g = geometry(player)
  local scale = player.display_scale
  local loc = d.layout_loc
  local chrome = 28 + 8 + 24 + 16
  if loc then
    d.layout_set_loc = U.fit_window(player, frame, pane, loc, chrome)
  else
    local wpx = 370 * scale
    local hpx = (chrome + 130) * scale
    local right = g.left + g.w * scale
    loc = {x = math.floor(right - wpx), y = math.max(0, math.floor(g.top - hpx - 8 * scale))}
    d.layout_set_loc = U.fit_window(player, frame, pane, loc, chrome, g.top - math.floor(8 * scale))
  end
  if shared.esc_track then shared.esc_track(player, frame) end     -- Esc closes it
end

local function bset_toggle_item(player, name)
  local d = pdata(player)
  local off = bar_off(player, d)
  off[name] = (not off[name]) or nil
end

local function bset_setting(player, key, state)
  local d = pdata(player)
  if key == "show_net" then bview(d).show_net = state
  elseif key == "per_planet" then bar_set_per_planet(player, d, state) end
end

-- The tab table, the slot table and the slot scroll-pane, wherever the tabs are.
local function panels(bar)
  local row = bar and bar.valid and bar.tmb_row
  if not row then return end
  local holder = row.tmb_col or row
  local strip = bar.parent and bar.parent.tmb_strip_win      -- Beta: the tabs live in the tab bar
  local tab_panel = holder.tmb_tab_panel or (strip and strip.valid and strip.tmb_inner and strip.tmb_inner.tmb_tab_panel)
  if not (tab_panel and holder.tmb_grid_panel) then return end
  local grid_scroll = holder.tmb_grid_panel.tmb_scroll
  return tab_panel.tmb_scroll.tmb_tabs, grid_scroll.tmb_grid, grid_scroll
end

local function reposition(player)
  local screen = player.gui.screen
  if not (screen.tmb_bar and screen.tmb_toggle) then return build_frame(player) end
  local g = geometry(player)
  screen.tmb_bar.location = {g.left, g.panel_top}
  if g.beta and screen.tmb_strip_win then screen.tmb_strip_win.location = {g.bar_x, g.bar_y} end
  if screen.tmb_fold_filler then
    if g.fill_x then screen.tmb_fold_filler.location = {g.fill_x, g.panel_top} else return build_frame(player) end
  elseif g.fill_x and screen.tmb_strip_win then return build_frame(player) end
  screen.tmb_toggle.location = {g.toggle_left, pdata(player).open and g.toggle_top or g.toggle_top_closed}
end


-- Category layout: subgroups in "newspaper" columns, like the crafting menu but
-- using the whole bar. Columns are 5 or 10 wide (lined up with the blocks of 5);
-- a leftover block becomes a narrow last column. Each subgroup starts its own row
-- and wraps inside its column if it's long. Columns are filled top to bottom.
-- Returns {pos -> name} keyed by (row-1)*width + col, and the number of rows.
local function layout_columns(subgroups, width, min_rows)
  local longest = 1
  for _, sg in ipairs(subgroups) do longest = math.max(longest, #sg) end
  local col_w = math.min(BLOCK_COL, math.ceil(longest / GROUP) * GROUP, width)
  local widths = {}
  for _ = 1, math.floor(width / col_w) do widths[#widths + 1] = col_w end
  local spare = width - #widths * col_w
  if spare >= GROUP then widths[#widths + 1] = spare end

  local function try(height)
    local cells, col, used, x = {}, 1, 0, 0
    for _, sg in ipairs(subgroups) do
      local need = math.ceil(#sg / widths[col])
      if used > 0 and used + need > height then
        x = x + widths[col]
        col, used = col + 1, 0
        if col > #widths then return nil end
        need = math.ceil(#sg / widths[col])
      end
      if need > height then return nil end
      for i, name in ipairs(sg) do
        local r = used + math.floor((i - 1) / widths[col])
        local c = x + (i - 1) % widths[col]
        cells[r * width + c + 1] = name
      end
      used = used + need
    end
    return cells
  end

  local height = min_rows
  while true do
    local cells = try(height)
    if cells then return cells, height end
    height = height + 1
  end
end

-- Compact: subgroups follow one another left to right, one empty slot apart (no gap
-- at the start of a row).
local function layout_compact(subgroups, width, min_rows)
  local cells, pos = {}, 0
  for _, sg in ipairs(subgroups) do
    if pos % width ~= 0 then pos = pos + 1 end
    for _, name in ipairs(sg) do
      pos = pos + 1
      cells[pos] = name
    end
  end
  return cells, math.max(min_rows, math.ceil(pos / width))
end

-- Columns: each subgroup fills top to bottom (bar height), then the next column; one
-- empty column between subgroups. A subgroup that doesn't fit what's left of the width
-- starts a new band of rows below (the grid scrolls down, never sideways).
local function layout_bands(subgroups, width, rows)
  local cells, L = {}, 0     -- L = column index counted across bands (band * width + x)
  for _, sg in ipairs(subgroups) do
    local ncols = math.ceil(#sg / rows)
    local x = L % width
    if x > 0 and x + ncols > width then L = L - x + width end
    for i, name in ipairs(sg) do
      local col = L + math.floor((i - 1) / rows)
      local band, c = math.floor(col / width), col % width
      local r = band * rows + (i - 1) % rows
      cells[r * width + c + 1] = name
    end
    L = L + ncols
    if L % width ~= 0 then L = L + 1 end
  end
  local bands = math.max(1, math.ceil(L / width))
  return cells, bands * rows
end

-- "All" tab: packed, in crafting-menu order.
local function layout_packed(names, width, min_rows)
  local cells = {}
  for i, name in ipairs(names) do cells[i] = name end
  return cells, math.max(min_rows, math.ceil(#names / width))
end

-- ★ Custom: your own panel, slot by slot (click an empty slot: the game's picker, placeable things
-- only; middle-click empties a slot), with loadouts 1–4 (click: load, Shift + click: save). One for
-- Normal and Remote View alike. d.cslots = {[slot index] = item name}, d.custom_lo = {["1".."4"] = copy}.
-- Folding layout: blocks per subgroup with a fold handle; folds kept per tab (and apart in Remote View)
local FOLD_COLS = 6
local FOLD_HANDLE_W = 16
local FOLD_LABEL_H = 16
local fold_blocks = nil
local function fold_key(player, tab)
  return (U.is_remote(player) and "rv:" or "") .. tostring(tab)
end
local function fold_table(player, d, tab)
  d.folds = d.folds or {}
  local key = fold_key(player, tab)
  d.folds[key] = d.folds[key] or {}
  return d.folds[key]
end
-- "transport-belt" -> "Transport belt"
local function pretty_sg(name)
  local t = name:gsub("-", " ")
  return t:sub(1, 1):upper() .. t:sub(2)
end

-- What a building is, for the Folding layout: one fold per kind, whatever mod subgroup it sits in
local FOLD_KIND = {
  ["transport-belt"] = "belts", ["underground-belt"] = "belts", ["splitter"] = "belts",
  ["lane-splitter"] = "belts", ["linked-belt"] = "belts",
  ["loader"] = "loaders", ["loader-1x1"] = "loaders",
  ["container"] = "chests", ["logistic-container"] = "chests", ["linked-container"] = "chests",
  ["pipe"] = "pipes", ["pipe-to-ground"] = "pipes",
  ["straight-rail"] = "rails", ["half-diagonal-rail"] = "rails", ["curved-rail-a"] = "rails", ["curved-rail-b"] = "rails",
  ["elevated-straight-rail"] = "rails", ["elevated-half-diagonal-rail"] = "rails", ["elevated-curved-rail-a"] = "rails",
  ["elevated-curved-rail-b"] = "rails", ["rail-ramp"] = "rails", ["rail-support"] = "rails", ["legacy-straight-rail"] = "rails",
  ["legacy-curved-rail"] = "rails",
  ["rail-signal"] = "signals", ["rail-chain-signal"] = "signals", ["train-stop"] = "signals",
}
local BELT_RANK = {["transport-belt"] = 1, ["underground-belt"] = 2, ["splitter"] = 3, ["lane-splitter"] = 4, ["linked-belt"] = 5}
local LOGI_RANK = {["passive-provider"] = 1, ["active-provider"] = 2, ["storage"] = 3, ["buffer"] = 4, ["requester"] = 5}
local function place_entity(name)
  local p = prototypes.item[name]
  local e = p and p.place_result
  if type(e) == "table" or type(e) == "userdata" then return e end
  return nil
end
-- the fold an item goes in, and its label
local function fold_kind(name)
  if name:find("balancer") then return "balancers" end
  local e = place_entity(name)
  local t = e and e.type
  if t and FOLD_KIND[t] then return FOLD_KIND[t] end
  if t then return "t:" .. t end
  local p = prototypes.item[name]
  return "sg:" .. ((p and p.subgroup and p.subgroup.name) or "other")
end
local function fold_label(kind)
  local t = kind:match("^t:(.+)$") or kind:match("^sg:(.+)$")
  if t then
    t = t:gsub("-", " ")
    return t:sub(1, 1):upper() .. t:sub(2)
  end
  return {"tmb.fold-kind-" .. kind}
end
local function inv_size(e)
  local ok, n = pcall(function() return e.get_inventory_size(1) end)
  return ok and n or 0
end

local CUSTOM_TAB = "__custom__"
local LOADOUTS = 4
local function cslots(d)
  d.cslots = d.cslots or {}
  return d.cslots
end
local function copy_slots(t)
  local c = {}
  for k, v in pairs(t or {}) do c[tostring(k)] = v end
  return c
end

-- Fill tabs and grid from the current inventory. Skips work if nothing changed.
local function refresh(player, force)
  local screen = player.gui.screen
  local bar = screen.tmb_bar
  if not (bar and bar.valid) then return end
  local d = pdata(player)
  local g = geometry(player)

  local q = cur_quality(d)
  local counts, byq, net_items = collect(player, q)

  -- everything that can appear in a category tab: every buildable in the game
  -- (researched or not) + whatever you carry
  local known = {}
  for _, name in ipairs(all_buildable_names()) do known[name] = true end
  for name in pairs(counts) do known[name] = true end

  local present, names = {}, {}
  for name in pairs(known) do
    names[#names + 1] = name
    local grp = prototypes.item[name].group
    present[grp.name] = grp
  end
  table.sort(names, before)

  local groups = {}
  for _, grp in pairs(present) do groups[#groups + 1] = grp end
  table.sort(groups, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.name < b.name
  end)

  -- (All is gone: a save that had it open, or a group that's gone, opens the first category)
  local tab = bar_tab(player, d)
  if tab ~= CUSTOM_TAB and not present[tab] then tab = groups[1] and groups[1].name or CUSTOM_TAB end
  local custom = tab == CUSTOM_TAB
  local remote = U.is_remote(player)
  local blue_on = remote and bview(d).show_net
  local off = blue_on and bar_off(player, d) or {}
  local shown = {}
  local cs = cslots(d)
  if custom then
    local idx = {}
    for k, name in pairs(cs) do
      if prototypes.item[name] then idx[#idx + 1] = tonumber(k) else cs[k] = nil end
    end
    table.sort(idx)
    for _, i in ipairs(idx) do shown[#shown + 1] = cs[tostring(i)] end
  else
    for _, name in ipairs(names) do
      if prototypes.item[name].group.name == tab then shown[#shown + 1] = name end
    end
  end

  -- signature: rebuild when the layout or an item's have/have-none state changes;
  -- otherwise just update counts
  local layout, by_type = slot_layout(player), sort_mode(player) == "type"
  local parts = {tab, q, layout, by_type and "t" or "c", d.custom_lo_cur or 0}
  if layout == "folding" then
    for k in pairs(fold_table(player, d, tab)) do parts[#parts + 1] = "F" .. k end
  end
  if custom then
    for k, name in pairs(cs) do parts[#parts + 1] = k .. "=" .. name end
    for i = 1, LOADOUTS do parts[#parts + 1] = (d.custom_lo and d.custom_lo[tostring(i)]) and "L" or "l" end
  end
  for _, grp in ipairs(groups) do parts[#parts + 1] = grp.name end
  parts[#parts + 1] = "|"
  for _, name in ipairs(shown) do
    parts[#parts + 1] = name .. (counts[name] and "+" or "-") .. ((blue_on and counts[name] and not off[name]) and "b" or "")
  end
  parts[#parts + 1] = remote and "R" or "P"
  for n, t in pairs(d.maintain or {}) do parts[#parts + 1] = "M" .. n .. t end
  local sig = table.concat(parts, ",")
  -- what the cog window lists: the open tab's network buildables
  local nets = {}
  if remote then
    for _, name in ipairs(shown) do if counts[name] then nets[#nets + 1] = name end end
  end

  local tabs_tbl, grid, grid_scroll = panels(bar)
  if not tabs_tbl then return end
  -- Beta: the tab bar's squeeze depends on how many tabs there are
  local n_tabs = custom and (2 + LOADOUTS) or (1 + #groups)      -- flipped: ‹ ★ 1 2 3 4
  if U.beta_on(player) and d.tab_count ~= n_tabs then
    d.tab_count = n_tabs
    d.list_sig = nil
    build_frame(player)
    return refresh(player, true)
  end

  if force or sig ~= d.list_sig then
    d.list_sig = sig

    -- tabs: ★ Custom, then each group that has buildables; ★ open, the strip flips to ‹ ★ 1 2 3 4
    tabs_tbl.clear()
    local tile = (U.beta_on(player) and g.bt == 40) and "tmb_bar_tile" or "tmb_tab_button"
    if custom then
      tabs_tbl.add{type = "sprite-button", style = tile, sprite = "tmb-arrow-left",
        tooltip = {"tmb.custom-back"}, tags = {tmb_custom_back = true}, mouse_button_filter = {"left"}}
      tabs_tbl.add{type = "sprite-button", style = tile, sprite = "tmb-star",
        tooltip = {"tmb.custom-tab-open"}, tags = {tmb_custom_back = true}, toggled = true, mouse_button_filter = {"left"}}
      for i = 1, LOADOUTS do
        local saved = d.custom_lo and d.custom_lo[tostring(i)]
        local b = tabs_tbl.add{type = "button", style = tile, caption = tostring(i),
          toggled = d.custom_lo_cur == i, tags = {tmb_custom_lo = i}, mouse_button_filter = {"left"},
          tooltip = {saved and "tmb.custom-lo-tip" or "tmb.custom-lo-empty", i}}
        b.style.font = "default-bold"
        if not saved then b.style.font_color = {0.45, 0.45, 0.45} end
      end
    else
      tabs_tbl.add{type = "sprite-button", style = tile, sprite = "tmb-star",
        tooltip = {"tmb.custom-tab"}, tags = {tmb_tab = CUSTOM_TAB}, mouse_button_filter = {"left"}}
      for _, grp in ipairs(groups) do
        tabs_tbl.add{type = "sprite-button", style = tile, sprite = group_sprite(grp.name),
          tooltip = grp.localised_name, tags = {tmb_tab = grp.name}, toggled = (tab == grp.name)}
      end
    end
    -- the divider where the categories end (strip on top, nothing tucked)
    if tabs_tbl.column_count > n_tabs then
      local wrap = tabs_tbl.add{type = "flow", direction = "horizontal"}
      wrap.style.width = 8
      wrap.style.height = g.bt or TAB
      wrap.style.horizontal_align = "center"
      local ln = wrap.add{type = "line", direction = "vertical"}
      ln.style.height = (g.bt or TAB) - 4
      ln.style.top_margin = 2
    end
    -- the cog (Buildables settings) after the tabs (Beta: at the bar's right end instead)
    if not U.beta_on(player) then
      tabs_tbl.add{type = "sprite-button", name = "tmb_bar_settings", style = "tmb_tab_button", sprite = "tmb-cog",
        tooltip = {"tmb.bar-settings"}, toggled = d.bset_open and true or false}
    end

    -- grid
    local cells, total_rows
    local folding = (layout == "folding") and not custom
    fold_blocks = nil
    if custom then
      -- your own slots, where you put them
      cells, total_rows = {}, g.rows
      for k, name in pairs(cs) do
        local i = tonumber(k)
        cells[i] = name
        total_rows = math.max(total_rows, math.ceil(i / g.width))
      end
      total_rows = total_rows + ((#shown > 0 and #shown >= total_rows * g.width) and 1 or 0)
    elseif layout == "dense" then
      if by_type then shown = group_by(shown, building_type) end
      cells, total_rows = layout_packed(shown, g.width, g.rows)
    else
      -- split into subgroups (shown is already in crafting-menu order)
      local subgroups, last = {}, nil
      for _, name in ipairs(shown) do
        local sg = prototypes.item[name].subgroup.name
        if sg ~= last then subgroups[#subgroups + 1] = {}; last = sg end
        local list = subgroups[#subgroups]
        list[#list + 1] = name
      end
      if by_type then
        for i, sg in ipairs(subgroups) do subgroups[i] = group_by(sg, building_type) end
      end
      if layout == "folding" then
        -- one fold per kind of building (in the order their first item comes); each fold's items
        -- are laid out as a grid of logical rows, cut into blocks of the panel's height
        local rows = g.rows
        local kinds, by_kind = {}, {}
        for _, name in ipairs(shown) do
          local k = fold_kind(name)
          if not by_kind[k] then by_kind[k] = {}; kinds[#kinds + 1] = k end
          local l = by_kind[k]
          l[#l + 1] = name
        end
        fold_blocks = {}
        local function add_blocks(k, columns)       -- columns: a list of columns (lists of names, top first)
          for i = 1, #columns, FOLD_COLS do
            local blk = {key = k, label = fold_label(k), cols = math.min(FOLD_COLS, #columns - i + 1), cells = {}, names = {}}
            for c = 1, blk.cols do
              local col = columns[i + c - 1]
              for r = 1, rows do
                local name = col[r]
                if name then
                  blk.cells[(r - 1) * blk.cols + c] = name
                  blk.names[#blk.names + 1] = name
                end
              end
            end
            fold_blocks[#fold_blocks + 1] = blk
          end
        end
        local function add_rows(k, lines)           -- lines: logical rows (up to 6 names each)
          for i = 1, #lines, rows do
            local cols = 0
            for j = i, math.min(#lines, i + rows - 1) do cols = math.max(cols, #lines[j]) end
            local blk = {key = k, label = fold_label(k), cols = math.max(1, cols), cells = {}, names = {}}
            for j = i, math.min(#lines, i + rows - 1) do
              for c, name in ipairs(lines[j]) do
                blk.cells[(j - i) * blk.cols + c] = name
                blk.names[#blk.names + 1] = name
              end
            end
            fold_blocks[#fold_blocks + 1] = blk
          end
        end
        local function chunk(list, n)               -- a list cut into pieces of n
          local out = {}
          for i = 1, #list, n do
            local part = {}
            for j = i, math.min(#list, i + n - 1) do part[#part + 1] = list[j] end
            out[#out + 1] = part
          end
          return out
        end
        for _, k in ipairs(kinds) do
          local list = by_kind[k]
          if k == "belts" and rows >= 3 then
            -- one column per tier (belt speed): belt, underground, splitter…
            local tiers, by_speed = {}, {}
            for _, name in ipairs(list) do
              local e = place_entity(name)
              local sp = (e and e.belt_speed) or 0
              if not by_speed[sp] then by_speed[sp] = {}; tiers[#tiers + 1] = sp end
              local t = by_speed[sp]
              t[#t + 1] = name
            end
            table.sort(tiers)
            local columns = {}
            for _, sp in ipairs(tiers) do
              local t = by_speed[sp]
              table.sort(t, function(a, b)
                local ea, eb = place_entity(a), place_entity(b)
                local ra, rb = BELT_RANK[ea and ea.type] or 9, BELT_RANK[eb and eb.type] or 9
                if ra ~= rb then return ra < rb end
                return a < b
              end)
              -- each kind on its own row (belt, underground, splitter…) so they line up across tiers;
              -- a second of a kind (or one past the panel's rows) goes in the next free spot / column
              local col, extra = {}, {}
              for _, name in ipairs(t) do
                local e = place_entity(name)
                local r = BELT_RANK[e and e.type] or 9
                if r <= rows and not col[r] then col[r] = name else extra[#extra + 1] = name end
              end
              for _, name in ipairs(extra) do
                local placed = false
                for r = 1, rows do if not col[r] then col[r] = name; placed = true; break end end
                if not placed then columns[#columns + 1] = col; col = {name} end
              end
              columns[#columns + 1] = col
            end
            add_blocks(k, columns)
          elseif k == "chests" then
            -- row by row: plain chests (small to large), then one row per logistic chest size,
            -- the logistic types side by side in the same order
            local plain, sizes, by_size = {}, {}, {}
            for _, name in ipairs(list) do
              local e = place_entity(name)
              if e and e.type == "logistic-container" then
                local n = inv_size(e)
                if not by_size[n] then by_size[n] = {}; sizes[#sizes + 1] = n end
                local t = by_size[n]
                t[#t + 1] = name
              else
                plain[#plain + 1] = name
              end
            end
            table.sort(plain, function(a, b)
              local na, nb = inv_size(place_entity(a) or {}), inv_size(place_entity(b) or {})
              if na ~= nb then return na < nb end
              return a < b
            end)
            table.sort(sizes)
            local lines = chunk(plain, FOLD_COLS)
            for _, n in ipairs(sizes) do
              local t = by_size[n]
              table.sort(t, function(a, b)
                local ea, eb = place_entity(a), place_entity(b)
                local ra, rb = LOGI_RANK[ea and ea.logistic_mode] or 9, LOGI_RANK[eb and eb.logistic_mode] or 9
                if ra ~= rb then return ra < rb end
                return a < b
              end)
              for _, part in ipairs(chunk(t, FOLD_COLS)) do lines[#lines + 1] = part end
            end
            add_rows(k, lines)
          else
            -- top to bottom, column after column
            add_blocks(k, chunk(list, rows))
          end
        end
        cells, total_rows = {}, g.rows
      elseif layout == "compact" then
        cells, total_rows = layout_compact(subgroups, g.width, g.rows)
      elseif layout == "columns" then
        cells, total_rows = layout_bands(subgroups, g.width, g.rows)
      else
        cells, total_rows = layout_columns(subgroups, g.width, g.rows)
      end
    end
    total_rows = math.max(total_rows, g.rows)

    grid.clear()
    -- one slot (with a count, greyed when you have none, a picker or blank), into parent
    local function add_slot(parent, name, cidx)
      local slot_el
      if name and counts[name] then
        slot_el = parent.add{type = "sprite-button",
          style = (blue_on and not off[name]) and "tmb_net_slot_button" or "slot_button", sprite = "item/" .. name,
          number = counts[name], quality = badge(q),
          elem_tooltip = {type = "item-with-quality", name = name, quality = q},
          tags = {tmb_item = name}, mouse_button_filter = {"left", "right"}}
      elseif name then
        -- none on you: item icon with a dark layer over it
        local b = parent.add{type = "sprite-button", style = "slot_button",
          elem_tooltip = {type = "item-with-quality", name = name, quality = q},
          tags = {tmb_item = name, tmb_zero = true}, mouse_button_filter = {"left", "right"}}
        slot_el = b
        local isz = math.min(32, g.gs - 4)
        local icon = b.add{type = "sprite", sprite = "item/" .. name, resize_to_sprite = false,
          ignored_by_interaction = true}
        icon.style.size = isz
        icon.style.stretch_image_to_widget_size = true
        local dim = b.add{type = "sprite", sprite = "tmb-dim", resize_to_sprite = false,
          ignored_by_interaction = true}
        dim.style.size = isz
        dim.style.left_margin = -isz
        dim.style.stretch_image_to_widget_size = true
        if badge(q) then
          local qb = b.add{type = "sprite", sprite = "quality/" .. q, resize_to_sprite = false,
            ignored_by_interaction = true}
          qb.style.size = 14
          qb.style.left_margin = -isz
          qb.style.top_margin = isz - 14
          qb.style.stretch_image_to_widget_size = true
        end
      elseif custom then
        -- ★ Custom: an empty slot is a picker (only things you can place)
        slot_el = parent.add{type = "choose-elem-button", elem_type = "item", style = "slot_button",
          elem_filters = {{filter = "place-result"}, {filter = "place-as-tile"}},
          tags = {tmb_cslot_pick = cidx}, tooltip = {"tmb.custom-pick"}}
      else
        slot_el = parent.add{type = "sprite-button", style = "slot_button", mouse_button_filter = {"left"}}
      end
      if custom and name then                       -- middle-click empties it (Custom only)
        local t = slot_el.tags
        t.tmb_cslot = cidx
        slot_el.tags = t
        slot_el.mouse_button_filter = {"left", "right", "middle"}
      end
      if g.gs ~= SLOT then slot_el.style.size = g.gs end
      if name then U.set_qtip(slot_el, quality_tip(byq, name, q, net_items)) end
      if name and shared.maint_badge then shared.maint_badge(slot_el, player, name, counts[name] or 0, g.gs) end
      return slot_el
    end

    if folding then
      -- Folding: one block per subgroup (up to 6 columns, filled top to bottom), a label strip on
      -- top, a ‹ handle after it; blocks pack left to right and wrap to a new band
      local fold = fold_table(player, d, tab)
      local rows = g.rows
      local room = g.width * g.gs + (g.width > GROUP and math.floor((g.width - 1) / GROUP) * GROUP_GAP or 0)
      -- blocks into bands (as many as fit across, leaving room for the ▲ / ▼ column), stacked;
      -- each band is exactly the grid's height, so ▲ / ▼ (scroll_to_element) land on a whole band
      local step_w = 22
      local fit = room - step_w
      local bands, cur, used = {}, nil, fit + 1
      for _, blk in ipairs(fold_blocks) do
        local w = (fold[blk.key] == true and 0 or blk.cols) * g.gs + FOLD_HANDLE_W + 4
        if not cur or used + w > fit then cur = {}; bands[#bands + 1] = cur; used = 0 end
        used = used + w
        cur[#cur + 1] = blk
      end
      local band_h = g.gs * g.rows + g.fold_h
      local holder = grid.add{type = "flow", name = "tmb_fold_bands", direction = "vertical"}
      holder.style.vertical_spacing = 0
      for bi, blocks in ipairs(bands) do
      local band = holder.add{type = "flow", name = "tmb_fold_band_" .. bi, direction = "horizontal"}
      band.style.horizontal_spacing = 0
      band.style.height = band_h
      band.style.width = room
      for _, blk in ipairs(blocks) do
        local folded = fold[blk.key] == true
        local cols = folded and 0 or blk.cols
        local col = band.add{type = "flow", direction = "vertical"}
        col.style.vertical_spacing = 0
        -- label strip: the first item's icon, then the name (cut to fit; just the icon when narrow)
        local strip = col.add{type = "flow", direction = "horizontal"}
        strip.style.height = FOLD_LABEL_H
        strip.style.vertical_align = "center"
        strip.style.horizontal_spacing = 2
        local tip = {"tmb.fold-tip", blk.label, #blk.names}
        local ic = strip.add{type = "sprite", sprite = "item/" .. blk.names[1], resize_to_sprite = false, tooltip = tip}
        ic.style.size = FOLD_LABEL_H - 2
        ic.style.stretch_image_to_widget_size = true
        if not folded and cols * g.gs - FOLD_LABEL_H > 24 then
          local l = strip.add{type = "label", caption = blk.label, tooltip = tip, style = "tmb_fold_label"}
          l.style.maximal_width = cols * g.gs - FOLD_LABEL_H - 2
        end
        local body = col.add{type = "flow", direction = "horizontal"}
        body.style.horizontal_spacing = 0
        if not folded then
          local t = body.add{type = "table", column_count = cols, style = "slot_table"}
          -- the block's cells, row by row
          for r = 1, rows do
            for c = 1, cols do
              local name = blk.cells[(r - 1) * cols + c]
              if name then add_slot(t, name) else
                local gap = t.add{type = "empty-widget"}
                gap.style.size = g.gs
              end
            end
          end
        end
        local h = body.add{type = "sprite-button", style = "tmb_fold_handle",
          sprite = folded and "tmb-arrow-right" or "tmb-arrow-left", tooltip = tip,
          tags = {tmb_fold = blk.key, tmb_fold_tab = tab}, mouse_button_filter = {"left"}}
        h.style.height = rows * g.gs
        h.style.left_margin = 2
        h.style.right_margin = 2
      end
      -- ▲ / ▼: jump exactly one band (the wheel scrolls as usual)
      if #bands > 1 then
        local push = band.add{type = "empty-widget"}
        push.style.horizontally_stretchable = true
        local sc = band.add{type = "flow", direction = "vertical"}
        sc.style.width = step_w
        sc.style.horizontal_align = "center"
        sc.style.vertical_spacing = 0
        local up = sc.add{type = "sprite-button", style = "tmb_fold_step", sprite = "tmb-arrow-up",
          tooltip = {"tmb.fold-up"}, tags = {tmb_fold_jump = bi - 1}, enabled = bi > 1, mouse_button_filter = {"left"}}
        local n = sc.add{type = "label", caption = bi .. "/" .. #bands, style = "tmb_fold_label"}
        n.style.top_margin = 2
        local gap = sc.add{type = "empty-widget"}
        gap.style.vertically_stretchable = true
        local dn = sc.add{type = "sprite-button", style = "tmb_fold_step", sprite = "tmb-arrow-down",
          tooltip = {"tmb.fold-down"}, tags = {tmb_fold_jump = bi + 1}, enabled = bi < #bands, mouse_button_filter = {"left"}}
      end
      end
    else
      for r = 1, total_rows do
        for c = 1, g.width do
          if c > 1 and (c - 1) % GROUP == 0 and c <= (g.exp_base or g.width) then
            local gap = grid.add{type = "empty-widget"}
            gap.style.width = GROUP_GAP
            gap.style.height = g.gs
          end
          add_slot(grid, cells[(r - 1) * g.width + c], (r - 1) * g.width + c)
        end
      end
    end
    -- the cog lists these network items: rebuild it only when that list changed (rebuilding the
    -- window while it's being dragged drops it out of the player's hand)
    local function sig(t) return t and table.concat(t, ",") or "" end
    local changed = sig(net_shown[player.index]) ~= sig(nets)
    net_shown[player.index] = nets
    if changed and U.is_remote(player) and shared.tw_refresh then shared.tw_refresh(player) end
  else
    -- same layout: only the numbers can have changed (Folding nests its slots in blocks)
    local function update(box)
      for _, el in pairs(box.children) do
        local name = el.tags and el.tags.tmb_item
        if name then
          if not el.tags.tmb_zero and el.number ~= counts[name] then el.number = counts[name] end
          U.set_qtip(el, quality_tip(byq, name, q, net_items))
          if shared.maint_badge then shared.maint_badge(el, player, name, counts[name] or 0, g.gs) end
        elseif el.type == "flow" or el.type == "table" then
          update(el)
        end
      end
    end
    update(grid)
  end
end

---------------------------------------------------------------------------
-- Hidden by the game? (cutscenes, quickbar / controller GUI turned off)
---------------------------------------------------------------------------
local function game_hides_quickbar(player)
  if player.controller_type == defines.controllers.cutscene then return true end
  local gvs = player.game_view_settings
  -- the quickbar hidden by TMB itself (bar open) doesn't count
  local qb_by_tmb = storage.players and storage.players[player.index] and storage.players[player.index].qb_hidden
  return (not gvs.show_quickbar and not qb_by_tmb) or not gvs.show_controller_gui
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------
local function toggle(player)
  local d = pdata(player)
  d.open = not d.open
  if d.open then
    if get_width(player) ~= d.width or not player.gui.screen.tmb_bar then build_frame(player) end
    refresh(player, true)
  end
  update_visibility(player)
  if d.bset_open and not player.gui.screen.tmb_barset then B_bset_build(player) end
end

shared.bar_force_refresh = function(player) refresh(player, true) end
-- a UI Tweaks window opened or closed: the cog's buttons show which are open
shared.bset_rebuild = function(player) if pdata(player).bset_open then B_bset_build(player) end end

return {
  get_rows = get_rows,
  get_width = get_width,
  geometry = geometry,
  collect = collect,
  destroy_gui = destroy_gui,
  update_visibility = update_visibility,
  build_frame = build_frame,
  reposition = reposition,
  layout_columns = layout_columns,
  layout_packed = layout_packed,
  layout_compact = layout_compact,
  layout_bands = layout_bands,
  panels = panels,
  refresh = refresh,
  game_hides_quickbar = game_hides_quickbar,
  toggle = toggle,
  bset_build = function(player) return B_bset_build(player) end,
  fold_table = fold_table,
  -- Folding: ▲ / ▼ jump to band i
  fold_jump = function(player, i)
    local _, _, scroll = panels(player.gui.screen.tmb_bar)
    local holder = scroll and scroll.tmb_grid and scroll.tmb_grid.children[1]
    local band = holder and holder.valid and holder["tmb_fold_band_" .. i]
    if band then scroll.scroll_to_element(band, "in-view") end
  end,
  CUSTOM_TAB = CUSTOM_TAB,
  cslots = cslots,
  copy_slots = copy_slots,
  CUSTOM_LOADOUTS = LOADOUTS,
  extra_rows = extra_rows,
  tools_available = function() return tools_available() end,
  TOOLS = TOOLS,
  bset_toggle_item = bset_toggle_item,
  layout_build = layout_build,
  bset_setting = bset_setting,
  set_bar_tab = set_bar_tab,
  bar_tab = bar_tab,
  bview = bview,
}
