-- =============================================================
-- controls.lua -- BrightSign Controller
--
-- Every Q-SYS control that can be wired, pinned, or interacted
-- with is declared here. Each one becomes a control object at
-- runtime (accessed via Controls["name"]) and can optionally
-- be exposed as an external pin on the plugin block for wiring
-- in the schematic.
--
-- The visual position and styling of these controls is handled
-- separately in layout.lua -- this file is purely about naming,
-- types, and pin behavior.
-- =============================================================


-- =============================================================
-- STATUS INDICATORS
-- All output-only. Populated by the DWS poll loop in runtime.lua.
-- =============================================================

-- Green/red LED that reflects whether the player is reachable.
-- Driven by SetState() whenever the state machine transitions.
table.insert(ctrls, {
  Name          = "OnlineStatus",
  ControlType   = "Indicator",
  IndicatorType = "LED",
  Count         = 1,
  UserPin       = true,
  PinStyle      = "Output"
})

-- Short human-readable state string: "Online", "Offline", or
-- "Rebooting...". Color-coded in the layout via StatusText.Color.
table.insert(ctrls, {
  Name          = "StatusText",
  ControlType   = "Indicator",
  IndicatorType = "Text",
  Count         = 1,
  UserPin       = true,
  PinStyle      = "Output"
})

-- Model name pulled from GET /api/v1/info/ (e.g. "XD1035")
table.insert(ctrls, {
  Name          = "DeviceModel",
  ControlType   = "Indicator",
  IndicatorType = "Text",
  Count         = 1,
  UserPin       = true,
  PinStyle      = "Output"
})

-- Player serial number from the same /info/ response
table.insert(ctrls, {
  Name          = "SerialNumber",
  ControlType   = "Indicator",
  IndicatorType = "Text",
  Count         = 1,
  UserPin       = true,
  PinStyle      = "Output"
})

-- BrightSign OS / firmware version string
table.insert(ctrls, {
  Name          = "FirmwareVersion",
  ControlType   = "Indicator",
  IndicatorType = "Text",
  Count         = 1,
  UserPin       = true,
  PinStyle      = "Output"
})

-- Uptime as reported by the player (human-friendly string)
table.insert(ctrls, {
  Name          = "Uptime",
  ControlType   = "Indicator",
  IndicatorType = "Text",
  Count         = 1,
  UserPin       = true,
  PinStyle      = "Output"
})

-- IP address extracted from the ethernet or wifi block in /info/
table.insert(ctrls, {
  Name          = "IPAddress",
  ControlType   = "Indicator",
  IndicatorType = "Text",
  Count         = 1,
  UserPin       = true,
  PinStyle      = "Output"
})

-- Timestamp of the most recent successful poll cycle
table.insert(ctrls, {
  Name          = "LastPoll",
  ControlType   = "Indicator",
  IndicatorType = "Text",
  Count         = 1,
  UserPin       = true,
  PinStyle      = "Output"
})


-- =============================================================
-- PLAYER CONTROLS
-- Active commands sent to the DWS.
-- =============================================================

-- Fires a PUT /api/v1/control/reboot/ request. Momentary so you
-- don't accidentally leave it latched.
table.insert(ctrls, {
  Name        = "Reboot",
  ControlType = "Button",
  ButtonType  = "Momentary",
  Count       = 1,
  UserPin     = true,
  PinStyle    = "Input"
})

-- Toggles the HDMI output power save state via
-- PUT /api/v1/video/hdmi/output/0/. Bidirectional pin so an
-- external script can both read and set the current state.
table.insert(ctrls, {
  Name        = "HDMIPowerSave",
  ControlType = "Button",
  ButtonType  = "Toggle",
  Count       = 1,
  UserPin     = true,
  PinStyle    = "Both"
})


-- =============================================================
-- UDP VARIABLE SLOTS (8 fixed)
--
-- Each slot has three controls:
--   VariableName_N  - the BrightSign variable name (internal)
--   VariableValue_N - the value string (bidirectional pin)
--   VariablePush_N  - momentary trigger to send this variable
--
-- Variable names are not pinned because they're usually
-- configured once and left alone. Values are bidirectional so
-- other Q-SYS components can feed them. The push buttons are
-- input-only triggers.
-- =============================================================

for i = 1, 8 do
  -- What to call the variable on the BrightSign side
  table.insert(ctrls, {
    Name          = "VariableName_" .. i,
    ControlType   = "Indicator",
    IndicatorType = "Text",
    Count         = 1,
    UserPin       = false,
    PinStyle      = "None"
  })

  -- The payload value that gets sent with the variable name
  table.insert(ctrls, {
    Name          = "VariableValue_" .. i,
    ControlType   = "Indicator",
    IndicatorType = "Text",
    Count         = 1,
    UserPin       = true,
    PinStyle      = "Both"
  })

  -- Hit this to fire a single UDP packet for slot i
  table.insert(ctrls, {
    Name        = "VariablePush_" .. i,
    ControlType = "Button",
    ButtonType  = "Momentary",
    Count       = 1,
    UserPin     = true,
    PinStyle    = "Input"
  })
end


-- =============================================================
-- PUSH ALL
-- Sends every populated variable slot in one batched UDP packet
-- using the "!!" delimiter. Handy for refreshing all values
-- at once after a player restart.
-- =============================================================

table.insert(ctrls, {
  Name        = "PushAll",
  ControlType = "Button",
  ButtonType  = "Momentary",
  Count       = 1,
  UserPin     = true,
  PinStyle    = "Input"
})


-- =============================================================
-- SETUP PAGE CONTROLS
-- Read-only mirrors of the property values. These are populated
-- once by InitSetupControls() at runtime startup so the operator
-- can see the current config without opening the Properties
-- panel. None of these are pinned.
-- =============================================================

table.insert(ctrls, {
  Name          = "CfgPlayerName",
  ControlType   = "Indicator",
  IndicatorType = "Text",
  Count         = 1,
  UserPin       = false,
  PinStyle      = "None"
})

table.insert(ctrls, {
  Name          = "CfgHostname",
  ControlType   = "Indicator",
  IndicatorType = "Text",
  Count         = 1,
  UserPin       = false,
  PinStyle      = "None"
})

table.insert(ctrls, {
  Name          = "CfgDwsPassword",
  ControlType   = "Indicator",
  IndicatorType = "Text",
  Count         = 1,
  UserPin       = false,
  PinStyle      = "None"
})

table.insert(ctrls, {
  Name        = "CfgHttpsPort",
  ControlType = "Knob",
  ControlUnit = "Integer",
  Min         = 1,
  Max         = 65535,
  Count       = 1,
  UserPin     = false,
  PinStyle    = "None"
})

table.insert(ctrls, {
  Name        = "CfgUdpPort",
  ControlType = "Knob",
  ControlUnit = "Integer",
  Min         = 1,
  Max         = 65535,
  Count       = 1,
  UserPin     = false,
  PinStyle    = "None"
})

table.insert(ctrls, {
  Name        = "CfgPollInterval",
  ControlType = "Knob",
  ControlUnit = "Integer",
  Min         = 1,
  Max         = 300,
  Count       = 1,
  UserPin     = false,
  PinStyle    = "None"
})
