-- =============================================================
-- pages.lua -- BrightSign Controller
--
-- Turns the PageNames array (defined in plugin.lua) into the
-- table of page definitions that Q-SYS Designer expects from
-- GetPages(). Each entry creates one clickable tab at the top
-- of the plugin panel.
--
-- Right now there are two:
--   Control - the main operational view (status, reboot, vars)
--   Setup   - read-only mirror of the Plugin Properties values
-- =============================================================

for ix, name in ipairs(PageNames) do
  table.insert(pages, { name = PageNames[ix] })
end
