--!nonstrict
-- Quick settings: six tiles, two sliders, media, battery.
--
-- A tile toggles; its chevron (or a tile with nothing to toggle) opens the
-- full panel. State comes from bin/dock-status on open and every 3 s while
-- open. A change shows at once and holds until a read agrees or 4 s pass.

local DIR = noctalia.pluginDir() or noctalia.expandPath("~/.local/share/noctalia-plugins/dock")
local AWAKECTL = noctalia.expandPath("~/.local/share/noctalia-plugins/rog-helper/bin/awakectl")
local HOLD_MS = 4000

local st, held = {}, {}
local isOpen, ticks, hover, gen = false, 0, "", 0
local art = { url = "", path = nil }
local render

local function val(k)
  local h = held[k]
  return h and h.v or st[k]
end

local function read()
  gen = gen + 1
  local mine = gen
  noctalia.runAsync({ DIR .. "/bin/dock-status" }, function(res)
    if mine ~= gen or not isOpen then return end
    local t = {}
    for line in (res.stdout or ""):gmatch("[^\n]+") do
      local k, v = line:match("^(%w+)=(.*)$")
      if k then t[k] = v end
    end
    st = t
    for k, h in pairs(held) do
      if t[k] == h.v or noctalia.nowMs() > h.untilMs then held[k] = nil end
    end
    render()
  end, 6000)
end

local function set(k, v, argv)
  held[k] = { v = v, untilMs = noctalia.nowMs() + HOLD_MS }
  render()
  noctalia.runAsync(argv, function() read() end, 15000)
end

-- Sliders: one command at a time, and the newest value wins, so a drag never
-- queues up a process per pixel.
local sliding = {}
local function slide(k, v, argv)
  held[k] = { v = v, untilMs = noctalia.nowMs() + HOLD_MS }
  render()
  if sliding[k] then sliding[k] = argv return end
  sliding[k] = true
  local function go(cmd)
    noctalia.runAsync(cmd, function()
      local nextCmd = sliding[k]
      if type(nextCmd) == "table" then sliding[k] = true; go(nextCmd) else sliding[k] = nil end
    end, 3000)
  end
  go(argv)
end

local function open(id, context)
  local argv = { "noctalia", "msg", "panel-open", id }
  if context then argv[#argv + 1] = context end
  noctalia.runAsync(argv)
end

local function onHover(id)
  return function(state)
    if state == "true" then hover = id elseif hover == id then hover = "" end
    render()
  end
end

-- ── pieces ───────────────────────────────────────────────────────────────────

local function tile(o)
  local fg = o.on and "on_primary" or "on_surface"
  local lit = hover == o.id or hover == o.id .. ":more"
  local kids = {
    ui.glyph({ name = o.glyph, size = 20, color = fg }),
    ui.column({ key = o.id .. ":text", flexGrow = 1, gap = 0, justify = "center" }, {
      ui.label({ text = o.label, fontSize = 13, fontWeight = "semibold", color = fg, maxLines = 1 }),
      ui.label({ text = o.sub, fontSize = 11, color = o.on and "on_primary/0.75" or "on_surface_variant", maxLines = 1 }),
    }),
  }
  if o.more then
    kids[#kids + 1] = ui.row({ key = o.id .. ":more", width = 26, height = 36, radius = 9, align = "center", justify = "center",
      fill = hover == o.id .. ":more" and (fg .. "/0.14") or (fg .. "/0.001"), onClick = o.more, onHover = onHover(o.id .. ":more") }, {
      ui.glyph({ name = "chevron-right", size = 15, color = fg, opacity = 0.7 }),
    })
  end
  return ui.row({
    key = o.id, flexGrow = 1, width = 151, height = 54, paddingH = 12, gap = 10, radius = 15, align = "center",
    fill = o.on and (lit and "primary/0.9" or "primary") or (lit and "surface_container_highest" or "surface_container_high"),
    onHover = onHover(o.id),
    onClick = function() if hover ~= o.id .. ":more" then o.click() end end,
  }, kids)
end

local function pair(key, a, b) return ui.row({ key = key, gap = 10 }, { a, b }) end

local function slider(o)
  return ui.row({ key = o.id, height = 32, gap = 12, align = "center" }, {
    ui.row({ key = o.id .. ":icon", width = 28, height = 28, radius = 9, align = "center", justify = "center",
      fill = hover == o.id and "on_surface/0.08" or "on_surface/0.001", onHover = o.click and onHover(o.id) or nil, onClick = o.click }, {
      ui.glyph({ name = o.glyph, size = 19, color = "on_surface" }),
    }),
    ui.slider({ key = o.id .. ":bar", flexGrow = 1, min = 0, max = 100, step = 1, value = o.value, onChange = o.change }),
    ui.label({ key = o.id .. ":n", width = 30, textAlign = "end", fontSize = 12, color = "on_surface_variant",
      text = string.format("%d", o.value) }),
  })
end

local function iconButton(id, glyph, tip, click, strong)
  return ui.row({ key = id, width = 34, height = 34, radius = 11, align = "center", justify = "center", tooltip = tip,
    fill = hover == id and "on_surface/0.1" or "on_surface/0.001", onHover = onHover(id), onClick = click }, {
    ui.glyph({ name = glyph, size = strong and 21 or 18, color = "on_surface" }),
  })
end

-- Album art: a local file as it is, a remote one downloaded once per track
local function artPath(url)
  if url == art.url then return art.path end
  art.url, art.path = url, nil
  if url:sub(1, 7) == "file://" then
    art.path = noctalia.string.urlDecode(url:sub(8))
  elseif url:sub(1, 8) == "https://" then
    local dir = noctalia.pluginDataDir()
    local dest = dir and (dir .. "/art-" .. (url:match("([%w]+)$") or "cover") .. ".jpg")
    if dest and noctalia.fileExists(dest) then
      art.path = dest
    elseif dest then
      for _, f in ipairs(noctalia.listDir(dir) or {}) do -- keep only the current cover
        local name = f:match("([^/]+)$")
        if name and name:match("^art%-%w+%.jpg$") then noctalia.removeFile(dir .. "/" .. name) end
      end
      noctalia.download(url, dest, function(ok)
        if ok and art.url == url then
          art.path = dest
          if isOpen then render() end
        end
      end)
    end
  end
  return art.path
end

local function media()
  local p = noctalia.mediaPlayer()
  if not p or p.title == "" then return nil end
  local function send(action)
    return function() noctalia.runAsync({ "noctalia", "msg", "media", action }, function() render() end, 3000) end
  end
  local path = artPath(p.artUrl or "")
  return ui.row({ key = "media", height = 62, paddingH = 10, gap = 10, radius = 15, align = "center", fill = "surface_container_high" }, {
    path and ui.image({ key = "media:art", path = path, width = 42, height = 42, radius = 9, fit = "cover" })
      or ui.row({ key = "media:noart", width = 42, height = 42, radius = 9, align = "center", justify = "center", fill = "on_surface/0.08" }, {
        ui.glyph({ name = "music", size = 19, color = "on_surface_variant" }) }),
    ui.column({ key = "media:text", flexGrow = 1, gap = 1, justify = "center" }, {
      ui.label({ text = p.title, fontSize = 13, fontWeight = "semibold", maxLines = 1 }),
      ui.label({ text = table.concat(p.artists or {}, ", "), fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
    }),
    iconButton("prev", "player-skip-back", "Previous", send("previous")),
    iconButton("play", p.status == "Playing" and "player-pause" or "player-play", nil, send("toggle"), true),
    iconButton("next", "player-skip-forward", "Next", send("next")),
  })
end

-- ── the panel ────────────────────────────────────────────────────────────────

local PERF = {
  quiet = { "Silent", "leaf" }, ["low-power"] = { "Silent", "leaf" },
  balanced = { "Balanced", "scale" }, performance = { "Turbo", "gauge" },
}

local function battery()
  local pct = tonumber(st.bat)
  if not pct then return "" end
  local text = pct .. "%"
  local mins = tonumber(st.mins)
  if st.batst == "Charging" then return text .. ", charging" end
  if st.batst ~= "Discharging" then return text .. ", plugged in" end
  if mins and mins < 60 * 40 then text = text .. ", " .. (mins < 60 and mins .. " min" or math.floor(mins / 60 + 0.5) .. " h") .. " left" end
  return text
end

render = function()
  if not isOpen then return end
  local wifi, bt = val("wifi") == "enabled", val("bt") == "yes"
  local dnd, awake = val("dnd") == "on", val("awake") ~= nil and val("awake") ~= "none"
  local muted = val("mute") == "yes"
  local perf = PERF[st.perf or ""] or { "Power", "gauge" }
  local vol = math.floor((tonumber(val("vol")) or 0) * 100 + 0.5)
  local cur, max = (val("light") or ""):match("^(%d+) (%d+)$")
  local light = cur and math.floor(tonumber(cur) / tonumber(max) * 100 + 0.5) or nil

  local kids = {
    pair("r1",
      tile({ id = "wifi", glyph = wifi and "wifi" or "wifi-off", label = "Wi-Fi", on = wifi,
        sub = not wifi and "Off" or (st.ssid or "Not connected"),
        click = function() set("wifi", wifi and "disabled" or "enabled", { "nmcli", "radio", "wifi", wifi and "off" or "on" }) end,
        more = function() open("ishaan/pond-panels:wifi") end }),
      tile({ id = "bt", glyph = bt and "bluetooth" or "bluetooth-off", label = "Bluetooth", on = bt,
        sub = not bt and "Off" or (st.btdev or "On"),
        click = function() set("bt", bt and "no" or "yes", { "noctalia", "msg", bt and "bluetooth-disable" or "bluetooth-enable" }) end,
        more = function() open("ishaan/pond-panels:bluetooth") end })),
    pair("r2",
      tile({ id = "perf", glyph = perf[2], label = perf[1], sub = "Power", on = perf[1] == "Silent",
        click = function() open("ishaan/rog-helper:panel") end, more = function() open("ishaan/rog-helper:panel") end }),
      tile({ id = "dnd", glyph = dnd and "bell-off" or "bell", label = "Focus", sub = dnd and "Notifications off" or "Off", on = dnd,
        click = function() set("dnd", dnd and "off" or "on", { "noctalia", "msg", "notification-dnd-set", dnd and "off" or "on" }) end })),
    pair("r3",
      tile({ id = "ts", glyph = "network", label = "Tailscale", sub = st.ts == "Running" and "Connected" or "Disconnected",
        on = st.ts == "Running",
        click = function() open("ishaan/tailscale:panel") end, more = function() open("ishaan/tailscale:panel") end }),
      tile({ id = "awake", glyph = "coffee", label = "Awake", sub = awake and "On" or "Off", on = awake,
        click = function() set("awake", awake and "none" or "screen", { AWAKECTL, "toggle" }) end,
        more = function() open("ishaan/rog-helper:panel", "sleep") end })),
    ui.spacer({ key = "g1", height = 2, flexGrow = 0 }),
    slider({ id = "vol", glyph = muted and "volume-off" or "volume", value = vol,
      click = function() set("mute", muted and "no" or "yes", { "wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", muted and "0" or "1" }) end,
      change = function(v)
        slide("vol", string.format("%.2f", tonumber(v) / 100), { "wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", string.format("%d%%", tonumber(v)) })
      end }),
  }
  if light then
    kids[#kids + 1] = slider({ id = "light", glyph = "sun", value = light, change = function(v)
      local n = math.max(1, math.floor(tonumber(v) + 0.5)) -- never a black screen
      slide("light", string.format("%d %s", math.floor(n / 100 * tonumber(max) + 0.5), max), { "brightnessctl", "-q", "set", n .. "%" })
    end })
  end
  kids[#kids + 1] = media()
  kids[#kids + 1] = ui.row({ key = "foot", height = 34, gap = 2, align = "center" }, {
    ui.row({ key = "bat", height = 34, paddingH = 8, radius = 11, align = "center", flexGrow = 1, onHover = onHover("bat"),
      fill = hover == "bat" and "on_surface/0.08" or "on_surface/0.001", onClick = function() open("ishaan/pond-panels:battery") end }, {
      ui.label({ text = battery(), fontSize = 12, fontWeight = "medium", color = "on_surface_variant", maxLines = 1 }) }),
    iconButton("mode", st.desktop == "on" and "app-window" or "layout-dashboard",
      st.desktop == "on" and "Switch to tiling" or "Switch to floating windows", function()
        noctalia.runAsync({ "hyprctl", "eval", "DesktopMode.toggle()" }, function() read() end, 5000) end),
    iconButton("clip", "clipboard", "Clipboard", function() open("clipboard") end),
    iconButton("settings", "settings", "Settings", function() panel.close(); noctalia.runAsync({ "noctalia", "msg", "settings-open" }) end),
    iconButton("power", "power", "Power", function() open("session") end),
  })
  panel.render(ui.column({ key = "root", gap = 10 }, kids))
end

function onOpen()
  isOpen, ticks, hover, held = true, 0, "", {}
  render()
  read()
  panel.setWantsSecondTicks(true)
end

function onClose()
  isOpen = false
  gen = gen + 1
  panel.setWantsSecondTicks(false)
end

function update()
  if not isOpen then return end
  ticks = ticks + 1
  if ticks % 3 == 0 then read() end
end
