--!nonstrict
-- Opens the shell's tray drawer (its look comes from [widget.tray]).

local Edge = require("./edge.luau")
local hover = false

local function render()
  barWidget.render(Edge.icon({
    glyph = "chevron-up", size = 16, hovered = hover, tooltip = "Background apps",
    onHover = function(s) hover = s == "true"; render() end,
    onClick = function() noctalia.togglePanel("tray-drawer") end,
  }))
end

render()
