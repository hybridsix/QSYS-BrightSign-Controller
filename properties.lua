-- =============================================================
-- properties.lua -- BrightSign Controller
--
-- Six designer-time properties that appear in the Properties
-- panel to the right of the plugin block in Q-SYS Designer.
-- None of these can be changed at runtime - they are baked in
-- when you push the design to the Core.
--
-- Supported property types: "string", "integer", "boolean",
-- "double", and "enum". We only use string and integer here.
-- At runtime: Properties["Foo"].Value gives you the value.
-- =============================================================


-- Friendly label shown on the plugin block face. Purely cosmetic;
-- has zero impact on network behavior. Useful when you have a
-- rack of BrightSign players and want to tell them apart at a
-- glance in the schematic.
table.insert(props, {
  Name  = "Player Name",
  Type  = "string",
  Value = ""
})


-- Target player's network address. Can be an IPv4 address like
-- "192.168.1.100" or a hostname / mDNS name such as
-- "BrightSign-RE433D006644.local". This is used for both the
-- HTTPS DWS requests and the outbound UDP variable sends.
table.insert(props, {
  Name  = "Hostname or IP",
  Type  = "string",
  Value = ""
})


-- Password for the BrightSign Local DWS (Diagnostic Web Server).
-- Authentication uses HTTP Digest Auth with username always
-- "admin". Out of the box the password is the player's serial
-- number, but it can be changed in the DWS settings page.
-- This is a string rather than a password type because Q-SYS
-- properties don't have a masked-input type. We mask it manually
-- on the Setup page at runtime.
table.insert(props, {
  Name  = "DWS Password",
  Type  = "string",
  Value = ""
})

-- HTTPS port for the DWS API. BrightSign OS 9.0.218 and later
-- enforce HTTPS-only; older firmware allowed plain HTTP on port
-- 80 but that is no longer supported. 443 is the factory default
-- and you almost never need to change this.
table.insert(props, {
  Name  = "HTTPS Port",
  Type  = "integer",
  Min   = 1,
  Max   = 65535,
  Value = 443
})


-- The UDP port the BrightSign listens on for incoming variable
-- messages. This is configured on the player side under
-- Presentation Settings > Interactive > Networking > UDP Receiver
-- Port in BA:connected. The factory default is 5000.
table.insert(props, {
  Name  = "UDP Destination Port",
  Type  = "integer",
  Min   = 1,
  Max   = 65535,
  Value = 5000
})


-- How many seconds between DWS health/info polls. Shorter
-- values give snappier status updates but generate more traffic.
-- When the player goes unreachable, the runtime automatically
-- backs off to a slower cadence (see OFFLINE_COOLDOWN in
-- runtime.lua) so we don't spam a dead endpoint.
table.insert(props, {
  Name  = "Poll Interval (s)",
  Type  = "integer",
  Min   = 1,
  Max   = 300,
  Value = 10
})
