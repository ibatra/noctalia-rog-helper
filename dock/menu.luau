--!nonstrict
-- An app's right-click menu: its windows, a new window, pin, close.

local Model = require("./model.luau")
local Shell = require("./shell.luau")

local appId, wins, hover = "", {}, ""
local render

local function handler(id)
  return function(state)
    if state == "true" then hover = id elseif hover == id then hover = "" end
    render()
  end
end

local function row(id, glyph, label, onClick, danger)
  return ui.row({
    key = id, height = 34, paddingH = 10, gap = 10, radius = 10, align = "center",
    fill = hover == id and "on_surface/0.08" or "surface_container/0.01", onHover = handler(id),
    onClick = function() panel.close(); onClick() end,
  }, {
    ui.glyph({ name = glyph, size = 16, color = danger and "error" or "on_surface_variant" }),
    ui.label({ text = label, fontSize = 13, fontWeight = "medium", maxLines = 1, flexGrow = 1,
      color = danger and "error" or "on_surface" }),
  })
end

render = function()
  local kids = {}
  for i, w in ipairs(wins) do
    if i > 6 then break end
    kids[#kids + 1] = row("w" .. i, w.minimised and "minus" or "app-window", w.title ~= "" and w.title or "Window",
      function() Shell.focus(w.address) end)
  end
  if #wins > 0 then
    kids[#kids + 1] = ui.column({ key = "rule", height = 9, justify = "center" }, {
      ui.row({ height = 1, fill = "outline_variant" }, { ui.spacer({ flexGrow = 1 }) }) })
  end
  kids[#kids + 1] = row("new", "plus", #wins > 0 and "New window" or "Open", function() Shell.launch(appId) end)
  local pins = Shell.pins()
  local pinned = false
  for _, p in ipairs(pins) do if Model.matches(p, appId) then pinned = true end end
  kids[#kids + 1] = row("pin", pinned and "pinned-off" or "pin", pinned and "Unpin from dock" or "Pin to dock",
    function() Shell.setPins(Model.togglePin(pins, appId)) end)
  if #wins > 0 then
    kids[#kids + 1] = row("close", "x", #wins > 1 and "Close all windows" or "Close window", function()
      for _, w in ipairs(wins) do Shell.close(w.address) end
    end, true)
  end
  panel.render(ui.column({ gap = 0 }, kids))
end

function onOpen(context)
  appId, wins, hover = tostring(context or ""), {}, ""
  render()
  noctalia.runAsync({ "hyprctl", "clients", "-j" }, function(res)
    local c = noctalia.json.decode(res.stdout or "")
    if type(c) ~= "table" then return end
    for _, it in ipairs(Model.items(c, { appId }, 0, "")) do
      if it.id == appId then wins = it.windows end
    end
    render()
  end, 3000)
end
