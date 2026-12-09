-- Unclog: drag over buildings, construction bots empty their trash slots (shown or hidden, like a
-- lab's spoiled packs) and their output slots into storage. Right-drag cancels those requests.
local ORANGE = {1, 0.6, 0.15}
local RED = {1, 0.25, 0.2}
-- crafting buildings and labs, plus burner buildings for their fuel / burnt-result slots
-- (rocket silos left out: their output is the rocket)
local TYPES = {"assembling-machine", "furnace", "lab", "boiler", "reactor", "mining-drill"}

data:extend({
  {
    type = "selection-tool",
    name = "tmb-unclog",
    icon = "__too-many-buildables__/graphics/unclog/unclog-tool.png",
    icon_size = 64,
    flags = {"only-in-cursor", "not-stackable", "spawnable"},
    auto_recycle = false,
    hidden = true,
    subgroup = "tool",
    order = "c[automated-construction]-z[tmb-casper]-e[unclog]",
    stack_size = 1,
    -- Drag: bots empty trash, unburnable fuel and burnt-result slots
    select = {
      border_color = ORANGE,
      cursor_box_type = "copy",
      mode = {"same-force", "any-entity"},
      entity_type_filters = TYPES,
      started_sound = {filename = "__core__/sound/deconstruct-select-start.ogg"},
      ended_sound = {filename = "__core__/sound/deconstruct-select-end.ogg"}
    },
    -- Shift + drag: the output slots too
    alt_select = {
      border_color = {1, 0.85, 0.2},
      cursor_box_type = "copy",
      mode = {"same-force", "any-entity"},
      entity_type_filters = TYPES,
      started_sound = {filename = "__core__/sound/deconstruct-select-start.ogg"},
      ended_sound = {filename = "__core__/sound/deconstruct-select-end.ogg"}
    },
    -- Right-drag: cancel the empty requests in the box
    reverse_select = {
      border_color = RED,
      cursor_box_type = "not-allowed",
      mode = {"same-force", "any-entity"},
      entity_type_filters = TYPES,
      started_sound = {filename = "__core__/sound/deconstruct-select-start.ogg"},
      ended_sound = {filename = "__core__/sound/deconstruct-select-end.ogg"}
    },
    alt_reverse_select = {
      border_color = RED,
      cursor_box_type = "not-allowed",
      mode = {"same-force", "any-entity"},
      entity_type_filters = TYPES,
      started_sound = {filename = "__core__/sound/deconstruct-select-start.ogg"},
      ended_sound = {filename = "__core__/sound/deconstruct-select-end.ogg"}
    }
  },

  -- Hotkey slot, unassigned by default (set it in Controls).
  {
    type = "custom-input",
    name = "tmb-unclog-give",
    key_sequence = "",
    consuming = "game-only",
    item_to_spawn = "tmb-unclog",
    action = "spawn-item",
    order = "e"
  },

  {
    type = "shortcut",
    name = "tmb-unclog-give",
    order = "b[blueprints]-z[tmb-casper]-e[unclog]",
    action = "spawn-item",
    item_to_spawn = "tmb-unclog",
    associated_control_input = "tmb-unclog-give",
    icon = "__too-many-buildables__/graphics/unclog/unclog-shortcut-x56.png",
    icon_size = 56,
    small_icon = "__too-many-buildables__/graphics/unclog/unclog-shortcut-x24.png",
    small_icon_size = 24
  },
})
