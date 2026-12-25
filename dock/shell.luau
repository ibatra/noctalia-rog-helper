--!nonstrict
-- Shell calls shared by the dock and its menu: pins, launching, windows.

local Model = require("./model.luau")
local Shell = {}

-- argv for a shell command. bin/nmsg.c, when built, answers in 1.4 ms;
-- `noctalia msg` starts the whole shell binary each time (55 ms).
local NMSG = noctalia.expandPath("~/.local/bin/nmsg")
function Shell.msg(...)
  if noctalia.fileExists(NMSG) then return { NMSG, ... } end
  return { "noctalia", "msg", ... }
end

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

-- The launcher turns into the app, so the app must outlive this command: run as
-- a plain child it was killed when the shell's time limit ran out, and the
-- failure then opened a second copy. setsid -f hands it off and returns at once.
function Shell.launch(id)
  noctalia.runAsync({ "sh", "-c",
    'if command -v uwsm-app >/dev/null; then set -- uwsm-app -- "$1.desktop"; else set -- gtk-launch "$1"; fi; exec setsid -f "$@" </dev/null >/dev/null 2>&1',
    "launch", id }, nil, 10000)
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
