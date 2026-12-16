-- TotA Meter DLC - Bosses count (a TotA Meter DLC, owner 2026-12-14).
--
-- A skull tab on the TotA Meter HUD (after Buff Monitoring's). Hovering it
-- opens a panel with every boss that gives a trophy or a coffer, one thin line
-- each, with how many times you killed it. Where the game's achievement journal
-- has a kill counter for the boss ("X Slain", "X Vanquished", "Coffer of X"),
-- that is the count (1.2.0, owner 2026-12-15). Kills seen in the combat chat
-- (the boss's death line, or your target dying after you hit it) are added
-- until the journal catches up, and are the count for bosses with no counter.
-- The settings (gear) can add - and + buttons to those lines.
--
-- Needs TotA Meter 1.4.3 (TotaMeter.RegisterTab); it does nothing on its own.
-- The boss list is bosses.json (built from the owner's boss registry sheet).
-- Every local starts with an explicit value (see TotA Meter's core.lua).
--
-- Ownership (rules learned with Buff Monitoring, 2026-12-13): the panel is
-- built in TotA Meter's hover handler, so its elements and their handlers
-- belong to TotA Meter. Panel handlers only change data (S) and panel elements;
-- saving runs in this add-on's own tick and callbacks.

local UI = Shroud.UI
local K = {}

K.VERSION = "1.3.5"
K.SLUG = "tota-bosses"
K.TAB_ID = "bosses"
K.AFTER_TAB = "buffs"   -- our tab sits after Buff Monitoring's (owner, 2026-12-14)
K.TAB_ICON_FILE = K.SLUG .. "/tab.png"
K.TICK = 0.5             -- seconds between checks of the target and saves
K.SAVE_EVERY = 10        -- seconds between saves (and at logout)
K.SYNC_EVERY = 60        -- seconds between reads of the game's achievements
K.HIT_MEMORY = 300       -- a boss you hit counts when you then see it dead as your target within this
K.SAME_KILL = 20         -- seconds: the combat line and the dead target of one kill count once
K.PANEL_W = 290
K.LIST_H = 440           -- the list scrolls past this height
K.LIST_H_SETTINGS = 300  -- shorter under the settings, where its lines set the respawn timers
K.ROW_H = 15             -- one thin line per boss (owner: "there's a lot of bosses")
K.FONT = 10
K.FIRST_ROWS = 12        -- lines built at once; the rest come K.ROWS_PER_REFRESH at a time (the game
K.ROWS_PER_REFRESH = 3   -- 1.3.4: 10 (80 elements twice a second) hit the limit in game (owner, 2026-12-15)  -- refuses elements made faster than ~200 a second after a burst of 500)
K.RESPAWN_STEP = 10      -- minutes: respawn timers are set in steps of 10 minutes (owner, 2026-12-15)
K.RESPAWN_MAX = 1440     -- minutes
K.TIMER_W = 52           -- "1:00:00 |"
K.COUNT_W = 34           -- "60+1"
K.BTN_W = 17             -- an 11 px mark and its margins
K.COFFER_STEPS = { 5, 10, 25, 50, 100 }

local GOLD, DIM, BRIGHT = "#c7a66b", "@text-dim", "@text-bright"

-- ---------------------------------------------------------------------------
-- The bosses (bosses.json)
-- ---------------------------------------------------------------------------

K.BOSSES = {}   -- { name, where, trophy, coffer, key }
K.BY_KEY = {}   -- K.Key(name) -> boss

-- Lower case, letters and digits only: "Ras'al'horag, Undead Lord" -> "rasalhoragundeadlord".
function K.Key(name)
  if type(name) ~= "string" then return "" end
  return (string.gsub(string.lower(name), "[^%w]", ""))
end

local function loadBosses()
  K.BOSSES, K.BY_KEY = {}, {}
  if ShroudLoadData == nil then
    ShroudConsoleLog("[Bosses count] This game version cannot read the boss list (ShroudLoadData).")
    return
  end
  local ok, data = pcall(ShroudLoadData, "bosses.json")
  if not ok or type(data) ~= "table" then
    ShroudConsoleLog("[Bosses count] bosses.json could not be read: " .. tostring(data))
    return
  end
  for _, b in ipairs(data) do
    if type(b) == "table" and type(b.name) == "string" and b.name ~= "" then
      local boss = { name = b.name, where = type(b.where) == "string" and b.where or "",
        trophy = b.trophy == true, coffer = b.coffer == true, key = K.Key(b.name),
        respawn = tonumber(b.respawn) or 0 }
      K.BOSSES[#K.BOSSES + 1] = boss
      K.BY_KEY[boss.key] = boss
    end
  end
end

-- The boss a name from the game means: exact, or without a leading "the"
-- ("Coffer of the Aether Dragon" names "Aether Dragon").
local function bossNamed(name)
  if type(name) ~= "string" or name == "" then return nil end
  local b = K.BY_KEY[K.Key(name)]
  if b then return b end
  local bare = string.match(name, "^[Tt]he%s+(.+)$")
  if bare then return K.BY_KEY[K.Key(bare)] end
  return nil
end
K.BossNamed = bossNamed

-- ---------------------------------------------------------------------------
-- State (character saved variable "state")
-- ---------------------------------------------------------------------------

local S = nil
local saveDirty = false
local lastSave = 0
local started = false
local errors = 0
local panelDirty = true     -- the panel's lines need filling again
local syncAt = -1000        -- when the achievements were last read
local syncPending = true
local logUntil = 0          -- /totabosses log: print every death line until then

local function defaults()
  return {
    v = 1,
    counts = {},   -- boss name -> kills
    last = {},     -- boss name -> wall-clock time of the last kill
    game = {},     -- boss name -> the kills the game's achievement rows show (nil: no row)
    pending = {},  -- boss name -> { clock times }: kills seen since the game's number last went up
    respawn = {},  -- boss name -> respawn minutes set in the settings (0 = no timer)
    opts = {
      buttons = false,    -- - and + on each line
      auto = true,        -- count kills from the combat chat and the target
      sync = true,        -- show the game's kill counter where it has one
      hideZero = false,   -- hide bosses never killed
      byKills = false,    -- most kills first (else by name)
      chat = true,        -- a chat line on each kill
    },
  }
end

local function load()
  S = defaults()
  local ok, saved = pcall(ShroudGetSavedVar, "state", "character")
  if not ok or type(saved) ~= "table" then return end
  for _, k in ipairs({ "counts", "last", "game", "pending", "respawn" }) do
    if type(saved[k]) == "table" then S[k] = saved[k] end
  end
  if type(saved.opts) == "table" then
    for k, v in pairs(saved.opts) do
      if type(v) == type(S.opts[k]) then S.opts[k] = v end
    end
  end
end

local function markDirty() saveDirty = true; panelDirty = true end

local function save(force)
  if not S or not saveDirty then return end
  local now = ShroudTime or 0
  if not force and now - lastSave < K.SAVE_EVERY then return end
  lastSave = now
  local ok, res = pcall(ShroudSetSavedVar, "state", S, "character")
  if ok and res ~= false then saveDirty = false end
end

local function clock()
  local ok, t = pcall(os.time)
  if ok and type(t) == "number" then return t end
  return ShroudTime or 0
end

local function say(text)
  if S and S.opts.chat then ShroudConsoleLog("[c7a66b][Bosses count][-] " .. tostring(text)) end
end

K.PENDING_MAX = 7200   -- seconds: a kill the game never counted stops showing as pending

-- The game's achievement journal counts every kill of a boss that has
-- trophy or coffer rows ("X Slain", "X Vanquished", "Coffer of X"). Where it
-- has one, that number is the count, plus the kills seen since the journal
-- last moved (it refreshes later than the kill). Elsewhere, the add-on's own count.
function K.FromGame(name) return S ~= nil and S.opts.sync == true and S.game[name] ~= nil end
function K.Pending(name) local p = S and S.pending[name] return (type(p) == "table") and #p or 0 end
function K.Own(name) return (S and S.counts[name]) or 0 end
function K.Count(name)
  if K.FromGame(name) then return S.game[name] + K.Pending(name) end
  return K.Own(name)
end
function K.CountText(name)
  if K.FromGame(name) and K.Pending(name) > 0 then return string.format("%d+%d", S.game[name], K.Pending(name)) end
  return tostring(K.Count(name))
end

-- Respawn timers: minutes from the settings, else bosses.json's default (0 = none).
-- The timer runs from the last kill this add-on saw (combat chat, dead target or +).
function K.Respawn(boss)
  local m = S and S.respawn[boss.name]
  if type(m) == "number" then return m end
  return boss.respawn or 0
end

local function clockSecs(t)
  t = math.max(0, math.floor(t + 0.5))
  local h, m, sec = math.floor(t / 3600), math.floor(t / 60) % 60, t % 60
  if h > 0 then return string.format("%d:%02d:%02d", h, m, sec) end
  return string.format("%d:%02d", m, sec)
end

-- text and colour of the timer cell, with the separator before the count
function K.TimerText(boss, nowClock, settings)
  local mins = K.Respawn(boss)
  if settings then
    if mins <= 0 then return "off |", DIM end
    if mins % 60 == 0 then return string.format("%dh |", math.floor(mins / 60)), GOLD end
    if mins > 60 then return string.format("%dh%02d |", math.floor(mins / 60), mins % 60), GOLD end
    return string.format("%dm |", mins), GOLD
  end
  if mins <= 0 then return "|", DIM end
  local last = S and S.last[boss.name]
  if type(last) ~= "number" then return "-- |", DIM end
  local left = last + mins * 60 - nowClock
  if left > 0 then return clockSecs(left) .. " |", "#e8a23a" end
  return "up |", "#6fbf5a"
end

local function setCount(boss, n)   -- the add-on's own count
  n = math.max(0, math.floor(n))
  S.counts[boss.name] = (n > 0) and n or nil
  markDirty()
end

-- ---------------------------------------------------------------------------
-- Counting kills
-- ---------------------------------------------------------------------------

local seen = {}      -- "k<targetKey>" (combat line) or "t<targetId>" (target) -> ShroudTime it was counted
-- A respawned boss can come back under the same key or id while you stay in the scene
-- (1.3.1 missed Paxillus Involutus's second kill that way), so a key only blocks
-- for as long as one corpse lasts.
K.SEEN_LINE = 60     -- s: one kill's death line repeated
K.SEEN_TARGET = 300  -- s: one corpse kept as target
local function wasSeen(id, now, span)
  local t = id and seen[id]
  return t ~= nil and now - t < span
end
local recent = {}    -- boss name -> { at, how }: the last kill counted, to count one kill once
local hitAt = {}     -- boss name -> when you (or your pet) last hit it

local function addKill(boss, how)
  local now = ShroudTime or 0
  recent[boss.name] = { at = now, how = how }
  setCount(boss, K.Own(boss.name) + 1)
  S.last[boss.name] = clock()
  if S.game[boss.name] ~= nil then
    local p = S.pending[boss.name] or {}
    p[#p + 1] = clock()
    S.pending[boss.name] = p
  end
  say(string.format("%s killed: %d kill%s.", boss.name, K.Count(boss.name), K.Count(boss.name) == 1 and "" or "s"))
end

local function onCombatEvents(events)
  if type(events) ~= "table" then return end
  local now = ShroudTime or 0
  local logging = now < logUntil
  for _, e in ipairs(events) do
    if type(e) == "table" then
      if e.kind == "death" then
        local boss = bossNamed(e.target)
        if logging then
          ShroudConsoleLog(string.format("[Bosses count] death line: \"%s\" -> \"%s\" (key %s%s)%s", tostring(e.source), tostring(e.target),
            tostring(e.targetKey), e.fromYou and ", yours" or (e.fromYourPet and ", your pet's" or (e.party and ", party" or "")),
            boss and (" = boss " .. boss.name) or " (not a boss)"))
        end
        if boss and S.opts.auto then
          local id = (type(e.targetKey) == "number" and e.targetKey ~= 0) and ("k" .. e.targetKey) or nil
          local r = recent[boss.name]
          if wasSeen(id, now, K.SEEN_LINE) then
            -- counted already
          elseif r and now - r.at < K.SAME_KILL and (r.how == "target" or id == nil) then
            if id then seen[id] = now end   -- the dead target was this one
          else
            if id then seen[id] = now end
            addKill(boss, "chat")
          end
        end
      elseif (e.fromYou or e.fromYourPet) and (tonumber(e.amount) or 0) > 0 and e.kind ~= "heal" and e.kind ~= "criticalHeal" then
        local boss = bossNamed(e.target)
        if boss then hitAt[boss.name] = now end
      end
    end
  end
end
K.OnCombatEvents = onCombatEvents

-- A boss you hit, now dead as your target: a kill the combat chat did not show
-- (another group's killing blow, out of chat range).
local function checkTarget(now)
  if not S.opts.auto or ShroudHasTarget == nil then return end
  local okH, has = pcall(ShroudHasTarget)
  if not okH or not has then return end
  local okD, dead = pcall(ShroudIsTargetDead)
  if not okD or not dead then return end
  local okN, name = pcall(ShroudGetTargetName)
  local boss = okN and bossNamed(name) or nil
  if not boss then return end
  local okI, tid = pcall(ShroudGetTargetId)
  local id = "t" .. tostring(okI and tid or name)
  if wasSeen(id, now, K.SEEN_TARGET) then return end
  seen[id] = now
  local hit = hitAt[boss.name]
  if not hit or now - hit > K.HIT_MEMORY then return end
  local r = recent[boss.name]
  if r and now - r.at < K.SAME_KILL then return end
  addKill(boss, "target")
end

-- ---------------------------------------------------------------------------
-- The game's own counters: coffers ("Coffer of X (5 Kills)": its value is the
-- kills the game counted since Build 404) and trophies (earned = killed once).
-- Counts are only ever raised to them, never lowered.
-- ---------------------------------------------------------------------------

K.TROPHY_STEPS = { 1, 10, 100 }   -- owner: trophies at the 1st, 10th and 100th kill
K.WORD_FOR_STEP = { [1] = "Slain", [10] = "Vanquished", [100] = "Vanquished" }

-- The game's achievement journal (seen in game on 2026-12-15, category Bosses):
--   "<Boss> Slain (<Type>)"       goal 1, reward "<Boss> Trophy"   ("Troll Slain" has no type)
--   "<Boss> Vanquished (<Type>)"  goal 10 and goal 100, rewards the Silver and Gold trophies
--   "Coffer of <Boss> (N Kills)"  goal N
-- Every row's value is the boss's full kill count (Troll 60/1, 60/10, 60/100), and
-- the journal shows only the earned steps and the next one.
local function stripType(s) return (string.gsub(s, "%s*%b()%s*$", "")) end

local function parseRow(row, bossesOnly)
  local name = type(row) == "table" and row.name or nil
  if type(name) ~= "string" then return nil end
  local raw, n = string.match(name, "^Coffer of (.-) %((%d+) Kills%)$")
  if raw then return raw, "coffer", tonumber(n), "Coffer" end
  if bossesOnly and row.category ~= "Bosses" then return nil end
  local bare = stripType(name)
  local word = nil
  raw = string.match(bare, "^(.-) Slain$")
  if raw then word = "Slain" else
    raw = string.match(bare, "^(.-) Vanquished$")
    if raw then word = "Vanquished" end
  end
  if not raw then   -- older names: "<Boss> [Silver |Gold ]Trophy"
    local tier = nil
    raw, tier = string.match(name, "^(.-) (Gold) Trophy$")
    if not raw then raw, tier = string.match(name, "^(.-) (Silver) Trophy$") end
    if not raw then raw = string.match(name, "^(.-) Trophy$"); tier = raw and "Trophy" or nil end
    if raw then word = tier end
  end
  if not raw or raw == "" then return nil end
  local step = tonumber(row.goal) or 0
  if word == "Gold" then step = 100 elseif word == "Silver" then step = 10 elseif word == "Trophy" then step = 1 end
  return raw, "trophy", step, word
end

-- Returns { [key] = { raw, boss, kills, coffers = {N = true}, trophies = {N = word} } }.
local function readGame()
  if ShroudGetAchievements == nil then return nil end
  local ok, rows = pcall(ShroudGetAchievements)
  if not ok or type(rows) ~= "table" then return nil end
  local bossesOnly = false
  for _, row in ipairs(rows) do
    if type(row) == "table" and row.category == "Bosses" then bossesOnly = true; break end
  end
  local found = {}
  for _, row in ipairs(rows) do
    local raw, kind, step, word = parseRow(row, bossesOnly)
    if raw then
      local key = K.Key(string.gsub(raw, "^[Tt]he%s+", ""))
      local e = found[key]
      if not e then e = { raw = raw, boss = bossNamed(raw), kills = 0, coffers = {}, trophies = {} }; found[key] = e end
      if kind == "coffer" then e.coffers[step] = true else e.trophies[step] = word end
      local v = tonumber(row.value) or 0
      if row.complete == true or (kind == "trophy" and row.earned == true and (tonumber(row.totalRungs) or 0) <= 1) then
        v = math.max(v, step)
      end
      e.kills = math.max(e.kills, v)
    end
  end
  return found
end
K.ReadGame = readGame

local function syncGame(report)
  local found = readGame()
  if not found then
    if report then ShroudConsoleLog("[Bosses count] The game's achievements are not loaded yet: try again in a moment.") end
    return
  end
  local now = clock()
  local changed = {}
  for _, e in pairs(found) do
    local boss = e.boss
    if boss then
      local name = boss.name
      local old = S.game[name]
      local p = S.pending[name] or {}
      if old ~= nil and e.kills > old then
        -- the journal went up by more kills than the add-on saw: a kill it missed (the
        -- killing blow's line was not passed on). Start the respawn timer now, the
        -- closest time known (the journal only refreshes when it is opened).
        if e.kills - old > #p then S.last[name] = now end
        for _ = 1, e.kills - old do table.remove(p, 1) end   -- the journal caught up with these
      end
      for i = #p, 1, -1 do if now - p[i] > K.PENDING_MAX then table.remove(p, i) end end
      S.pending[name] = (#p > 0) and p or nil
      if old ~= e.kills then
        if old ~= nil or e.kills ~= K.Own(name) then changed[#changed + 1] = string.format("%s %d", name, e.kills) end
        S.game[name] = e.kills
        markDirty()
      end
    end
  end
  table.sort(changed)
  if report then
    ShroudConsoleLog("[Bosses count] Read the game's kill counters" .. (#changed > 0 and (": " .. table.concat(changed, ", ")) or ": no change") .. ".")
  end
end

-- /totabosses compare: the bosses the game's journal names against bosses.json,
-- and the game's kill counters against the add-on's own counts.
local function compare()
  local found = readGame()
  if not found then
    ShroudConsoleLog("[Bosses count] The game's achievements are not loaded yet: try again in a moment.")
    return
  end
  local out = function(s) ShroudConsoleLog("[Bosses count] " .. s) end
  local missing, noRows, coffers, counts, naming, gameCount = {}, {}, {}, {}, {}, 0
  local seenBoss = {}
  for _, e in pairs(found) do
    gameCount = gameCount + 1
    local hasC = next(e.coffers) ~= nil
    if not e.boss then
      missing[#missing + 1] = string.format("%s (%d kills%s)", e.raw, e.kills, hasC and ", coffers" or "")
    else
      local b = e.boss
      seenBoss[b.name] = true
      if hasC ~= b.coffer then
        coffers[#coffers + 1] = string.format("%s: game %s coffers, list says %s", b.name, hasC and "has" or "shows no", b.coffer and "coffers" or "none")
      end
      if K.Own(b.name) ~= e.kills then
        counts[#counts + 1] = string.format("%s: game %d, add-on %d", b.name, e.kills, K.Own(b.name))
      end
      for step, word in pairs(e.trophies) do
        local want = K.WORD_FOR_STEP[step]
        if want and word ~= want and (word == "Slain" or word == "Vanquished") then
          naming[#naming + 1] = string.format("%s: the %d-kill trophy row is named \"%s\" (others say \"%s\")", b.name, step, word, want)
        end
      end
    end
  end
  for _, b in ipairs(K.BOSSES) do
    if not seenBoss[b.name] then noRows[#noRows + 1] = b.name end
  end
  table.sort(missing); table.sort(noRows); table.sort(coffers); table.sort(counts); table.sort(naming)
  out(string.format("Compare: the game's journal names %d bosses, the list has %d.", gameCount, #K.BOSSES))
  -- long lists go out 15 entries to a chat line
  local function list(title, items)
    if #items == 0 then out(title .. " (0): none.") return end
    for i = 1, #items, 15 do
      local part = {}
      for j = i, math.min(i + 14, #items) do part[#part + 1] = items[j] end
      out((i == 1 and (title .. " (" .. #items .. "): ") or "  ...") .. table.concat(part, "; ") .. (i + 15 > #items and "." or ";"))
    end
  end
  list("In the game, missing from the list", missing)
  list("In the list, no row in the game", noRows)
  list("Coffers differ", coffers)
  list("Kills, game vs the add-on's own count", counts)
  list("Trophy rows named unlike the others", naming)
  out("The panel shows the game's number where it has one. A boss never killed may have no row until its first kill.")
end

-- ---------------------------------------------------------------------------
-- The panel (TotA Meter builds it: these elements are TotA Meter's)
-- ---------------------------------------------------------------------------

local PUI = UI
local P = nil
local texCache = {}

local function packageTexture(file)
  local t = texCache[file]
  if t == nil then
    local ok, id = pcall(ShroudLoadTexture, K.SLUG .. "/" .. file)
    t = (ok and type(id) == "number") and id or -1
    texCache[file] = t
  end
  return t >= 0 and t or nil
end

local function lbl(text, cls, style) return PUI.Label{ text = text or "", class = cls or "text", style = style } end

local function nextCoffer(n)
  for _, step in ipairs(K.COFFER_STEPS) do if n < step then return step end end
  return nil
end

local function tooltipFor(boss)
  local parts = { boss.name }
  if boss.where ~= "" then parts[#parts + 1] = "Where: " .. boss.where end
  local rewards = {}
  if boss.trophy then rewards[#rewards + 1] = "trophies" end
  if boss.coffer then rewards[#rewards + 1] = "coffers" end
  if #rewards > 0 then parts[#parts + 1] = "Rewards: " .. table.concat(rewards, " and ") end
  if K.FromGame(boss.name) then
    local p = K.Pending(boss.name)
    parts[#parts + 1] = string.format("Kills from the game's achievements: %d%s", S.game[boss.name],
      p > 0 and string.format(" (+%d since, not in the journal yet)", p) or "")
  else
    parts[#parts + 1] = string.format("Kills counted by the add-on: %d%s", K.Own(boss.name),
      (S.game[boss.name] == nil) and " (the game shows no counter for this boss yet)" or "")
  end
  local n = K.Count(boss.name)
  local steps = {}
  if boss.trophy then
    local t = (n < 1 and 1) or (n < 10 and 10) or (n < 100 and 100) or nil
    steps[#steps + 1] = t and string.format("next trophy at %d", t) or "all trophies"
  end
  if boss.coffer then
    local c = nextCoffer(n)
    steps[#steps + 1] = c and string.format("next coffer at %d", c) or "all coffers"
  end
  if #steps > 0 then parts[#parts + 1] = table.concat(steps, ", ") end
  if K.Respawn(boss) > 0 then
    parts[#parts + 1] = string.format("Respawn: %d min (set in the settings, steps of 10)", K.Respawn(boss))
  end
  local t = S.last[boss.name]
  if type(t) == "number" and t > 1000000000 then
    local okD, d = pcall(os.date, "%Y-%m-%d", t)
    if okD and d then parts[#parts + 1] = "Last kill: " .. d end
  end
  return table.concat(parts, "\n")
end

-- A click on - or +: the line knows which boss it shows now.
local function bump(r, d)
  if not r.boss then return end
  if K.FromGame(r.boss.name) then return end   -- the game's number: nothing to correct
  setCount(r.boss, K.Own(r.boss.name) + d)
  if d > 0 then S.last[r.boss.name] = clock() end
  local n = K.Count(r.boss.name)
  r.count:SetText(K.CountText(r.boss.name))
  r.count:SetStyle({ color = n > 0 and BRIGHT or DIM })
  r.name:SetStyle({ color = n > 0 and "@text" or DIM })
  if P and P.total then P.total:SetText(K.TotalText()) end
end

-- A click on a respawn - or + (settings): steps of 10 minutes.
local function stepRespawn(r, d)
  if not r.boss then return end
  local m = K.Respawn(r.boss) + d * K.RESPAWN_STEP
  m = math.max(0, math.min(K.RESPAWN_MAX, m))
  S.respawn[r.boss.name] = m
  markDirty()
  local text, color = K.TimerText(r.boss, clock(), true)
  r.timer:SetText(text)
  r.timer:SetStyle({ color = color })
end

local function markButton(file, text, tip, fn)
  local tex = packageTexture(file)
  if tex then
    return PUI.Image{ texture = tex, width = 11, height = 11, tint = GOLD, tooltip = tip, onClick = fn,
      style = { marginLeft = 3, marginRight = 3, flexShrink = 0 } }
  end
  return PUI.Button{ text = text, tooltip = tip, onClick = fn, style = { fontSize = 9, height = K.ROW_H - 1,
    paddingLeft = 3, paddingRight = 3, paddingTop = 0, paddingBottom = 0, marginLeft = 2, marginRight = 2, flexShrink = 0 } }
end

local function makeRow(i)
  local r = { boss = nil }
  local cell = { fontSize = K.FONT, height = K.ROW_H, whiteSpace = "nowrap", flexShrink = 0 }
  r.name = lbl("", "text", { fontSize = K.FONT, height = K.ROW_H, whiteSpace = "nowrap", flexGrow = 1, flexShrink = 1 })
  r.tMinus = markButton("minus.png", "-", "Respawn 10 minutes shorter", function() stepRespawn(r, -1) end)
  r.timer = lbl("|", "dim", { fontSize = K.FONT, height = K.ROW_H, whiteSpace = "nowrap", flexShrink = 0, width = K.TIMER_W, textAlign = "right" })
  r.tPlus = markButton("plus.png", "+", "Respawn 10 minutes longer", function() stepRespawn(r, 1) end)
  r.minus = markButton("minus.png", "-", "One kill less", function() bump(r, -1) end)
  r.count = lbl("", "bright", { fontSize = K.FONT, height = K.ROW_H, whiteSpace = "nowrap", flexShrink = 0, width = K.COUNT_W, textAlign = "right" })
  r.plus = markButton("plus.png", "+", "One kill more", function() bump(r, 1) end)
  r.tMinus:SetVisible(false); r.tPlus:SetVisible(false); r.minus:SetVisible(false); r.plus:SetVisible(false)
  r.row = PUI.Row{ style = { alignItems = "center", height = K.ROW_H, paddingLeft = 3, paddingRight = 3,
    backgroundColor = (i % 2 == 0) and "#ffffff0a" or "#00000000" },
    children = { r.name, r.tMinus, r.timer, r.tPlus, r.minus, r.count, r.plus } }
  r.row:SetVisible(false)
  r.mode = nil
  return r
end

function K.TotalText()
  local kills, bosses = 0, 0
  for _, b in ipairs(K.BOSSES) do
    local n = K.Count(b.name)
    if n > 0 then kills = kills + n; bosses = bosses + 1 end
  end
  return string.format("%d kills, %d/%d bosses", kills, bosses, #K.BOSSES)
end

local function toggle(caption, key, after, tip)
  return PUI.Toggle{ text = caption, value = S.opts[key] == true, tooltip = tip,
    onChange = function(_, on)
      S.opts[key] = on == true
      markDirty()
      if after then after(on == true) end
    end, style = { fontSize = 11, marginTop = 2 } }
end

local function buildSettings()
  return PUI.Column{ visible = false, children = {
    -- short captions: the panel is 290 px wide (owner, 2026-12-16: they were cut off)
    toggle("- and + buttons on kill counts", "buttons", nil, "Correct a count by hand, on bosses the game has no counter for"),
    toggle("Count kills automatically", "auto", nil, "From your combat chat and your dead target"),
    toggle("Use the game's kill counters", "sync", function(on) if on then syncPending = true end end,
      "Where the achievement journal counts a boss, show its number"),
    toggle("Hide bosses never killed", "hideZero"),
    toggle("Most kills first", "byKills", nil, "Otherwise by name"),
    toggle("Chat line on each kill", "chat"),
  } }
end

function K.BuildPanel(UIx)
  PUI = UIx or UI
  P = { rows = {}, settingsOpen = false }
  P.title = lbl("Boss kills", "title", { fontSize = 14, whiteSpace = "nowrap", flexShrink = 0 })
  P.version = lbl("v" .. K.VERSION, "dim", { fontSize = 9, whiteSpace = "nowrap", marginLeft = 5, flexGrow = 1 })
  P.total = lbl("", "dim", { fontSize = 10, marginRight = 6, whiteSpace = "nowrap", flexShrink = 1 })
  P.settings = buildSettings()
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
    P.list:SetStyle({ height = P.settingsOpen and K.LIST_H_SETTINGS or K.LIST_H })
    paintGear()
    panelDirty = true
  end
  if gearTex then
    gearPic = PUI.Image{ texture = gearTex, width = 18, height = 18, onClick = toggleSettings }
  else
    gearPic = PUI.Button{ text = "*", onClick = toggleSettings, style = { fontSize = 12, paddingLeft = 6, paddingRight = 6, paddingTop = 0, paddingBottom = 0 } }
  end
  gearCell = PUI.Column{ tooltip = "Settings", style = { alignItems = "center", justifyContent = "center",
    paddingLeft = 2, paddingRight = 2, paddingTop = 2, paddingBottom = 2, borderWidth = 1, borderRadius = 4, flexShrink = 0 }, children = { gearPic } }
  -- column heads: Boss ........ Respawn | Kills
  local head = { fontSize = 9, height = 13, whiteSpace = "nowrap", flexShrink = 0 }
  P.hSpace = {}
  local function space() local e = lbl("", "dim", { width = K.BTN_W, height = 13, flexShrink = 0 }); P.hSpace[#P.hSpace + 1] = e; e:SetVisible(false); return e end
  P.head = PUI.Row{ style = { alignItems = "center", paddingLeft = 3, paddingRight = 3, marginBottom = 1 }, children = {
    lbl("Boss", "dim", { fontSize = 9, height = 13, flexGrow = 1 }), space(),
    lbl("Respawn |", "dim", { fontSize = 9, height = 13, whiteSpace = "nowrap", flexShrink = 0, width = K.TIMER_W, textAlign = "right" }), space(), space(),
    lbl("Kills", "dim", { fontSize = 9, height = 13, whiteSpace = "nowrap", flexShrink = 0, width = K.COUNT_W, textAlign = "right" }), space() } }
  local kids = {}
  for i = 1, math.min(K.FIRST_ROWS, #K.BOSSES) do
    local r = makeRow(i)
    P.rows[i] = r
    kids[#kids + 1] = r.row
  end
  P.empty = lbl("No boss killed yet.", "dim", { fontSize = 11, marginTop = 4 })
  P.empty:SetVisible(false)
  P.list = PUI.Scroll{ style = { height = K.LIST_H, flexShrink = 0 }, children = kids }
  local root = PUI.Column{ style = { flexShrink = 0 }, children = {
    PUI.Row{ style = { alignItems = "center", marginBottom = 3 }, children = { P.title, P.version, P.total, gearCell } },
    P.settings, P.head, P.empty, P.list } }
  paintGear()
  panelDirty = true
  return root
end

local function ordered()
  local list = {}
  for _, b in ipairs(K.BOSSES) do
    if not (S.opts.hideZero and K.Count(b.name) == 0 and not (P and P.settingsOpen)) then list[#list + 1] = b end
  end
  if S.opts.byKills then
    table.sort(list, function(a, c)
      local na, nc = K.Count(a.name), K.Count(c.name)
      if na ~= nc then return na > nc end
      return string.lower(a.name) < string.lower(c.name)
    end)
  end
  return list
end

-- While the panel is open, at every HUD refresh (runs as TotA Meter).
-- While the panel is open, at every HUD refresh (runs as TotA Meter, twice a second).
function K.RefreshPanel(now)
  if not P or not S then return end
  -- the rest of the lines, a few per refresh
  local built = #P.rows
  if built < #K.BOSSES then
    for i = built + 1, math.min(built + K.ROWS_PER_REFRESH, #K.BOSSES) do
      -- the game refuses elements made too fast: stop here and go on at the
      -- next refresh rather than raise an error (it counts against TotA Meter)
      local ok, r = pcall(makeRow, i)
      if not ok then break end
      local okAdd = pcall(P.list.Add, P.list, r.row)
      if not okAdd then break end
      P.rows[i] = r
    end
    panelDirty = true
  end
  local nowClock = clock()
  local settings = P.settingsOpen == true
  if panelDirty then
    panelDirty = false
    local list = ordered()
    local buttons = S.opts.buttons == true
    for i, r in ipairs(P.rows) do
      local boss = list[i]
      r.boss = boss
      r.row:SetVisible(boss ~= nil)
      if boss then
        local n = K.Count(boss.name)
        r.name:SetText(boss.name)
        r.name:SetStyle({ color = n > 0 and "@text" or DIM })
        r.count:SetText(K.CountText(boss.name))
        r.count:SetStyle({ color = n > 0 and BRIGHT or DIM })
        r.row:SetTooltip(tooltipFor(boss))
        -- s: settings (respawn - +), b: count - +, g: count - + greyed (the game counts it), n: none
        local mode = (settings and "s") or (buttons and (K.FromGame(boss.name) and "g" or "b")) or "n"
        if r.mode ~= mode then
          r.mode = mode
          r.tMinus:SetVisible(mode == "s"); r.tPlus:SetVisible(mode == "s")
          local cb = mode == "b" or mode == "g"
          r.minus:SetVisible(cb); r.plus:SetVisible(cb)
          if cb then
            local tint = (mode == "b") and GOLD or "#5a554c"
            pcall(function() r.minus:SetTint(tint); r.plus:SetTint(tint) end)
          end
        end
      end
    end
    P.empty:SetVisible(#list == 0)
    P.total:SetText(K.TotalText())
    P.hSpace[1]:SetVisible(settings); P.hSpace[2]:SetVisible(settings)
    P.hSpace[3]:SetVisible(buttons and not settings); P.hSpace[4]:SetVisible(buttons and not settings)
  end
  -- the timers tick
  for _, r in ipairs(P.rows) do
    if r.boss then
      local text, color = K.TimerText(r.boss, nowClock, settings)
      if r.timerText ~= text then
        r.timerText = text
        r.timer:SetText(text)
        r.timer:SetStyle({ color = color })
      end
    end
  end
end

-- ---------------------------------------------------------------------------
-- The tab after Buff Monitoring's
-- ---------------------------------------------------------------------------

local tabSpec = nil

-- TotA Meter lists tabs in the order they were added, and the game starts
-- tota-bosses before tota-buffs (folder order). Move ours after Buff
-- Monitoring's whenever it is ahead of it; RegisterTab again keeps the place
-- and tells TotA Meter to redraw the strip.
local function placeTab(Meter)
  local tabs = Meter.Tabs
  if type(tabs) ~= "table" or type(tabs.order) ~= "table" then return end
  local mine, theirs = nil, nil
  for i, id in ipairs(tabs.order) do
    if id == K.TAB_ID then mine = i elseif id == K.AFTER_TAB then theirs = i end
  end
  if mine and theirs and mine < theirs then
    table.remove(tabs.order, mine)
    table.insert(tabs.order, theirs, K.TAB_ID)   -- theirs moved up by one: this is right after it
    if tabSpec then pcall(Meter.RegisterTab, tabSpec) end
  end
end

-- ---------------------------------------------------------------------------
-- /totabosses
-- ---------------------------------------------------------------------------

local function findBoss(text)
  local key = K.Key(text)
  if key == "" then return nil end
  local exact = K.BY_KEY[key]
  if exact then return exact end
  local hit = nil
  for _, b in ipairs(K.BOSSES) do
    if string.find(b.key, key, 1, true) then
      if hit then return nil, "ambiguous" end
      hit = b
    end
  end
  return hit
end

local function command(args)
  if type(args) == "table" then args = table.concat(args, " ") end
  args = tostring(args or "")
  local cmd, rest = string.match(args, "^%s*(%S*)%s*(.-)%s*$")
  cmd = string.lower(cmd or "")
  if cmd == "log" then
    logUntil = (ShroudTime or 0) + 300
    ShroudConsoleLog("[Bosses count] For 5 minutes, every death line of your combat chat is printed with the name the add-on reads.")
  elseif cmd == "sync" then
    syncGame(true)
  elseif cmd == "compare" then
    compare()
  elseif cmd == "set" then
    local n, name = string.match(rest or "", "^(%d+)%s+(.+)$")
    local boss, why = findBoss(name)
    if not n or not boss then
      ShroudConsoleLog("[Bosses count] Usage: /totabosses set <kills> <boss name>" .. (why == "ambiguous" and " (several bosses match that name: type more of it)" or "") .. ".")
      return
    end
    setCount(boss, tonumber(n))
    ShroudConsoleLog(string.format("[Bosses count] %s: %d kills.", boss.name, K.Count(boss.name)))
  elseif cmd == "reset" then
    if string.lower(rest or "") ~= "yes" then
      ShroudConsoleLog("[Bosses count] This forgets every count. Type /totabosses reset yes to do it.")
      return
    end
    local opts = S.opts
    S = defaults(); S.opts = opts
    markDirty(); save(true)
    ShroudConsoleLog("[Bosses count] Every count is back to 0.")
  else
    local lines = {}
    for _, b in ipairs(K.BOSSES) do
      local n = K.Count(b.name)
      if n > 0 then lines[#lines + 1] = string.format("%s %d", b.name, n) end
    end
    ShroudConsoleLog("[Bosses count] " .. K.TotalText() .. (#lines > 0 and (": " .. table.concat(lines, ", ")) or "") .. ".")
    ShroudConsoleLog("[Bosses count] /totabosses set <kills> <boss> · sync: read the game's kill counters now · compare: the game's bosses against the list · log: print death lines for 5 min · reset yes: forget every count.")
  end
end

-- ---------------------------------------------------------------------------
-- Game callbacks
-- ---------------------------------------------------------------------------

local function tick()
  local now = ShroudTime or 0
  checkTarget(now)
  if syncPending or now - syncAt >= K.SYNC_EVERY then
    syncPending = false
    syncAt = now
    syncGame(false)
  end
  if type(TotaMeter) == "table" then placeTab(TotaMeter) end
  save(false)
end

local function guard(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then
    errors = errors + 1
    if errors == 1 or errors % 200 == 0 then ShroudConsoleLog("[Bosses count] Error (x" .. errors .. "): " .. tostring(err)) end
  end
end

function ShroudOnStart()
  local Meter = TotaMeter
  if type(Meter) ~= "table" or type(Meter.RegisterTab) ~= "function" then
    ShroudConsoleLog("[Bosses count] needs TotA Meter 1.4.3 or later: install or update TotA Meter, then /lua reload.")
    return
  end
  load()
  loadBosses()
  started = true
  local tabTexture = nil
  tabSpec = {
    id = K.TAB_ID, name = "Boss kills", width = K.PANEL_W,
    icon = function()
      if tabTexture == nil then
        local okT, tex = pcall(ShroudLoadTexture, K.TAB_ICON_FILE)
        tabTexture = (okT and type(tex) == "number") and tex or -1
      end
      return tabTexture
    end,
    build = function(UIx) return K.BuildPanel(UIx) end,
    refresh = function(n) K.RefreshPanel(n) end,
  }
  local ok, reason = Meter.RegisterTab(tabSpec)
  if not ok then ShroudConsoleLog("[Bosses count] Could not add the TotA Meter tab (" .. tostring(reason) .. ").") end
  placeTab(Meter)
  local okCmd = pcall(Shroud.Command, { name = "totabosses", help = "Bosses count: your kills; /totabosses set, sync, log, reset.",
    run = function(args) guard(command, args) end })
  if not okCmd then ShroudConsoleLog("[Bosses count] /totabosses is not available.") end
  ShroudRegisterPeriodic("tbo_tick", function() guard(tick) end, K.TICK, true)
  ShroudConsoleLog("[Bosses count] " .. K.VERSION .. " ready (" .. #K.BOSSES .. " bosses): hover the skull tab on the right of the TotA Meter HUD.")
end

function ShroudOnCombatEvents(events, dropped)
  if not started then return end
  guard(onCombatEvents, events)
end

function ShroudOnAchievementsChanged()
  syncPending = true
end

function ShroudOnSceneLoaded(sceneName)
  -- combat-line keys start over in each scene
  seen = {}
end

function ShroudOnBeforeLogOut()
  if not started then return end
  saveDirty = true; save(true)
  pcall(ShroudFlushSavedVars)
end

function ShroudOnDisableScript()
  if not started then return end
  saveDirty = true; save(true)
  if type(TotaMeter) == "table" and type(TotaMeter.UnregisterTab) == "function" then pcall(TotaMeter.UnregisterTab, K.TAB_ID) end
end

TotaBosses = K
