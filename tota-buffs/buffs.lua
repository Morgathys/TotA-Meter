-- TotA Meter DLC - Buff Monitoring (a TotA Meter DLC, owner 2026-12-13).
--
-- 1. Hotbar: a thin strip above each combat-deck slot whose rune gives you a
--    buff: green while it runs (the fill is the time left), orange in its last
--    seconds, red when it is missing (flashing in combat).
-- 2. TotA Meter tab: long buffs, in a panel that opens beside the Meter's HUD.
--    Blessings in fixed places (Devotional 2, Attunement 2, Adventure 2,
--    Castle Atos 1, Dungeon 1), long skill buffs, food and potions. Each can be
--    unticked (no more warnings); a food, potion or skill buff can be removed
--    until you take it again. The tab's border turns orange when one is about
--    to end and flashes red when one has worn off.
--
-- Needs TotA Meter 1.4.3 (TotaMeter.RegisterTab); it does nothing on its own.
-- Every local starts with an explicit value (see TotA Meter's core.lua).

local UI = Shroud.UI
local B = {}

B.VERSION = "1.4.2"
B.SLUG = "tota-buffs"
B.TAB_ICON_FILE = B.SLUG .. "/tab.png"
B.PIXEL_FILE = B.SLUG .. "/px.png"   -- a TRANSPARENT square: the strips are images (bars cannot be clicked,
-- images can) coloured by their backgroundColor. 1.0.5/1.0.6 tinted a white square instead, and
-- the game keeps a picture's proportions, so each strip showed as a small square dot (seen in game).
B.TICK = 0.25          -- seconds between checks (also the hotbar's flash speed)
B.LONG = 600           -- a skill or blessing this long (or longer) goes in the panel
B.SHORT_WARN = 5       -- hotbar: orange in the last seconds
B.TAB_WARN = 300       -- the TotA Meter tab (and a row's time) turns orange at 5 minutes left (owner, 2026-12-13)
B.SETTLE = 15          -- after the start and a scene change, buffs may be missing for a moment
B.ABSENT = 3           -- seconds a buff must be missing before it counts as worn off
B.ABSENT_EARLY = 60    -- ... when it still had more than 2 minutes to run (loading, death, dispel)
B.SAVE_EVERY = 10      -- seconds between saves of the state (and at logout)
B.POOL_SKILL = 8       -- rows for long skill buffs
B.POOL_ITEM = 10       -- rows for food and potions
B.MAX_H = 420          -- default most the buff lists take before they scroll (1.4.0)
B.PANEL_W = 340

-- Blessings with a fixed number of places (sotawiki.org "Blessings", 2026-12).
-- A blessing is put in a group by its name first (any case), else by length.
B.GROUPS = {
  { key = "devotional", label = "Devotional", cap = 2,
    words = { "devotional", "devotion" } },
  { key = "shrine", label = "Attunement", cap = 2,
    words = { "atenism", "chaos", "gaiaism", "lunaism", "necromancy", "sorcery", "tempestry", "thaumaturgy", "theurgy" } },
  { key = "adventure", label = "Adventure", cap = 2, words = {} },
  { key = "atos", label = "Castle Atos", cap = 1, words = { "atos" } },
  { key = "stack", label = "Dungeon", cap = 1, words = { "stack" } },
}
local GROUP = {}
for _, g in ipairs(B.GROUPS) do GROUP[g.key] = g end
local DAY = 86400

local COLOURS = { green = "#3fbf5f", orange = "#e8893a", red = "#ff3030", redDim = "#6a1c1c", grey = "#8a8a8a88", window = "#ff2bff", windowHi = "#ffffff", windowRest = "#ff2bff99", windowRestHi = "#5a0070cc",
  track = "#00000088", off = "#9a9a9a40" }

-- ---------------------------------------------------------------------------
-- State (character saved variable "state")
-- ---------------------------------------------------------------------------

local S = nil            -- the saved state, see defaults()
local liveLower = {}     -- the same, by B.Key (a skill and its buff differ in case and spaces)
local songClock = {}     -- name -> { start, total }: buffs the game gives no time for (songs)
local live = {}          -- name -> what the buff bar shows now (this tick)
local saveDirty = false
local lastSave = 0
local settleUntil = 0
local inCombat = false
local flash = false
local started = false
local errors = 0

local function defaults()
  return {
    v = 1,
    slots = {},          -- group key -> { name, name }
    recs = {},           -- name -> { name, kind, group, total, endsAt, effects = { [label] = { total, endsAt } }, expired, warned }
    muted = {},          -- name -> true: no warnings for it
    ignored = {},        -- name -> true: removed while active, back the next time it is taken
    known = {},          -- rune name -> longest buff seen from it (hotbar: the rune gives a buff)
    hotOff = {},         -- rune name -> true: its strip is switched off (clicked; a faint line stays to switch it back on)
    opts = { chat = true, voice = false, maxH = 420, closed = {} },
    -- 1.0.8: slotW = a strip's width only; pitch = slot start to slot start; extra = what slots
    -- 5 -> 6 add to the pitch (the owner: width changed every strip's place in 1.0.7)
    -- 1.1.0: the combat bar's slots are fixed in the game (only the whole bar moves), so the
    -- spacing is built in (B.GEOM) and the player only moves the row and picks a size.
    hot = { show = true, guide = false, size = 3 },
  }
end

local function load()
  S = defaults()
  local ok, saved = pcall(ShroudGetSavedVar, "state", "character")
  if not ok or type(saved) ~= "table" then return end
  for _, k in ipairs({ "slots", "recs", "muted", "ignored", "known", "hotOff" }) do
    if type(saved[k]) == "table" then S[k] = saved[k] end
  end
  -- 1.0.1: 1.0.0's default sizes (never changed by the player) take the new ones
  local oh = saved.hot
  if type(oh) == "table" and oh.slotW == 56 and oh.gap == 6 and oh.mid == 36 then oh.slotW, oh.mid = 63, 32 end
  -- 1.0.4: the owner's own place and sizes (/totabuffs where, 2026-12-14) are the defaults
  if type(oh) == "table" and oh.slotW == 63 and oh.gap == 6 and oh.mid == 32 and oh.h == 5 then oh.mid, oh.h = 34, 10 end
  -- 1.0.6: measured edge to edge on the owner's screenshot (slots 116 px, 124 px apart, 1.796 px a unit)
  if type(oh) == "table" and oh.slotW == 63 and oh.gap == 6 and oh.mid == 34 then oh.slotW, oh.gap, oh.mid = 65, 4, 33 end
  -- 1.0.8: gap/mid -> pitch/extra (same places on screen)
  if type(oh) == "table" and oh.pitch == nil and type(oh.slotW) == "number" and type(oh.gap) == "number" and type(oh.mid) == "number" then
    oh.pitch, oh.extra = oh.slotW + oh.gap, oh.mid - oh.gap
  end
  -- 1.0.9: measured on the owner's screenshot (slots 114 px wide from frame edge to frame edge,
  -- strips 5-6 px left of them, 1.796 px a unit): 63 wide and 3 units to the right, once
  local nudge = false
  if type(oh) == "table" and oh.slotW == 65 and oh.pitch == 69 and oh.extra == 29 then oh.slotW = 63; nudge = true end
  for _, k in ipairs({ "opts", "hot" }) do
    if type(saved[k]) == "table" then
      for kk, vv in pairs(saved[k]) do
        if type(vv) == type(S[k][kk]) then S[k][kk] = vv end
      end
    end
  end
  if nudge then B.pendingNudge = 3 end
end

local function markDirty() saveDirty = true end

local function save(force)
  if not S or not saveDirty then return end
  local now = ShroudTime or 0
  if not force and now - lastSave < B.SAVE_EVERY then return end
  lastSave = now
  local ok, res = pcall(ShroudSetSavedVar, "state", S, "character")
  if ok and res ~= false then saveDirty = false end
end

-- Wall-clock seconds, so a buff that ends while you are logged off is seen
-- as worn off at the next login. Falls back to the game clock.
local function clock()
  local ok, t = pcall(os.time)
  if ok and type(t) == "number" then return t end
  return ShroudTime or 0
end

local function say(text)
  if S and S.opts.chat then ShroudConsoleLog("[e8893a][Buff Monitoring][-] " .. tostring(text)) end
end

-- 75 -> "1:15", 4000 -> "1h 06m", 200000 -> "2d 07h"
local function span(secs)
  if type(secs) ~= "number" then return "-" end
  secs = math.max(0, math.floor(secs + 0.5))
  if secs >= DAY then return string.format("%dd %02dh", math.floor(secs / DAY), math.floor((secs % DAY) / 3600)) end
  if secs >= 3600 then return string.format("%dh %02dm", math.floor(secs / 3600), math.floor((secs % 3600) / 60)) end
  return string.format("%d:%02d", math.floor(secs / 60), secs % 60)
end

-- How early to warn: a tenth of the buff's length, at least 1 minute, at most 1 hour.
local function warnAt(total)
  if type(total) ~= "number" or total <= 0 then return 60 end
  return math.max(60, math.min(total * 0.1, 3600))
end

-- ---------------------------------------------------------------------------
-- Rules (1.3.0): rules.json, built from the owner's skill sheet (2026-12-14).
-- One entry per skill: { skill, buff (false: no buff, a trigger only),
-- show ("long": the panel only, never a strip), effect (part of the text of the
-- one effect to time), trigger, window (seconds) }. A skill in the rules is
-- shown exactly where its rule says, never in two places.
-- ---------------------------------------------------------------------------

B.RULES = {}
B.RULE_COUNT = 0
local windows = {}       -- lower-case skill -> { closes = ShroudTime, length = seconds }
local specCache = {}     -- specialization name -> { level, at }

-- A trigger window (1.3.1): from window (specialization 0) to windowMax
-- (specialization 100 and over), evenly in between, by the player's own level
-- of the school's specialization (the owner's sheet, 2026-12-14: 2 to 4.5 s,
-- Aetheric Feedback 4 to 6.5 s; Fortify Defenses a fixed 2 s).
-- 1.3.2: a specialization counts only for a school the player holds: the
-- Oracle sets it (ShroudGetSpecializations, API 14). Where a server does not
-- use the slots (empty list), the school's specialization skill set to
-- Learning is its specialization. Re-read every 30 s.
local function specLevel(name, now)
  local c = specCache[name]
  if c and now - c.at < 30 then return c.level end
  local level, schoolKey, mode = 0, nil, nil
  if ShroudGetSkill ~= nil then
    local ok, sk = pcall(ShroudGetSkill, name)
    if ok and type(sk) == "table" then
      level = tonumber(sk.level) or tonumber(sk.trainedLevel) or 0
      schoolKey, mode = sk.schoolKey, sk.mode
    end
  end
  local held = false
  local okS, specs = false, nil
  if ShroudGetSpecializations ~= nil then okS, specs = pcall(ShroudGetSpecializations) end
  if okS and type(specs) == "table" and #specs > 0 then
    for _, sp in ipairs(specs) do
      if type(sp) == "table" and schoolKey ~= nil and sp.schoolKey == schoolKey then held = true end
    end
  else
    held = (mode == "Learning")
  end
  if not held then level = 0 end
  specCache[name] = { level = level, at = now }
  return level
end

local function windowFor(rule, now)
  if not rule.windowMax or not rule.spec then return rule.window end
  local lvl = math.max(0, math.min(100, specLevel(rule.spec, now)))
  return rule.window + (rule.windowMax - rule.window) * lvl / 100
end
B.WindowFor = windowFor

-- A skill's name on the combat bar ("Rhapsody of Recovery") and its buff's key
-- ("RhapsodyOfRecovery") differ in case and spaces: compare them by this (1.3.7).
function B.Key(name)
  return (string.gsub(string.lower(tostring(name or "")), "[^%w]", ""))
end

local function loadRules()
  B.RULES, B.RULE_COUNT = {}, 0
  if ShroudLoadData == nil then return end
  local ok, data = pcall(ShroudLoadData, "rules.json")
  if not ok or type(data) ~= "table" then
    ShroudConsoleLog("[Buff Monitoring] rules.json could not be read: " .. tostring(data))
    return
  end
  for _, r in ipairs(data) do
    if type(r) == "table" and type(r.skill) == "string" and r.skill ~= "" then
      local window = tonumber(r.window)
      local windowMax = tonumber(r.windowMax)
      B.RULES[B.Key(r.skill)] = {
        windowMax = (windowMax and window and windowMax > window) and windowMax or nil,
        spec = (type(r.spec) == "string" and r.spec ~= "") and r.spec or nil,
        skill = r.skill,
        -- the buff's name when the game lists it under another one (Evasion's
        -- buff is "Tumble", seen 2026-12-20)
        buffName = (type(r.buffName) == "string" and r.buffName ~= "") and r.buffName or nil,
        buff = r.buff ~= false,
        show = (r.show == "long") and "long" or "hotbar",
        effect = (type(r.effect) == "string" and r.effect ~= "") and string.lower(r.effect) or nil,
        trigger = (type(r.trigger) == "string" and r.trigger ~= "" and window and window > 0) and r.trigger or nil,
        window = window,
      }
      B.RULE_COUNT = B.RULE_COUNT + 1
    end
  end
end

local function ruleFor(name)
  if type(name) ~= "string" then return nil end
  return B.RULES[B.Key(name)]
end
B.RuleFor = ruleFor

-- ---------------------------------------------------------------------------
-- Reading the buff bar
-- ---------------------------------------------------------------------------

-- name -> { name, cat, rem, total, icon, sound, effects = { { label, rem, total } } }
-- 1.0.3: the time left is read twice, from the rune list (Effects[i].CurrentDuration)
-- and from the buff bar's own per-effect list (ShroudGetBuffTimeRemaining), and the
-- smaller wins: on the owner's client long blessings read their full length from
-- the first (2026-12-13). /totabuffs prints both.
local function flatTimes()
  local out = {}
  if type(ShroudGetBuffCount) ~= "function" or type(ShroudGetBuffName) ~= "function" or type(ShroudGetBuffTimeRemaining) ~= "function" then return out end
  local okN, n = pcall(ShroudGetBuffCount)
  if not okN or type(n) ~= "number" then return out end
  for i = 0, n - 1 do
    local okA, name = pcall(ShroudGetBuffName, i)
    local okB, rem = pcall(ShroudGetBuffTimeRemaining, i)
    if okA and okB and type(name) == "string" and type(rem) == "number" and rem >= 0 then
      local list = out[name]
      if not list then list = {}; out[name] = list end
      list[#list + 1] = rem
    end
  end
  return out
end

local function scan()
  local ok, list = pcall(ShroudGetPlayerBuff)
  if not ok or type(list) ~= "table" then return false end
  local out = {}
  for _, r in ipairs(list) do
    if type(r) == "table" and type(r.RuneName) == "string" and r.RuneName ~= "" and (not r.IsDebuff or ruleFor(r.RuneName)) then
      local b = out[r.RuneName]
      if not b then
        b = { name = r.RuneName, cat = r.Category, rem = 0, total = 0, icon = r.IconId, sound = r.WarningSoundId,
          effects = {}, fromYou = r.FromYou == true }
        out[r.RuneName] = b
      end
      for _, e in ipairs(r.Effects or {}) do
        if type(e) == "table" then
          local rem = tonumber(e.CurrentDuration) or 0
          local total = tonumber(e.TotalDuration) or 0
          if total > b.total then b.total = total end
          b.effects[#b.effects + 1] = { label = tostring(e.Description or ""), rem = rem, total = total }
        end
      end
    end
  end
  local flat = flatTimes()
  for name, b in pairs(out) do
    local runeMax = 0
    for _, e in ipairs(b.effects) do if e.rem > runeMax then runeMax = e.rem end end
    b.remRune = runeMax
    local f = flat[name]
    if f and #f > 0 then
      local fmax = 0
      for _, v in ipairs(f) do if v > fmax then fmax = v end end
      b.remFlat = fmax
      if #f == #b.effects then
        -- pair them shortest with shortest
        local order = {}
        for i = 1, #b.effects do order[i] = i end
        table.sort(order, function(a, c) return b.effects[a].rem < b.effects[c].rem end)
        table.sort(f)
        for k, i in ipairs(order) do
          if f[k] > 0 and f[k] < b.effects[i].rem then b.effects[i].rem = f[k] end
        end
      elseif fmax > 0 then
        for _, e in ipairs(b.effects) do if e.rem > fmax then e.rem = fmax end end
      end
    end
    for _, e in ipairs(b.effects) do if e.rem > b.rem then b.rem = e.rem end end
    if b.rem <= 0 and b.total > 0 then
      -- songs: the game gives their length but no time left (seen 2026-12-14:
      -- Rhapsody of Recovery, 0:00 left of 0:48). Count it from when it appeared.
      local now = ShroudTime or 0
      local c = songClock[name]
      if not c or c.total ~= b.total or now - c.start >= b.total then
        c = { start = now, total = b.total }; songClock[name] = c
      end
      b.rem = math.max(0, b.total - (now - c.start))
      for _, e in ipairs(b.effects) do if e.total > 0 and e.rem <= 0 then e.rem = math.max(0, e.total - (now - c.start)) end end
    elseif b.rem <= 0 and (b.remFlat or 0) > 0 then
      -- no length and no time in the rune list: the buff bar's time counts (1.3.5)
      b.rem = b.remFlat; if b.total < b.rem then b.total = b.rem end
    end
  end
  for name in pairs(songClock) do if not out[name] then songClock[name] = nil end end
  live = out
  liveLower = {}
  for n, b in pairs(out) do liveLower[B.Key(n)] = b end
  return true
end

-- What a buff is: kind ("blessing", "skill", "food", "potion") and blessing
-- group, or nil when the panel does not follow it (short skill buffs: hotbar).
-- Buff names (1.2.0): the game hands some buffs their internal key
-- ("POT_Blessing_Sacrifice", "RuneFood_PlateOfApplePie"). Shown without the
-- prefix, words split: "Sacrifice", "Plate of Apple Pie". Names with spaces
-- (Enlightenment, Grilled Fish) are kept as they are.
local NAME_PREFIXES = { "Rune_Reward_Blessing_", "Reward_Blessing_", "POT_Blessing_", "RuneFood_", "RunePotion_",
  "Rune_Blessing_", "Blessing_", "Rune_", "POT_", "Reward_" }
local SMALL_WORDS = { of = true, ["and"] = true, the = true, ["in"] = true, on = true, with = true, a = true, an = true, to = true }
local nameCache = {}

function B.DisplayName(name)
  if type(name) ~= "string" then return tostring(name) end
  local cached = nameCache[name]
  if cached then return cached end
  local n = name
  for _, p in ipairs(NAME_PREFIXES) do
    if string.sub(n, 1, #p) == p and #n > #p then n = string.sub(n, #p + 1); break end
  end
  if n == name and not string.find(n, "_", 1, true) and string.find(n, " ", 1, true) then nameCache[name] = name; return name end
  n = string.gsub(n, "_", " ")
  n = string.gsub(n, "(%l)(%u)", "%1 %2")
  n = string.gsub(n, "(%u)(%u%l)", "%1 %2")
  n = string.gsub(n, "(%a)(%d)", "%1 %2")
  local words = {}
  for w in string.gmatch(n, "%S+") do
    if #words > 0 and SMALL_WORDS[string.lower(w)] then w = string.lower(w) end
    words[#words + 1] = w
  end
  -- numbers at the end are the game's variant ids ("Castle Atos 4 7"): dropped
  while #words > 1 and string.match(words[#words], "^%d+$") do words[#words] = nil end
  local out = table.concat(words, " ")
  if out == "" then out = name end
  nameCache[name] = out
  return out
end
local dn = B.DisplayName

-- The game's keys tell the blessing groups apart (seen in game 2026-12-14):
-- POT_Blessing_<Virtue> = Devotional, Rune_Reward_Blessing_<School> = shrine
-- attunement, Reward_Blessing_* = Adventure, Castle Atos or Dungeon.
local function groupByKey(name)
  local l = string.lower(name)
  if string.sub(l, 1, 13) == "pot_blessing_" then return "devotional" end
  if string.sub(l, 1, 21) == "rune_reward_blessing_" then return "shrine" end
  if string.sub(l, 1, 16) == "reward_blessing_" then
    if string.find(l, "atos", 1, true) then return "atos" end
    if string.find(l, "stack", 1, true) or string.find(l, "dungeon", 1, true) or string.find(l, "rise", 1, true) then return "stack" end
    return "adventure"
  end
  return nil
end

local function classify(b)
  local cat = b.cat
  if b.total <= 0 then return nil end
  -- a skill in the rules: the panel only when its rule says Long buffs
  local rule = ruleFor(b.name)
  if rule and cat ~= "Blessing" and cat ~= "Food" and cat ~= "Potion" then
    if rule.buff and rule.show == "long" then return "skill" end
    return nil
  end
  if cat == "Food" then return "food" end
  if cat == "Potion" then return "potion" end
  if cat == "Blessing" then
    local byKey = groupByKey(b.name)
    if byKey then return "blessing", byKey end
    local lname = string.lower(b.name)
    for _, g in ipairs(B.GROUPS) do
      for _, w in ipairs(g.words) do
        if string.find(lname, w, 1, true) then return "blessing", g.key end
      end
    end
    if b.total >= 4.5 * DAY and b.total <= 5.5 * DAY then return "blessing", "devotional" end
    if b.total >= 2.5 * DAY and b.total <= 3.5 * DAY then return "blessing", "adventure" end
    if b.total >= B.LONG then return "blessing" end
    return nil
  end
  if (cat == "Skill" or cat == "Song") and b.total >= B.LONG then return "skill" end
  return nil
end
B.Classify = classify

-- A new blessing takes a free place in its group, else the place of one that
-- has worn off or is gone, else of the one ending first (the game allows only
-- so many, so the new one replaced it).
local function assignSlot(groupKey, name)
  local g = GROUP[groupKey]
  if not g then return end
  local list = S.slots[groupKey]
  if type(list) ~= "table" then list = {}; S.slots[groupKey] = list end
  for _, n in ipairs(list) do if n == name then return end end
  if #list < g.cap then list[#list + 1] = name; return end
  local pick, pickEnd = 1, math.huge
  for i, n in ipairs(list) do
    local r = S.recs[n]
    if not r or r.expired or not live[n] then pick = i; break end
    if (r.endsAt or 0) < pickEnd then pick, pickEnd = i, r.endsAt or 0 end
  end
  local old = list[pick]
  if old and old ~= name then S.recs[old] = nil end
  list[pick] = name
end

local function dropFromSlots(name)
  for _, list in pairs(S.slots) do
    for i = #list, 1, -1 do if list[i] == name then table.remove(list, i) end end
  end
end

local function warn(rec, key, text, sound)
  rec.warned = rec.warned or {}
  if rec.warned[key] then return end
  rec.warned[key] = true
  markDirty()
  if S.muted[rec.name] then return end
  say(text)
  if S.opts.voice and type(sound) == "number" and sound >= 0 and type(ShroudPlayWarningSound) == "function" then
    pcall(ShroudPlayWarningSound, sound, false)
  end
end

local function rearm(rec, key) if rec.warned and rec.warned[key] then rec.warned[key] = nil; markDirty() end end

-- Follows every long buff: warnings before it ends, worn off when it is gone.
local function track(now)
  local t = clock()
  local settled = now >= settleUntil
  for name, b in pairs(live) do
    -- hotbar: remember which runes give a buff
    local mine = b.fromYou or (tonumber(ShroudLuaApiVersion) or 0) < 47
    if mine and (b.cat == "Skill" or b.cat == "Song") and (S.known[name] or 0) < b.total then S.known[name] = b.total; markDirty() end
    local kind, group = classify(b)
    if kind and not S.ignored[name] then
      local rec = S.recs[name]
      if not rec then
        rec = { name = name, kind = kind, group = group, warned = {} }
        S.recs[name] = rec
        if group then assignSlot(group, name) end
      elseif group and rec.group ~= group then
        dropFromSlots(name); rec.group = group; assignSlot(group, name)
      end
      rec.kind, rec.total, rec.endsAt, rec.expired, rec.absent = kind, b.total, t + b.rem, nil, nil
      rec.sound = (type(b.sound) == "number" and b.sound >= 0) and b.sound or rec.sound
      -- the whole buff
      local w = warnAt(b.total)
      if b.rem <= w then warn(rec, "*", dn(name) .. " ends in " .. span(b.rem) .. ".", rec.sound)
      elseif b.rem > w + 30 then rearm(rec, "*") end
      -- a blessing with effects of different lengths (Castle Atos, Dungeon)
      rec.effects = rec.effects or {}
      local seen = {}
      for _, e in ipairs(b.effects) do
        -- only real parts of the blessings in fixed places: "None" is the game's
        -- placeholder line, and Celestial Blessing's parts change when recast (1.3.9)
        if kind == "blessing" and group and e.total > 0 and e.total < b.total - 60 and e.label ~= "" and e.label ~= "None" then
          seen[e.label] = true
          rec.effects[e.label] = { total = e.total, endsAt = t + e.rem }
          local we = warnAt(e.total)
          if e.rem <= we then warn(rec, e.label, dn(name) .. ": " .. e.label .. " ends in " .. span(e.rem) .. ".", nil)
          elseif e.rem > we + 30 then rearm(rec, e.label) end
        end
      end
      for label, e in pairs(rec.effects) do
        if not group or label == "None" then
          rec.effects[label] = nil      -- kept by 1.3.8 and earlier: forget it
        elseif not seen[label] and e.endsAt > t + 120 then
          rec.effects[label] = nil      -- gone long before its end: the buff changed, not a part that wore off
        elseif not seen[label] and e.endsAt > t then
          e.endsAt = t
        end
      end
      for label, e in pairs(rec.effects) do
        if e.endsAt <= t then
          if not (rec.warned and rec.warned["end:" .. label]) then
            warn(rec, "end:" .. label, "[ff5050]" .. dn(name) .. ": " .. label .. " has worn off.[-]", nil)
          end
        else
          rearm(rec, "end:" .. label)
          if rec.ack and rec.ack[label] then rec.ack[label] = nil end
        end
      end
      markDirty()
    end
  end
  if not settled then return end
  -- gone from the buff bar: worn off (or removed)
  for name, rec in pairs(S.recs) do
    if not live[name] and not rec.expired then
      rec.absent = rec.absent or now
      local early = (rec.endsAt or 0) - t > 120
      if now - rec.absent >= (early and B.ABSENT_EARLY or B.ABSENT) then
        rec.expired, rec.expiredAt = true, t
        markDirty()
        if not S.muted[name] then say("[ff5050]" .. dn(name) .. " has worn off.[-]") end
      end
    end
  end
  for name in pairs(S.ignored) do
    if not live[name] then S.ignored[name] = nil; markDirty() end
  end
end

-- The tab's border: "alert" when a followed buff has worn off, "warn" when one
-- is about to.
local function badge()
  if not S then return nil end
  local t = clock()
  local state = nil
  for name, rec in pairs(S.recs) do
    if not S.muted[name] then
      if rec.expired then return "alert" end
      local rem = (rec.endsAt or t) - t
      if rem <= B.TAB_WARN then state = "warn" end
      for label, e in pairs(rec.effects or {}) do
        local er = (e.endsAt or t) - t
        if er <= 0 then
          if not (rec.ack and rec.ack[label]) then return "alert" end
        elseif er <= B.TAB_WARN then state = "warn" end
      end
    end
  end
  return state
end

local function endedEffects(rec, t)
  local n = 0
  for label, e in pairs(rec.effects or {}) do
    if (e.endsAt or t) <= t and not (rec.ack and rec.ack[label]) then n = n + 1 end
  end
  return n
end

-- Remove (x): a food, potion or skill buff leaves the list until it is taken
-- again; a blessing place is emptied. On a blessing still running, x only
-- acknowledges the parts that have worn off (Castle Atos' 1-day part...).
local function removeRec(name)
  local rec = S.recs[name]
  if not rec then return end
  if rec.kind == "blessing" and rec.group and not rec.expired and live[name] then
    local t = clock()
    rec.ack = rec.ack or {}
    for label, e in pairs(rec.effects or {}) do if (e.endsAt or t) <= t then rec.ack[label] = true end end
    markDirty()
    return
  end
  S.recs[name] = nil
  dropFromSlots(name)
  if live[name] then S.ignored[name] = true end
  markDirty()
end

local function setMuted(name, muted)
  if muted then S.muted[name] = true else S.muted[name] = nil end
  markDirty()
end

-- ---------------------------------------------------------------------------
-- Hotbar strips (this add-on's own HUD frame)
-- ---------------------------------------------------------------------------

local hot = { frame = nil, cells = {}, fills = {}, rests = {}, runes = {}, deck = nil, deckAt = -100, colour = {}, shown = {},
  fillW = {}, restTint = {}, tip = {}, px = -1, strips = {},
  relayout = false, move = nil, frameShown = nil }
local GRIP = 14          -- room above the strips for the frame's move grip
local HOT_X, HOT_Y = 420, 640   -- only before API 31 (no screen size)
-- Default place, as fractions of the screen in UI units, so it follows the
-- resolution and the UI scale: the strips' centre across, their bottom edge
-- down. /totabuffs where prints these for the place the player chose.
-- Measured on the owner's screen (2138x1202 UI units, scale 1.796), 2026-12-14.
B.HOT_CX, B.HOT_BY = 0.4993, 0.8527   -- 1.0.6: same left edge with the wider strips, 2 units lower
local applyHot = nil     -- defined below refreshHot

-- Does this rune put a buff on you? Seen on you before, or the game has a
-- spoken expiry warning for it (friendly timed buffs of 10 s or more).
-- Does this rune get a strip? Its rule decides (a timed buff shown on the
-- Hotbar). A skill missing from the rules gets one once seen giving you a buff
-- shorter than B.LONG (longer ones go to the panel: never both).
local function givesBuff(name)
  if not name or name == "" then return false end
  local rule = ruleFor(name)
  if rule then return rule.buff and rule.show == "hotbar" end
  local seen = S.known[name]
  if seen == nil then
    local k = B.Key(name)
    for n, v in pairs(S.known) do if B.Key(n) == k then seen = v; break end end
  end
  return type(seen) == "number" and seen > 0 and seen < B.LONG
end

local function hasTrigger(name)
  local rule = ruleFor(name)
  return rule ~= nil and rule.trigger ~= nil
end

-- The time left on a slot's buff: the effect its rule names, else the longest
-- effect (a skill with a strong short part and a longer weaker one is timed by
-- the longer one). A rule with a trigger and an effect counts only that effect
-- (Aetheric Feedback: the regeneration, not the +Focus).
local function liveFor(name)
  local b = live[name] or liveLower[B.Key(name)]
  if not b then
    local rule = ruleFor(name)
    if rule and rule.buffName then b = live[rule.buffName] or liveLower[B.Key(rule.buffName)] end
  end
  return b
end

local function buffTime(name)
  local b = liveFor(name)
  if not b then return nil end
  local rule = ruleFor(name)
  if rule and rule.effect then
    local rem, total = 0, 0
    for _, e in ipairs(b.effects) do
      if string.find(string.lower(e.label), rule.effect, 1, true) and e.rem > rem then rem, total = e.rem, e.total end
    end
    if rem > 0 then return rem, total end
    if rule.trigger then return nil end
  end
  if b.rem > 0 then return b.rem, b.total end
  return nil
end

-- The combat deck's slots 1..10 (left to right): the rune that is always
-- there (locked, or the only rune assigned to the slot), else nil.
local function readDeck(now)
  if now - hot.deckAt < 2 then return end
  hot.deckAt = now
  local okD, d = pcall(ShroudCurrentDeck)
  local name = (okD and type(d) == "table") and d.name or nil
  if name == hot.deck and now - (hot.layoutAt or -100) < 10 then return end
  hot.deck, hot.layoutAt = name, now
  local runes = {}
  if type(ShroudGetDeckLayout) == "function" then
    local ok, lay = pcall(ShroudGetDeckLayout)
    if ok and type(lay) == "table" and type(lay.slots) == "table" then
      for i, s in ipairs(lay.slots) do
        if i <= 10 and type(s) == "table" then
          if s.kind == "locked" and type(s.card) == "table" and s.card.kind == "rune" then runes[i] = s.card.name
          elseif s.kind == "assigned" and type(s.cards) == "table" and #s.cards == 1 and s.cards[1].kind == "rune" then runes[i] = s.cards[1].name end
        end
      end
    end
  end
  hot.runes = runes
end

-- The game's combat bar in UI units, measured on the owner's screen (2026-12-14, aligned
-- within 1 px): slots 63 wide, 69 from one slot's start to the next, 29 more between 5 and 6.
B.GEOM = { slot = 63, pitch = 69, extra = 29, h = 10 }
-- Indicator sizes (Settings > Size): 1 = a dot (colour only), 2 = a short strip, 3 = the full strip.
B.SIZES = { { w = 10, h = 10, fill = false }, { w = 32, h = 7, fill = true }, { w = 63, h = 10, fill = true } }

local function sizeSpec()
  return B.SIZES[S.hot.size] or B.SIZES[3]
end

local function hotGeometry()
  local g = B.GEOM
  return 9 * g.pitch + g.extra + g.slot, g.h + GRIP + 2
end

local function screenUI()
  if type(ShroudGetScreenInfo) ~= "function" then return nil end
  local ok, si = pcall(ShroudGetScreenInfo)
  if ok and type(si) == "table" and type(si.uiWidth) == "number" and si.uiWidth > 0 and type(si.uiHeight) == "number" then return si end
  return nil
end

-- The frame's top-left corner for the default place.
local function defaultHotPos()
  local w, ht = hotGeometry()
  local si = screenUI()
  if not si then return HOT_X, HOT_Y end
  local x = math.floor(si.uiWidth * B.HOT_CX - w / 2 + 0.5)
  local y = math.floor(si.uiHeight * B.HOT_BY - ht + 0.5)
  return math.max(0, x), math.max(0, y)
end

-- /totabuffs where: the place the player chose, as the fractions above.
function B.Where()
  if not hot.frame then ShroudConsoleLog("[Buff Monitoring] The strips are not built.") return end
  local x, y = hot.frame:GetPosition()
  local w, ht = hotGeometry()
  local si = screenUI()
  if not si or type(x) ~= "number" then
    ShroudConsoleLog("[Buff Monitoring] Strips at x=" .. tostring(x) .. ", y=" .. tostring(y) .. " (no screen size on this client).")
    return
  end
  local h = S.hot
  ShroudConsoleLog(string.format("[Buff Monitoring] TB_POS cx=%.4f by=%.4f | x=%d y=%d w=%d h=%d | ui=%dx%d scale=%.3f %s | size=%d",
    (x + w / 2) / si.uiWidth, (y + ht) / si.uiHeight, x, y, w, ht, si.uiWidth, si.uiHeight, tonumber(si.uiScale) or 0,
    tostring(si.mode), h.size or 3))
end

local function layoutHot()
  if not hot.frame then return end
  local g, sz = B.GEOM, sizeSpec()
  -- centred over the slot, bottom edge where the full strip's is
  local left = math.floor((g.slot - sz.w) / 2 + 0.5)
  for i, cell in ipairs(hot.cells) do
    local cw = (i == 5) and (g.pitch + g.extra) or ((i < 10) and g.pitch or g.slot)
    cell:SetStyle({ width = cw, height = g.h, marginRight = 0 })
    hot.strips[i]:SetStyle({ width = sz.w, height = sz.h, marginLeft = left, marginTop = g.h - sz.h })
    hot.fills[i]:SetStyle({ height = sz.h })
    hot.rests[i]:SetStyle({ height = sz.h })
    hot.fillW[i] = nil
  end
  local w, ht = hotGeometry()
  hot.frame:SetSize(w, ht)
end

-- 1.0.5: a click on a strip switches that skill's strip off (Sprint, used only
-- when needed) or back on. These images are ours, so their clicks run as us.
local function toggleStrip(i)
  local name = hot.runes[i]
  if not name then return end
  if S.hotOff[name] then
    S.hotOff[name] = nil
    say(dn(name) .. ": strip on.")
  else
    S.hotOff[name] = true
    say(dn(name) .. ": strip off (click its faint line to turn it back on).")
  end
  hot.tip[i] = nil
  markDirty()
end

local function buildHot()
  local okT, px = pcall(ShroudLoadTexture, B.PIXEL_FILE)
  hot.px = (okT and type(px) == "number") and px or -1
  if hot.px < 0 then error("cannot load " .. B.PIXEL_FILE) end
  local cells = {}
  for i = 1, 10 do
    local index = i
    local g = B.GEOM
    local fill = UI.Image{ texture = hot.px, width = g.slot, height = g.h, visible = false,
      onClick = function() toggleStrip(index) end,
      style = { flexShrink = 0, width = g.slot, height = g.h, backgroundColor = COLOURS.grey } }
    local rest = UI.Image{ texture = hot.px, width = 1, height = g.h, visible = false,
      onClick = function() toggleStrip(index) end,
      style = { flexGrow = 1, flexShrink = 1, width = 1, height = g.h, backgroundColor = COLOURS.track } }
    hot.fills[i], hot.rests[i] = fill, rest
    local strip = UI.Row{ style = { width = g.slot, height = g.h, flexShrink = 0 }, children = { fill, rest } }
    hot.strips[i] = strip
    cells[i] = UI.Row{ style = { width = g.pitch, height = g.h, flexShrink = 0 }, children = { strip } }
  end
  hot.cells = cells
  local w, ht = hotGeometry()
  local x0, y0 = defaultHotPos()
  hot.frame = UI.HudFrame{ id = "tb_hotbar", x = x0, y = y0, width = w, height = ht,
    children = { UI.Row{ style = { alignItems = "start", marginTop = GRIP }, children = cells } } }
  layoutHot()
  hot.frameShown = S.hot.show and (inCombat or S.hot.guide) and true or false
  hot.frame:SetVisible(hot.frameShown)
end

-- mode: nil (nothing), "bar" (fill = value), "off" (switched off: a faint line)
local function setBar(i, mode, value, colour, tip, restColour)
  local fill, rest = hot.fills[i], hot.rests[i]
  local visible = mode ~= nil
  if hot.shown[i] ~= visible then
    fill:SetVisible(visible); rest:SetVisible(visible); hot.shown[i] = visible
  end
  if not visible then return end
  if hot.tip[i] ~= tip then fill:SetTooltip(tip); rest:SetTooltip(tip); hot.tip[i] = tip end
  local sz = sizeSpec()
  local fw = 0
  if mode == "bar" then
    -- a dot shows only the colour; the strips also show the time left
    fw = sz.fill and math.floor(sz.w * math.max(0, math.min(1, value)) + 0.5) or sz.w
  end
  if hot.fillW[i] ~= fw then
    fill:SetStyle({ width = fw }); hot.fillW[i] = fw
  end
  if mode == "bar" and hot.colour[i] ~= colour then fill:SetStyle({ backgroundColor = colour }); hot.colour[i] = colour end
  local rt = restColour or ((mode == "off") and COLOURS.off or COLOURS.track)
  if hot.restTint[i] ~= rt then rest:SetStyle({ backgroundColor = rt }); hot.restTint[i] = rt end
end

local function refreshHot(now)
  applyHot()
  if not hot.frame or not S.hot.show then return end
  readDeck(now)
  for i = 1, 10 do
    local name = hot.runes[i]
    local buff = name and givesBuff(name)
    local trig = name and hasTrigger(name)
    local tip = name and (dn(name) .. (S.hotOff[name] and ": strip off. Click to turn it back on." or ": click to turn this strip off.")) or nil
    if name and S.hotOff[name] then
      setBar(i, "off", 0, nil, tip)
    elseif S.hot.guide then
      setBar(i, "bar", 1, (buff or trig) and COLOURS.green or COLOURS.grey, tip)
    elseif buff or trig then
      local rem, total = nil, nil
      if buff then rem, total = buffTime(name) end
      local win = trig and windows[B.Key(name)] or nil
      -- cast in time: its effect started after the trigger, so the window is used
      if win and rem and total and total > 0 and now - (total - rem) >= win.opened - 0.25 then
        windows[B.Key(name)] = nil
        win = nil
      end
      if win and win.closes > now then
        -- the trigger happened: flashing purple, draining over the window. It comes
        -- first, even while the skill's buff runs: it is the cue to cast now (1.3.3)
        -- bright magenta and white, swapping 4 times a second, the empty part lit too (1.3.4)
        setBar(i, "bar", (win.closes - now) / win.length, flash and COLOURS.windowHi or COLOURS.window, tip,
          flash and COLOURS.windowRestHi or COLOURS.windowRest)
      elseif rem then
        total = (total and total > 0) and total or math.max(rem, 1)
        setBar(i, "bar", rem / total, (rem <= B.SHORT_WARN) and COLOURS.orange or COLOURS.green, tip)
      elseif trig then
        setBar(i, nil)          -- a trigger skill shows only its window (and its buff), never red
      else
        -- missing: flashing red in combat, dark red otherwise
        setBar(i, "bar", 1, (inCombat and flash) and COLOURS.red or COLOURS.redDim, tip)
      end
    else
      setBar(i, nil)
    end
  end
end

function B.SetHotShown(on)
  S.hot.show = on == true
  markDirty()
end

-- Settings from the panel, applied here in our own tick (see PUI above).
-- The strips follow the game's combat bar: it is only on screen in combat mode
-- (Z), so are they (owner, 2026-12-14). The alignment guide keeps them shown.
local function hotWanted()
  return S.hot.show and (inCombat or S.hot.guide) and true or false
end

applyHot = function()
  if not hot.frame then return end
  if B.pendingNudge then
    local dx = B.pendingNudge
    B.pendingNudge = nil
    local x, y = hot.frame:GetPosition()
    if type(x) == "number" then hot.frame:SetPosition(x + dx, y) end
    markDirty()
  end
  local want = hotWanted()
  if hot.frameShown ~= want then hot.frame:SetVisible(want); hot.frameShown = want end
  if hot.relayout then hot.relayout = false; layoutHot() end
  local mv = hot.move
  if mv then
    hot.move = nil
    if mv.reset then hot.frame:SetPosition(defaultHotPos())
    else
      local x, y = hot.frame:GetPosition()
      local dx, dy = defaultHotPos()
      hot.frame:SetPosition((x or dx) + mv.dx, (y or dy) + mv.dy)
    end
  end
end

function B.Move(dx, dy)
  local mv = hot.move or { dx = 0, dy = 0 }
  if dx == nil then mv.reset = true else mv.dx, mv.dy = mv.dx + dx, mv.dy + dy end
  hot.move = mv
end

-- ---------------------------------------------------------------------------
-- The TotA Meter panel (built by TotA Meter when the tab first opens)
-- ---------------------------------------------------------------------------

local P = nil    -- panel elements
-- The panel belongs to TotA Meter (it builds it, in its own callback): only
-- TotA Meter's code may change it, and its controls run as TotA Meter. So the
-- panel never touches the hotbar strips, which belong to this add-on: it only
-- changes S.hot and sets hot.relayout / hot.move, and our own tick applies them.
local PUI = UI

local function iconSpec(name, liveIcon)
  if type(liveIcon) == "number" and liveIcon >= 0 then return liveIcon end
  if type(ShroudGetSkillIcon) == "function" then
    local ok, t = pcall(ShroudGetSkillIcon, name)
    if ok and type(t) == "number" and t >= 0 then return t end
  end
  return nil
end

local function lbl(text, cls, style) return PUI.Label{ text = text or "", class = cls or "text", style = style } end

-- One line: [group] [icon] name / effects   time  [notify] [x]
local function makeRow(withGroup)
  local r = {}
  r.group = withGroup and lbl("", "dim", { fontSize = 11, width = 70, whiteSpace = "nowrap", flexShrink = 0 }) or nil
  local Meter = TotaMeter
  local fallback = Meter and Meter.MetricIcon and Meter.MetricIcon("rune") or nil
  r.fallback = fallback
  if fallback then
    r.icon = PUI.Image{ texture = fallback.tex, uv = fallback.uv, width = 18, height = 18, style = { marginRight = 5, flexShrink = 0 } }
  end
  r.name = lbl("", "text", { fontSize = 12, whiteSpace = "nowrap", flexShrink = 1 })
  r.sub = lbl("", "dim", { fontSize = 10, whiteSpace = "wrap" })
  r.sub:SetVisible(false)
  local mid = PUI.Column{ style = { flexGrow = 1, flexShrink = 1 }, children = { r.name, r.sub } }
  r.time = lbl("", "bright", { fontSize = 12, width = 62, textAlign = "right", whiteSpace = "nowrap", flexShrink = 0 })
  r.toggle = PUI.Toggle{ text = "", value = true, tooltip = "Untick: no more warnings for this buff",
    onChange = function(_, on) if r.key then setMuted(r.key, not on) end end }
  r.remove = PUI.Button{ text = "x", tooltip = "Remove it (it comes back the next time you take it). On a blessing: clear the worn-off warning",
    onClick = function() if r.key then removeRec(r.key) end end,
    style = { fontSize = 10, paddingLeft = 5, paddingRight = 5, paddingTop = 0, paddingBottom = 0, marginLeft = 2 } }
  local kids = {}
  if r.group then kids[#kids + 1] = r.group end
  if r.icon then kids[#kids + 1] = r.icon end
  kids[#kids + 1] = mid
  kids[#kids + 1] = r.time
  kids[#kids + 1] = r.toggle
  kids[#kids + 1] = r.remove
  r.row = PUI.Row{ style = { alignItems = "center", marginTop = 2, minHeight = 22 }, children = kids }
  r.colour = nil
  return r
end

-- Icons (1.2.0): our own for Adventure, Castle Atos, Dungeon, food and potions;
-- Devotional and Attunement blessings use a picture per virtue / school when
-- the package has it (dev_<virtue>.png, shrine_<school>.png), else the game's.
B.ICON_FILES = { devotional = "ico_devotional.png", shrine = "ico_attunement.png", adventure = "ico_adventure.png",
  atos = "ico_atos.png", stack = "ico_dungeon.png", food = "ico_food.png", potion = "ico_food.png" }
B.VIRTUES = { "compassion", "honesty", "honor", "humility", "justice", "sacrifice", "spirituality", "valor" }
B.SCHOOLS = { "atenism", "chaos", "gaiaism", "lunaism", "necromancy", "sorcery", "tempestry", "thaumaturgy", "theurgy" }
B.HAVE_FILES = {}   -- the per-virtue / per-school pictures shipped, e.g. ["dev_valor.png"] = true
local texCache = {}

local function packageTexture(file)
  local t = texCache[file]
  if t == nil then
    local ok, id = pcall(ShroudLoadTexture, B.SLUG .. "/" .. file)
    t = (ok and type(id) == "number") and id or -1
    texCache[file] = t
  end
  return t >= 0 and t or nil
end

local function iconFile(rec)
  if not rec then return nil end
  local f = B.ICON_FILES[rec.group or ""] or B.ICON_FILES[rec.kind or ""]
  if f then return f end
  local l = string.lower(rec.name)
  if rec.group == "devotional" then
    for _, v in ipairs(B.VIRTUES) do
      if string.find(l, v, 1, true) and B.HAVE_FILES["dev_" .. v .. ".png"] then return "dev_" .. v .. ".png" end
    end
  elseif rec.group == "shrine" then
    for _, v in ipairs(B.SCHOOLS) do
      if string.find(l, v, 1, true) and B.HAVE_FILES["shrine_" .. v .. ".png"] then return "shrine_" .. v .. ".png" end
    end
  end
  return nil
end

local function setIcon(r, name, liveIcon, rec, dim)
  if not r.icon then return end
  local tint = dim and "#7a7a7a" or "#ffffff"
  if r.tint ~= tint then r.icon:SetTint(tint); r.tint = tint end
  local file = iconFile(rec)
  local tex = (file and packageTexture(file)) or iconSpec(name, liveIcon)
  local key = tex and ("t" .. tex) or "f"
  if r.iconKey == key then return end
  r.iconKey = key
  if tex then r.icon:SetTexture(tex); r.icon:SetUV(0, 0, 1, 1)
  elseif r.fallback then r.icon:SetTexture(r.fallback.tex); r.icon:SetUV(r.fallback.uv[1], r.fallback.uv[2], r.fallback.uv[3], r.fallback.uv[4]) end
end

local function setColour(r, colour)
  if r.colour == colour then return end
  r.colour = colour
  r.time:SetStyle({ color = colour })
end

-- Fills one row with a followed buff (rec), or "Empty" for a blessing place.
local function fillRow(r, rec, t, groupKey)
  r.key = rec and rec.name or nil
  if not rec then
    r.name:SetText("Empty"); r.name:SetStyle({ color = "@text-dim" })
    r.time:SetText(""); r.sub:SetVisible(false)
    r.toggle:SetVisible(false); r.remove:SetVisible(false)
    -- an empty blessing place keeps its group's icon, dimmed
    setIcon(r, "", nil, groupKey and { name = "", group = groupKey, kind = "blessing" } or nil, true)
    return
  end
  r.name:SetStyle({ color = S.muted[rec.name] and "@text-dim" or "@text" })
  r.name:SetText(dn(rec.name))
  r.name:SetTooltip(dn(rec.name) ~= rec.name and (dn(rec.name) .. " (" .. rec.name .. ")") or rec.name)
  local b = live[rec.name]
  setIcon(r, rec.name, b and b.icon or nil, rec)
  local muted = S.muted[rec.name] == true
  r.toggle:SetVisible(true)
  r.toggle:SetValue(not muted)
  local rem = b and b.rem or ((rec.endsAt or t) - t)
  if rec.expired then
    r.time:SetText("worn off"); setColour(r, muted and "@text-dim" or "@red")
  elseif not b then
    r.time:SetText("..."); setColour(r, "@text-dim")
  else
    r.time:SetText(span(rem))
    setColour(r, muted and "@text-dim" or ((rem <= B.TAB_WARN) and COLOURS.orange or "@text-bright"))
  end
  -- x: food, potions, skills always; a blessing place once it has worn off
  r.remove:SetVisible(rec.kind ~= "blessing" or rec.group == nil or rec.expired == true or endedEffects(rec, t) > 0)
  -- effects of different lengths (Castle Atos, Dungeon)
  local parts = {}
  for label, e in pairs(rec.effects or {}) do
    local er = (e.endsAt or t) - t
    parts[#parts + 1] = { label = label, text = label .. ": " .. ((er > 0) and span(er) or "worn off"), total = e.total or 0 }
  end
  table.sort(parts, function(a, c) return a.total > c.total end)
  if #parts > 0 then
    local out = {}
    for _, p in ipairs(parts) do out[#out + 1] = p.text end
    r.sub:SetText(table.concat(out, " · "))
    r.sub:SetVisible(true)
  else
    r.sub:SetVisible(false)
  end
end

local function sorted(kinds)
  local list = {}
  for _, rec in pairs(S.recs) do
    if kinds[rec.kind] and not (rec.kind == "blessing" and rec.group) then list[#list + 1] = rec end
  end
  table.sort(list, function(a, c)
    if (a.expired == true) ~= (c.expired == true) then return a.expired == true end
    return (a.endsAt or 0) < (c.endsAt or 0)
  end)
  return list
end

local function section(title)
  return lbl(title, "heading", { fontSize = 12, marginTop = 8, marginBottom = 2 })
end

-- A list's heading that folds it (1.4.0): click the arrow or the title. The
-- elements are TotA Meter's (the panel is): the click only flips the saved
-- state and folds the rows, all inside the panel.
local function foldHead(key, title)
  local h = { key = key, title = title, rows = {} }
  local function flip()
    S.opts.closed = S.opts.closed or {}
    S.opts.closed[key] = (not S.opts.closed[key]) or nil
    markDirty()
    if P and P.applyFolds then P.applyFolds() end
  end
  local open, closed = packageTexture("chev_open.png"), packageTexture("chev_closed.png")
  h.arrow = (open and closed) and PUI.Image{ texture = open, width = 12, height = 12, onClick = flip,
    style = { marginRight = 5, flexShrink = 0 } } or nil
  h.texOpen, h.texClosed = open, closed
  h.label = PUI.Button{ text = title, onClick = flip, style = { fontSize = 12, color = "@gold", backgroundColor = "#00000000",
    borderWidth = 0, paddingLeft = 0, paddingRight = 0, paddingTop = 0, paddingBottom = 0, flexShrink = 1 } }
  local kids = {}
  if h.arrow then kids[#kids + 1] = h.arrow end
  kids[#kids + 1] = h.label
  h.row = PUI.Row{ style = { alignItems = "center", marginTop = 8, marginBottom = 2 }, children = kids }
  return h
end

-- Size 1 / 2 / 3: the chosen one in gold. Its buttons are TotA Meter's (the
-- panel is), so they only change S.hot.size; our own tick re-lays the strips.
local function sizeRow()
  local btns = {}
  local function paint()
    for n, b in ipairs(btns) do b:SetStyle({ color = (n == (S.hot.size or 3)) and "@gold" or "@text" }) end
  end
  for n = 1, 3 do
    btns[n] = PUI.Button{ text = tostring(n), tooltip = ({ "A small dot", "A short strip", "The full strip" })[n],
      onClick = function()
        S.hot.size = n
        markDirty()
        hot.relayout = true
        paint()
      end,
      style = { fontSize = 11, paddingLeft = 9, paddingRight = 9, paddingTop = 1, paddingBottom = 1, marginRight = 3 } }
  end
  paint()
  return PUI.Row{ style = { alignItems = "center", marginTop = 4 }, children = {
    lbl("Size", "dim", { fontSize = 11, width = 96 }), btns[1], btns[2], btns[3] } }
end

local function toggle(caption, get, set)
  return PUI.Toggle{ text = caption, value = get(), onChange = function(_, on) set(on == true); markDirty() end,
    style = { fontSize = 11, marginTop = 2 } }
end

local moveStep = 10
local function moveRow()
  local function b(text, fn) return PUI.Button{ text = text, onClick = fn,
    style = { fontSize = 11, paddingLeft = 7, paddingRight = 7, paddingTop = 1, paddingBottom = 1, marginRight = 3 } } end
  local stepBtn = nil
  stepBtn = b("10 px", function()
    moveStep = (moveStep == 10) and 1 or 10
    stepBtn:SetText(moveStep .. " px")
  end)
  return PUI.Row{ style = { alignItems = "center", marginTop = 4 }, children = {
    lbl("Move strips", "dim", { fontSize = 11, width = 96 }),
    b("<", function() B.Move(-moveStep, 0) end), b(">", function() B.Move(moveStep, 0) end),
    b("^", function() B.Move(0, -moveStep) end), b("v", function() B.Move(0, moveStep) end),
    stepBtn, b("Reset", function() B.Move(nil) end) } }
end

-- The most the buff lists take on screen before they scroll (1.4.0).
local function heightRow()
  local value = lbl("", "text", { fontSize = 11, width = 44, textAlign = "right" })
  local function show() value:SetText(tostring(S.opts.maxH or B.MAX_H)) end
  show()
  return PUI.Row{ style = { alignItems = "center", marginTop = 4 }, children = {
    lbl("Height", "dim", { fontSize = 11, width = 96 }),
    PUI.Slider{ min = 160, max = 1000, step = 20, value = S.opts.maxH or B.MAX_H, style = { flexGrow = 1 },
      onChange = function(_, v)
        S.opts.maxH = math.floor((tonumber(v) or B.MAX_H) + 0.5); show(); markDirty()
        if P and P.fit then P.fit(true) end
      end },
    value } }
end

local function buildSettings()
  local kids = {
    section("Hotbar"),
    toggle("Strips above the combat deck slots", function() return S.hot.show end, function(on) B.SetHotShown(on) end),
    toggle("Alignment guide (all strips, to line them up)", function() return S.hot.guide end, function(on) S.hot.guide = on end),
    lbl("If you move the game's combat bar, tick the guide and move the strips with it: the buttons below, or the grip at their top-left corner (unlock the HUD to see it).", "dim",
      { fontSize = 10, whiteSpace = "wrap", marginTop = 2 }),
    moveRow(),
    sizeRow(),
    section("Panel"),
    heightRow(),
    section("Warnings"),
    toggle("Chat message before a buff ends and when it wears off", function() return S.opts.chat end, function(on) S.opts.chat = on end),
    toggle("Spoken warning (English game voice)", function() return S.opts.voice end, function(on) S.opts.voice = on end),
  }
  return PUI.Column{ visible = false, children = kids }
end

function B.BuildPanel(UIx)
  PUI = UIx or UI
  P = { groups = {}, skills = {}, items = {} }
  P.title = lbl("Buff Monitoring", "title", { fontSize = 14 })
  -- the version beside the title, small and dim (1.4.1)
  P.version = lbl("v" .. B.VERSION, "dim", { fontSize = 11, marginLeft = 6, flexGrow = 1 })
  P.settings = buildSettings()
  -- 1.2.2: a gear (not a "Settings" button); lit while the settings show, and
  -- the settings replace the buff lists (hotbar and warnings only)
  local gearTex = packageTexture("gear.png")
  local gearCell = nil
  local gearPic = nil
  local function paintGear()
    gearCell:SetStyle({ borderColor = P.settingsOpen and "@gold" or "#00000000",
      backgroundColor = P.settingsOpen and "#c7a66c33" or "#00000000" })
    if gearPic and gearTex then gearPic:SetTint(P.settingsOpen and "#ffffff" or "#a08f6a") end
  end
  local function toggleSettings()
    P.settingsOpen = not P.settingsOpen
    P.settings:SetVisible(P.settingsOpen)
    P.scroll:SetVisible(not P.settingsOpen)
    P.title:SetText(P.settingsOpen and "Buff Monitoring: settings" or "Buff Monitoring")
    paintGear()
  end
  if gearTex then
    gearPic = PUI.Image{ texture = gearTex, width = 20, height = 20, onClick = toggleSettings }
  else
    gearPic = PUI.Button{ text = "*", onClick = toggleSettings, style = { fontSize = 12, paddingLeft = 6, paddingRight = 6, paddingTop = 0, paddingBottom = 0 } }
  end
  gearCell = PUI.Column{ tooltip = "Settings", style = { alignItems = "center", justifyContent = "center",
    paddingLeft = 3, paddingRight = 3, paddingTop = 3, paddingBottom = 3, borderWidth = 1, borderRadius = 4 }, children = { gearPic } }
  local kids = {}
  -- 1.4.0: each list folds under its heading; the lists scroll past a height
  local function body(h)
    h.body = PUI.Column{ children = {} }
    kids[#kids + 1] = h.row
    kids[#kids + 1] = h.body
    return h
  end
  P.heads = {
    body(foldHead("blessings", "Blessings")),
    body(foldHead("skills", "Long skill buffs and other blessings")),
    body(foldHead("items", "Food and potions")),
  }
  local hb, hs, hi = P.heads[1], P.heads[2], P.heads[3]
  for _, g in ipairs(B.GROUPS) do
    P.groups[g.key] = {}
    for i = 1, g.cap do
      local r = makeRow(true)
      r.group:SetText(i == 1 and g.label or "")
      P.groups[g.key][i] = r
      hb.body:Add(r.row)
    end
  end
  P.skillEmpty = lbl("None yet: they appear when you cast them.", "dim", { fontSize = 11 })
  hs.body:Add(P.skillEmpty)
  for i = 1, B.POOL_SKILL do
    local r = makeRow(false); r.row:SetVisible(false); P.skills[i] = r; hs.body:Add(r.row)
  end
  P.itemEmpty = lbl("None yet: they appear when you eat or drink one.", "dim", { fontSize = 11 })
  hi.body:Add(P.itemEmpty)
  for i = 1, B.POOL_ITEM do
    local r = makeRow(false); r.row:SetVisible(false); P.items[i] = r; hi.body:Add(r.row)
  end
  P.content = PUI.Column{ style = { flexShrink = 0, paddingRight = 8 }, children = kids }
  P.scroll = PUI.Scroll{ style = { flexShrink = 0 }, children = { P.content } }
  P.scrollH = nil

  function P.applyFolds()
    local closed = S.opts.closed or {}
    for _, h in ipairs(P.heads) do
      local shut = closed[h.key] == true
      h.body:SetVisible(not shut)
      if h.arrow then h.arrow:SetTexture(shut and h.texClosed or h.texOpen) end
      h.label:SetText(h.title .. ((shut and h.count and h.count > 0) and ("  (" .. h.count .. ")") or ""))
    end
    P.fit(true)
  end

  -- The scroll box takes the lists' own height, up to the chosen most.
  function P.fit(force)
    local _, ch = P.content:GetSize()
    local most = S.opts.maxH or B.MAX_H
    local want = ch and math.min(math.ceil(ch) + 2, most) or most
    if force or not P.scrollH or math.abs(want - P.scrollH) > 1 then
      P.scrollH = want
      P.scroll:SetStyle({ height = want })
    end
  end

  local root = PUI.Column{ style = { flexShrink = 0 }, children = {
    PUI.Row{ style = { alignItems = "center", marginBottom = 2 }, children = { P.title, P.version, gearCell } },
    P.settings, P.scroll } }
  paintGear()
  P.applyFolds()
  return root
end

local function fillPool(pool, list, emptyLabel, t)
  for i, r in ipairs(pool) do
    local rec = list[i]
    r.row:SetVisible(rec ~= nil)
    if rec then fillRow(r, rec, t) end
  end
  emptyLabel:SetVisible(#list == 0)
end

function B.RefreshPanel(now)
  if not P or not S then return end
  local t = clock()
  for _, g in ipairs(B.GROUPS) do
    local list = S.slots[g.key] or {}
    for i, r in ipairs(P.groups[g.key]) do
      local name = list[i]
      fillRow(r, name and S.recs[name] or nil, t, g.key)
    end
  end
  local skills, items = sorted({ skill = true, blessing = true }), sorted({ food = true, potion = true })
  fillPool(P.skills, skills, P.skillEmpty, t)
  fillPool(P.items, items, P.itemEmpty, t)
  -- a folded list shows how many it holds
  local nb = 0
  for _, g in ipairs(B.GROUPS) do nb = nb + #(S.slots[g.key] or {}) end
  local counts = { blessings = nb, skills = #skills, items = #items }
  local changed = false
  for _, h in ipairs(P.heads) do
    if h.count ~= counts[h.key] then h.count = counts[h.key]; changed = true end
  end
  if changed then P.applyFolds() else P.fit(false) end
end

-- ---------------------------------------------------------------------------
-- /totabuffs: what the add-on sees on the buff bar (to check the groups)
-- ---------------------------------------------------------------------------

local function dump()
  scan()
  local n = 0
  for name, b in pairs(live) do
    n = n + 1
    local kind, group = classify(b)
    ShroudConsoleLog(string.format("[Buff Monitoring] %s = %s | %s | %s left of %s (rune list %s, buff bar %s) | %s%s%s", dn(name), name, tostring(b.cat),
      span(b.rem), span(b.total), span(b.remRune), b.remFlat and span(b.remFlat) or "-",
      kind or (givesBuff(name) and "hotbar" or "-"), group and (" / " .. group) or "", S.muted[name] and " (unticked)" or ""))
    for _, e in ipairs(b.effects) do
      ShroudConsoleLog(string.format("[Buff Monitoring]     effect \"%s\": %s left of %s", e.label, span(e.rem), span(e.total)))
    end
  end
  if n == 0 then ShroudConsoleLog("[Buff Monitoring] No buffs on you right now.") end
end

local function deckReport()
  hot.deckAt, hot.layoutAt = -100, -100
  readDeck(ShroudTime or 0)
  local raw = {}
  local okL, list = pcall(ShroudGetPlayerBuff)
  if okL and type(list) == "table" then
    for _, r in ipairs(list) do
      if type(r) == "table" and type(r.RuneName) == "string" then
        raw[#raw + 1] = string.format("%s (%s%s%s)", r.RuneName, tostring(r.Category), r.IsDebuff and ", debuff" or "", r.FromYou and ", yours" or "")
      end
    end
  end
  ShroudConsoleLog("[Buff Monitoring] buffs the game lists: " .. (#raw > 0 and table.concat(raw, "; ") or "none"))
  for i = 1, 10 do
    local name = hot.runes[i]
    if not name then
      ShroudConsoleLog(string.format("[Buff Monitoring] slot %d: no fixed skill (empty, or several skills share it)", i % 10))
    else
      local rule = ruleFor(name)
      local rem, total = buffTime(name)
      ShroudConsoleLog(string.format("[Buff Monitoring] slot %d: %s | rule: %s | learned: %s | buff found: %s | strip: %s", i % 10, name,
        rule and ((rule.show or "?") .. (rule.effect and (", watches \"" .. rule.effect .. "\"") or "")) or "none",
        S.known[name] and span(S.known[name]) or "no", liveFor(name) and (rem and (span(rem) .. " left") or "yes, but no time") or "no",
        S.hotOff[name] and "off" or (hasTrigger(name) and "trigger" or (givesBuff(name) and "yes" or "no"))))
    end
  end
end

local function command(args)
  if type(args) == "table" then args = table.concat(args, " ") end
  local cmd = string.lower(string.match(tostring(args or ""), "^%s*(%S*)") or "")
  if cmd == "reset" then
    local hotKeep = S.hot
    S = defaults(); S.hot = hotKeep
    markDirty(); save(true)
    ShroudConsoleLog("[Buff Monitoring] Forgot every followed buff (the hotbar settings stay).")
  elseif cmd == "hotbar" then
    B.SetHotShown(not S.hot.show)
  elseif cmd == "where" then
    B.Where()
  elseif cmd == "deck" then
    deckReport()
  elseif cmd == "trace" then
    traceUntil = (ShroudTime or 0) + 60
    ShroudConsoleLog("[Buff Monitoring] trace on for 60 s: every critical, dodge, parry and block the add-on receives, and the windows it opens.")
  else
    dump()
    ShroudConsoleLog("[Buff Monitoring] /totabuffs lists your buffs · hotbar: show or hide the strips · where: the strips' place and size · deck: what each slot's strip reads · trace: 60 s of trigger events · reset: forget the list.")
  end
end

-- ---------------------------------------------------------------------------
-- Game callbacks
-- ---------------------------------------------------------------------------

local function tick()
  local now = ShroudTime or 0
  flash = not flash
  if scan() then track(now) end
  refreshHot(now)
  save(false)
end

local function guardedTick()
  local ok, err = pcall(tick)
  if not ok then
    errors = errors + 1
    if errors == 1 or errors % 200 == 0 then ShroudConsoleLog("[Buff Monitoring] Error (x" .. errors .. "): " .. tostring(err)) end
  end
end

function ShroudOnStart()
  local Meter = TotaMeter
  if type(Meter) ~= "table" or type(Meter.RegisterTab) ~= "function" then
    ShroudConsoleLog("[Buff Monitoring] needs TotA Meter 1.4.3 or later: install or update TotA Meter, then /lua reload.")
    return
  end
  load()
  loadRules()
  started = true
  local now = ShroudTime or 0
  settleUntil = now + B.SETTLE
  local okC, c = pcall(ShroudGetPlayerCombatMode)
  inCombat = okC and c == true
  local okH, errH = pcall(buildHot)
  if not okH then ShroudConsoleLog("[Buff Monitoring] The hotbar strips could not be built: " .. tostring(errH)) end
  local tabTexture = nil
  local ok, reason = Meter.RegisterTab{
    id = "buffs", name = "Buff Monitoring", width = B.PANEL_W,
    icon = function()
      if tabTexture == nil then
        local okT, tex = pcall(ShroudLoadTexture, B.TAB_ICON_FILE)
        tabTexture = (okT and type(tex) == "number") and tex or -1
      end
      return tabTexture
    end,
    build = function(UIx) return B.BuildPanel(UIx) end,
    refresh = function(n) B.RefreshPanel(n) end,
    badge = function() return badge() end,
  }
  if not ok then ShroudConsoleLog("[Buff Monitoring] Could not add the TotA Meter tab (" .. tostring(reason) .. ").") end
  local okCmd = pcall(Shroud.Command, { name = "totabuffs", help = "Buff Monitoring: list your buffs; /totabuffs hotbar, where, deck, trace, reset.",
    run = function(args) local okR, e = pcall(command, args) if not okR then ShroudConsoleLog("[Buff Monitoring] " .. tostring(e)) end end })
  if not okCmd then ShroudConsoleLog("[Buff Monitoring] /totabuffs is not available.") end
  ShroudRegisterPeriodic("tb_tick", guardedTick, B.TICK, true)
  ShroudConsoleLog("[Buff Monitoring] " .. B.VERSION .. " ready (" .. B.RULE_COUNT .. " skill rules): hover the tab on the right of the TotA Meter HUD.")
end

-- Trigger windows (1.3.0): the combat lines your combat chat shows.
local MAGIC = { life = true, death = true, sun = true, lunar = true, earth = true, water = true, fire = true, air = true,
  chaos = true, curse = true }
local PHYSICAL = { handToHand = true, blade = true, polearm = true, bludgeon = true, ranged = true, shield = true }

local traceUntil = 0

local function onCombatEvents(events)
  if type(events) ~= "table" then return end
  local now = ShroudTime or 0
  local tracing = now < traceUntil
  for _, e in ipairs(events) do
    if type(e) == "table" then
      local fired = {}
      if e.fromYou and e.kind == "critical" and not e.dot then
        if MAGIC[e.damageType] then fired.spellCritical = true end
        if PHYSICAL[e.damageType] then fired.weaponCritical = true end
      end
      if e.fromYou and e.kind == "criticalHeal" then fired.criticalHeal = true end
      if e.toYou and e.kind == "critical" then fired.criticalTaken = true end
      if e.toYou and (e.kind == "dodge" or e.kind == "parry" or e.kind == "block") then fired[e.kind] = true end
      -- casting the skill closes its window
      if e.fromYou and type(e.rune) == "string" and e.rune ~= "" then windows[B.Key(e.rune)] = nil end
      local opened = {}
      if next(fired) then
        for key, rule in pairs(B.RULES) do
          if rule.trigger and fired[rule.trigger] then
            local length = windowFor(rule, now)
            windows[key] = { closes = now + length, length = length, opened = now }
            opened[#opened + 1] = rule.skill .. string.format(" %.1f s", length)
          end
        end
      end
      if tracing and (e.fromYou or e.toYou) and e.kind ~= "hit" and e.kind ~= "heal" then
        ShroudConsoleLog(string.format("[Buff Monitoring] trace: %s | %s | damage %s%s | %s%s -> %s", tostring(e.kind), tostring(e.rune),
          tostring(e.damageType), e.dot and " (tick)" or "", e.fromYou and "from you" or "", e.toYou and "to you" or "",
          #opened > 0 and ("window: " .. table.concat(opened, ", ")) or "no window"))
      end
    end
  end
end
B.OnCombatEvents = onCombatEvents

function ShroudOnCombatEvents(events, dropped)
  if not started then return end
  local ok, err = pcall(onCombatEvents, events)
  if not ok then
    errors = errors + 1
    if errors == 1 or errors % 200 == 0 then ShroudConsoleLog("[Buff Monitoring] Error (x" .. errors .. "): " .. tostring(err)) end
  end
end

function ShroudOnSceneLoaded(sceneName)
  settleUntil = (ShroudTime or 0) + B.SETTLE
  hot.deckAt, hot.layoutAt = -100, -100
end

function ShroudOnCombatModeChanged(on) inCombat = on == true end

function ShroudOnBeforeLogOut()
  if not started then return end
  markDirty(); save(true)
  pcall(ShroudFlushSavedVars)
end

function ShroudOnDisableScript()
  if not started then return end
  markDirty(); save(true)
  if type(TotaMeter) == "table" and type(TotaMeter.UnregisterTab) == "function" then pcall(TotaMeter.UnregisterTab, "buffs") end
end
