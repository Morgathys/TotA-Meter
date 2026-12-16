-- TotA Meter: shared helpers and settings.
-- Every local starts with an explicit value: some MoonSharp builds were seen
-- to keep an old value in a bare `local x`.

TotaMeter = TotaMeter or {}
local M = TotaMeter

M.VERSION = "1.7.3"

-- Slash commands (owner, 2026-10-30: /tota instead of /totameter), listed in
-- the Setup tab and in the game's /help.
M.CMD = "tota"
M.COMMAND_LIST = {
  { "/tota", "Open or close the TotA Meter window" },
  { "/tota export", "Open the Export tab (codes for Tools of the Avatar)" },
  { "/tota setup", "Open this Setup tab" },
  { "/tota hud", "Show or hide the HUD" },
  { "/tota weather", "The weather and wind now, and every condition TotA Meter has seen" },
  { "/tota debug", "Check that the meter receives and counts your combat lines" },
  { "/tota errors", "List the errors caught since the last reload" },
  { "/tota errors clear", "Forget the recorded errors" },
}
M.SLUG = "tota-meter"

-- The gauge icon shipped with the package (store icon: icon.png).
M.ICON_FILE = M.SLUG .. "/meter-48.png"
local iconTexture = nil
function M.Icon()
  if iconTexture == nil then
    local ok, tex = pcall(ShroudLoadTexture, M.ICON_FILE)
    iconTexture = (ok and type(tex) == "number") and tex or -1
  end
  return iconTexture >= 0 and iconTexture or nil
end

-- Metric icons (owner, 2026-10-28): one picture, 12 frames of 64 px side by
-- side, shown one at a time with uv (a package may ship 12 pictures at most).
M.SHEET_FILE = M.SLUG .. "/metrics.png"
M.SHEET = { "dps", "peak", "total", "duration", "crit", "casts", "pet", "missed", "focus", "glancing", "ultraslay", "rune" }
local sheetIndex = {}
for i, n in ipairs(M.SHEET) do sheetIndex[n] = i end
local sheetTexture = nil
function M.Sheet()
  if sheetTexture == nil then
    local ok, tex = pcall(ShroudLoadTexture, M.SHEET_FILE)
    sheetTexture = (ok and type(tex) == "number") and tex or -1
  end
  return sheetTexture >= 0 and sheetTexture or nil
end

-- An icon: { tex, uv = { x, y, w, h }, key }, or nil when the sheet is missing.
function M.MetricIcon(name)
  local tex = M.Sheet()
  local i = sheetIndex[name]
  if not tex or not i then return nil end
  local w = 1 / #M.SHEET
  return { tex = tex, uv = { (i - 1) * w, 0, w, 1 }, key = "m:" .. name }
end

-- Game date and time icons (1.6.0, owner 2026-12-15), the HUD's gear (1.6.1),
-- weather and wind (1.7.0): time.png, 31 frames of 64 px in this order, laid out
-- in a grid of TIME_COLS columns (1.7.2: a texture may be 1024 px a side at most).
M.TIME_SHEET_FILE = M.SLUG .. "/time.png"
M.TIME_SHEET = { "spring", "summer", "autumn", "winter",
  "moon_new", "moon_waxing_crescent", "moon_first_quarter", "moon_waxing_gibbous",
  "moon_full", "moon_waning_gibbous", "moon_third_quarter", "moon_waning_crescent",
  "day", "night", "dawn", "dusk", "clock", "gear",
  "w_clear", "w_partly", "w_cloudy", "w_fog", "w_rain_light", "w_rain_heavy", "w_snow", "w_storm", "w_siege", "w_unknown",
  "wind_calm", "wind_light", "wind_heavy" }
M.TIME_COLS, M.TIME_ROWS = 16, 2
local timeIndex = {}
for i, n in ipairs(M.TIME_SHEET) do timeIndex[n] = i end
local timeTexture = nil
function M.TimeIcon(name)
  if timeTexture == nil then
    local ok, tex = pcall(ShroudLoadTexture, M.TIME_SHEET_FILE)
    timeTexture = (ok and type(tex) == "number") and tex or -1
  end
  local i = timeIndex[name]
  if timeTexture < 0 or not i then return nil end
  local w, h = 1 / M.TIME_COLS, 1 / M.TIME_ROWS
  local col, row = (i - 1) % M.TIME_COLS, math.floor((i - 1) / M.TIME_COLS)
  return { tex = timeTexture, uv = { col * w, row * h, w, h }, key = "t:" .. name }
end

local MOON = {
  New = { "moon_new", "New" }, WaxingCrescent = { "moon_waxing_crescent", "Wax. cres." },
  FirstQuarter = { "moon_first_quarter", "1st qtr" }, WaxingGibbous = { "moon_waxing_gibbous", "Wax. gib." },
  Full = { "moon_full", "Full" }, WaningGibbous = { "moon_waning_gibbous", "Wan. gib." },
  ThirdQuarter = { "moon_third_quarter", "3rd qtr" }, WaningCrescent = { "moon_waning_crescent", "Wan. cres." },
}
local function cap(s) return (string.gsub(s, "^%l", string.upper)) end

-- The game's date and time for the HUD's top line, or nil while the game
-- clock is not ready (ShroudGetGameTime gives zeros and empty strings then).
-- Each part: { icon = <TIME_SHEET name>, text = short text, tip = full text }.
function M.GameTimeInfo()
  if type(ShroudGetGameTime) ~= "function" then return nil end
  local ok, raw = pcall(ShroudGetGameTime)
  if not ok or raw == nil then M.lastGameTime = nil return nil end
  -- 1.6.3: the game hands back an object, not a Lua table (type "userdata"),
  -- so 1.6.2 never read it: copy its fields into a table first.
  local t = {}
  for _, k in ipairs({ "Season", "PeriodOfDay", "MoonPhaseKey", "MoonPhase", "Hour", "Day", "Month", "Year" }) do
    local okK, v = pcall(function() return raw[k] end)
    if okK then t[k] = v end
  end
  M.lastGameTime = t   -- for /tota debug
  -- 1.6.2: ready as soon as any field is filled (1.6.1 also wanted a Year,
  -- which left every icon on its placeholder)
  local filled = (type(t.Season) == "string" and t.Season ~= "") or (type(t.PeriodOfDay) == "string" and t.PeriodOfDay ~= "")
    or (type(t.MoonPhaseKey) == "string" and t.MoonPhaseKey ~= "") or (type(t.Hour) == "number" and t.Hour > 0)
  if not filled then return nil end
  local out = {}
  local season = string.lower(tostring(t.Season or ""))
  local sIcon = string.find(season, "spring") and "spring" or string.find(season, "summer") and "summer"
    or (string.find(season, "autumn") or string.find(season, "fall")) and "autumn" or string.find(season, "winter") and "winter" or nil
  out.season = { icon = sIcon, text = season ~= "" and cap(season) or "-", tip = "Season: " .. (season ~= "" and cap(season) or "unknown") }
  local m = MOON[tostring(t.MoonPhaseKey or "")]
  local moonName = (type(t.MoonPhase) == "string" and t.MoonPhase ~= "") and t.MoonPhase or (m and m[2]) or "-"
  out.moon = { icon = m and m[1] or nil, text = m and m[2] or moonName, tip = "Moon: " .. moonName }
  local period = string.lower(tostring(t.PeriodOfDay or ""))
  local h = (type(t.Hour) == "number" and t.Hour or 0) % 24
  local pIcon
  if string.find(period, "dawn") or string.find(period, "sunrise") then pIcon = "dawn"
  elseif string.find(period, "dusk") or string.find(period, "sunset") or string.find(period, "evening") then pIcon = "dusk"
  elseif string.find(period, "night") or string.find(period, "midnight") then pIcon = "night"
  elseif period ~= "" then pIcon = "day"
  else pIcon = (h >= 6 and h < 20) and "day" or "night" end
  local dayNight = (pIcon == "night") and "Night" or "Day"
  out.period = { icon = pIcon, text = period ~= "" and cap(period) or dayNight, tip = dayNight .. (period ~= "" and (" (" .. cap(period) .. ")") or "") }
  local hh, mm = math.floor(h), math.floor((h % 1) * 60)
  out.clock = { icon = "clock", text = string.format("%02d:%02d", hh, mm),
    tip = string.format("Game time %02d:%02d, day %d of month %d, year %d", hh, mm, t.Day or 0, t.Month or 0, t.Year or 0) }
  return out
end

-- ---------------------------------------------------------------------------
-- Weather and wind (1.7.0, owner 2026-12-15), as the compass shows them:
-- ShroudGetWeather() (API 14) gives weather / weatherKey, wind / windKey
-- ("Calm", "Light", "Heavy") and windToward ("N" .. "NW"), or nil without a sky.
-- The docs do not list the weather keys, so every condition seen is kept
-- (account saved var "weatherSeen") and listed by /tota weather; a key the
-- icons do not know yet shows the "?" cloud.
-- ---------------------------------------------------------------------------

M.weatherSeen = { weather = {}, wind = {} }

function M.LoadWeatherSeen()
  local saved = ShroudGetSavedVar("weatherSeen", "account")
  M.weatherSeen = { weather = {}, wind = {} }
  if type(saved) ~= "table" then return end
  for _, part in ipairs({ "weather", "wind" }) do
    if type(saved[part]) == "table" then
      for k, v in pairs(saved[part]) do
        if type(k) == "string" and type(v) == "string" then M.weatherSeen[part][k] = v end
      end
    end
  end
end

local function rememberWeather(part, key, name)
  if type(key) ~= "string" or key == "" then return end
  if M.weatherSeen[part][key] == nil then
    M.weatherSeen[part][key] = (type(name) == "string" and name ~= "") and name or key
    ShroudSetSavedVar("weatherSeen", M.weatherSeen, "account")
  end
end

-- weather key / name -> icon of time.png
function M.WeatherIcon(key, name)
  local k = string.lower(tostring(key or "") .. " " .. tostring(name or ""))
  local has = function(...) for _, w in ipairs({ ... }) do if string.find(k, w, 1, true) then return true end end return false end
  if has("siege") then return "w_siege" end
  if has("thunder", "storm", "lightning") then return "w_storm" end
  if has("snow", "blizzard", "sleet", "hail") then return "w_snow" end
  if has("precip", "rain", "drizzle", "shower", "downpour") then
    return has("heavy", "downpour", "torrent") and "w_rain_heavy" or "w_rain_light"
  end
  if has("fog", "mist", "haze", "smog") then return "w_fog" end
  if has("partly", "partial", "scattered", "few", "broken") then return "w_partly" end
  if has("cloud", "overcast", "grey", "gray") then return "w_cloudy" end
  if has("clear", "sunny", "fair", "sun") then return "w_clear" end
  return "w_unknown"
end

local WIND_ICON = { calm = "wind_calm", light = "wind_light", heavy = "wind_heavy" }

-- The HUD's weather and wind cells, or nil when the scene has no sky.
function M.WeatherInfo()
  if type(ShroudGetWeather) ~= "function" then return nil end
  local ok, raw = pcall(ShroudGetWeather)
  if not ok or raw == nil then M.lastWeather = nil return nil end
  local w = {}   -- the game may hand back an object: read each field with care
  for _, k in ipairs({ "weather", "weatherKey", "wind", "windKey", "windToward" }) do
    local okK, v = pcall(function() return raw[k] end)
    if okK and type(v) == "string" then w[k] = v end
  end
  M.lastWeather = w
  rememberWeather("weather", w.weatherKey, w.weather)
  rememberWeather("wind", w.windKey, w.wind)
  local out = {}
  if (w.weatherKey or "") ~= "" or (w.weather or "") ~= "" then
    local name = (w.weather or "") ~= "" and w.weather or w.weatherKey
    out.weather = { icon = M.WeatherIcon(w.weatherKey, w.weather), text = name, tip = "Weather: " .. name }
  end
  if (w.windKey or "") ~= "" or (w.wind or "") ~= "" then
    local name = (w.wind or "") ~= "" and w.wind or w.windKey
    local toward = (w.windToward or "") ~= "" and (" toward " .. w.windToward) or ""
    out.wind = { icon = WIND_ICON[string.lower(w.windKey or "")] or "wind_light", text = name, tip = "Wind: " .. name .. toward }
  end
  return out
end

-- /tota weather
function M.PrintWeather()
  local now = M.WeatherInfo()
  local w = M.lastWeather
  M.Say(w and string.format("now: weather %q (key %q) · wind %q (key %q) toward %q", tostring(w.weather), tostring(w.weatherKey),
    tostring(w.wind), tostring(w.windKey), tostring(w.windToward)) or "now: no sky in this scene (no weather)")
  for _, part in ipairs({ "weather", "wind" }) do
    local keys = {}
    for k in pairs(M.weatherSeen[part]) do keys[#keys + 1] = k end
    table.sort(keys)
    local list = {}
    for _, k in ipairs(keys) do
      local icon = part == "weather" and M.WeatherIcon(k, M.weatherSeen[part][k]) or (WIND_ICON[string.lower(k)] or "?")
      list[#list + 1] = k .. " = " .. M.weatherSeen[part][k] .. " [" .. icon .. "]"
    end
    M.Say(string.format("%s seen so far (%d): %s", part, #keys, #keys > 0 and table.concat(list, " · ") or "none yet"))
  end
  return now
end

-- A skill's own game icon (ShroudGetSkills().icon, else ShroudGetSkillIcon by
-- rune name, e.g. combos); a pet attack shows the paw, an unknown rune the rune.
local skillTextures = nil
function M.ResetSkillIcons() skillTextures = nil end
function M.SkillIcon(k)
  if not M.Sheet() then return nil end
  if k.owner == "Pet" then return M.MetricIcon("pet") end
  if not skillTextures then
    skillTextures = {}
    for _, s in ipairs(ShroudGetSkills() or {}) do
      if type(s.id) == "number" and type(s.icon) == "number" and s.icon >= 0 then skillTextures[s.id] = s.icon end
    end
  end
  local tex = k.skillId and skillTextures[k.skillId] or nil
  if not tex and type(k.name) == "string" then
    local cached = skillTextures["n:" .. k.name]
    if cached == nil then
      local ok, t = pcall(ShroudGetSkillIcon, k.name)
      cached = (ok and type(t) == "number" and t >= 0) and t or false
      skillTextures["n:" .. k.name] = cached
    end
    tex = cached or nil
  end
  if tex then return { tex = tex, uv = { 0, 0, 1, 1 }, key = "t:" .. tostring(tex) } end
  return M.MetricIcon("rune")
end

function M.Say(text) ShroudConsoleLog("[TotA Meter] " .. tostring(text)) end

-- The engine clock (seconds), the same clock as combat lines' `time`.
function M.Now() return ShroudTime or 0 end

-- 12345.6 -> "12,346"
function M.Num(n)
  if type(n) ~= "number" or n ~= n then return "0" end
  local s = string.format("%d", math.floor(n + 0.5))
  local neg = ""
  if string.sub(s, 1, 1) == "-" then neg = "-"; s = string.sub(s, 2) end
  local out = s
  while true do
    local k = 0
    out, k = string.gsub(out, "^(%d+)(%d%d%d)", "%1,%2")
    if k == 0 then break end
  end
  return neg .. out
end

-- 1234 -> "1.2k", 1234567 -> "1.23M" (rates on the HUD)
function M.Short(n)
  if type(n) ~= "number" or n ~= n then return "0" end
  local a = math.abs(n)
  if a >= 1e6 then return string.format("%.2fM", n / 1e6) end
  if a >= 1e4 then return string.format("%.0fk", n / 1e3) end
  if a >= 1e3 then return string.format("%.1fk", n / 1e3) end
  return M.Num(n)
end

-- 0.183 -> "18%" (nil when there is nothing to divide)
function M.Pct(part, whole)
  if type(whole) ~= "number" or whole <= 0 then return "-" end
  return string.format("%d%%", math.floor(100 * part / whole + 0.5))
end

-- 75 -> "1:15"
function M.Clock(secs)
  secs = math.max(0, math.floor((secs or 0) + 0.5))
  return string.format("%d:%02d", math.floor(secs / 60), secs % 60)
end

-- One decimal (two below 1), without trailing zeros ("2.5", "3", "0.16").
function M.Dec(n)
  if type(n) ~= "number" then return "-" end
  local s = string.format(math.abs(n) < 1 and "%.2f" or "%.1f", n)
  s = string.gsub(s, "(%.%d-)0+$", "%1")
  return (string.gsub(s, "%.$", ""))
end

-- The first line of a name: a pet's `source` reads "Phoenix\n<Owner>".
function M.FirstLine(s)
  if type(s) ~= "string" then return "" end
  return string.match(s, "^([^\n]*)") or s
end

-- ---------------------------------------------------------------------------
-- Settings (character saved variables)
-- ---------------------------------------------------------------------------

-- What the HUD shows (owner, 2026-10-28): each line can be switched on or off.
M.HUD_ITEMS = {
  { key = "clock", label = "Game season, moon, day or night, weather, wind and time (top line)" },
  { key = "advXp", label = "Adventurer XP and XP/hour since reset" },
  { key = "prodXp", label = "Producer XP and XP/hour since reset" },
  { key = "dps", label = "DPS" },
  { key = "peak", label = "Peak DPS (best 5 s)" },
  { key = "total", label = "Total damage" },
  { key = "crit", label = "Critical rate" },
  { key = "share", label = "Skill damage share" },
  { key = "max", label = "Skill max hit" },
  { key = "perMinute", label = "Skill uses per minute" },
  { key = "loot", label = "Last artifact / crown / blueprint" },
  { key = "gold", label = "Gold gained and gold/hour since reset" },
}
M.HUD_DEFAULT = { dps = true, peak = true, total = true, crit = true, share = true, max = false, perMinute = false, advXp = true, prodXp = true, loot = true, gold = true, clock = true }
M.HUD_SKILL_CHOICES = { "3", "5", "8" }

M.settings = { hud = true, hudShow = {}, hudSkills = 5, combatDeck = nil, altDeck = nil, includeSkills = true, layout = 2 }
for k, v in pairs(M.HUD_DEFAULT) do M.settings.hudShow[k] = v end

function M.LoadSettings()
  local saved = ShroudGetSavedVar("settings", "character")
  if type(saved) == "table" then
    if saved.hud == false then M.settings.hud = false end
    if type(saved.combatDeck) == "string" then M.settings.combatDeck = saved.combatDeck end
    if type(saved.altDeck) == "string" then M.settings.altDeck = saved.altDeck end
    if saved.includeSkills == false then M.settings.includeSkills = false end
    if saved.hudSkills == 3 or saved.hudSkills == 5 or saved.hudSkills == 8 then M.settings.hudSkills = saved.hudSkills end
    if type(saved.hudShow) == "table" then
      for _, item in ipairs(M.HUD_ITEMS) do
        if type(saved.hudShow[item.key]) == "boolean" then M.settings.hudShow[item.key] = saved.hudShow[item.key] end
      end
    end
    -- 1.6.3 (owner, 2026-12-15): the HUD's gold and loot lines had been switched
    -- off in older saved settings; turn them back on once (Setup can still hide them).
    if (tonumber(saved.layout) or 0) < 2 then
      M.settings.hudShow.gold, M.settings.hudShow.loot, M.settings.hudShow.clock = true, true, true
    end
  end
  -- Build Tester runs saved before 1.5.0, read only: the Build Tester DLC copies them
  -- once into its own saved data (a DLC cannot read another add-on's saved variables).
  local h = ShroudGetSavedVar("tests", "character")
  M.tests = type(h) == "table" and h or {}
  M.LoadLoot()
  M.LoadXp()
  M.LoadWeatherSeen()
end

function M.SaveSettings()
  ShroudSetSavedVar("settings", M.settings, "character")
end

-- ---------------------------------------------------------------------------
-- Loot of note (owner, 2026-10-28): artifacts, Crowns of the Obsidians and
-- blueprints, from ShroudOnItemsGained (name, quantity, icon only: the API has
-- no rarity, so the name decides). Cleared with the meter.
-- ---------------------------------------------------------------------------

M.LOOT_KEEP = 200          -- items remembered
M.LOOT_TOOLTIP = 20        -- items listed when hovering the HUD's loot line
M.ARTIFACT_WORDS = { common = true, uncommon = true, rare = true, legendary = true, epic = true }
M.LOOT_LABEL = { artifact = "Artifact", crown = "Crown", blueprint = "Blueprint" }
-- Also artifacts: any name containing one of these (owner, 2026-10-28; any case).
-- Shown orange like the rarity artifacts (owner, 2026-11-01):
M.ARTIFACT_PHRASES = {
  "Short Glowing Blue Cylinder", "Short Glowing Cylinder", "Ring of Luck", "Cowbell of Reaping", "Embry's Harp",
  "Fleet Flute", "Flute of Defiance", "Glowing Belt Buckle", "Harp of Invigoration", "Lute of Discordant Notes",
  "Lute of Inspiration",
}
-- Logged too, in the normal text colour:
M.NAMED_PHRASES = {
  "Supply Bundle", "Book of Learning", "Strip of Thick Troll Skin", "Mossy Green Handle", "Savage Handle",
  "Torc'Dawl's", "Lich Skull", "Troll Rib Cage", "Troll Pelvic Bones", "Unicorn Blood", "Unicorn Hair",
  "Shadow Essence",
}
-- HUD colours of the last item looted (owner, 2026-11-01): orange artifacts
-- (as the game's chat shows them), yellow Crowns (the icon's colour).
M.LOOT_ORANGE = "#e8893a"
M.LOOT_YELLOW = "#f2c94c"
M.LOOT_TEXT = "@text-bright"
local function lowered(list) local out = {} for i, p in ipairs(list) do out[i] = string.lower(p) end return out end
local artifactPhrases, namedPhrases = lowered(M.ARTIFACT_PHRASES), lowered(M.NAMED_PHRASES)

-- An item name for matching: lower case, typographic apostrophes (U+2019) as plain ones.
function M.LootKey(name)
  return string.lower((string.gsub(name, "\226\128\153", "'")))
end

local function hasPhrase(lower, list)
  for _, p in ipairs(list) do
    if string.find(lower, p, 1, true) then return true end
  end
  return false
end

-- "artifact", "crown", "blueprint" or nil, and whether it shows orange.
function M.LootKind(name)
  if type(name) ~= "string" or name == "" then return nil end
  local lower = M.LootKey(name)
  if string.find(lower, "^%s*blueprint") then return "blueprint", false end
  if string.find(lower, "crowns? of the obsidians?") then return "crown", false end
  for word in string.gmatch(lower, "%a+") do
    if M.ARTIFACT_WORDS[word] then return "artifact", true end
  end
  if hasPhrase(lower, artifactPhrases) then return "artifact", true end
  if hasPhrase(lower, namedPhrases) then return "artifact", false end
  return nil
end

-- The HUD colour of a logged item.
function M.LootColour(it)
  if not it then return M.LOOT_TEXT end
  if it.kind == "crown" then return M.LOOT_YELLOW end
  local _, orange = M.LootKind(it.name)
  return orange and M.LOOT_ORANGE or M.LOOT_TEXT
end

local function emptyLoot() return { items = {}, counts = { artifact = 0, crown = 0, blueprint = 0 } } end
M.loot = emptyLoot()

-- The loot list is a character saved variable, so /lua reload and relogs keep
-- it until the meter is reset (it used to live in memory only).
-- Item icons are texture ids the game registers for the current session only
-- (0.6.2: a saved id shown after a reload or relog raised "no texture with id"
-- on every HUD refresh until the game turned the add-on off). So icons are
-- kept in memory and never saved.
function M.SaveLoot()
  local items = {}
  for i, it in ipairs(M.loot.items) do items[i] = { name = it.name, quantity = it.quantity, kind = it.kind } end
  ShroudSetSavedVar("loot", { items = items, counts = M.loot.counts }, "character")
  ShroudFlushSavedVars()
end

function M.LoadLoot()
  local saved = ShroudGetSavedVar("loot", "character")
  M.loot = emptyLoot()
  if type(saved) ~= "table" or type(saved.items) ~= "table" then return end
  for _, it in ipairs(saved.items) do
    if type(it) == "table" and type(it.name) == "string" and M.LOOT_LABEL[it.kind] and #M.loot.items < M.LOOT_KEEP then
      local qty = (type(it.quantity) == "number" and it.quantity > 0) and it.quantity or 1
      M.loot.items[#M.loot.items + 1] = { name = it.name, quantity = qty, kind = it.kind }   -- no icon: see SaveLoot
    end
  end
  if type(saved.counts) == "table" then
    for k in pairs(M.loot.counts) do
      if type(saved.counts[k]) == "number" and saved.counts[k] >= 0 then M.loot.counts[k] = saved.counts[k] end
    end
  end
end

function M.ResetLoot()
  M.loot = emptyLoot()
  M.SaveLoot()
end

-- Items gained ({ name, quantity, icon }); returns how many were of note.
function M.AddLoot(items)
  local n = 0
  for _, it in ipairs(items or {}) do
    local kind = type(it) == "table" and M.LootKind(it.name) or nil
    if kind then
      local qty = (type(it.quantity) == "number" and it.quantity > 0) and it.quantity or 1
      table.insert(M.loot.items, 1, { name = it.name, quantity = qty, kind = kind,
        icon = (type(it.icon) == "number" and it.icon >= 0) and it.icon or nil })
      M.loot.counts[kind] = M.loot.counts[kind] + qty
      n = n + 1
    end
  end
  for i = #M.loot.items, M.LOOT_KEEP + 1, -1 do M.loot.items[i] = nil end
  if n > 0 then M.SaveLoot() end
  return n
end

-- Loot only (owner, 2026-11-01): ShroudOnItemsGained also fires for items
-- taken out of a chest, the bank or a crafting station. An item counts only
-- when the chat also says "You looted / harvested an item (<name>)." within LOOT_MATCH
-- seconds of it arriving in the bags (either one may come first).
M.LOOT_MATCH = 5
M.lootLines = {}     -- key -> time the chat named it (items of note only)
M.lootPending = {}   -- items of note waiting for their chat line: { item, key, at }
M.lootLinesSeen = 0  -- for /tota debug

-- The chat words that mean an item came from loot (1.1.1: the game also says
-- "You harvested an item (Crown of the Obsidians x23)." for a body's loot).
M.LOOT_VERBS = { looted = true, harvested = true }

-- The item named by a "You looted / harvested ..." chat line, or nil. A
-- stack's " x23" is not part of the name.
function M.LootLineName(message)
  if type(message) ~= "string" or not string.find(message, "(", 1, true) then return nil end
  local text = string.gsub(message, "<[^>]->", "")
  local verb, name = string.match(text, "[Yy]ou (%a+)[^%(]*%((.+)%)")
  if not verb or not M.LOOT_VERBS[string.lower(verb)] then return nil end
  name = string.gsub(name, "%s+[xX]%s?%d+$", "")
  name = string.gsub(string.gsub(name, "^%s+", ""), "%s+$", "")
  return name ~= "" and name or nil
end

-- A chat line; returns how many items were logged.
function M.OnLootLine(message, now)
  local name = M.LootLineName(message)
  if not name then return 0 end
  M.lootLinesSeen = M.lootLinesSeen + 1
  if not M.LootKind(name) then return 0 end
  local key = M.LootKey(name)
  for i, p in ipairs(M.lootPending) do
    if p.key == key then
      table.remove(M.lootPending, i)
      return M.AddLoot({ p.item })
    end
  end
  M.lootLines[key] = now
  return 0
end

-- Items that arrived in the bags; returns how many were logged now.
function M.OnItemsGained(items, now)
  local confirmed = {}
  for _, it in ipairs(items or {}) do
    if type(it) == "table" and M.LootKind(it.name) then
      local key = M.LootKey(it.name)
      local t = M.lootLines[key]
      if t and now - t <= M.LOOT_MATCH then
        M.lootLines[key] = nil
        confirmed[#confirmed + 1] = it
      else
        M.lootPending[#M.lootPending + 1] = { item = it, key = key, at = now }
      end
    end
  end
  return #confirmed > 0 and M.AddLoot(confirmed) or 0
end

-- Drops what found no match in time (an item from a chest, or a line about
-- an item that never reached the bags).
function M.ExpireLoot(now)
  for i = #M.lootPending, 1, -1 do
    if now - M.lootPending[i].at > M.LOOT_MATCH or now < M.lootPending[i].at then table.remove(M.lootPending, i) end
  end
  for k, t in pairs(M.lootLines) do
    if now - t > M.LOOT_MATCH or now < t then M.lootLines[k] = nil end
  end
end

-- ---------------------------------------------------------------------------
-- Experience gained since the last reset (owner, 2026-11-01): Adventurer and
-- Producer, from ShroudOnExperienceGain. A character saved variable (written
-- at logout / reload), cleared with the meter like the loot list.
-- ---------------------------------------------------------------------------

-- Also the gold gained (owner, 2026-11-03: rises of ShroudPlayerGold, so
-- spending is not taken off) and the time the add-on ran (for the /hour
-- rates: offline time does not count).
M.xp = { adventurer = 0, producer = 0, gold = 0, seconds = 0 }
M.SESSION_SAVE = 30   -- seconds between saves of the session totals

function M.LoadXp()
  local saved = ShroudGetSavedVar("xpGained", "character")
  M.xp = { adventurer = 0, producer = 0, gold = 0, seconds = 0 }
  if type(saved) ~= "table" then return end
  for k in pairs(M.xp) do
    if type(saved[k]) == "number" and saved[k] >= 0 and saved[k] < 1e15 then M.xp[k] = saved[k] end
  end
end

local function saveSession(now)
  ShroudSetSavedVar("xpGained", M.xp, "character")
  M.sessionSavedAt = now
end

function M.AddXp(kind, amount)
  if type(amount) ~= "number" or amount <= 0 or amount ~= amount then return false end
  local k = kind == "Adventurer" and "adventurer" or kind == "Producer" and "producer" or nil
  if not k then return false end
  M.xp[k] = M.xp[k] + amount
  saveSession(M.Now())
  return true
end

-- Every meter tick: running time and gold. A reading of 0 (no player yet,
-- loading a scene) is skipped so the whole purse is not counted as gained
-- when it comes back.
function M.SampleSession(now)
  if M.lastSessionTick then
    local dt = now - M.lastSessionTick
    if dt > 0 and dt < 10 then M.xp.seconds = M.xp.seconds + dt end
  end
  M.lastSessionTick = now
  local g = ShroudPlayerGold
  if type(g) == "number" and g > 0 and g < 1e12 then
    if M.lastGold and g > M.lastGold then M.xp.gold = M.xp.gold + (g - M.lastGold) end
    M.lastGold = g
  end
  if not M.sessionSavedAt or now - M.sessionSavedAt >= M.SESSION_SAVE or now < M.sessionSavedAt then saveSession(now) end
end

-- Per hour of play since the last reset; nil for the first minute.
function M.PerHour(total)
  if M.xp.seconds < 60 then return nil end
  return total * 3600 / M.xp.seconds
end

function M.ResetXp()
  M.xp = { adventurer = 0, producer = 0, gold = 0, seconds = 0 }
  saveSession(M.Now())
end

-- The game's tooltip text: the last LOOT_TOOLTIP items, newest first (tooltips stop at 512 characters).
function M.LootTooltip()
  local items = M.loot.items
  if #items == 0 then return "Artifacts, Crowns of the Obsidians and blueprints you loot show here." end
  local lines = { "Last " .. math.min(#items, M.LOOT_TOOLTIP) .. " looted (newest first):" }
  local size = #lines[1]
  for i = 1, math.min(#items, M.LOOT_TOOLTIP) do
    local it = items[i]
    local line = it.name .. (it.quantity > 1 and (" x" .. it.quantity) or "")
    if size + #line + 1 > 500 then lines[#lines + 1] = "..." break end
    lines[#lines + 1] = line
    size = size + #line + 1
  end
  return table.concat(lines, "\n")
end

-- Reads a stat by name; nil when unknown, hidden or unreadable.
function M.Stat(name)
  local ok, v = pcall(ShroudGetStatValueByName, name)
  if not ok or type(v) ~= "number" or v == InvalidStatResult then return nil end
  if v == 0 and not ShroudIsStatVisible(name) then return nil end
  return v
end
