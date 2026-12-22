--!nonstrict
-- Album covers: a local file as it is, a remote one downloaded once. Only the
-- newest few are kept.

local Art = {}
local KEEP = 6
local loading = {}

local function prune(dir)
  local covers = {}
  for _, f in ipairs(noctalia.listDir(dir) or {}) do
    local name = f:match("([^/]+)$")
    if name and name:match("^art%-%w+%.jpg$") then
      local info = noctalia.fileInfo(dir .. "/" .. name)
      covers[#covers + 1] = { name = name, at = info and info.mtime or 0 }
    end
  end
  table.sort(covers, function(a, b) return a.at > b.at end)
  for i = KEEP + 1, #covers do noctalia.removeFile(dir .. "/" .. covers[i].name) end
end

-- The cover's path, or nil while it loads; onReady runs once it is there
function Art.path(url, onReady)
  if url:sub(1, 7) == "file://" then return noctalia.string.urlDecode(url:sub(8)) end
  if url:sub(1, 8) ~= "https://" then return nil end
  local dir = noctalia.pluginDataDir()
  local id = url:match("([%w]+)[^/%w]*$")
  if not dir or not id then return nil end
  local dest = dir .. "/art-" .. id .. ".jpg"
  if noctalia.fileExists(dest) and not loading[dest] then return dest end
  if not loading[dest] then
    loading[dest] = true
    noctalia.download(url, dest, function(ok)
      loading[dest] = nil
      if ok then
        prune(dir)
        onReady()
      end
    end)
  end
  return nil
end

return Art
