-- Headless tests for model.luau, run under plain Lua 5.4:
--   lua dock/tests/model.lua
local dir = arg[0]:match("^(.*)/tests/") or "dock"
local M = assert(loadfile(dir .. "/model.luau"))()
local pass, fail = 0, 0
local function eq(name, want, got)
  if want == got then pass = pass + 1 else
    fail = fail + 1; print(("FAIL %s\n  want: %s\n  got:  %s"):format(name, tostring(want), tostring(got))) end
end
local function win(addr, class, ws, order, id)
  return { address = addr, class = class, title = class, workspace = { id = ws }, focusHistoryID = order, stableId = id }
end

eq("same name", true, M.matches("google-chrome", "google-chrome"))
eq("launcher suffix", true, M.matches("spotify-launcher", "spotify"))
eq("reverse DNS", true, M.matches("org.kde.dolphin", "dolphin"))
eq("case", true, M.matches("com.anthropic.Claude", "com.anthropic.claude"))
eq("different apps", false, M.matches("code-oss", "code"))
eq("no class", false, M.matches("code-oss", ""))

local pins = { "org.kde.dolphin", "spotify-launcher" }
local clients = {
  win("0x3", "steam", 2, 2, "3"), win("0x1", "org.kde.dolphin", 1, 0, "1"),
  win("0x2", "spotify", -99, 3, "2"), win("0x4", "org.kde.dolphin", 2, 1, "4"),
}
local it = M.items(clients, pins, 1, "0x1")
eq("pins first, then the rest", "org.kde.dolphin,spotify-launcher,steam", it[1].id .. "," .. it[2].id .. "," .. it[3].id)
eq("on this desktop", true, it[1].here)
eq("and on another", true, it[1].away)
eq("focused", true, it[1].focused)
eq("minimised is away, not here", nil, it[2].here)
eq("minimised is marked", true, it[2].windows[1].minimised)
local sp = win("0x9", "steam", nil, 0, "9"); sp.workspace = { type = "special", name = "special:special" }
eq("minimised without a desktop id (Hyprland 0.57)", true, M.items({ sp }, {}, 1, "")[1].windows[1].minimised)
eq("unpinned", false, it[3].pinned)
eq("most recent window first", "0x1", it[1].windows[1].address)

local function click(item, f) local a, b = M.click(item, f); return a .. ":" .. (b or "") end
eq("two windows, focused: step to the other", "focus:0x4", click(it[1], "0x1"))
eq("minimised: bring back", "focus:0x2", click(it[2], "0x1"))
eq("not running: launch", "launch:", click(M.items({}, pins, 1, "")[1], ""))
eq("one window, focused: minimise", "minimise:0x3", click(M.items({ clients[1] }, {}, 2, "0x3")[1], "0x3"))

eq("three desktops when idle", "1,2,3", table.concat(M.desktops({}, 1), ","))
eq("extra ones show, special ones don't", "1,2,3,5", table.concat(M.desktops({ { id = 5 }, { id = -99 }, { id = 2 } }, 1), ","))

local function ev(n, d) local a, b = M.event(n, d); return tostring(a) .. ":" .. tostring(b) end
eq("workspace event", "workspace:2", ev("workspacev2", "2,2"))
eq("focus event", "focus:0x55ab", ev("activewindowv2", "55ab"))
eq("focus lost", "focus:", ev("activewindowv2", ""))
eq("window opened", "windows:nil", ev("openwindow", "55ab,1,steam,Steam"))
eq("title changes are ignored", "nil:nil", ev("windowtitlev2", "55ab,x"))

eq("pin", "a,b", table.concat(M.togglePin({ "a" }, "b"), ","))
eq("unpin by class", "a", table.concat(M.togglePin({ "a", "spotify-launcher" }, "spotify"), ","))

print(("%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0)
