--!nonstrict
-- The dock: desktop dots, the launcher, then every pinned or open app.
--
-- Hyprland's event stream drives it. A desktop or focus change is applied from
-- the event itself, so the dash moves with the switch; only opening, closing
-- and moving windows read the lists again (one hyprctl run, coalesced).
-- update() ticks at 16 ms while something eases and is idle otherwise.

local Model = require("./model.luau")
local Shell = require("./shell.luau")
local Edge = require("./edge.luau")

local MENU = "ishaan/dock:menu"

-- Sizes are bar units (the bar's scale of 1.2 turns 30 into 36 px)
local TILE_W, TILE_H = 42, Edge.H
local ICON, ICON_HOVER = 26, 30
local NEAR = 0.4              -- how much a neighbour of the hovered icon grows
local DOT, DASH = 5, 16
local NONE = "surface_container/0.01" -- a nil fill keeps the old one

local clients, workspaces = {}, {}
local pins = Shell.pins()
local activeWs, focused = 1, ""
local items = {}
local launching = {} -- app id -> when it was launched, until its window opens
local hover = ""

-- Icons with a wide empty margin in their file, drawn larger to match the rest
local OPTICAL = { ["com.anthropic.Claude"] = 1.17, ["google-chrome"] = 0.96 }
local render

-- ── easing ───────────────────────────────────────────────────────────────────
-- eased[key] follows the target it was last drawn with; 63% of the way in
-- EASE_MS, so a hover or a desktop switch settles in about 100 ms.
local EASE_MS = 28
local IDLE_MS = 60000
local LAUNCH_MS = 6000 -- stop pulsing if no window shows up by then
local eased, lastTick, ticking = {}, 0, false

local function ease(key, target)
  local e = eased[key]
  if not e then
    e = { v = target, to = target }
    eased[key] = e
  end
  e.to = target
  return e.v
end

local function wake()
  if next(launching) and not ticking then
    ticking, lastTick = true, noctalia.nowMs()
    noctalia.setUpdateInterval(16)
    return
  end
  for _, e in pairs(eased) do
    if e.v ~= e.to then
      if not ticking then
        ticking, lastTick = true, noctalia.nowMs()
        noctalia.setUpdateInterval(16)
      end
      return
    end
  end
end

function update()
  if not ticking then
    noctalia.setUpdateInterval(IDLE_MS)
    return
  end
  local now = noctalia.nowMs()
  local k = 1 - math.exp(-math.min(now - lastTick, 100) / EASE_MS)
  lastTick = now
  local moving = false
  for _, e in pairs(eased) do
    if e.v ~= e.to then
      e.v = e.v + (e.to - e.v) * k
      if math.abs(e.to - e.v) < 0.01 then e.v = e.to else moving = true end
    end
  end
  for id, since in pairs(launching) do
    if now - since > LAUNCH_MS then launching[id] = nil else moving = true end
  end
  if not moving then
    ticking = false
    noctalia.setUpdateInterval(IDLE_MS)
  end
  render()
end

-- ── drawing ──────────────────────────────────────────────────────────────────

local function hoverHandler(id)
  return function(state)
    if state == "true" then hover = id elseif hover == id then hover = "" end
    render()
  end
end

local function dots()
  local kids = {}
  for _, n in ipairs(Model.desktops(workspaces, activeWs)) do
    local id = "ws" .. n
    local on = n == activeWs
    local busy = false
    for _, w in ipairs(workspaces) do
      if w.id == n and (w.windows or 0) > 0 then busy = true end
    end
    local t = ease(id, on and 1 or 0)
    local fill = on and "primary" or (hover == id and "on_surface/0.8" or (busy and "on_surface/0.75" or "on_surface/0.4"))
    kids[#kids + 1] = Edge.seat({
      key = id, tooltip = "Desktop " .. n, onClick = function() Shell.desktop(n) end, onHover = hoverHandler(id),
    }, ui.row({ key = id .. ":in", height = TILE_H, paddingH = 4, align = "center" }, {
      ui.box({ key = id .. ":dot", width = DOT + (DASH - DOT) * t, height = DOT, radius = DOT / 2, fill = fill }),
    }))
  end
  return ui.row({ key = "dots", gap = 0, align = "start" }, kids)
end

-- One tile: the icon grows inside a fixed slot, so its neighbours stay put.
-- near: the pointer is on the tile next to it.
local function tile(id, tooltip, icon, mark, lit, onClick, near)
  local h = ease("h:" .. id, hover == id and 1 or 0)
  local grow = ease("g:" .. id, hover == id and 1 or (near and NEAR or 0))
  local size = ICON + (ICON_HOVER - ICON) * grow
  return Edge.seat({ key = id, width = TILE_W, tooltip = tooltip, onClick = onClick, onHover = hoverHandler(id) }, ui.column({
    key = id .. ":tile", width = TILE_W, height = TILE_H, gap = 0, align = "center", justify = "start", radius = Edge.RADIUS,
    fill = string.format("on_surface/%.3f", math.max(0.001, (lit and 0.1 or 0) + 0.07 * h)),
  }, {
    -- fixed offsets: the icon sits on the card's centre line and the mark
    -- below it, instead of the pair being centred and the icon riding high
    ui.spacer({ key = id .. ":top", height = 4, flexGrow = 0 }),
    ui.row({ key = id .. ":slot", width = ICON_HOVER, height = ICON_HOVER, align = "center", justify = "center" }, { icon(size) }),
    ui.spacer({ key = id .. ":gap", height = 1, flexGrow = 0 }),
    mark,
  }))
end

local function appTile(it, near)
  local id = "app:" .. it.id
  local running = #it.windows > 0
  local w = ease("m:" .. id, it.here and 13 or (running and 4 or 0))
  local mark = ui.box({
    key = id .. ":mark", width = math.max(0.01, w), height = 3, radius = 1.5,
    fill = it.here and "primary" or (running and "on_surface/0.5" or NONE),
  })
  local path = noctalia.appIconPath(it.id, 96)
  if not path and it.id == "spotify" then path = noctalia.appIconPath("spotify-launcher", 96) end
  local tip = it.id:match("([^.]+)$") or it.id
  if #it.windows == 1 and it.windows[1].title ~= "" then tip = it.windows[1].title end
  if #it.windows > 1 then tip = tip .. ", " .. #it.windows .. " windows" end
  local since = launching[it.id]
  return tile(id, tip, function(size)
    size = math.min(ICON_HOVER, size) * (OPTICAL[it.id] or 1)
    if path then
      return ui.image({ key = id .. ":icon", path = path, width = size, height = size, fit = "contain",
        -- a slow pulse from the click until the window opens
        opacity = since and 0.65 + 0.35 * math.cos((noctalia.nowMs() - since) / 1000 * math.pi * 2.2) or 1 })
    end
    return ui.glyph({ key = id .. ":glyph", name = "app-window", size = size * 0.8, color = "on_surface" })
  end, mark, it.focused, function()
    local what, address = Model.click(it, focused)
    if what == "launch" then
      launching[it.id] = noctalia.nowMs()
      Shell.launch(it.id)
      render()
    elseif what == "minimise" then Shell.minimise(address)
    else Shell.focus(address) end
  end, near)
end

render = function()
  local kids = {
    ui.spacer({ key = "gap0", width = 7, flexGrow = 0 }), -- dots need more air than tiles do
    dots(),
    ui.spacer({ key = "gap1", width = 6, flexGrow = 0 }),
    ui.row({ key = "rule", height = TILE_H, align = "center" }, {
      ui.box({ key = "rule:line", width = 1, height = 20, fill = "outline_variant" }) }),
    ui.spacer({ key = "gap2", width = 3, flexGrow = 0 }),
    tile("launcher", "Search and apps", function(size)
      return ui.glyph({ key = "launcher:glyph", name = "layout-grid", size = size * 0.8, color = "primary" })
    end, ui.box({ key = "launcher:mark", width = 0.01, height = 3, fill = NONE }), false, function()
      noctalia.runAsync({ "vicinae", "toggle" })
    end),
  }
  local at = 0 -- the hovered tile's place; the launcher is 0
  for i, it in ipairs(items) do
    if hover == "app:" .. it.id then at = i end
  end
  local any = at > 0 or hover == "launcher"
  for i, it in ipairs(items) do kids[#kids + 1] = appTile(it, any and math.abs(i - at) == 1) end
  barWidget.render(ui.row({ key = "root", height = Edge.TALL, gap = 2, align = "start" }, kids))
  wake()
end

-- ── state ────────────────────────────────────────────────────────────────────

local function rebuild()
  items = Model.items(clients, pins, activeWs, focused)
  for _, it in ipairs(items) do
    if #it.windows > 0 then launching[it.id] = nil end
  end
  render()
end

local reading, again = false, false
local function read()
  if reading then again = true return end
  reading = true
  noctalia.runAsync({ "hyprctl", "--batch", "-j", "clients ; workspaces ; monitors ; activewindow" },
    function(res)
      reading = false
      local parts = {}
      for part in ((res.stdout or "") .. "\n\n\n"):gmatch("(.-)\n\n\n") do parts[#parts + 1] = part end
      local c, w, m, a = noctalia.json.decode(parts[1] or ""), noctalia.json.decode(parts[2] or ""),
        noctalia.json.decode(parts[3] or ""), noctalia.json.decode(parts[4] or "")
      if type(c) == "table" and type(w) == "table" and type(m) == "table" then
        clients, workspaces = c, w
        focused = type(a) == "table" and a.address or ""
        for _, mon in ipairs(m) do
          if mon.name == barWidget.outputName() and mon.activeWorkspace then activeWs = mon.activeWorkspace.id end
        end
        rebuild()
      end
      if again then again = false; read() end
    end, 5000)
end

local function onEvent(name, data)
  if name == "reset" then return read() end
  local what, value = Model.event(name, data)
  if what == "windows" then
    read()
  elseif what == "focus" then
    if value ~= focused then focused = value; rebuild() end
  elseif what == "workspace" and value and value > 0 and noctalia.focusedOutputName() == barWidget.outputName() then
    if value == activeWs then return end
    activeWs = value
    rebuild()
  end
end

noctalia.compositor.subscribe(nil, onEvent)
noctalia.state.watch("dock.pins", function() pins = Shell.pins(); rebuild() end)

-- ── the bar's own gestures, on whatever is under the pointer ─────────────────

local function hovered()
  for _, it in ipairs(items) do
    if hover == "app:" .. it.id then return it end
  end
end

function onRightClick()
  local it = hovered()
  if it then
    noctalia.runAsync(Shell.msg("panel-toggle", MENU, it.id))
  elseif hover == "launcher" then
    noctalia.togglePanel("ishaan/apple-menu:panel")
  end
end

function onMiddleClick()
  local it = hovered()
  if it and it.windows[1] then Shell.close(it.windows[1].address) end
end

function onScroll(_axis, steps, startsGesture)
  if not startsGesture then return end
  local list = Model.desktops(workspaces, activeWs)
  for i, n in ipairs(list) do
    if n == activeWs then
      local to = list[i + (steps > 0 and 1 or -1)]
      if to then Shell.desktop(to) end
      return
    end
  end
end

-- noctalia msg plugin ishaan/dock:bar focused launch <desktop id>: as a click does
function onIpc(event, payload)
  if event == "launch" and type(payload) == "string" and payload:match("^[%w%._-]+$") then Shell.launch(payload) end
end

rebuild()
read()
noctalia.runAsync({ "hyprctl", "eval", "if DockDodge then DockDodge.push() end" })
