-- =============================================================
-- layout.lua -- BrightSign Controller
--
-- Pixel-level layout of every control and graphic element on
-- the plugin panel. Q-SYS Designer calls GetControlLayout()
-- which populates two tables:
--   layout{}    - keyed by control name, positions each control
--   graphics{}  - array of decorative elements (group boxes,
--                 labels, static text, etc.)
--
-- There are two pages (tabs): Control and Setup. We switch on
-- CurrentPage to build the right one. Each page is an
-- independent layout - controls that belong to the other page
-- simply aren't placed.
--
-- Coordinates: (0,0) is top-left of the panel interior. Sizes
-- are in pixels. The panel is roughly 500px wide.
-- =============================================================

local CurrentPage = PageNames[props["page_index"].Value]

-- Common width for all group boxes (panel is 500px, box starts at x=5)
local W = 490

-- ============================================================
-- CONTROL PAGE
-- Three group boxes stacked vertically:
--   1. Player Control  (Reboot + HDMI Power Save)
--   2. Player Status   (LED, text fields for device info)
--   3. UDP Variables   (8 rows of name/value/push + Push All)
-- ============================================================
if CurrentPage == "Control" then

  -- ---- Player Control group box ----
  -- Spans the top of the panel. Contains two action controls:
  -- a momentary reboot button and a toggle for HDMI power save.
  table.insert(graphics, {
    Type         = "GroupBox",
    Text         = "Player Control",
    Fill         = { 195, 195, 195 },
    StrokeWidth  = 2,
    StrokeColor  = { 100, 50, 180 },
    CornerRadius = 8,
    Position     = { 5, 5 },
    Size         = { W, 60 }
  })

  layout["Reboot"] = {
    PrettyName = "Control~Reboot",
    Style      = "Button",
    Legend     = "Reboot",
    Position   = { 15, 30 },
    Size       = { 100, 25 },
    Color      = { 255, 140, 0 }
  }

  table.insert(graphics, {
    Type       = "Text",
    Text       = "HDMI Power Save:",
    Position   = { 200, 30 },
    Size       = { 115, 25 },
    FontSize   = 11,
    HTextAlign = "Right",
    Color      = { 60, 60, 60 }
  })

  layout["HDMIPowerSave"] = {
    PrettyName = "Control~HDMI Power Save",
    Style      = "Button",
    Legend     = "Power Save",
    Position   = { 320, 30 },
    Size       = { 100, 25 },
    Color      = { 213, 0, 0 }
  }

  -- ---- Connection Status group box ----
  -- Shows a green/red LED, status text, model, serial, firmware,
  -- IP, uptime, and the timestamp of the last successful poll.
  -- All read-only - populated by the polling loop in runtime.lua.
  local statusY    = 75
  local statusBoxH = 155

  table.insert(graphics, {
    Type         = "GroupBox",
    Text         = "Player Status",
    Fill         = { 200, 200, 200 },
    StrokeWidth  = 2,
    StrokeColor  = { 100, 50, 180 },
    CornerRadius = 8,
    Position     = { 5, statusY },
    Size         = { W, statusBoxH }
  })

  local labelX = 10
  local labelW = 85
  local ledX   = 100
  local textX  = 120
  local textW  = 350
  local rowH   = 18

  -- Helper: creates a label + text field row inside the status box.
  -- isLed=true produces a small round indicator instead of a text field.
  local function statusRow(label, ctrlName, rowIdx, isLed)
    local y = statusY + 25 + (rowIdx * rowH)
    table.insert(graphics, {
      Type       = "Text",
      Text       = label,
      Position   = { labelX, y },
      Size       = { labelW, rowH },
      FontSize   = 10,
      HTextAlign = "Right",
      Color      = { 60, 60, 60 }
    })
    if isLed then
      layout[ctrlName] = {
        PrettyName = "Status~" .. ctrlName,
        Style      = "Indicator",
        Color      = { 0, 200, 0 },
        Position   = { ledX, y + 1 },
        Size       = { 14, 14 }
      }
    else
      layout[ctrlName] = {
        PrettyName = "Status~" .. ctrlName,
        Style      = "Text",
        Position   = { textX, y },
        Size       = { textW, rowH },
        FontSize   = 10
      }
    end
  end

  -- Row 0 is special: it has both an LED indicator and a text
  -- label side by side (e.g., green dot + "Online"). The rest
  -- of the rows are straightforward label + text pairs.
  local y0 = statusY + 25
  table.insert(graphics, {
    Type       = "Text",
    Text       = "Status:",
    Position   = { labelX, y0 },
    Size       = { labelW, rowH },
    FontSize   = 10,
    HTextAlign = "Right",
    Color      = { 60, 60, 60 }
  })
  layout["OnlineStatus"] = {
    PrettyName = "Status~Online",
    Style      = "Indicator",
    Color      = { 0, 200, 0 },
    Position   = { ledX, y0 + 1 },
    Size       = { 14, 14 }
  }
  layout["StatusText"] = {
    PrettyName = "Status~Text",
    Style      = "Text",
    Position   = { ledX + 20, y0 },
    Size       = { textW - 20, rowH },
    FontSize   = 10
  }

  statusRow("Model:",     "DeviceModel",     1, false)
  statusRow("Serial:",    "SerialNumber",    2, false)
  statusRow("Firmware:",  "FirmwareVersion", 3, false)
  statusRow("IP Address:","IPAddress",       4, false)
  statusRow("Uptime:",    "Uptime",          5, false)
  statusRow("Last Poll:", "LastPoll",        6, false)

  -- ---- UDP Variables group box ----
  -- Eight rows, each with a name field (what to call the variable
  -- on the BrightSign), a value field (the payload), and a "Send"
  -- button. Plus a "Push All" button at the bottom that batches
  -- everything into one UDP packet.
  local varsY    = 240
  local varsBoxH = 210

  table.insert(graphics, {
    Type         = "GroupBox",
    Text         = "UDP Variables",
    Fill         = { 195, 195, 195 },
    StrokeWidth  = 2,
    StrokeColor  = { 100, 50, 180 },
    CornerRadius = 8,
    Position     = { 5, varsY },
    Size         = { W, varsBoxH }
  })

  -- Column header labels for the variable grid
  table.insert(graphics, {
    Type       = "Text",
    Text       = "Variable Name",
    Position   = { 15, varsY + 18 },
    Size       = { 150, 14 },
    FontSize   = 9,
    HTextAlign = "Center",
    Color      = { 80, 80, 80 }
  })

  table.insert(graphics, {
    Type       = "Text",
    Text       = "Value",
    Position   = { 170, varsY + 18 },
    Size       = { 210, 14 },
    FontSize   = 9,
    HTextAlign = "Center",
    Color      = { 80, 80, 80 }
  })

  table.insert(graphics, {
    Type       = "Text",
    Text       = "Push",
    Position   = { 385, varsY + 18 },
    Size       = { 60, 14 },
    FontSize   = 9,
    HTextAlign = "Center",
    Color      = { 80, 80, 80 }
  })

  -- Lay out the 8 variable rows. Each row is 20px tall with the
  -- three controls (name, value, push) side by side.
  for i = 1, 8 do
    local ry = varsY + 32 + ((i - 1) * 20)

    layout["VariableName_" .. i] = {
      PrettyName  = "Var " .. i .. "~Name",
      Style       = "Text",
      Position    = { 15, ry },
      Size        = { 150, 18 },
      FontSize    = 10,
      Color       = { 255, 255, 255 },
      StrokeColor = { 100, 50, 180 },
      StrokeWidth = 1,
      Fill        = { 0, 0, 0 }
    }

    layout["VariableValue_" .. i] = {
      PrettyName  = "Var " .. i .. "~Value",
      Style       = "Text",
      Position    = { 170, ry },
      Size        = { 210, 18 },
      FontSize    = 10,
      Color       = { 255, 255, 255 },
      StrokeColor = { 100, 50, 180 },
      StrokeWidth = 1,
      Fill        = { 0, 0, 0 }
    }

    layout["VariablePush_" .. i] = {
      PrettyName = "Var " .. i .. "~Push",
      Style      = "Button",
      Legend     = "Send",
      Position   = { 395, ry },
      Size       = { 50, 18 },
      FontSize   = 9,
      Color      = { 0, 180, 0 }
    }
  end

  -- "Push All" sits at the bottom-right of the variable box
  layout["PushAll"] = {
    PrettyName = "Variables~Push All",
    Style      = "Button",
    Legend     = "Push All",
    Position   = { 350, varsY + varsBoxH - 25 },
    Size       = { 95, 20 },
    FontSize   = 10,
    Color      = { 0, 150, 220 }
  }


-- ============================================================
-- SETUP PAGE
-- A single group box that mirrors the current property values
-- in read-only text fields. This lets the operator confirm
-- the config without opening the Properties panel. Values are
-- populated once by InitSetupControls() in runtime.lua.
-- ============================================================
elseif CurrentPage == "Setup" then

  table.insert(graphics, {
    Type         = "GroupBox",
    Text         = "Configuration (from Properties)",
    Fill         = { 200, 200, 200 },
    StrokeWidth  = 2,
    StrokeColor  = { 100, 50, 180 },
    CornerRadius = 8,
    Position     = { 5, 5 },
    Size         = { W, 175 }
  })

  local function cfg_label(text, y)
    table.insert(graphics, {
      Type       = "Text",
      Text       = text,
      Position   = { 12, y },
      Size       = { 120, 16 },
      FontSize   = 11,
      HTextAlign = "Right",
      Color      = { 60, 60, 60 }
    })
  end

  local function cfg_auto(name, y)
    return {
      PrettyName  = "Setup~" .. name,
      Style       = "Text",
      Position    = { 137, y },
      Size        = { 250, 16 },
      FontSize    = 11,
      HTextAlign  = "Left",
      Color       = { 160, 160, 160 },
      StrokeWidth = 0,
      Fill        = { 40, 40, 40 }
    }
  end

  cfg_label("Player Name:",    35)
  layout["CfgPlayerName"] = cfg_auto("Player Name", 35)

  cfg_label("Hostname / IP:",  55)
  layout["CfgHostname"] = cfg_auto("Hostname", 55)

  cfg_label("DWS Password:",   75)
  layout["CfgDwsPassword"] = cfg_auto("DWS Password", 75)

  cfg_label("HTTPS Port:",     95)
  layout["CfgHttpsPort"] = cfg_auto("HTTPS Port", 95)

  cfg_label("UDP Dest Port:",  115)
  layout["CfgUdpPort"] = cfg_auto("UDP Port", 115)

  cfg_label("Poll Interval:",  135)
  layout["CfgPollInterval"] = cfg_auto("Poll Interval", 135)

  table.insert(graphics, {
    Type       = "Text",
    Text       = "These values are set in the Properties panel. Shown here for reference.",
    Position   = { 12, 155 },
    Size       = { 475, 14 },
    FontSize   = 9,
    HTextAlign = "Left",
    Color      = { 105, 104, 104 }
  })

end
