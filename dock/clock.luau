--!nonstrict
-- Time over date; click opens the calendar. Ticks on the minute.

local Edge = require("./edge.luau")
local Shell = require("./shell.luau")
local hover = false

local function render()
  barWidget.render(Edge.seat({
    key = "root",
    onHover = function(s) hover = s == "true"; render() end,
    onClick = function() noctalia.togglePanel("ishaan/pond-panels:calendar") end,
  }, ui.row({ key = "tile", height = Edge.H, paddingH = 8, radius = Edge.RADIUS, align = "center", fill = Edge.fill(hover) }, {
    ui.column({ key = "text", gap = 0, align = "end" }, {
      ui.label({ key = "time", text = noctalia.formatTime("%H:%M"), fontSize = 13, fontWeight = "semibold", color = "on_surface" }),
      ui.label({ key = "date", text = noctalia.formatTime("%a %-d %b"), fontSize = 10.5, fontWeight = "medium", color = "on_surface_variant" }),
    }),
  })))
end

function update()
  noctalia.setUpdateInterval(60000 - noctalia.nowMs() % 60000 + 50)
  render()
end

function onRightClick()
  noctalia.runAsync(Shell.msg("panel-toggle", "control-center", "calendar"))
end

render()
