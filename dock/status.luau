--!nonstrict
-- One button for Wi-Fi, sound and battery; click opens quick settings, scroll
-- changes the volume. The sound server and NetworkManager push their changes
-- (pactl subscribe, nmcli monitor); the battery is read every 30 s, and at once
-- when the charger is plugged in or out ([hooks] send "refresh").

local Edge = require("./edge.luau")
local Shell = require("./shell.luau")

local PANEL = "ishaan/dock:quick"
local BAT_MS = 30000

local hover = false
local st = { vol = nil, mute = false, wifi = nil, pct = nil, charging = false }

local function volGlyph()
  if st.mute or st.vol == 0 then return "volume-off" end
  return (st.vol or 100) < 50 and "volume-2" or "volume"
end

local function wifiGlyph()
  if st.wifi == nil then return "wifi-off" end
  return st.wifi >= 66 and "wifi" or (st.wifi >= 33 and "wifi-2" or "wifi-1")
end

local function batGlyph()
  if st.charging then return "battery-charging" end
  local p = st.pct or 100
  return p >= 80 and "battery-4" or p >= 55 and "battery-3" or p >= 30 and "battery-2" or p >= 10 and "battery-1" or "battery"
end

local function render()
  local low = st.pct and st.pct <= 10 and not st.charging
  local kids = {
    ui.glyph({ key = "wifi", name = wifiGlyph(), size = 17, color = "on_surface" }),
    ui.glyph({ key = "vol", name = volGlyph(), size = 17, color = "on_surface" }),
  }
  if st.pct then
    kids[#kids + 1] = ui.row({ key = "bat", gap = 3, align = "center" }, {
      ui.glyph({ key = "bat:g", name = batGlyph(), size = 18, color = low and "error" or "on_surface" }),
      ui.label({ key = "bat:n", text = st.pct .. "%", fontSize = 12, fontWeight = "medium", color = low and "error" or "on_surface" }),
    })
  end
  barWidget.render(Edge.seat({
    key = "root",
    onHover = function(s) hover = s == "true"; render() end,
    onClick = function() noctalia.togglePanel(PANEL) end,
  }, ui.row({ key = "tile", height = Edge.H, paddingH = 10, gap = 9, radius = Edge.RADIUS, align = "center", fill = Edge.fill(hover) }, kids)))
end

-- Bursts of events become one read, 80 ms after the first
local function debounced(argv, apply)
  local queued = false
  return function()
    if queued then return end
    queued = true
    noctalia.runAsync({ "sh", "-c", "sleep 0.08; " .. argv }, function(res)
      queued = false
      apply(res.stdout or "")
      render()
    end, 4000)
  end
end

local readVolume = debounced("wpctl get-volume @DEFAULT_AUDIO_SINK@", function(out)
  local v = tonumber(out:match("([%d%.]+)"))
  st.vol = v and math.floor(v * 100 + 0.5) or nil
  st.mute = out:find("MUTED", 1, true) ~= nil
end)

local readWifi = debounced("nmcli -t -f IN-USE,SIGNAL dev wifi list --rescan no | sed -n 's/^\\*://p'", function(out)
  st.wifi = tonumber(out:match("%d+"))
end)

local function readBattery()
  for _, n in ipairs({ "BAT0", "BAT1", "BATT" }) do
    local dir = "/sys/class/power_supply/" .. n
    local p = noctalia.readFile(dir .. "/capacity")
    if p then
      st.pct = tonumber(p:match("%d+"))
      st.charging = (noctalia.readFile(dir .. "/status") or ""):match("^Charging") ~= nil
      return
    end
  end
end

function update()
  noctalia.setUpdateInterval(BAT_MS)
  readBattery()
  readWifi() -- signal strength drifts without an event
  render()
end

function onScroll(axis, steps)
  if axis ~= "vertical" then return end
  noctalia.runAsync(Shell.msg(steps < 0 and "volume-up" or "volume-down"))
end

function onIpc(event)
  if event == "refresh" then readBattery(); render() end
end

noctalia.runStream("LC_ALL=C exec pactl subscribe", function(line)
  if line:find("on sink #", 1, true) or line:find("on server", 1, true) then readVolume() end
end)
noctalia.runStream("LC_ALL=C exec nmcli monitor", function() readWifi() end)

readBattery()
render()
readVolume()
readWifi()
