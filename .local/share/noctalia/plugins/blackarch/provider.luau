--!nonstrict
-- BlackArch launcher provider. Reads the tool index blackarch-launchers caches
-- (~/.local/share/blackarch/tools.tsv: <tool>\t<groups>\t<binary> per line),
-- lists every installed BlackArch tool under the `/ba` prefix, and runs the
-- chosen one in a held kitty window. The category filter bar comes from the
-- [[launcher_provider.category]] chips in plugin.toml; a tool is tagged with the
-- first of its groups that maps to a chip.

local function cachePath()
  local data = noctalia.getenv("XDG_DATA_HOME")
  if not data or data == "" then
    data = (noctalia.getenv("HOME") or "") .. "/.local/share"
  end
  return data .. "/blackarch/tools.tsv"
end

-- Parsed rows: { tool, groups, bin, cat }. Loaded at start and re-read each
-- time the launcher opens (see onQuery).
local ALL = {}

-- Tabler glyph per BlackArch group, so a tool carries its category's icon
-- instead of a bare terminal. Keys are the raw group shorts (t.cat); keep in
-- lockstep with the [[launcher_provider.category]] glyphs in plugin.toml.
local CATEGORY_GLYPH = {
  ai = "brain",
  ["anti-forensic"] = "eraser",
  automation = "robot",
  automobile = "car",
  backdoor = "door",
  binary = "binary",
  bluetooth = "bluetooth",
  ["code-audit"] = "file-search",
  config = "settings",
  cracker = "key",
  crypto = "lock",
  database = "database",
  debugger = "stethoscope",
  decompiler = "file-code",
  defensive = "shield-check",
  disassembler = "puzzle",
  dos = "flame",
  drone = "drone",
  exploitation = "bomb",
  fingerprint = "fingerprint",
  firmware = "cpu",
  forensic = "fingerprint",
  fuzzer = "bug",
  gpu = "components",
  hardware = "server",
  honeypot = "fish-hook",
  ids = "shield-search",
  keylogger = "keyboard",
  malware = "virus",
  misc = "box",
  mobile = "device-mobile",
  networking = "network",
  nfc = "nfc",
  packer = "package",
  proxy = "arrows-exchange",
  radio = "radio",
  recon = "binoculars",
  reversing = "transform",
  scanner = "radar",
  sniffer = "eye",
  social = "users",
  spoof = "mask",
  stego = "photo",
  ["threat-model"] = "sitemap",
  tunnel = "route",
  unpacker = "package-import",
  voip = "phone",
  webapp = "world-www",
  windows = "brand-windows",
  wireless = "wifi",
  wordlist = "list",
}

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
  if text == "" or #ALL == 0 then
    -- An empty query is the launcher opening: re-read the index then, so tools
    -- installed since (and a rerun of blackarch-launchers) show without
    -- reloading Noctalia. Also covers a cache not yet built on first open.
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
        glyph = CATEGORY_GLYPH[t.cat] or "terminal-2",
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
  -- Hold the window open after the tool exits so its output stays readable.
  -- argv form (no shell parsing) since the binary comes from the cache.
  noctalia.runAsync({ "kitty", "--hold", "-e", id })
end
