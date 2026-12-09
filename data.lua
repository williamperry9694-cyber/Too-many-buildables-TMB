local styles = data.raw["gui-style"]["default"]

data:extend({
  -- Toggle key: Shift + E by default. "game-only": the game itself does nothing else on Shift + E
  -- (so it can't also open an inventory); other mods still see the key.
  {
    type = "custom-input",
    name = "tmb-toggle",
    key_sequence = "SHIFT + E",
    consuming = "game-only",
    action = "lua",
    order = "a"
  },
  -- Ghost Project slot marks: part of a part (top-left) / can't be hand-crafted (top-right)
  {type = "sprite", name = "tmb-gp-deeper", filename = "__too-many-buildables__/graphics/gp-deeper.png",
   size = 32, scale = 0.5, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-gp-machine", filename = "__too-many-buildables__/graphics/gp-machine.png",
   size = 32, scale = 0.5, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-arrow-down", filename = "__too-many-buildables__/graphics/arrow-down.png",
   size = 32, scale = 0.5, flags = {"gui-icon"}},
  -- "How many?" popup: Ctrl + click on an item or recipe (also in the vanilla menus).
  -- Alt + click is left to the game (Factoriopedia).
  {
    type = "custom-input",
    name = "tmb-how-many",
    key_sequence = "CONTROL + mouse-button-1",
    consuming = "none",
    include_selected_prototype = true,
    action = "lua",
    order = "c"
  },
  -- Pipette (Q by default) over a TMB slot puts that item in your hand, or its ghost.
  -- Linked to the game's own Pipette control, so it follows the player's key binding.
  {
    type = "custom-input",
    name = "tmb-pipette",
    key_sequence = "",
    linked_game_control = "pipette",
    consuming = "none",
    include_selected_prototype = true,
    action = "lua"
  },
  -- Hide every TMB panel while the console is open: linked to the game's own console key (~ by
  -- default, follows the player's binding); the console still opens
  {
    type = "custom-input",
    name = "tmb-console",
    key_sequence = "",
    linked_game_control = "toggle-console",
    consuming = "none",
    action = "lua"
  },
  -- Peek: hide / show every TMB panel (to read the console, see the game's own panels); unbound
  {
    type = "custom-input",
    name = "tmb-peek",
    key_sequence = "",
    consuming = "none",
    action = "lua",
    order = "d"
  },
  -- Pin info: Ctrl + Shift + left click on a building pins its info in a window that stays
  {
    type = "custom-input",
    name = "tmb-pin",
    key_sequence = "CONTROL + SHIFT + mouse-button-1",
    consuming = "none",
    action = "lua",
    order = "e"
  },
  -- The game's Increase / Decrease quality (Alt + wheel by default, follows the player's binding):
  -- over the TMB panel it steps the panel's quality; elsewhere the panel follows the hand
  {type = "custom-input", name = "tmb-quality-up", key_sequence = "", linked_game_control = "cycle-quality-up",
   consuming = "none", action = "lua", hidden = true},
  {type = "custom-input", name = "tmb-quality-down", key_sequence = "", linked_game_control = "cycle-quality-down",
   consuming = "none", action = "lua", hidden = true},
  -- Any click (hidden, never blocks it): closes the alert list when it lands outside it
  {type = "custom-input", name = "tmb-click-left", key_sequence = "mouse-button-1", consuming = "none",
   action = "lua", hidden = true},
  {type = "custom-input", name = "tmb-click-right", key_sequence = "mouse-button-2", consuming = "none",
   action = "lua", hidden = true},
  -- Materials panel: optional toggle key, unbound by default
  {
    type = "custom-input",
    name = "tmb-toggle-materials",
    key_sequence = "",
    consuming = "none",
    action = "lua",
    order = "b"
  },
  {type = "sprite", name = "tmb-arrow-right", filename = "__too-many-buildables__/graphics/arrow-right.png",
   size = 32, scale = 0.5, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-arrow-left", filename = "__too-many-buildables__/graphics/arrow-left.png",
   size = 32, scale = 0.5, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-list", filename = "__too-many-buildables__/graphics/list.png",
   size = 32, scale = 0.5, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-layout", filename = "__too-many-buildables__/graphics/layout.png",
   size = 32, scale = 0.5, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-minus", filename = "__too-many-buildables__/graphics/minus.png",
   size = 32, scale = 0.5, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-plus", filename = "__too-many-buildables__/graphics/plus.png",
   size = 32, scale = 0.5, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-layout-rows", filename = "__too-many-buildables__/graphics/layout-rows.png",
   width = 64, height = 48, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-layout-compact", filename = "__too-many-buildables__/graphics/layout-compact.png",
   width = 64, height = 48, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-layout-columns", filename = "__too-many-buildables__/graphics/layout-columns.png",
   width = 64, height = 48, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-layout-folding", filename = "__too-many-buildables__/graphics/layout-folding.png",
   width = 64, height = 48, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-layout-dense", filename = "__too-many-buildables__/graphics/layout-dense.png",
   width = 64, height = 48, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-cog", filename = "__too-many-buildables__/graphics/cog.png",
   size = 32, scale = 0.5, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-star", filename = "__too-many-buildables__/graphics/star.png",
   size = 64, scale = 0.5, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-lock", filename = "__too-many-buildables__/graphics/lock.png",
   size = 32, scale = 0.5, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-unlock", filename = "__too-many-buildables__/graphics/unlock.png",
   size = 32, scale = 0.5, flags = {"gui-icon"}},
  -- dark layer drawn over items you have none of
  {type = "sprite", name = "tmb-dim", filename = "__too-many-buildables__/graphics/dim.png",
   size = 32, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-auto-track", filename = "__too-many-buildables__/graphics/casper/auto-track-x24.png",
   size = 24, flags = {"gui-icon"}},
  {type = "sprite", name = "tmb-arrow-up", filename = "__too-many-buildables__/graphics/arrow-up.png",
   size = 32, scale = 0.5, flags = {"gui-icon"}}
})

-- The ▾/▴ tab on top of the quickbar.
styles.tmb_toggle_button = {
  type = "button_style",
  parent = "frame_button",
  width = 48,
  height = 20,
  padding = 0
}

-- Outer frame: the vanilla quickbar frame, sized from Lua.
styles.tmb_bar_frame = {
  type = "frame_style",
  parent = "quick_bar_slot_window_frame",
  minimal_width = 0,
  top_padding = 5,
  bottom_padding = 11,
  left_padding = 4,
  right_padding = 4
}

-- Scroll areas: no scrollbar drawn, mouse wheel still scrolls.
styles.tmb_scroll = {
  type = "scroll_pane_style",
  parent = "naked_scroll_pane",
  padding = 0,
  extra_padding_when_activated = 0
}

-- Category tabs: 28x28 with thin 3px borders so the group icon has room.
local function tab_tex(name)
  return {base = {filename = "__too-many-buildables__/graphics/" .. name .. ".png",
                  position = {0, 0}, corner_size = 3}}
end
styles.tmb_tab_button = {
  type = "button_style",
  parent = "button",
  size = 28,
  padding = 0,
  default_graphical_set = tab_tex("tab"),
  hovered_graphical_set = tab_tex("tab-hover"),
  clicked_graphical_set = tab_tex("tab-selected"),
  selected_graphical_set = tab_tex("tab-selected"),
  selected_hovered_graphical_set = tab_tex("tab-selected"),
  selected_clicked_graphical_set = tab_tex("tab-selected"),
  left_click_sound = {filename = "__core__/sound/gui-square-button.ogg", volume = 0.6}
}

-- Small toggle for the Materials panel, next to the quickbar tab.
styles.tmb_mat_toggle_button = {
  type = "button_style",
  parent = "frame_button",
  width = 28,
  height = 20,
  padding = 0
}

-- Section strip inside the Materials panel / Track menu: a flat, full-width button
-- so the whole strip is clickable (collapses the section).
styles.tmb_strip_button = {
  type = "button_style",
  parent = "button",
  horizontally_stretchable = "on",
  height = 22,
  padding = 0,
  left_padding = 4,
  horizontal_align = "left",
  font = "default-bold",
  default_font_color = {0.9, 0.9, 0.9},
  hovered_font_color = {1, 1, 1},
  clicked_font_color = {1, 1, 1},
  default_graphical_set = {},
  -- centre pixel of the vanilla button graphics only (no border, so no extra padding)
  hovered_graphical_set = {base = {center = {position = {42, 25}, size = {1, 1}}, opacity = 0.35}},
  clicked_graphical_set = {base = {center = {position = {59, 25}, size = {1, 1}}, opacity = 0.5}}
}

-- Remote View: items the viewed logistic network holds (and you don't track): the vanilla
-- blue slot, tinted down to a dark button with a clear blue
local NET_TINT = {r = 0.6, g = 0.34, b = 0.52, a = 1}
local NET_TINT_HOVER = {r = 0.75, g = 0.45, b = 0.66, a = 1}
styles.tmb_net_slot_button = {
  type = "button_style",
  parent = "slot_button",
  default_graphical_set = {base = {border = 4, position = {160, 504}, size = 80, tint = NET_TINT}},
  hovered_graphical_set = {base = {border = 4, position = {160, 504}, size = 80, tint = NET_TINT_HOVER}},
  clicked_graphical_set = {base = {border = 4, position = {80, 504}, size = 80, tint = NET_TINT}}
}

-- Track menu: in the network you're looking at — lit green (tracked) / faded green (not tracked)
local GREEN = {r = 0.35, g = 0.85, b = 0.35, a = 1}
local GREEN_HOVER = {r = 0.5, g = 1, b = 0.5, a = 1}
local GREEN_FADED = {r = 0.22, g = 0.42, b = 0.22, a = 0.75}
local GREEN_FADED_HOVER = {r = 0.32, g = 0.55, b = 0.32, a = 0.85}
styles.tmb_track_green = {
  type = "button_style",
  parent = "slot_button",
  default_graphical_set = {base = {border = 4, position = {160, 504}, size = 80, tint = GREEN}},
  hovered_graphical_set = {base = {border = 4, position = {160, 504}, size = 80, tint = GREEN_HOVER}},
  clicked_graphical_set = {base = {border = 4, position = {80, 504}, size = 80, tint = GREEN}}
}
styles.tmb_track_green_faded = {
  type = "button_style",
  parent = "slot_button",
  default_graphical_set = {base = {border = 4, position = {160, 504}, size = 80, tint = GREEN_FADED}},
  hovered_graphical_set = {base = {border = 4, position = {160, 504}, size = 80, tint = GREEN_FADED_HOVER}},
  clicked_graphical_set = {base = {border = 4, position = {80, 504}, size = 80, tint = GREEN_FADED}}
}

-- Beta: the expand arrow at the bar's right edge (narrow, full height)
styles.tmb_expand_button = {
  type = "button_style",
  parent = "tmb_tab_button",
  width = 16,
  minimal_height = 28,
  padding = 0
}

-- Beta: ◂ ▸ shortcut bar length: same cell as the tabs, smaller and greyer arrow
styles.tmb_sc_button = {
  type = "button_style",
  parent = "tmb_tab_button",
  padding = 7
}

-- Beta tab bar tiles: the size of a shortcut bar button, so each ◂ ▸ step is one tile
styles.tmb_bar_tile = {
  type = "button_style",
  parent = "tmb_tab_button",
  size = 40,
  padding = 4
}
styles.tmb_bar_sc_tile = {
  type = "button_style",
  parent = "tmb_bar_tile",
  padding = 11
}

styles.tmb_strip_frame = {
  type = "frame_style",
  parent = "subheader_frame",
  height = 24,
  padding = 0,
  left_padding = 2,
  right_padding = 4,
  horizontally_stretchable = "on"
}

-- Side windows (Materials panel, Track menu): vanilla frame with a fixed 4px gap
-- between title bar and body, so TMB can work out their height.
styles.tmb_side_frame = {
  type = "frame_style",
  parent = "frame",
  vertical_flow_style = {type = "vertical_flow_style", vertical_spacing = 4}
}

-- Small tab that shows the Materials panel (left edge / panel spot).
styles.tmb_side_tab = {
  type = "button_style",
  parent = "frame_button",
  size = 28,
  padding = 0
}

-- Upright version of the toolbelt tab, for the left-edge (centred) panel.
styles.tmb_toggle_button_v = {
  type = "button_style",
  parent = "frame_button",
  width = 20,
  height = 48,
  padding = 0
}

-- Quality buttons: same look as the category tabs, 20x20.
styles.tmb_quality_button = {
  type = "button_style",
  parent = "tmb_tab_button",
  size = 20,
  padding = 2
}

-- Casper: Ghost Tracking, built in. Left out when the standalone Casper mod is installed.
if not mods["casper-ghost-tracking"] then
  require("prototypes.casper")
end
require("prototypes.reaper")
require("prototypes.unclog")

-- Crafting queue animations (the crafting slot): 64 frames each, and their pictures for the cog
for _, kind in ipairs({"clock", "fill"}) do
  for i = 0, 63 do
    data:extend({{type = "sprite", name = "tmb-craft-" .. kind .. "-" .. i,
      filename = "__too-many-buildables__/graphics/craft-" .. kind .. ".png",
      size = 64, x = i * 64, flags = {"gui-icon"}}})
  end
end
for _, kind in ipairs({"clock", "fill", "bar"}) do
  data:extend({{type = "sprite", name = "tmb-craft-preview-" .. kind,
    filename = "__too-many-buildables__/graphics/craft-preview-" .. kind .. ".png", size = 64, flags = {"gui-icon"}}})
end

-- Crafting queue opacity (its cog → Slot / Button opacity): the vanilla slot and tool button
-- looks, faded to 0..99 % (100 % uses the vanilla styles). Only the backgrounds fade: icons,
-- counts and the crafting animation stay solid. Tints are premultiplied, so all four channels scale.
do
  local function faded(c, a)
    if not c then return {a, a, a, a} end
    local r, g, b, al = c.r or c[1] or 1, c.g or c[2] or 1, c.b or c[3] or 1, c.a or c[4] or 1
    if r > 1 or g > 1 or b > 1 or al > 1 then r, g, b, al = r / 255, g / 255, b / 255, al / 255 end
    return {r * a, g * a, b * a, al * a}
  end
  local function fade_layer(l, a)
    if type(l) ~= "table" then return end
    if l.position or l.filename or l.border or l.corner_size then l.tint = faded(l.tint, a) end
  end
  local function fade_set(set, a)
    if type(set) ~= "table" then return end
    if set.base or set.shadow or set.glow then
      for _, k in ipairs({"base", "shadow", "glow"}) do fade_layer(set[k], a) end
    else
      fade_layer(set, a)
    end
  end
  -- graphical sets of a style, its own or (when it has none) its parent's
  local function sets_of(name)
    local out, st = {}, styles[name]
    while st do
      for k, v in pairs(st) do
        if type(k) == "string" and k:find("_graphical_set$") and out[k] == nil then out[k] = v end
      end
      -- (no parent: a button style inherits the plain "button", as tool_button does)
      local up = st.parent or (st.type == "button_style" and st ~= styles.button and "button") or nil
      st = up and styles[up] or nil
    end
    return out
  end
  local slot_sets, tool_sets = sets_of("slot_button"), sets_of("tool_button")
  for n = 0, 99 do
    local a = n / 100
    local s = {type = "button_style", parent = "slot_button"}
    for k, v in pairs(slot_sets) do s[k] = table.deepcopy(v); fade_set(s[k], a) end
    styles["tmb_cq_slot_" .. n] = s
    local t = {type = "button_style", parent = "tool_button"}
    for k, v in pairs(tool_sets) do t[k] = table.deepcopy(v); fade_set(t[k], a) end
    styles["tmb_cq_tool_" .. n] = t
  end
end

-- Materials rail (left edge of the panel): the tab look, and a red one for Ghost Project / Missing
styles.tmb_rail_button = {type = "button_style", parent = "tmb_tab_button", size = 28, padding = 2}
styles.tmb_rail_button_red = {type = "button_style", parent = "tool_button_red", size = 28, padding = 2}
-- Materials, All view: the group icon that starts each group's row (click: fold the group)
styles.tmb_mat_group_cell = {type = "button_style", parent = "transparent_slot", padding = 4}

data:extend({
  -- the game's Open Factoriopedia (Alt + left click by default, follows the player's binding):
  -- on a TMB / Materials / crafting queue / equipment slot, that item's (or recipe's) page
  {type = "custom-input", name = "tmb-factoriopedia", key_sequence = "", linked_game_control = "open-factoriopedia",
   consuming = "none", action = "lua", hidden = true},
  -- mouse wheel over the Materials rail: step through its groups (never blocks the wheel)
  {type = "custom-input", name = "tmb-wheel-up", key_sequence = "mouse-wheel-up", consuming = "none",
   action = "lua", hidden = true},
  {type = "custom-input", name = "tmb-wheel-down", key_sequence = "mouse-wheel-down", consuming = "none",
   action = "lua", hidden = true},
})

-- The Materials top panel's fold strip (Custom, Ghost Project, Missing, Waste): thin, full width
styles.tmb_fold_strip = {type = "button_style", parent = "frame_button", height = 14, padding = 0}
styles.tmb_fold_strip_red = {type = "button_style", parent = "tool_button_red", height = 14, padding = 0}

-- Folding layout: the ‹ / › handle after each block (narrow, the block's full height) and its label
styles.tmb_fold_handle = {type = "button_style", parent = "tmb_tab_button", width = 16, minimal_height = 28, padding = 0}
styles.tmb_fold_label = {type = "label_style", parent = "label", font = "default-small-semibold", single_line = true}
styles.tmb_fold_step = {type = "button_style", parent = "tmb_tab_button", size = 20, padding = 0}
