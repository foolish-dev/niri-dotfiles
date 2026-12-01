--!nonstrict
-- BlackArch launcher provider. Reads the tool index blackarch-launchers caches
-- (~/.local/share/blackarch/tools.tsv: <tool>\t<groups>\t<binary> per line),
-- lists every installed BlackArch tool under the `/ba` prefix, and runs the
-- chosen one in a held ghostty window. The category filter bar comes from the
-- [[launcher_provider.category]] chips in plugin.toml; a tool is tagged with the
-- first of its groups that maps to a chip.

local function cachePath()
  local data = noctalia.getenv("XDG_DATA_HOME")
  if not data or data == "" then
    data = (noctalia.getenv("HOME") or "") .. "/.local/share"
  end
  return data .. "/blackarch/tools.tsv"
end

-- Parsed rows: { tool, groups, bin, cat }. Loaded once; reloaded lazily if the
-- cache was still being built on first open.
local ALL = {}

local function loadRows()
  ALL = {}
  local content = noctalia.readFile(cachePath())
  if not content then
    return
  end
  for line in content:gmatch("[^\n]+") do
    local tool, groups, bin = line:match("^([^\t]+)\t([^\t]*)\t([^\t]+)$")
    if tool and bin then
      -- first group (raw short); plugin.toml declares a chip for every group,
      -- so this always matches a filter-bar label.
      local cat = groups:match("^([^,]+)")
      table.insert(ALL, { tool = tool, groups = groups, bin = bin, cat = cat })
    end
  end
end

loadRows()

function onQuery(query)
  local text = noctalia.string.trim(query):lower()
  if #ALL == 0 then
    -- cache may not have been built yet; try once more, then guide the user.
    loadRows()
  end
  if #ALL == 0 then
    launcher.setResults(query, {
      {
        id = "",
        title = "No BlackArch tools indexed",
        subtitle = "run blackarch-launchers (or install BlackArch tools), then reopen",
        glyph = "alert-triangle",
      },
    })
    return
  end

  local rows = {}
  for _, t in ipairs(ALL) do
    if text == "" or t.tool:lower():find(text, 1, true) or t.groups:lower():find(text, 1, true) then
      rows[#rows + 1] = {
        id = t.bin,
        title = t.tool,
        subtitle = t.groups,
        glyph = "terminal-2",
        category = t.cat,
      }
    end
  end
  launcher.setResults(query, rows)
end

function onActivate(id)
  if id == nil or id == "" then
    return
  end
  -- Hold the window open after the tool exits so its output stays readable,
  -- matching the blackarch.desktop / blackarch-menu behaviour. argv form (no
  -- shell parsing) since the binary comes from the cache.
  noctalia.runAsync({ "ghostty", "--wait-after-command=true", "-e", id })
end
