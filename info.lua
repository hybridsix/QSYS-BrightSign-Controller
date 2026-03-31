-- =============================================================
-- info.lua -- BrightSign Controller
--
-- Plugin identity block consumed by PLUGCC and embedded into
-- the compiled .qplug file. Q-SYS Designer reads these fields
-- to populate the plugin library and Properties panel.
--
-- Naming convention: the tilde (~) in the Name field creates
-- a folder hierarchy in Designer's plugin browser, so this
-- will show up under "Hybridsix Software > BrightSign Controller".
--
-- BuildVersion is bumped automatically by compile_plugin.sh
-- each time the build task runs. Don't touch it by hand.
--
-- The Id GUID is generated once (by uuidgen) on the first
-- compile. After that it stays fixed forever. Changing it
-- would break any existing Q-SYS design files that reference
-- this plugin, so leave it alone.
-- =============================================================

PluginInfo = {
  Name        = "Hybridsix Software~BrightSign Controller",
  Version     = "0.1.0",
  BuildVersion= "0.1.0.1",
  Id          = "7db95b0c-c049-4684-ab28-903ee0714be4",
  Author      = "Michael King",
  Description = "Control BrightSign players from Q-SYS: send UDP variables to drive presentations, poll player health via the DWS API, reboot, and toggle HDMI power save."
}
