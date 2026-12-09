-- What's New: a window (button at the top of Buildables settings) listing what each recent version
-- added, one short line per feature with a dense tooltip. Mods can't read changelog.txt at runtime,
-- so the text lives in locale/en/whatsnew.cfg ([tmb-new]); update it with each release.
-- The button stays lit until the window has been opened once on this version.
local U = require("scripts.util")
local shared = require("scripts.shared")
local events = require("scripts.events")
local pdata = U.pdata

local NAME = "tmb_whatsnew"
local W = 380
-- newest first: the current version and the two before it
local VERSIONS = {
  {v = "0.14.0", items = {"custom", "folding", "materials", "toppanel", "unclog", "pin", "alerts", "quality", "pedia", "tweaks",
    "cq", "console", "keys"}, fixes = 4},
  {v = "0.13.1", items = {"eq", "tw"}},
  {v = "0.13.0", items = {"new-default", "maintain", "missing", "gp", "cq", "rv", "keys", "howmany"}},
}
local function vkey(v) return (v:gsub("%.", "_")) end

local function current()
  return script.active_mods["too-many-buildables"] or VERSIONS[1].v
end
local function st(player)
  local d = pdata(player)
  d.wn = d.wn or {}
  return d.wn
end
-- not opened yet on this version: the cog's button is lit
local function unseen(player)
  return st(player).seen ~= current()
end

local function build(player)
  local screen = player.gui.screen
  local s = st(player)
  local old = screen[NAME]
  local loc = old and old.location
  if old then old.destroy() end
  if not s.open then return end
  local frame = screen.add{type = "frame", name = NAME, direction = "vertical", style = "tmb_side_frame"}
  frame.style.width = W
  local bar = frame.add{type = "flow", direction = "horizontal"}
  bar.style.horizontal_spacing = 8
  bar.style.vertical_align = "center"
  bar.add{type = "label", caption = {"tmb-new.title"}, style = "frame_title", ignored_by_interaction = true}
  local drag = bar.add{type = "empty-widget", style = "draggable_space_header"}
  drag.style.height = 24
  drag.style.horizontally_stretchable = true
  drag.drag_target = frame
  bar.add{type = "sprite-button", name = "tmb_wn_close", style = "frame_action_button", sprite = "utility/close",
    tooltip = {"tmb.track-close"}, mouse_button_filter = {"left"}}

  -- version tabs
  local tab = s.tab or VERSIONS[1].v
  local tabs = frame.add{type = "flow", direction = "horizontal"}
  tabs.style.horizontal_spacing = 4
  for i, ver in ipairs(VERSIONS) do
    local b = tabs.add{type = "button", caption = ver.v, toggled = ver.v == tab, tags = {tmb_wn_tab = ver.v},
      tooltip = i == 1 and {"tmb-new.tab-current"} or nil, mouse_button_filter = {"left"}}
    b.style.minimal_width = 72
  end

  local box = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  box.style.horizontally_stretchable = true
  local list = box.add{type = "flow", direction = "vertical"}
  list.style.vertical_spacing = 2
  local ver
  for _, x in ipairs(VERSIONS) do if x.v == tab then ver = x end end
  ver = ver or VERSIONS[1]
  local k = vkey(ver.v)
  local function line(caption, tip)
    local r = list.add{type = "flow", direction = "horizontal", tooltip = tip}
    r.style.vertical_align = "center"
    local l = r.add{type = "label", caption = {"", "• ", caption}, tooltip = tip}
    l.style.single_line = false
    l.style.maximal_width = W - 70
    local push = r.add{type = "empty-widget"}
    push.style.horizontally_stretchable = true
    r.add{type = "label", caption = "[img=utility/tip_icon]", tooltip = tip}
  end
  for _, item in ipairs(ver.items) do
    line({"tmb-new." .. k .. "-" .. item}, {"tmb-new." .. k .. "-" .. item .. "-tip"})
  end
  if ver.fixes then
    line({"tmb-new.fixes", ver.fixes}, {"tmb-new." .. k .. "-fixes-tip"})
  end
  local foot = frame.add{type = "label", caption = {"tmb-new.foot"}}
  foot.style.font_color = {0.6, 0.6, 0.6}
  foot.style.single_line = false
  foot.style.maximal_width = W - 24

  -- beside Buildables settings (where UI Tweaks opens), or where it was
  if loc then
    frame.location = loc
  else
    local cog = screen.tmb_barset
    local scale = player.display_scale
    if cog and cog.valid then
      local cl = cog.location
      local cx, cy = cl.x or cl[1] or 0, cl.y or cl[2] or 0
      local x = cx + (cog.style.minimal_width or 300) * scale + 8 * scale
      local res = player.display_resolution
      if x + W * scale > res.width then x = math.max(0, cx - W * scale - 8 * scale) end
      frame.location = {math.floor(x), cy}
    else
      frame.auto_center = true
    end
  end
  frame.visible = not pdata(player).hidden
  if shared.esc_track then shared.esc_track(player, frame) end       -- Esc closes it
end

local function toggle(player)
  local s = st(player)
  s.open = not s.open or nil
  if s.open then
    s.seen = current()
    s.tab = VERSIONS[1].v
  end
  build(player)
  if shared.bset_build then shared.bset_build(player) end     -- the button stops glowing
end
local function close(player)
  local s = st(player)
  if not s.open then return end
  s.open = nil
  build(player)
  if shared.bset_build then shared.bset_build(player) end
end
shared.esc_closers = shared.esc_closers or {}
shared.esc_closers[NAME] = close

events.on_event(defines.events.on_gui_click, function(e)
  local el = e.element
  if not (el and el.valid) then return end
  local player = game.get_player(e.player_index)
  if el.name == "tmb_wn_close" then return close(player) end
  local t = el.tags
  if not t then return end
  if t.tmb_wn_open then return toggle(player) end
  if t.tmb_wn_tab then
    st(player).tab = t.tmb_wn_tab
    return build(player)
  end
end)

local WN = {toggle = toggle, close = close, build = build, unseen = unseen, current = current, VERSIONS = VERSIONS}
shared.whatsnew = WN
return WN
