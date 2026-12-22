--!nonstrict
-- Shell calls shared by the dock and its menu: pins, launching, windows.

local Model = require("./model.luau")
local Shell = {}

local PINS = (noctalia.pluginDataDir() or noctalia.expandPath("~/.local/state/noctalia")) .. "/pins.json"

function Shell.pins()
  local s = noctalia.readFile(PINS)
  local t = s and noctalia.json.decode(s) or nil
  return type(t) == "table" and t or Model.DEFAULT_PINS
end

function Shell.setPins(pins)
  noctalia.writeFile(PINS, noctalia.json.encode(pins) or "[]")
  noctalia.state.set("dock.pins", noctalia.nowMs()) -- every dock re-reads
end

function Shell.launch(id)
  noctalia.runAsync({ "uwsm", "app", "--", id .. ".desktop" }, function(res)
    if res.exitCode ~= 0 then noctalia.runAsync({ "gtk-launch", id }) end
  end, 10000)
end

local function eval(code) noctalia.runAsync({ "hyprctl", "eval", code }) end

-- addresses come from hyprctl; checked anyway, as they end up inside Lua code
local function ok(address) return type(address) == "string" and address:match("^0x%x+$") ~= nil end

function Shell.focus(address)
  if ok(address) then eval(`hl.dispatch(hl.dsp.focus(\{ window = "address:{address}" }))`) end
end

function Shell.close(address)
  if ok(address) then eval(`hl.dispatch(hl.dsp.window.close(\{ window = "address:{address}" }))`) end
end

function Shell.minimise(address)
  if ok(address) then eval(`DesktopMode.minimise(hl.get_window("address:{address}"))`) end
end

function Shell.desktop(n)
  eval(`hl.dispatch(hl.dsp.focus(\{ workspace = {math.floor(n)} }))`)
end

return Shell
