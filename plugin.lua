-- =============================================================
-- plugin.lua -- BrightSign Controller
-- Author: Michael King
--
-- Main entry point for the PLUGCC compiler. When you build
-- this project, PLUGCC walks through plugin.lua and expands
-- every #include directive inline, producing one consolidated
-- .qplug file that Q-SYS Designer can import.
--
-- Everything in *this* file (and most of what it includes) runs
-- at DESIGN TIME inside Q-SYS Designer -- basically whenever
-- the designer opens or modifies the schematic. The only piece
-- that actually runs on a live Core is runtime.lua, guarded by
-- the "if Controls then" block at the bottom.
--
-- Source file map:
--   info.lua              Identity block (name, version, GUID)
--   properties.lua        Designer-editable properties
--   controls.lua          Control object definitions
--   layout.lua            Pixel-level panel layout
--   pages.lua             Tab pages for the plugin UI
--   model.lua             Hardware model entry
--   pins.lua              External signal pins (none for us)
--   components.lua        Internal DSP components (none)
--   wiring.lua            Internal component routing (none)
--   rectify_properties.lua  Property visibility tweaks
--   runtime.lua           Live Core logic (polling, UDP, etc.)
-- =============================================================

--[[ #include "info.lua" ]]


-- -------------------------------------------------------------
-- GetColor(props)
-- Paints the colored accent bar on the plugin block in the
-- Q-SYS Designer schematic. This purple is close to the
-- BrightSign brand color (#6432B4). Just an aesthetic choice.
-- -------------------------------------------------------------
function GetColor(props)
  return { 100, 50, 180 }
end


-- -------------------------------------------------------------
-- GetPrettyName(props)
-- Builds the two-line label shown on the plugin block face.
-- First line is always "BrightSign Controller"; the second
-- line shows the Player Name (or "(unconfigured)" if blank).
-- The non-breaking space keeps "BrightSign Controller" from
-- getting word-wrapped awkwardly by the block renderer.
-- -------------------------------------------------------------
function GetPrettyName(props)
  local nbsp = "\xC2\xA0"
  local title = "BrightSign" .. nbsp .. "Controller"
  local name = props["Player Name"].Value
  if name ~= "" then
    return title .. "\n" .. name
  end
  return title .. "\n(unconfigured)"
end


-- -------------------------------------------------------------
-- PageNames
-- Hard-coded list of tab pages. "Control" is the operational
-- view (status, variables, reboot). "Setup" shows a read-only
-- mirror of the Property values for quick reference without
-- needing to open the Properties panel.
-- -------------------------------------------------------------
PageNames = { "Control", "Setup" }


-- *************************************************************
-- Design-time callbacks
-- Q-SYS Designer calls each of these functions when building
-- or refreshing the plugin instance in the schematic. They all
-- follow the same pattern: create a local table, #include the
-- relevant sub-file that populates it, and return it.
-- *************************************************************


-- Build the page tab list from PageNames
function GetPages(props)
  local pages = {}
  --[[ #include "pages.lua" ]]
  return pages
end


-- Single model entry - nothing fancy
function GetModel(props)
  local model = {}
  --[[ #include "model.lua" ]]
  return model
end


-- All six user-facing property definitions
function GetProperties()
  local props = {}
  --[[ #include "properties.lua" ]]
  return props
end


-- No audio/video signal pins. All I/O is handled through
-- control pins, UDP, and HTTPS.
function GetPins(props)
  local pins = {}
  --[[ #include "pins.lua" ]]
  return pins
end


-- Post-load property fixup (currently a no-op)
function RectifyProperties(props)
  --[[ #include "rectify_properties.lua" ]]
  return props
end


-- No internal DSP components
function GetComponents(props)
  local components = {}
  --[[ #include "components.lua" ]]
  return components
end


-- No internal wiring
function GetWiring(props)
  local wiring = {}
  --[[ #include "wiring.lua" ]]
  return wiring
end


-- Control definitions (buttons, indicators, text fields, knobs)
function GetControls(props)
  local ctrls = {}
  --[[ #include "controls.lua" ]]
  return ctrls
end


-- Pixel-perfect panel layout for both pages
function GetControlLayout(props)
  local layout   = {}
  local graphics = {}
  --[[ #include "layout.lua" ]]
  return layout, graphics
end


-- =============================================================
-- RUNTIME
-- The "if Controls then" wrapper is the standard Q-SYS idiom
-- for separating design-time from runtime code. Controls only
-- exists on a running Core, so everything inside this block is
-- skipped when Designer evaluates the plugin at design time.
-- =============================================================
if Controls then
  --[[ #include "runtime.lua" ]]
end
