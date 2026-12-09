local defs = {
  {
    type = "bool-setting",
    name = "tmb-tuck-alerts",
    setting_type = "startup",
    default_value = true,
    order = "z"
  },
  {
    type = "int-setting",
    name = "tmb-rows",
    setting_type = "runtime-per-user",
    default_value = 2,
    allowed_values = {1, 2, 3, 4},
    order = "a"
  },
  {
    type = "string-setting",
    name = "tmb-width",
    setting_type = "runtime-per-user",
    default_value = "auto",
    allowed_values = {"auto", "10", "15", "20", "25", "30"},
    order = "b"
  },
  {
    type = "string-setting",
    name = "tmb-tab-position",
    setting_type = "runtime-per-user",
    default_value = "left",
    allowed_values = {"left", "top", "right"},
    order = "b1"
  },
  {
    type = "string-setting",
    name = "tmb-slot-layout",
    setting_type = "runtime-per-user",
    default_value = "rows",
    allowed_values = {"rows", "compact", "columns", "dense", "folding"},
    order = "b2"
  },
  {
    type = "string-setting",
    name = "tmb-sort",
    setting_type = "runtime-per-user",
    default_value = "crafting",
    allowed_values = {"crafting", "type"},
    order = "b3"
  },
  {
    type = "int-setting",
    name = "tmb-offset-x",
    setting_type = "runtime-per-user",
    default_value = 0,
    minimum_value = -400,
    maximum_value = 400,
    order = "c"
  },
  {
    type = "int-setting",
    name = "tmb-offset-y",
    setting_type = "runtime-per-user",
    default_value = 0,
    minimum_value = -400,
    maximum_value = 400,
    order = "d"
  },
  {
    type = "int-setting",
    name = "tmb-mat-width",
    setting_type = "runtime-per-user",
    default_value = 6,
    minimum_value = 4,
    maximum_value = 7,
    order = "e"
  },
  {
    type = "string-setting",
    name = "tmb-mat-position",
    setting_type = "runtime-per-user",
    default_value = "equipment",
    allowed_values = {"equipment", "center", "free"},
    order = "f"
  },
  {
    type = "int-setting",
    name = "tmb-mat-offset-x",
    setting_type = "runtime-per-user",
    default_value = 0,
    minimum_value = -400,
    maximum_value = 400,
    order = "g"
  },
  {
    type = "int-setting",
    name = "tmb-mat-offset-y",
    setting_type = "runtime-per-user",
    default_value = 0,
    minimum_value = -400,
    maximum_value = 400,
    order = "h"
  },
  -- 0.12.0: UI Tweaks (also in the cog windows; both stay in sync)
  {
    type = "bool-setting",
    name = "tmb-stretch",            -- (pre-0.13.0 Beta switch; unused now, kept so old saves load)
    setting_type = "runtime-per-user",
    default_value = false,
    hidden = true,
    order = "d1"
  },
  {
    type = "bool-setting",
    name = "tmb-legacy",             -- 0.13.0: the old quickbar-style panel (off: the new layout)
    setting_type = "runtime-per-user",
    default_value = false,
    order = "d0"
  },
  {
    type = "int-setting",
    name = "tmb-size-w",
    setting_type = "runtime-per-user",
    default_value = 0,
    minimum_value = -800,
    maximum_value = 800,
    order = "d2"
  },
  {
    type = "int-setting",
    name = "tmb-size-h",
    setting_type = "runtime-per-user",
    default_value = 0,
    minimum_value = 0,
    maximum_value = 200,
    order = "d3"
  },
  {
    type = "int-setting",
    name = "tmb-shortcut-gap",
    setting_type = "runtime-per-user",
    default_value = 10,
    minimum_value = -100,
    maximum_value = 200,
    order = "d4"
  },
  {
    type = "string-setting",
    name = "tmb-slot-size",
    setting_type = "runtime-per-user",
    default_value = "40",
    allowed_values = {"40", "36", "32"},
    order = "d5"
  },
  {
    type = "int-setting",
    name = "tmb-mat-size-w",
    setting_type = "runtime-per-user",
    default_value = 0,
    minimum_value = -200,
    maximum_value = 400,
    order = "h1"
  },
  {
    type = "int-setting",
    name = "tmb-mat-max-rows",
    setting_type = "runtime-per-user",
    default_value = 10,
    minimum_value = 3,
    maximum_value = 10,
    order = "h2"
  },
  {
    type = "string-setting",
    name = "tmb-mat-height-mode",
    setting_type = "runtime-per-user",
    default_value = "grow",
    allowed_values = {"grow", "tall"},
    order = "h3"
  },
  {
    type = "string-setting",
    name = "tmb-mat-slot-size",
    setting_type = "runtime-per-user",
    default_value = "40",
    allowed_values = {"40", "36", "32"},
    order = "h3"
  },
  -- loadouts (UI Tweaks values), kept with the player so they follow you to every save
  {
    type = "string-setting",
    name = "tmb-loadouts-bar",
    setting_type = "runtime-per-user",
    default_value = "",
    allow_blank = true,
    hidden = true,
    order = "z1"
  },
  {
    type = "string-setting",
    name = "tmb-loadouts-mat",
    setting_type = "runtime-per-user",
    default_value = "",
    allow_blank = true,
    hidden = true,
    order = "z2"
  }
}
-- The author's own layout (4K, 200% UI), taken from his Share → Export on 0.14.0: every UI default
-- below, Normal and Remote View. (Loadouts and Legacy's Stretch are left at their own defaults.)
local AUTHOR = {
  ["tmb-beta-alert-anchor"] = "right",
  ["tmb-beta-alert-gap"] = 4,
  ["tmb-beta-alert-offset-x"] = 0,
  ["tmb-beta-alert-offset-y"] = 14,
  ["tmb-beta-alert-size"] = "40",
  ["tmb-beta-bar-tile"] = "28",
  ["tmb-beta-cq-cols"] = 6,
  ["tmb-beta-cq-gap"] = 4,
  ["tmb-beta-cq-offset-x"] = 0,
  ["tmb-beta-cq-offset-y"] = 0,
  ["tmb-beta-cq-rows"] = 5,
  ["tmb-beta-cq-slot"] = "bar",
  ["tmb-beta-eq-anchor"] = "corner",
  ["tmb-beta-eq-charge-h"] = 4,
  ["tmb-beta-eq-gap"] = 0,
  ["tmb-beta-eq-mat-btn"] = "above",
  ["tmb-beta-eq-offset-x"] = 0,
  ["tmb-beta-eq-offset-y"] = 0,
  ["tmb-beta-eq-rows"] = "bar",
  ["tmb-beta-eq-slot"] = "bar",
  ["tmb-beta-exp-cols"] = 6,
  ["tmb-beta-extra-cols"] = 2,
  ["tmb-beta-offset-x"] = 1,
  ["tmb-beta-offset-y"] = 0,
  ["tmb-beta-rows"] = 4,
  ["tmb-beta-sc-shared"] = false,
  ["tmb-beta-sc-slots"] = 5,
  ["tmb-beta-shortcut-gap"] = 10,
  ["tmb-beta-size-h"] = 0,
  ["tmb-beta-size-w"] = 0,
  ["tmb-beta-slot-layout"] = "compact",
  ["tmb-beta-slot-size"] = "40",
  ["tmb-beta-sort"] = "crafting",
  ["tmb-beta-strip-offset-x"] = 0,
  ["tmb-beta-strip-offset-y"] = 0,
  ["tmb-beta-tab-position"] = "top",
  ["tmb-beta-width"] = "10",
  ["tmb-console-hide"] = 10,
  ["tmb-cq-anim"] = "fill",
  ["tmb-cq-btn-opacity"] = 100,
  ["tmb-cq-slot-opacity"] = 0,
  ["tmb-legacy"] = false,
  ["tmb-mat-height-mode"] = "tall",
  ["tmb-mat-max-rows"] = 4,
  ["tmb-mat-offset-x"] = 0,
  ["tmb-mat-offset-y"] = 0,
  ["tmb-mat-position"] = "equipment",
  ["tmb-mat-size-w"] = 0,
  ["tmb-mat-slot-size"] = "32",
  ["tmb-mat-width"] = 6,
  ["tmb-offset-x"] = 0,
  ["tmb-offset-y"] = 0,
  ["tmb-pin-gap"] = 0,
  ["tmb-pin-max-h"] = 700,
  ["tmb-pin-offset-x"] = 0,
  ["tmb-pin-offset-y"] = 0,
  ["tmb-pin-preview-h"] = 140,
  ["tmb-pin-remember"] = false,
  ["tmb-pin-width"] = 0,
  ["tmb-rows"] = 4,
  ["tmb-rv-beta-alert-anchor"] = "right",
  ["tmb-rv-beta-alert-gap"] = 4,
  ["tmb-rv-beta-alert-offset-x"] = 0,
  ["tmb-rv-beta-alert-offset-y"] = 14,
  ["tmb-rv-beta-alert-size"] = "40",
  ["tmb-rv-beta-bar-tile"] = "28",
  ["tmb-rv-beta-cq-cols"] = 6,
  ["tmb-rv-beta-cq-gap"] = 4,
  ["tmb-rv-beta-cq-offset-x"] = 0,
  ["tmb-rv-beta-cq-offset-y"] = 0,
  ["tmb-rv-beta-cq-rows"] = 5,
  ["tmb-rv-beta-cq-slot"] = "bar",
  ["tmb-rv-beta-eq-anchor"] = "corner",
  ["tmb-rv-beta-eq-charge-h"] = 4,
  ["tmb-rv-beta-eq-gap"] = 0,
  ["tmb-rv-beta-eq-mat-btn"] = "above",
  ["tmb-rv-beta-eq-offset-x"] = 0,
  ["tmb-rv-beta-eq-offset-y"] = -8,
  ["tmb-rv-beta-eq-rows"] = "bar",
  ["tmb-rv-beta-eq-slot"] = "bar",
  ["tmb-rv-beta-offset-x"] = 1,
  ["tmb-rv-beta-offset-y"] = 0,
  ["tmb-rv-beta-rows"] = 4,
  ["tmb-rv-beta-shortcut-gap"] = 10,
  ["tmb-rv-beta-size-h"] = 0,
  ["tmb-rv-beta-size-w"] = 0,
  ["tmb-rv-beta-slot-layout"] = "compact",
  ["tmb-rv-beta-slot-size"] = "40",
  ["tmb-rv-beta-sort"] = "crafting",
  ["tmb-rv-beta-strip-offset-x"] = 0,
  ["tmb-rv-beta-strip-offset-y"] = 0,
  ["tmb-rv-beta-tab-position"] = "top",
  ["tmb-rv-beta-width"] = "10",
  ["tmb-rv-cq-btn-opacity"] = 100,
  ["tmb-rv-cq-slot-opacity"] = 100,
  ["tmb-rv-mat-height-mode"] = "grow",
  ["tmb-rv-mat-max-rows"] = 6,
  ["tmb-rv-mat-offset-x"] = 0,
  ["tmb-rv-mat-offset-y"] = 0,
  ["tmb-rv-mat-position"] = "equipment",
  ["tmb-rv-mat-size-w"] = 0,
  ["tmb-rv-mat-slot-size"] = "32",
  ["tmb-rv-mat-width"] = 6,
  ["tmb-rv-offset-x"] = 0,
  ["tmb-rv-offset-y"] = 0,
  ["tmb-rv-pin-gap"] = 0,
  ["tmb-rv-pin-max-h"] = 700,
  ["tmb-rv-pin-offset-x"] = -16,
  ["tmb-rv-pin-offset-y"] = 184,
  ["tmb-rv-pin-preview-h"] = 140,
  ["tmb-rv-pin-remember"] = false,
  ["tmb-rv-pin-width"] = -4,
  ["tmb-rv-rows"] = 4,
  ["tmb-rv-shortcut-gap"] = 10,
  ["tmb-rv-size-h"] = 0,
  ["tmb-rv-size-w"] = 0,
  ["tmb-rv-slot-layout"] = "compact",
  ["tmb-rv-slot-size"] = "40",
  ["tmb-rv-sort"] = "crafting",
  ["tmb-rv-tab-position"] = "top",
  ["tmb-rv-width"] = "auto",
  ["tmb-shortcut-gap"] = 10,
  ["tmb-size-h"] = 0,
  ["tmb-size-w"] = 0,
  ["tmb-slot-layout"] = "compact",
  ["tmb-slot-size"] = "40",
  ["tmb-sort"] = "crafting",
  ["tmb-tab-position"] = "top",
  ["tmb-width"] = "auto",
}
local function author_defaults(list)
  for _, d in ipairs(list) do
    local v = AUTHOR[d.name]
    if v ~= nil then
      local ok = true
      if d.allowed_values then
        ok = false
        for _, a in ipairs(d.allowed_values) do if a == v then ok = true end end
      end
      if d.minimum_value and type(v) == "number" and v < d.minimum_value then ok = false end
      if d.maximum_value and type(v) == "number" and v > d.maximum_value then ok = false end
      if ok then d.default_value = v end
    end
  end
end

author_defaults(defs)
data:extend(defs)

-- Beta Panel Layout (0.12.0): its own copy of the bar's layout settings, set from UI Tweaks while the
-- Beta Panel Layout is on. Hidden from the Mod settings menu.
local BETA = {["tmb-rows"] = true, ["tmb-width"] = true, ["tmb-tab-position"] = true, ["tmb-slot-layout"] = true,
  ["tmb-sort"] = true, ["tmb-offset-x"] = true, ["tmb-offset-y"] = true, ["tmb-size-w"] = true,
  ["tmb-size-h"] = true, ["tmb-shortcut-gap"] = true, ["tmb-slot-size"] = true}
local copies = {}
for _, d in ipairs(defs) do
  if BETA[d.name] then
    local c = {}
    for k, v in pairs(d) do c[k] = v end      -- allowed_values tables can be shared
    c.name = "tmb-beta-" .. d.name:sub(5)
    c.hidden = true
    c.order = "y-" .. (d.order or "")
    if d.name == "tmb-width" then
      -- Beta: the bar no longer follows the game's quickbar width, so no "Auto"; 10 to start
      c.allowed_values = {"10", "15", "20", "25", "30"}
      c.default_value = "10"
    end
    -- the current layout's own defaults (tuned in game)
    if d.name == "tmb-rows" then c.default_value = 4 end
    if d.name == "tmb-offset-x" then c.default_value = 1 end
    copies[#copies + 1] = c
  end
end
-- Beta only: Bar length (extra slot columns on the left, into the crafting queue's gap)
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-extra-cols", setting_type = "runtime-per-user",
  default_value = 0, minimum_value = 0, maximum_value = 200, hidden = true, order = "y-e"}
-- Beta only: crafting queue layout (Debug tools → Crafting queue); 0 / "bar" = automatic
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-cq-cols", setting_type = "runtime-per-user",
  default_value = 6, minimum_value = 0, maximum_value = 60, hidden = true, order = "y-f"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-cq-rows", setting_type = "runtime-per-user",
  default_value = 5, minimum_value = 0, maximum_value = 20, hidden = true, order = "y-g"}
copies[#copies + 1] = {type = "string-setting", name = "tmb-beta-cq-slot", setting_type = "runtime-per-user",
  default_value = "bar", allowed_values = {"bar", "40", "36", "32"}, hidden = true, order = "y-h"}
-- Beta only: the game's shortcut bar length in columns (◂ ▸ on the bar), for the strip and the expand arrow
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-sc-slots", setting_type = "runtime-per-user",
  default_value = 12, minimum_value = 0, maximum_value = 12, hidden = true, order = "y-i"}
-- Beta only: slot columns added over the shortcut bar while expanded (◂ ▸ remembers each state)
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-exp-cols", setting_type = "runtime-per-user",
  default_value = 5, minimum_value = 0, maximum_value = 12, hidden = true, order = "y-i2"}
-- Beta only: one ◂ ▸ value for both states (expanded adds as many columns as the shortcut bar length)
copies[#copies + 1] = {type = "bool-setting", name = "tmb-beta-sc-shared", setting_type = "runtime-per-user",
  default_value = false, hidden = true, order = "y-i3"}
-- Beta only: the top strip over the shortcut bar (its own piece): offsets
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-strip-offset-x", setting_type = "runtime-per-user",
  default_value = 0, minimum_value = -400, maximum_value = 400, hidden = true, order = "y-j"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-strip-offset-y", setting_type = "runtime-per-user",
  default_value = 0, minimum_value = -400, maximum_value = 400, hidden = true, order = "y-k"}
-- Beta only: tab bar tile size (28, or 40 = a shortcut bar button, when expanded or always)
copies[#copies + 1] = {type = "string-setting", name = "tmb-beta-bar-tile", setting_type = "runtime-per-user",
  default_value = "28", allowed_values = {"28", "40-expanded", "40-always"}, hidden = true, order = "y-l"}
-- Beta only: crafting queue offsets (UI Tweaks : Beta → Crafting queue — move)
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-cq-offset-x", setting_type = "runtime-per-user",
  default_value = 0, minimum_value = -400, maximum_value = 400, hidden = true, order = "y-m"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-cq-offset-y", setting_type = "runtime-per-user",
  default_value = 0, minimum_value = -400, maximum_value = 400, hidden = true, order = "y-n"}
-- Beta only: crafting queue gap to the equipment frame and the screen bottom (UI Tweaks — Crafting queue)
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-cq-gap", setting_type = "runtime-per-user",
  default_value = 4, minimum_value = 0, maximum_value = 100, hidden = true, order = "y-o"}
-- Equipment panel (UI Tweaks — Equipment panel)
copies[#copies + 1] = {type = "string-setting", name = "tmb-beta-eq-rows", setting_type = "runtime-per-user",
  default_value = "bar", allowed_values = {"bar", "1", "2"}, hidden = true, order = "y-p1"}
copies[#copies + 1] = {type = "string-setting", name = "tmb-beta-eq-anchor", setting_type = "runtime-per-user",
  default_value = "corner", allowed_values = {"corner", "bar"}, hidden = true, order = "y-p2"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-eq-gap", setting_type = "runtime-per-user",
  default_value = 0, minimum_value = 0, maximum_value = 400, hidden = true, order = "y-p3"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-eq-offset-x", setting_type = "runtime-per-user",
  default_value = 0, minimum_value = -400, maximum_value = 400, hidden = true, order = "y-p4"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-eq-offset-y", setting_type = "runtime-per-user",
  default_value = 0, minimum_value = -400, maximum_value = 400, hidden = true, order = "y-p5"}
copies[#copies + 1] = {type = "string-setting", name = "tmb-beta-eq-slot", setting_type = "runtime-per-user",
  default_value = "bar", allowed_values = {"bar", "40", "36", "32", "28"}, hidden = true, order = "y-p6"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-eq-charge-h", setting_type = "runtime-per-user",
  default_value = 4, minimum_value = 0, maximum_value = 12, hidden = true, order = "y-p7"}
copies[#copies + 1] = {type = "string-setting", name = "tmb-beta-eq-mat-btn", setting_type = "runtime-per-user",
  default_value = "above", allowed_values = {"above", "left", "hidden"}, hidden = true, order = "y-p8"}
-- Alert strip (UI Tweaks — TMB bar)
copies[#copies + 1] = {type = "string-setting", name = "tmb-beta-alert-anchor", setting_type = "runtime-per-user",
  default_value = "right", allowed_values = {"right", "left", "center"}, hidden = true, order = "y-a1"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-alert-gap", setting_type = "runtime-per-user",
  default_value = 4, minimum_value = 0, maximum_value = 400, hidden = true, order = "y-a2"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-alert-offset-x", setting_type = "runtime-per-user",
  default_value = 0, minimum_value = -2000, maximum_value = 2000, hidden = true, order = "y-a3"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-beta-alert-offset-y", setting_type = "runtime-per-user",
  default_value = 14, minimum_value = -2000, maximum_value = 2000, hidden = true, order = "y-a4"}
copies[#copies + 1] = {type = "string-setting", name = "tmb-beta-alert-size", setting_type = "runtime-per-user",
  default_value = "40", allowed_values = {"40", "36", "32", "28"}, hidden = true, order = "y-a5"}
-- Pin info (UI Tweaks → Pin info)
copies[#copies + 1] = {type = "int-setting", name = "tmb-pin-gap", setting_type = "runtime-per-user",
  default_value = 0, minimum_value = -400, maximum_value = 400, hidden = true, order = "y-q2"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-pin-offset-x", setting_type = "runtime-per-user",
  default_value = 0, minimum_value = -2000, maximum_value = 2000, hidden = true, order = "y-q3"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-pin-offset-y", setting_type = "runtime-per-user",
  default_value = 0, minimum_value = -2000, maximum_value = 2000, hidden = true, order = "y-q4"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-pin-width", setting_type = "runtime-per-user",
  default_value = 0, minimum_value = -100, maximum_value = 400, hidden = true, order = "y-q5"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-pin-preview-h", setting_type = "runtime-per-user",
  default_value = 140, minimum_value = 40, maximum_value = 400, hidden = true, order = "y-q6"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-pin-max-h", setting_type = "runtime-per-user",
  default_value = 700, minimum_value = 200, maximum_value = 2000, hidden = true, order = "y-q7"}
-- Crafting queue cog: how the crafting slot shows its progress
copies[#copies + 1] = {type = "string-setting", name = "tmb-cq-anim", setting_type = "runtime-per-user",
  default_value = "clock", allowed_values = {"clock", "fill", "bar"}, hidden = true, order = "y-c0"}
-- Crafting queue cog: how solid the slot / button backgrounds are (100 = vanilla)
copies[#copies + 1] = {type = "int-setting", name = "tmb-cq-slot-opacity", setting_type = "runtime-per-user",
  default_value = 100, minimum_value = 0, maximum_value = 100, hidden = true, order = "y-c0a"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-cq-btn-opacity", setting_type = "runtime-per-user",
  default_value = 100, minimum_value = 0, maximum_value = 100, hidden = true, order = "y-c0b"}
-- Pin info: keep a dragged pin window where it was after it closes
copies[#copies + 1] = {type = "bool-setting", name = "tmb-pin-remember", setting_type = "runtime-per-user",
  default_value = false, hidden = true, order = "y-q0"}
copies[#copies + 1] = {type = "int-setting", name = "tmb-console-hide", setting_type = "runtime-per-user",
  default_value = 10, minimum_value = -1, maximum_value = 120, hidden = true, order = "y-c1"}
copies[#copies + 1] = {type = "string-setting", name = "tmb-loadouts-all", setting_type = "runtime-per-user",
  default_value = "", allow_blank = true, hidden = true, order = "z6"}
copies[#copies + 1] = {type = "string-setting", name = "tmb-loadouts-eq", setting_type = "runtime-per-user",
  default_value = "", allow_blank = true, hidden = true, order = "z5"}
copies[#copies + 1] = {type = "string-setting", name = "tmb-loadouts-cq", setting_type = "runtime-per-user",
  default_value = "", allow_blank = true, hidden = true, order = "z4"}
copies[#copies + 1] = {type = "string-setting", name = "tmb-loadouts-beta", setting_type = "runtime-per-user",
  default_value = "", allow_blank = true, hidden = true, order = "z3"}
-- Remote View: its own hidden copy of every UI Tweaks setting (scripts/rvkeys.lua)
do
  local RV = require("scripts.rvkeys")
  local by_name = {}
  for _, d in pairs(defs) do by_name[d.name] = d end
  for _, d in pairs(copies) do by_name[d.name] = d end
  local rv = {}
  for _, k in ipairs(RV.list) do
    local d = by_name[k]
    if d then
      local c = {}
      for f, v in pairs(d) do c[f] = v end
      c.name = RV.rv(k)
      c.hidden = true
      c.order = "zz-" .. k
      rv[#rv + 1] = c
    end
  end
  for _, c in ipairs(rv) do copies[#copies + 1] = c end
end
author_defaults(copies)
data:extend(copies)
