--!nonstrict
-- The cards grow out of the screen's bottom edge: the bar hangs 17 px below it
-- (margin_edge in config.toml), which hides the lower corners and border, as
-- the shell cannot round only the top ones. So content is not centred in the
-- card but seated 6 px under its top, and the click area runs on to the very
-- edge: throw the pointer down and it still hits.

local Edge = {}

Edge.H = 40      -- what is seen of a button: 48 px, 6 px in from the top and the edge
Edge.TALL = 54   -- with the part down to the edge and past it
Edge.RADIUS = 8  -- 10 px: the card's 16 less the 6 px inset

-- inner: a node Edge.H high; target: key, onClick, onHover, tooltip, width
function Edge.seat(target, inner)
  target.height, target.align, target.justify, target.gap = Edge.TALL, "center", "start", 0
  return ui.column(target, { inner })
end

-- The lit shape behind a button
function Edge.fill(hovered) return hovered and "on_surface/0.09" or "on_surface/0.001" end

-- A bar widget that is one icon
function Edge.icon(o)
  return Edge.seat({ key = "root", tooltip = o.tooltip, onClick = o.onClick, onHover = o.onHover },
    ui.row({ key = "tile", height = Edge.H, paddingH = 7, radius = Edge.RADIUS, align = "center", fill = Edge.fill(o.hovered) }, {
      ui.glyph({ name = o.glyph, size = o.size or 17, color = o.color or "on_surface" }),
    }))
end

return Edge
