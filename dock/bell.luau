--!nonstrict
-- Shows up when a notification arrives and goes once clicked; right-click
-- dismisses it. Plugins cannot read the shell's unread count, so this listens
-- for the arrival itself: --profile prints one line per call and none of the
-- notification's text.

local Edge = require("./edge.luau")
local Shell = require("./shell.luau")
local hover = false

local function render()
  barWidget.render(Edge.icon({
    glyph = "bell", color = "primary", hovered = hover, tooltip = "Notifications",
    onHover = function(s) hover = s == "true"; render() end,
    onClick = function()
      barWidget.setVisible(false)
      noctalia.runAsync(Shell.msg("panel-toggle", "control-center", "notifications"))
    end,
  }))
end

function onRightClick() barWidget.setVisible(false) end

noctalia.runStream("exec dbus-monitor --session --profile \"interface='org.freedesktop.Notifications',member='Notify'\"", function(line)
  if line:match("Notify%s*$") then barWidget.setVisible(true) end
end)

render()
barWidget.setVisible(false)
