--!nonstrict
-- Now playing, in the empty corner left of the dock: cover, title, artist,
-- play / pause and next. It changes in place with the song, so track changes
-- need no pop-up ([osd.kinds] media = false). Gone while nothing plays.
-- Click the song to go to its player; scroll skips.

local Model = require("./model.luau")
local Shell = require("./shell.luau")
local Art = require("./art.luau")
local Edge = require("./edge.luau")

local TEXT_W = 148 -- fixed, so the card keeps its size from song to song
local hover, shown = "", nil
local render

local function onHover(id)
  return function(s)
    if s == "true" then hover = id elseif hover == id then hover = "" end
    render()
  end
end

-- A click shows at once; the player's own answer takes over when it agrees, or
-- after 1.5 s if it never does
local want, wantUntil = nil, 0
local function status(p)
  if want and (p.status == want or noctalia.nowMs() > wantUntil) then want = nil end
  return want or p.status
end

local function send(action)
  local p = noctalia.mediaPlayer()
  if action == "toggle" and p then
    want, wantUntil = status(p) == "Playing" and "Paused" or "Playing", noctalia.nowMs() + 1500
    render()
  end
  noctalia.runAsync(Shell.msg("media", action), function() render() end, 3000)
end

local function goToPlayer()
  local p = noctalia.mediaPlayer()
  if not p then return end
  local id = p.desktopEntry ~= "" and p.desktopEntry or p.identity
  noctalia.runAsync({ "hyprctl", "clients", "-j" }, function(res)
    local c = noctalia.json.decode(res.stdout or "")
    if type(c) ~= "table" then return end
    local it = Model.items(c, { id }, 0, "")[1]
    if it and it.windows[1] then Shell.focus(it.windows[1].address) end
  end, 3000)
end

local function button(id, glyph, action)
  return Edge.seat({ key = id, width = 32, onHover = onHover(id), onClick = function() send(action) end },
    ui.row({ key = id .. ":tile", width = 32, height = Edge.H, radius = Edge.RADIUS, align = "center", justify = "center",
      fill = Edge.fill(hover == id) }, {
      ui.glyph({ name = glyph, size = 17, color = "on_surface" }),
    }))
end

render = function()
  local p = noctalia.mediaPlayer()
  if not p or p.title == "" or p.status == "Stopped" then
    if shown ~= false then
      shown = false
      barWidget.setVisible(false)
    end
    return
  end
  if shown ~= true then
    shown = true
    barWidget.setVisible(true)
  end
  local path = Art.path(p.artUrl or "", function() render() end)
  local artist = table.concat(p.artists or {}, ", ")
  barWidget.render(ui.row({ key = "root", height = Edge.TALL, gap = 2, align = "start" }, {
    Edge.seat({ key = "song", onHover = onHover("song"), onClick = goToPlayer }, ui.row({ key = "song:tile",
      height = Edge.H, paddingH = 4, gap = 9, radius = Edge.RADIUS, align = "center", fill = Edge.fill(hover == "song") }, {
      path and ui.image({ key = "art", path = path, width = 32, height = 32, radius = 5, fit = "cover" })
        or ui.row({ key = "noart", width = 32, height = 32, radius = 5, align = "center", justify = "center", fill = "on_surface/0.1" }, {
          ui.glyph({ name = "music", size = 16, color = "on_surface_variant" }) }),
      ui.column({ key = "text", width = TEXT_W, gap = 0, justify = "center" }, {
        ui.label({ key = "title", text = p.title, fontSize = 13, fontWeight = "semibold", color = "on_surface", maxLines = 1, maxWidth = TEXT_W }),
        ui.label({ key = "artist", text = artist ~= "" and artist or p.identity, fontSize = 10.5, fontWeight = "medium",
          color = "on_surface_variant", maxLines = 1, maxWidth = TEXT_W }),
      }),
    })),
    button("play", status(p) == "Playing" and "player-pause" or "player-play", "toggle"),
    button("next", "player-skip-forward", "next"),
  }))
end

-- The shell holds the player state in memory, so looking at it is free; the
-- card is only drawn again when something it shows has changed
local last = ""
function update()
  noctalia.setUpdateInterval(700)
  local p = noctalia.mediaPlayer()
  local now = p and table.concat({ p.title, status(p), p.artUrl, table.concat(p.artists or {}, ",") }, "|") or ""
  if now ~= last then
    last = now
    render()
  end
end

function onScroll(_axis, steps, startsGesture)
  if startsGesture then send(steps > 0 and "next" or "previous") end
end

render()
