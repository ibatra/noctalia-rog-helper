--!nonstrict
-- What the dock shows and what a click does, with no drawing and no shell
-- calls. Kept to the Lua 5.4 subset of Luau so tests/model.lua can load it.

local Model = {}

Model.DESKTOPS = 3 -- always shown; more appear while they exist

Model.DEFAULT_PINS = {
  "org.kde.dolphin", "google-chrome", "com.anthropic.Claude",
  "spotify-launcher", "com.mitchellh.ghostty", "code-oss",
}

-- Does a window of this class belong to the desktop entry id? Most match by
-- name; some launchers start an app under another one (spotify-launcher), and
-- some apps drop the reverse-DNS prefix (org.kde.dolphin -> dolphin).
function Model.matches(id, class)
  id, class = (id or ""):lower(), (class or ""):lower()
  if id == "" or class == "" then return false end
  if id == class then return true end
  if (id:gsub("%-launcher$", "")) == class then return true end
  return id:match("([^.]+)$") == class or class:match("([^.]+)$") == id
end

-- clients: `hyprctl clients -j`. Returns items in dock order:
--   { id, pinned, windows = { { address, title, ws, minimised, order } },
--     here, away, focused }
-- windows run from most to least recently used.
function Model.items(clients, pins, activeWs, focused)
  local items = {}
  for _, id in ipairs(pins) do
    items[#items + 1] = { id = id, pinned = true, windows = {} }
  end
  local open = {}
  for _, c in ipairs(clients) do
    if c.mapped ~= false and (c.class or "") ~= "" then open[#open + 1] = c end
  end
  -- unpinned apps keep the order they were opened in: stableId only grows
  table.sort(open, function(a, b) return tostring(a.stableId or a.address) < tostring(b.stableId or b.address) end)
  for _, c in ipairs(open) do
    local item
    for _, it in ipairs(items) do
      if Model.matches(it.id, c.class) then item = it; break end
    end
    if not item then
      item = { id = c.class, pinned = false, windows = {} }
      items[#items + 1] = item
    end
    -- special workspaces (the scratchpad holds minimised windows) have a
    -- negative id, or none at all on Hyprland 0.57
    local ws = c.workspace and c.workspace.id or -1
    item.windows[#item.windows + 1] = {
      address = c.address, title = c.title or "", ws = ws, minimised = ws < 0,
      order = c.focusHistoryID or 0,
    }
    if ws == activeWs then item.here = true else item.away = true end
    if c.address == focused then item.focused = true end
  end
  for _, it in ipairs(items) do
    table.sort(it.windows, function(a, b) return a.order < b.order end)
  end
  return items
end

-- What a left click on an item does:
--   "launch" | "minimise", address | "focus", address
-- Like Windows: a click on the focused app minimises it, or steps through its
-- windows when it has several.
function Model.click(item, focused)
  local w = item.windows
  if #w == 0 then return "launch" end
  if not item.focused then return "focus", w[1].address end
  if #w == 1 then return "minimise", w[1].address end
  return "focus", w[#w].address
end

-- Desktop numbers to draw: 1..DESKTOPS, plus any other open numbered one
function Model.desktops(workspaces, activeWs)
  local seen, list = {}, {}
  local function add(n)
    if type(n) == "number" and n > 0 and not seen[n] then
      seen[n] = true
      list[#list + 1] = n
    end
  end
  for n = 1, Model.DESKTOPS do add(n) end
  for _, w in ipairs(workspaces) do add(w.id) end
  add(activeWs)
  table.sort(list)
  return list
end

-- One Hyprland event -> what it changes: "workspace", id | "focus", address |
-- "windows" (read the lists again) | nil
local STALE = {
  openwindow = true, closewindow = true, movewindowv2 = true, focusedmonv2 = true,
  createworkspacev2 = true, destroyworkspacev2 = true, configreloaded = true,
}
function Model.event(name, data)
  data = tostring(data or "")
  if name == "workspacev2" then return "workspace", tonumber(data:match("^(%-?%d+)")) end
  if name == "activewindowv2" then
    local a = data:match("^%x+$")
    return "focus", a and ("0x" .. a) or ""
  end
  if STALE[name] then return "windows" end
  return nil
end

-- pins with id added at the end or taken out
function Model.togglePin(pins, id)
  local out, found = {}, false
  for _, p in ipairs(pins) do
    if Model.matches(p, id) then found = true else out[#out + 1] = p end
  end
  if not found then out[#out + 1] = id end
  return out
end

return Model
