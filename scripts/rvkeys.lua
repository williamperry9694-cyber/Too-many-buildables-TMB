-- Too Many Buildables (TMB): the UI Tweaks settings that have their own Remote View (RV) copy.
-- Shared by settings.lua (makes the hidden copies) and util.lua (reads them in Remote View).
local keys = {
  -- TMB bar (normal and Beta)
  "tmb-rows", "tmb-width", "tmb-tab-position", "tmb-slot-layout", "tmb-sort", "tmb-offset-x", "tmb-offset-y",
  "tmb-size-w", "tmb-size-h", "tmb-shortcut-gap", "tmb-slot-size",
  "tmb-beta-rows", "tmb-beta-width", "tmb-beta-tab-position", "tmb-beta-slot-layout", "tmb-beta-sort",
  "tmb-beta-offset-x", "tmb-beta-offset-y", "tmb-beta-size-w", "tmb-beta-size-h", "tmb-beta-shortcut-gap",
  "tmb-beta-slot-size", "tmb-beta-bar-tile", "tmb-beta-strip-offset-x", "tmb-beta-strip-offset-y",
  -- Materials
  "tmb-mat-width", "tmb-mat-position", "tmb-mat-offset-x", "tmb-mat-offset-y", "tmb-mat-size-w",
  "tmb-mat-max-rows", "tmb-mat-height-mode", "tmb-mat-slot-size",
  -- crafting queue
  "tmb-beta-cq-gap", "tmb-beta-cq-offset-x", "tmb-beta-cq-offset-y", "tmb-beta-cq-rows", "tmb-beta-cq-cols",
  "tmb-beta-cq-slot", "tmb-cq-slot-opacity", "tmb-cq-btn-opacity",
  -- equipment panel
  "tmb-beta-eq-rows", "tmb-beta-eq-anchor", "tmb-beta-eq-gap", "tmb-beta-eq-offset-x", "tmb-beta-eq-offset-y",
  "tmb-beta-eq-slot", "tmb-beta-eq-charge-h", "tmb-beta-eq-mat-btn",
  -- alert strip
  "tmb-beta-alert-anchor", "tmb-beta-alert-gap", "tmb-beta-alert-offset-x", "tmb-beta-alert-offset-y",
  "tmb-beta-alert-size",
  -- pin info
  "tmb-pin-remember", "tmb-pin-gap", "tmb-pin-offset-x", "tmb-pin-offset-y", "tmb-pin-width",
  "tmb-pin-preview-h", "tmb-pin-max-h",
  -- loadouts
  "tmb-loadouts-bar", "tmb-loadouts-mat", "tmb-loadouts-beta", "tmb-loadouts-cq", "tmb-loadouts-eq", "tmb-loadouts-all",
}
local set = {}
for _, k in ipairs(keys) do set[k] = true end
local function rv(key) return "tmb-rv-" .. key:sub(5) end
return {list = keys, set = set, rv = rv}
