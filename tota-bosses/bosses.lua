-- TotA Meter DLC - Bosses count (a TotA Meter DLC, owner 2026-12-14).
--
-- A skull tab on the TotA Meter HUD (after Buff Monitoring's). Hovering it
-- opens a panel with every boss that gives a trophy or a coffer, one thin line
-- each, with how many times you killed it. Kills are counted from the combat
-- chat (the boss's death line) and from your target dying after you hit it, and
-- are raised to the game's own kill counters (trophy and coffer steps). The
-- settings (gear) can add - and + buttons on each line to correct a count.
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

K.VERSION = "1.1.0"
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
K.ROW_H = 15             -- one thin line per boss (owner: "there's a lot of bosses")
K.FONT = 10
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
        trophy = b.trophy == true, coffer = b.coffer == true, key = K.Key(b.name) }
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
    game = {},     -- boss name -> the kills the game's trophy and coffer rows show
    opts = {
      buttons = false,    -- - and + on each line
      auto = true,        -- count kills from the combat chat and the target
      sync = true,        -- raise counts to the game's kill counters (trophies and coffers)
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
  for _, k in ipairs({ "counts", "last", "game" }) do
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

function K.Count(name) return (S and S.counts[name]) or 0 end

local function setCount(boss, n)
  n = math.max(0, math.floor(n))
  S.counts[boss.name] = (n > 0) and n or nil
  markDirty()
end

-- ---------------------------------------------------------------------------
-- Counting kills
-- ---------------------------------------------------------------------------

local seen = {}      -- "k<targetKey>" (combat line) or "t<targetId>" (target): this corpse was counted
local recent = {}    -- boss name -> { at, how }: the last kill counted, to count one kill once
local hitAt = {}     -- boss name -> when you (or your pet) last hit it

local function addKill(boss, how)
  local now = ShroudTime or 0
  recent[boss.name] = { at = now, how = how }
  setCount(boss, K.Count(boss.name) + 1)
  S.last[boss.name] = clock()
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
          ShroudConsoleLog(string.format("[Bosses count] death line: \"%s\" -> \"%s\" (key %s)%s", tostring(e.source), tostring(e.target),
            tostring(e.targetKey), boss and (" = boss " .. boss.name) or " (not a boss)"))
        end
        if boss and S.opts.auto then
          local id = (type(e.targetKey) == "number" and e.targetKey ~= 0) and ("k" .. e.targetKey) or nil
          local r = recent[boss.name]
          if id and seen[id] then
            -- counted already
          elseif r and now - r.at < K.SAME_KILL and (r.how == "target" or id == nil) then
            if id then seen[id] = true end   -- the dead target was this one
          else
            if id then seen[id] = true end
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
  if seen[id] then return end
  seen[id] = true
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

K.TROPHY_TIERS = { Trophy = 1, Silver = 10, Gold = 100 }   -- owner: trophies at the 1st, 10th and 100th kill

-- Every boss the game's achievement journal names, with the kills it shows.
-- Coffer rows "Coffer of <boss> (N Kills)" and trophy rows "<boss> [Silver |Gold ]Trophy"
-- are kill counters: their value is the kills, and an earned step means at
-- least its number of kills (coffers 5..100, trophies 1, 10, 100).
-- Returns { [raw boss name] = { boss = entry or nil, kills, coffers = {N = true}, trophies = {N = true} } }.
local function readGame()
  if ShroudGetAchievements == nil then return nil end
  local ok, rows = pcall(ShroudGetAchievements)
  if not ok or type(rows) ~= "table" then return nil end
  local found = {}
  local function entry(raw)
    local key = K.Key(string.gsub(raw, "^[Tt]he%s+", ""))
    local e = found[key]
    if not e then e = { raw = raw, boss = bossNamed(raw), kills = 0, coffers = {}, trophies = {} }; found[key] = e end
    return e
  end
  local function seenKills(e, row, tierKills)
    local v = tonumber(row.value) or 0
    if row.complete == true or row.earned == true then v = math.max(v, tierKills) end
    local rungs = tonumber(row.earnedRungs) or 0
    if (tonumber(row.totalRungs) or 0) == 3 and rungs >= 1 and tierKills == 1 then
      v = math.max(v, ({ 1, 10, 100 })[math.min(rungs, 3)])   -- one row holding the three trophies
    end
    e.kills = math.max(e.kills, v)
  end
  for _, row in ipairs(rows) do
    local name = type(row) == "table" and row.name or nil
    if type(name) == "string" then
      local coffer, n = string.match(name, "^Coffer of (.-) %((%d+) Kills%)$")
      if coffer then
        local e = entry(coffer)
        e.coffers[tonumber(n)] = true
        seenKills(e, row, tonumber(n))
      else
        local raw, tier = string.match(name, "^(.-) (Gold) Trophy$")
        if not raw then raw, tier = string.match(name, "^(.-) (Silver) Trophy$") end
        if not raw then raw = string.match(name, "^(.-) Trophy$"); tier = raw and "Trophy" or nil end
        if raw and raw ~= "" then
          local e = entry(raw)
          e.trophies[K.TROPHY_TIERS[tier]] = true
          seenKills(e, row, K.TROPHY_TIERS[tier])
        end
      end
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
  local raised = {}
  for _, e in pairs(found) do
    local boss = e.boss
    if boss then
      if e.kills ~= S.game[boss.name] then S.game[boss.name] = e.kills; markDirty() end
      if S.opts.sync and e.kills > K.Count(boss.name) then
        raised[#raised + 1] = string.format("%s %d -> %d", boss.name, K.Count(boss.name), e.kills)
        setCount(boss, e.kills)
      end
    end
  end
  table.sort(raised)
  if #raised > 0 then
    ShroudConsoleLog("[Bosses count] Raised to the game's kill counters (trophies and coffers): " .. table.concat(raised, ", ") .. ".")
  elseif report then
    ShroudConsoleLog("[Bosses count] Your counts already match the game's kill counters.")
  end
end

-- /totabosses compare: the bosses the game's journal names against bosses.json.
local function tiersText(set, all)
  local have, miss = {}, {}
  for _, n in ipairs(all) do if set[n] then have[#have + 1] = n else miss[#miss + 1] = n end end
  return #have, table.concat(miss, "/")
end

local function compare()
  local found = readGame()
  if not found then
    ShroudConsoleLog("[Bosses count] The game's achievements are not loaded yet: try again in a moment.")
    return
  end
  local out = function(s) ShroudConsoleLog("[Bosses count] " .. s) end
  local missing, noRows, wrong, partial, gameCount = {}, {}, {}, {}, 0
  local seenBoss = {}
  for _, e in pairs(found) do
    gameCount = gameCount + 1
    local hasT, hasC = next(e.trophies) ~= nil, next(e.coffers) ~= nil
    local what = (hasT and "trophies" or "") .. ((hasT and hasC) and " + " or "") .. (hasC and "coffers" or "")
    if not e.boss then
      missing[#missing + 1] = string.format("%s (%s, %d kills)", e.raw, what, e.kills)
    else
      seenBoss[e.boss.name] = true
      if hasT ~= e.boss.trophy or hasC ~= e.boss.coffer then
        wrong[#wrong + 1] = string.format("%s: game has %s, list says %s", e.boss.name, what,
          (e.boss.trophy and "trophies" or "") .. ((e.boss.trophy and e.boss.coffer) and " + " or "") .. (e.boss.coffer and "coffers" or ""))
      end
      if hasT then
        local n, miss = tiersText(e.trophies, { 1, 10, 100 })
        if n < 3 then
          partial[#partial + 1] = string.format("%s trophies (missing %s)", e.boss.name, miss)
        end
      end
      if hasC then
        local n, miss = tiersText(e.coffers, { 5, 10, 25, 50, 100 })
        if n < 5 then partial[#partial + 1] = string.format("%s coffers (missing %s)", e.boss.name, miss) end
      end
    end
  end
  for _, b in ipairs(K.BOSSES) do
    if not seenBoss[b.name] then noRows[#noRows + 1] = b.name end
  end
  table.sort(missing); table.sort(noRows); table.sort(wrong); table.sort(partial)
  out(string.format("Compare: the game's journal names %d bosses, the list has %d.", gameCount, #K.BOSSES))
  -- long lists go out 15 names to a chat line
  local function list(title, items)
    if #items == 0 then out(title .. " (0): none.") return end
    for i = 1, #items, 15 do
      local part = {}
      for j = i, math.min(i + 14, #items) do part[#part + 1] = items[j] end
      out((i == 1 and (title .. " (" .. #items .. "): ") or "  ...") .. table.concat(part, "; ") .. (i + 15 > #items and "." or ";"))
    end
  end
  list("In the game, missing from the list", missing)
  list("In the list, no trophy or coffer row in the game", noRows)
  list("Rewards differ", wrong)
  list("Steps missing", partial)
  out("Hidden achievements stay hidden, and a single-row trophy shows one row for its three steps.")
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
  if S.game[boss.name] then parts[#parts + 1] = string.format("Game's kill counter: %d", S.game[boss.name]) end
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
  setCount(r.boss, K.Count(r.boss.name) + d)
  local n = K.Count(r.boss.name)
  r.count:SetText(tostring(n))
  r.count:SetStyle({ color = n > 0 and BRIGHT or DIM })
  r.name:SetStyle({ color = n > 0 and "@text" or DIM })
  if P and P.total then P.total:SetText(K.TotalText()) end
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
  r.name = lbl("", "text", { fontSize = K.FONT, height = K.ROW_H, whiteSpace = "nowrap", flexGrow = 1, flexShrink = 1 })
  r.count = lbl("", "bright", { fontSize = K.FONT, height = K.ROW_H, width = 28, textAlign = "right", whiteSpace = "nowrap", flexShrink = 0 })
  r.minus = markButton("minus.png", "-", "One kill less", function() bump(r, -1) end)
  r.plus = markButton("plus.png", "+", "One kill more", function() bump(r, 1) end)
  r.row = PUI.Row{ style = { alignItems = "center", height = K.ROW_H, paddingLeft = 3, paddingRight = 3,
    backgroundColor = (i % 2 == 0) and "#ffffff0a" or "#00000000" }, children = { r.name, r.minus, r.count, r.plus } }
  r.buttons = nil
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

local function toggle(caption, key, after)
  return PUI.Toggle{ text = caption, value = S.opts[key] == true,
    onChange = function(_, on)
      S.opts[key] = on == true
      markDirty()
      if after then after(on == true) end
    end, style = { fontSize = 11, marginTop = 2 } }
end

local function buildSettings()
  return PUI.Column{ visible = false, children = {
    toggle("- and + buttons on each line, to correct a count", "buttons"),
    toggle("Count kills automatically (combat chat and dead target)", "auto"),
    toggle("Raise counts to the game's kill counters (trophies, coffers)", "sync", function(on) if on then syncPending = true end end),
    toggle("Hide bosses never killed", "hideZero"),
    toggle("Most kills first (else by name)", "byKills"),
    toggle("Chat line on each kill", "chat"),
    lbl("A kill counts when the boss's death shows in your combat chat, or when your target dies after you hit it. "
      .. "The game's trophies mark the 1st, 10th and 100th kill and its coffers the 5th to 100th; coffers only count from Build 404 (December 10, 2026). /totabosses compare checks the list against the game.", "dim",
      { fontSize = 10, whiteSpace = "wrap", marginTop = 4 }),
  } }
end

function K.BuildPanel(UIx)
  PUI = UIx or UI
  P = { rows = {}, settingsOpen = false }
  P.title = lbl("Boss kills", "title", { fontSize = 14, flexGrow = 1 })
  P.total = lbl("", "dim", { fontSize = 10, marginRight = 6, whiteSpace = "nowrap" })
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
    P.list:SetVisible(not P.settingsOpen)
    P.title:SetText(P.settingsOpen and "Boss kills: settings" or "Boss kills")
    paintGear()
    panelDirty = true
  end
  if gearTex then
    gearPic = PUI.Image{ texture = gearTex, width = 18, height = 18, onClick = toggleSettings }
  else
    gearPic = PUI.Button{ text = "*", onClick = toggleSettings, style = { fontSize = 12, paddingLeft = 6, paddingRight = 6, paddingTop = 0, paddingBottom = 0 } }
  end
  gearCell = PUI.Column{ tooltip = "Settings", style = { alignItems = "center", justifyContent = "center",
    paddingLeft = 2, paddingRight = 2, paddingTop = 2, paddingBottom = 2, borderWidth = 1, borderRadius = 4 }, children = { gearPic } }
  local kids = {}
  for i = 1, #K.BOSSES do
    local r = makeRow(i)
    P.rows[i] = r
    kids[#kids + 1] = r.row
  end
  P.empty = lbl("No boss killed yet.", "dim", { fontSize = 11, marginTop = 4 })
  P.empty:SetVisible(false)
  kids[#kids + 1] = P.empty
  P.list = PUI.Scroll{ style = { height = K.LIST_H, flexShrink = 0 }, children = kids }
  local root = PUI.Column{ style = { flexShrink = 0 }, children = {
    PUI.Row{ style = { alignItems = "center", marginBottom = 3 }, children = { P.title, P.total, gearCell } },
    P.settings, P.list } }
  paintGear()
  panelDirty = true
  return root
end

local function ordered()
  local list = {}
  for _, b in ipairs(K.BOSSES) do
    if not (S.opts.hideZero and K.Count(b.name) == 0) then list[#list + 1] = b end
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
function K.RefreshPanel(now)
  if not P or not S then return end
  if not panelDirty then return end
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
      r.count:SetText(tostring(n))
      r.count:SetStyle({ color = n > 0 and BRIGHT or DIM })
      r.row:SetTooltip(tooltipFor(boss))
      if r.buttons ~= buttons then
        r.buttons = buttons
        r.minus:SetVisible(buttons)
        r.plus:SetVisible(buttons)
      end
    end
  end
  P.empty:SetVisible(#list == 0)
  P.total:SetText(K.TotalText())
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
