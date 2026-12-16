-- TotA Meter: the HUD and the main window (tabs: Meter, Export, Setup).
-- Pages are built the first time they are opened (the game limits how many
-- elements can be created at once); refreshes only change texts.

local M = TotaMeter
local UI = Shroud.UI
local Model = M.Model
local View = {}
M.View = View

-- ---------------------------------------------------------------------------
-- Small building blocks
-- ---------------------------------------------------------------------------

local GOLD = "@gold"
local CLEAR = "#00000000"
local STRIPE = "#ffffff08"

local function label(text, cls, style) return UI.Label{ text = text or "", class = cls or "text", style = style } end

-- An icon picture (see M.MetricIcon / M.SkillIcon); nil when there is no icon.
local function iconImage(spec, size, style)
  if not spec then return nil end
  local st = style or { marginRight = 6 }
  return UI.Image{ texture = spec.tex, uv = spec.uv, width = size, height = size, style = st }
end

-- Shows `spec` in `img`; `holder` remembers what it shows so nothing changes
-- needlessly. A texture the game no longer knows (an id from another session)
-- is refused once, then the metric icon `fallback` is shown instead and that
-- id is not tried again. Returns false when `spec` was refused.
local badTextures = {}
local function setIcon(holder, img, spec, fallback)
  if not img or not spec then return true end
  if badTextures[spec.tex] and fallback then spec = fallback end
  if holder.iconKey == spec.key then return true end
  local ok = pcall(img.SetTexture, img, spec.tex)
  if not ok then
    badTextures[spec.tex] = true
    if fallback and fallback ~= spec then return setIcon(holder, img, fallback) and false end
    return false
  end
  img:SetUV(spec.uv[1], spec.uv[2], spec.uv[3], spec.uv[4])
  holder.iconKey = spec.key
  return true
end

local function heading(text)
  return UI.Label{ text = text, class = "heading", style = { marginTop = 14, marginBottom = 4 } }
end

-- A stat card: caption, big value, small note.
local CARD_GAP = 8
local function card(iconName, last)
  local caption = label("", "dim", { fontSize = 11, whiteSpace = "nowrap" })
  local img = iconImage(M.MetricIcon(iconName), 16, { marginRight = 6 })
  local value = label("-", "bright", { fontSize = 22, whiteSpace = "nowrap", marginTop = 4 })
  local note = label(" ", "dim", { fontSize = 11, whiteSpace = "nowrap" })
  local head = img and UI.Row{ style = { alignItems = "center" }, children = { img, caption } } or caption
  -- 4 cards share a row: the same base width, the rest of the row split evenly
  local box = UI.Column{ class = "inset", style = { width = "23%", flexGrow = 1, flexShrink = 1, minHeight = 82,
    paddingLeft = 12, paddingRight = 12, paddingTop = 10, paddingBottom = 10, marginRight = last and 0 or CARD_GAP },
    children = { head, value, note } }
  return box, { caption = caption, value = value, note = note }
end

-- One row of equal cards (Grid's equal shares don't leave room for gaps).
local function cardRow(icons)
  local boxes, cards = {}, {}
  for i, name in ipairs(icons) do boxes[i], cards[i] = card(name, i == #icons) end
  return UI.Row{ style = { alignItems = "stretch", marginBottom = CARD_GAP }, children = boxes }, cards
end

-- A table: cols = { { title, width, align } }, n rows. Returns container, rows.
local ICON_SIZE = 18
local function grid(cols, n, withIcons)
  local icons = withIcons and M.Sheet() ~= nil
  local function row(cls, stripe, header)
    local cells = {}
    local lead = nil
    if icons then
      lead = header and label("", "dim", { width = ICON_SIZE, marginRight = 6 }) or iconImage(M.MetricIcon("rune"), ICON_SIZE)
    end
    for i, c in ipairs(cols) do
      cells[i] = UI.Label{ text = "", class = cls, style = { width = c[2], textAlign = c[3] or "right", whiteSpace = "nowrap",
        marginLeft = 0, marginRight = 6, fontSize = 13 } }
    end
    local kids = cells
    if lead then
      kids = { lead }
      for _, c in ipairs(cells) do kids[#kids + 1] = c end
    end
    local r = UI.Row{ style = { paddingTop = 3, paddingBottom = 3, paddingLeft = 6, alignItems = "center",
      backgroundColor = stripe and STRIPE or CLEAR }, children = kids }
    return r, cells, (not header) and lead or nil
  end
  local head, headCells = row("dim", false, true)
  for i, c in ipairs(cols) do headCells[i]:SetText(c[1]) end
  local children, rows = { head }, {}
  for i = 1, n do
    local r, cells, img = row("text", i % 2 == 0, false)
    r:SetVisible(false)
    rows[i] = { row = r, cells = cells, icon = img }
    children[#children + 1] = r
  end
  return UI.Column{ class = "inset", style = { paddingTop = 4, paddingBottom = 4 }, children = children }, rows
end

local function fillGrid(rows, data, cellsOf, iconOf)
  for i, r in ipairs(rows) do
    local item = data[i]
    if item then
      local cells = cellsOf(item, i)
      for j, c in ipairs(r.cells) do c:SetText(cells[j] or "") end
      if r.icon and iconOf then setIcon(r, r.icon, iconOf(item), M.MetricIcon("rune")) end
    end
    r.row:SetVisible(item ~= nil)
  end
end

-- Key / value lines (Details).
local function kvBlock(keys)
  local children, values = {}, {}
  for i, k in ipairs(keys) do
    values[i] = label("", "text", { whiteSpace = "wrap", flexGrow = 1, flexShrink = 1 })
    children[i] = UI.Row{ style = { marginTop = 3 }, children = { label(k, "dim", { width = 140, whiteSpace = "nowrap" }), values[i] } }
  end
  return UI.Column{ children = children }, values, children
end

local function button(text, fn, style) return UI.Button{ text = text, onClick = fn, style = style } end

-- ---------------------------------------------------------------------------
-- Shared texts
-- ---------------------------------------------------------------------------

local SKILL_COLS = { { "Skill / attack", 150, "left" }, { "Damage", 78 }, { "Share", 50 }, { "Max hit", 62 }, { "Uses", 44 },
  { "Uses/min", 62 }, { "Crit", 46 }, { "Glancing", 60 }, { "Ultraslay", 62 }, { "Focus/cast", 70 } }

local function skillCells(k)
  return { (k.owner == "Pet" and "Pet: " or "") .. k.name, M.Num(k.damage), M.Pct(k.share, 1), M.Num(k.max), M.Num(k.uses),
    (k.uses > 0) and M.Dec(k.perMinute) or "-", M.Pct(k.critRate, 1), M.Pct(k.glancingRate, 1), M.Pct(k.ultraslayRate, 1),
    (k.owner == "You" and k.focus) and M.Num(k.focus) or "-" }
end

local function joinList(list, sep) return #list > 0 and table.concat(list, sep or ", ") or "-" end

-- Details of a summary (+ the session for the start snapshot and notes).
local DETAIL_KEYS = { "Damage by type", "Combos", "Other effects", "Decks", "At the start", "Notes" }
local function detailTexts(sum, s)
  local types, combos, others, decks = {}, {}, {}, {}
  for _, t in ipairs(sum.types) do types[#types + 1] = t.type .. " " .. M.Pct(t.share, 1) end
  for _, c in ipairs(sum.combos) do
    local text = c.name .. " x" .. c.uses .. " (" .. M.Num(c.damage) .. ")"
    if c.other then others[#others + 1] = text else combos[#combos + 1] = text end
  end
  local secs = 0
  for _, d in ipairs(sum.decks) do secs = secs + d.seconds end
  for _, d in ipairs(sum.decks) do
    decks[#decks + 1] = d.name .. ": " .. M.Num(d.damage) .. " (" .. M.Pct(d.damage, sum.damage) .. ")" ..
      (secs > 0 and (", " .. M.Pct(d.seconds, secs) .. " of the time") or "")
  end
  local snap = s and s.snap or {}
  local st = {}
  local function stat(name, v, pct) if type(v) == "number" then st[#st + 1] = name .. " " .. (pct and (M.Dec(v * 100) .. "%") or M.Dec(v)) end end
  stat("Attack speed", snap.AttackSpeed)
  stat("Melee/ranged crit", snap.WeaponCritBonus, true)
  stat("Spell crit", snap.SpellCriticalChanceBonus, true)
  stat("Rune focus cost", snap.GlyphFocusCost, true)
  if snap.pet then
    stat("Pet crit", snap.pet.CriticalHit and snap.pet.CriticalHit / 100, true)
    stat("Pet attack speed", snap.pet.AttackSpeed)
  end
  if sum.petAttackInterval then st[#st + 1] = "Pet attacks every " .. M.Dec(sum.petAttackInterval) .. " s" end
  local notes = {}
  if snap.consumables and #snap.consumables > 0 then notes[#notes + 1] = "Potions/food active: " .. table.concat(snap.consumables, ", ") end
  if s and s.ignored > 0 then notes[#notes + 1] = M.Num(s.ignored) .. " lines from others ignored" end
  if s and s.dropped > 0 then notes[#notes + 1] = "the game dropped some combat lines (over 50 at once): totals may be low" end
  if s and s.nameMismatch > 0 then notes[#notes + 1] = s.nameMismatch .. " of your lines named someone else" end
  return { joinList(types), joinList(combos), joinList(others), joinList(decks, "; "), joinList(st), joinList(notes, "; ") }
end

-- ---------------------------------------------------------------------------
-- HUD
-- ---------------------------------------------------------------------------

local hud = nil
local H = {}               -- HUD elements
local hudLayoutKey = nil
local HUD_X, HUD_Y = 40, 300
local HUD_SKILL_POOL = 8
local HUD_STATS = { { "dps", "DPS", "dps" }, { "peak", "Peak", "peak" }, { "total", "Total", "total" }, { "crit", "Critical", "crit" } }
local HUD_COLS = { { "share", "Share" }, { "max", "Max" }, { "perMinute", "/min" } }

-- The session the HUD shows: the meter's fight (the Build Tester is a DLC since 1.5.0).
local function hudSession()
  if M.fight and M.fight.start then return M.fight, "fight" end
  return nil, "none"
end

local function hudTitle(s, kind, now)
  if kind == "fight" then return (Model.InCombat(s) and "In combat " or "Meter ") .. M.Clock(Model.Duration(s, now)) end
  return "TotA Meter " .. M.VERSION
end

local function hudRow(key, iconName)
  local k = label(key, "dim", { fontSize = 12, width = 64, whiteSpace = "nowrap" })
  local v = label("", "bright", { fontSize = 12, flexGrow = 1, textAlign = "right", whiteSpace = "nowrap" })
  local img = iconImage(M.MetricIcon(iconName), 14, { marginRight = 6 })
  return UI.Row{ style = { marginTop = 1, alignItems = "center" }, children = img and { img, k, v } or { k, v } }, v
end

-- ---------------------------------------------------------------------------
-- DLC tabs (1.4.0, owner 2026-12-13). Another add-on (a "DLC") adds a tab on
-- the right of the HUD with TotaMeter.RegisterTab; hovering the tab opens its
-- panel to the right of the HUD, clicking it keeps the panel open (pinned).
-- The specs live in the global TotaMeter table, so they survive a reload of
-- this file; everything on screen is built here, in TotA Meter's own
-- callbacks (a DLC's file top level may not create elements).
--
--   TotaMeter.RegisterTab{
--     id = "buffs",                   -- unique, letters/digits/-/_
--     name = "Buff Monitoring",           -- the tab's tooltip
--     icon = function() return tex end,  -- a texture id (or a function giving one)
--     width = 330,                    -- the panel's width
--     build = function(UI, Meter) return element end,  -- called once, the first time it opens; build
--                                     -- with this UI (handlers guarded). The panel belongs to TotA Meter:
--                                     -- its handlers may change only panel elements, never the DLC's own.
--     refresh = function(now) end,    -- while the panel is open, at every HUD refresh
--     badge = function(now) return nil | "warn" | "alert" end,  -- the tab's border colour
--   }
--   TotaMeter.UnregisterTab(id)
-- ---------------------------------------------------------------------------

M.API = 1
M.Tabs = M.Tabs or { order = {}, byId = {} }
-- The tab strip's width: icon 24 + cell padding 2+2 and border 2+2 + strip padding 3+3, border 1+1,
-- margin 2 = 42, plus room to spare. 1.4.3: this is the floor, not a fallback: 1.4.2 trusted the
-- measured width and the game still cut the strip's right edge off while the panel was closed.
local TAB_W = 50
local TAB_ICON = 24
local FLY_CLOSE = 0.35     -- seconds the pointer may be off the tab and the panel before it closes
local RED, ORANGE = "#e04040", "#e8893a"
local T = { cells = {}, pages = {}, failed = {}, hov = {}, open = nil, pinned = nil, leftAt = nil, flyW = 0,
  dirty = true, flash = false, curW = nil, curH = nil }

function M.RegisterTab(spec)
  if type(spec) ~= "table" or type(spec.id) ~= "string" or not string.match(spec.id, "^[%w_-]+$") then return false, "badId" end
  if type(spec.build) ~= "function" then return false, "badBuild" end
  local tabs = M.Tabs
  if not tabs.byId[spec.id] then tabs.order[#tabs.order + 1] = spec.id end
  tabs.byId[spec.id] = spec
  T.dirty = true
  return true, "ok"
end

function M.UnregisterTab(id)
  local tabs = M.Tabs
  if not tabs.byId[id] then return false end
  tabs.byId[id] = nil
  for i = #tabs.order, 1, -1 do if tabs.order[i] == id then table.remove(tabs.order, i) end end
  T.dirty = true
  return true
end

local function hudWidth()
  local w = math.max(H.w or 260, T.panelW or 0)
  if #M.Tabs.order > 0 then w = w + math.max(TAB_W, T.stripW or 0) end
  if T.open then w = w + math.max(T.flyW + 4, T.flyMeasured or 0) end
  return w
end

-- One place sets the frame's size: the Meter panel, plus the tab strip, plus the open panel.
local function applyHudSize()
  if not hud then return end
  local w, h = hudWidth(), H.h or 200
  if w ~= T.curW or h ~= T.curH then
    T.curW, T.curH = w, h
    hud:SetSize(w, h)
  end
end

local function measuredHeight(el)
  if not el then return nil end
  local ok, _, h = pcall(el.GetSize, el)
  if ok and type(h) == "number" and h > 0 then return h end
  return nil
end

local function measuredWidth(el)
  if not el then return nil end
  local ok, w = pcall(el.GetSize, el)
  if ok and type(w) == "number" and w > 0 then return w end
  return nil
end

local function tabSpec(id) return M.Tabs.byId[id] end

-- A DLC's function runs guarded: an error is recorded (/tota errors), never
-- reaches the game, and never stops the meter.
local function runDlc(id, fn, now)
  if M.Guard then return M.Guard("DLC " .. id, fn, now) end
  local ok, err = pcall(fn, now)
  if not ok then M.Say("Error in DLC " .. id .. ": " .. tostring(err)) end
  return ok
end

-- The UI a DLC builds its panel with (1.4.1): the same constructors, but every
-- handler in a spec (onClick, onChange, onHover, onSubmit, onClose) runs
-- guarded. A DLC's panel belongs to TotA Meter and its handlers run as TotA
-- Meter, so an error there would count against TotA Meter and could get it
-- switched off by the game (seen in game, 2026-12-13); now it is recorded in
-- /tota errors instead. Set handlers in the spec, not with :OnClick() etc.
local HANDLERS = { onClick = true, onChange = true, onHover = true, onSubmit = true, onClose = true }
local function safeUI(id)
  local proxy = {}
  return setmetatable(proxy, { __index = function(_, kind)
    local ctor = UI[kind]
    if ctor == nil then return nil end
    local f = function(spec)
      if type(spec) == "table" then
        local copy = {}
        for k, v in pairs(spec) do
          if HANDLERS[k] and type(v) == "function" then
            local fn = v
            copy[k] = function(...)
              if M.Guard then M.Guard("DLC " .. id, fn, ...)
              else local ok, err = pcall(fn, ...) if not ok then M.Say("Error in DLC " .. id .. ": " .. tostring(err)) end end
            end
          else
            copy[k] = v
          end
        end
        spec = copy
      end
      return ctor(spec)
    end
    rawset(proxy, kind, f)
    return f
  end })
end

local function closeTab()
  if not T.open then return end
  if H.flyout then H.flyout:SetVisible(false) end
  T.open, T.pinned, T.leftAt = nil, nil, nil
  applyHudSize()   -- the height shrinks back at the next fit
end

local function openTab(id)
  local d = tabSpec(id)
  if not d or not H.flyout then return end
  T.leftAt = nil
  if T.open == id then return end
  local page = T.pages[id]
  if not page then
    local ok, el = pcall(d.build, safeUI(id), M)
    if not ok or el == nil then
      if not T.failed[id] then M.Say("The " .. tostring(d.name or id) .. " panel could not be built (" .. tostring(el) .. ").") end
      T.failed[id] = true
      return
    end
    T.failed[id] = nil
    page = H.flyout:Add(el)
    T.pages[id] = page
  end
  for key, p in pairs(T.pages) do p:SetVisible(key == id) end
  T.open = id
  T.flyMeasured = nil
  T.flyW = (type(d.width) == "number" and d.width > 0) and d.width or 300
  H.flyout:SetStyle({ width = T.flyW })
  H.flyout:SetVisible(true)
  if type(d.refresh) == "function" then runDlc(id, d.refresh, M.Now()) end
  local fh = measuredHeight(H.flyout)
  if fh and fh + 2 > (H.h or 0) then H.h = math.ceil(fh) + 2 end
  applyHudSize()
end

local function anyHover()
  for _, on in pairs(T.hov) do if on then return true end end
  return false
end

-- Hover flags are kept per element, so the order of the enter and leave
-- events (tab -> its icon -> the panel) never matters.
local function hoverWatch(el, key, id)
  el:OnHover(function(_, over)
    T.hov[key] = over == true
    if over then
      if id and T.pinned ~= id then openTab(id) end
      T.leftAt = nil
    elseif not anyHover() then
      T.leftAt = M.Now()
    end
  end)
end

function View.ToggleTabPin(id)
  if T.pinned == id then
    T.pinned = nil
    T.leftAt = M.Now()
  else
    openTab(id)
    if T.open == id then T.pinned = id end
  end
end

local function tabIcon(d)
  local tex = d.icon
  if type(tex) == "function" then
    local ok, t = pcall(tex)
    tex = ok and t or nil
  end
  if type(tex) == "number" and tex >= 0 then return tex end
  return nil
end

-- (Re)builds the tab strip from M.Tabs, inside TotA Meter's own callback.
local function rebuildTabs()
  T.dirty = false
  if not H.strip then return end
  H.strip:Clear()
  T.cells, T.hov = {}, {}
  -- pages of tabs that are gone
  for id, page in pairs(T.pages) do
    if not tabSpec(id) then
      pcall(page.Destroy, page)
      T.pages[id] = nil
      if T.open == id then T.open, T.pinned = nil, nil; H.flyout:SetVisible(false) end
    end
  end
  for _, id in ipairs(M.Tabs.order) do
    local d = tabSpec(id)
    local tex = tabIcon(d)
    local pic = nil
    if tex then
      pic = UI.Image{ texture = tex, width = TAB_ICON, height = TAB_ICON, onClick = function() View.ToggleTabPin(id) end }
    else
      pic = UI.Button{ text = string.upper(string.sub(tostring(d.name or id), 1, 1)), onClick = function() View.ToggleTabPin(id) end,
        style = { fontSize = 11, width = TAB_ICON, height = TAB_ICON, paddingLeft = 0, paddingRight = 0, paddingTop = 0, paddingBottom = 0 } }
    end
    local cell = UI.Column{ tooltip = tostring(d.name or id), style = { alignItems = "center", justifyContent = "center",
      paddingLeft = 2, paddingRight = 2, paddingTop = 2, paddingBottom = 2, marginBottom = 4,
      borderWidth = 2, borderColor = CLEAR, borderRadius = 4 }, children = { pic } }
    H.strip:Add(cell)
    hoverWatch(cell, "c:" .. id, id)
    hoverWatch(pic, "p:" .. id, id)
    T.cells[id] = { cell = cell, border = nil }
  end
  H.strip:SetVisible(#M.Tabs.order > 0)
  applyHudSize()
end

-- Every HUD refresh: rebuild the strip when tabs came or went, close the
-- panel once the pointer has left, colour each tab's border, refresh the open panel.
local function refreshTabs(now)
  if not hud or not H.strip then return end
  if T.dirty then rebuildTabs() end
  if T.open and not T.pinned and T.leftAt and not anyHover() and now - T.leftAt > FLY_CLOSE then closeTab() end
  T.flash = not T.flash
  for id, c in pairs(T.cells) do
    local d = tabSpec(id)
    local state = nil
    if d and type(d.badge) == "function" then
      local ok, s = pcall(d.badge, now)
      if ok then state = s end
    end
    local border = CLEAR
    if state == "alert" then border = T.flash and RED or "#5a1a1a"
    elseif state == "warn" then border = ORANGE
    elseif T.pinned == id then border = GOLD
    elseif T.open == id then border = "#c7a66c88" end
    if border ~= c.border then c.cell:SetStyle({ borderColor = border }); c.border = border end
  end
  if T.open then
    local d = tabSpec(T.open)
    if d and type(d.refresh) == "function" then runDlc(T.open, d.refresh, now) end
  end
end

-- The HUD panel, the tab strip and the DLC panel side by side (1.4.0).
local PANEL_STYLE = { backgroundColor = "#0b0e0de6", borderColor = "#c7a66c55", borderWidth = 1, borderRadius = 4 }
local function panelStyle(extra)
  local s = {}
  for k, v in pairs(PANEL_STYLE) do s[k] = v end
  for k, v in pairs(extra) do s[k] = v end
  return s
end

function View.BuildHud()
  H = { stats = {}, skills = {}, cols = {} }
  T.cells, T.pages, T.hov, T.open, T.pinned, T.leftAt, T.curW, T.curH, T.dirty = {}, {}, {}, nil, nil, nil, nil, nil, true
  local title = label("TotA Meter " .. M.VERSION, "bright", { fontSize = 12, flexGrow = 1, whiteSpace = "nowrap" })
  -- 1.6.1 (owner): a gear instead of the Menu button
  local gearSpec = M.TimeIcon("gear")
  local menu = gearSpec and UI.Image{ texture = gearSpec.tex, uv = gearSpec.uv, width = 18, height = 18,
      tooltip = "TotA Meter: open the window", style = { marginLeft = 6 }, onClick = function() View.Toggle() end }
    or button("Menu", function() View.Toggle() end,
      { fontSize = 11, paddingLeft = 8, paddingRight = 8, paddingTop = 1, paddingBottom = 1, marginLeft = 6 })
  H.title = title
  local headRow = { title, menu }
  local icon = M.Icon()
  if icon then
    table.insert(headRow, 1, UI.Image{ texture = icon, width = 20, height = 20, style = { marginRight = 6 } })
  end
  local children = { UI.Row{ style = { alignItems = "center", marginBottom = 4 }, children = headRow } }
  -- 1.6.0 (owner, 2026-12-15): four sections with a thin line between them:
  -- the game's date and time, the XP, the combat metrics, then gold and loot.
  local function separator()
    return UI.Row{ style = { height = 1, backgroundColor = "#c7a66c40", marginTop = 5, marginBottom = 5, alignSelf = "stretch" } }
  end
  -- Season | moon phase | day or night | time of day: icons only (1.6.1, owner),
  -- the name in each one's tooltip; the time of day keeps its digits.
  H.time = { cells = {} }
  local timeCells = {}
  for i, part in ipairs({ "season", "moon", "period", "weather", "wind", "clock" }) do
    local holder = {}
    holder.img = iconImage(M.TimeIcon("clock"), 18, { marginRight = part == "clock" and 4 or 0 })
    holder.text = label("-", "bright", { fontSize = 11, whiteSpace = "nowrap" })
    holder.text:SetVisible(part == "clock" or not holder.img)
    holder.cell = UI.Row{ style = { alignItems = "center", marginRight = 8 }, tooltip = "Game time",
      children = holder.img and { holder.img, holder.text } or { holder.text } }
    holder.part = part
    H.time.cells[i] = holder
    timeCells[#timeCells + 1] = holder.cell
  end
  H.time.row = UI.Row{ style = { alignItems = "center", marginTop = 1, marginBottom = 1 }, children = timeCells }
  children[#children + 1] = H.time.row
  H.sepTime = separator()
  children[#children + 1] = H.sepTime
  -- Experience since the last reset: one line each, total on the left and
  -- XP/H on the right.
  -- 1.7.1 (owner): "Adv.XP: 14,698,284   XP/H: 1.23M": each value right after
  -- its name, and the rate part starts at the same place on every line (the
  -- name and value sit in a box of the same width).
  local function totalLine(key, rateKey, colour)
    local k = label(key, "dim", { fontSize = 12, whiteSpace = "nowrap" })
    local vStyle = { fontSize = 12, whiteSpace = "nowrap", marginLeft = 4 }
    if colour then vStyle.color = colour end
    local v = label("0", "bright", vStyle)
    local left = UI.Row{ style = { alignItems = "center", width = 126 }, children = { k, v } }
    local rk = label(rateKey, "dim", { fontSize = 12, whiteSpace = "nowrap" })
    local r = label("-", "bright", { fontSize = 12, whiteSpace = "nowrap", marginLeft = 4 })
    return UI.Row{ style = { alignItems = "center", marginTop = 1 }, children = { left, rk, r } }, v, r
  end
  local advRow, advValue, advRate = totalLine("Adv.XP:", "XP/H:")
  local prodRow, prodValue, prodRate = totalLine("Prod.XP:", "XP/H:")
  H.xp = { adv = advRow, prod = prodRow, advValue = advValue, prodValue = prodValue, advRate = advRate, prodRate = prodRate }
  children[#children + 1] = advRow
  children[#children + 1] = prodRow
  H.sepXp = separator()
  children[#children + 1] = H.sepXp
  for i, st in ipairs(HUD_STATS) do
    local row, value = hudRow(st[2], st[3])
    H.stats[i] = { key = st[1], row = row, value = value }
    children[#children + 1] = row
  end
  -- skills: name + up to three columns
  local headCells = { label("Skill", "dim", { fontSize = 11, flexGrow = 1, whiteSpace = "nowrap" }) }
  for i, c in ipairs(HUD_COLS) do
    H.cols[i] = { key = c[1], head = label(c[2], "dim", { fontSize = 11, width = 50, textAlign = "right", whiteSpace = "nowrap" }) }
    headCells[#headCells + 1] = H.cols[i].head
  end
  H.skillHead = UI.Row{ style = { marginTop = 6 }, children = headCells }
  children[#children + 1] = H.skillHead
  for i = 1, HUD_SKILL_POOL do
    local name = label("", "text", { fontSize = 12, flexGrow = 1, flexShrink = 1, whiteSpace = "nowrap" })
    local img = iconImage(M.MetricIcon("rune"), 16, { marginRight = 6 })
    local cells = img and { img, name } or { name }
    local values = {}
    for j = 1, #HUD_COLS do
      values[j] = label("", "text", { fontSize = 12, width = 50, textAlign = "right", whiteSpace = "nowrap" })
      cells[#cells + 1] = values[j]
    end
    local row = UI.Row{ style = { alignItems = "center", marginTop = 1 }, children = cells }
    row:SetVisible(false)
    H.skills[i] = { row = row, name = name, values = values, icon = img }
    children[#children + 1] = row
  end
  -- Gold, then right under it the loot of note (the last artifact / crown /
  -- blueprint; hovering it shows the game's tooltip with the last 20).
  H.sepLoot = separator()
  children[#children + 1] = H.sepLoot
  local goldRow, goldValue, goldRate = totalLine("Gold:", "Gold/H:", "@gold")
  H.gold = { row = goldRow, value = goldValue, rate = goldRate }
  children[#children + 1] = goldRow
  local L = { tip = nil }
  L.img = iconImage(M.MetricIcon("total"), 20, { marginRight = 6 })
  L.name = label("", "bright", { fontSize = 12, whiteSpace = "nowrap", flexShrink = 1, flexGrow = 1 })
  L.row = UI.Row{ style = { alignItems = "center", height = 20, marginTop = 3 }, tooltip = M.LootTooltip(),
    children = L.img and { L.img, L.name } or { L.name } }
  L.section = L.row
  H.loot = L
  children[#children + 1] = L.section
  -- The panel keeps its natural height (no flexGrow), so GetSize() reports what
  -- its lines really need and the frame is fitted to it (see fitHud).
  H.w, H.h = 260, 200
  H.panel = UI.Column{ style = panelStyle({ paddingLeft = 10, paddingRight = 10, paddingTop = 6, paddingBottom = 8,
    width = H.w, flexShrink = 0, alignSelf = "start" }), children = children }
  -- DLC tabs (1.4.0): a strip on the right, hidden until a DLC registers, and
  -- the open DLC panel beside it.
  H.strip = UI.Column{ visible = false, style = panelStyle({ paddingLeft = 3, paddingRight = 3, paddingTop = 4, paddingBottom = 0,
    marginLeft = 2, flexShrink = 0, alignSelf = "start", alignItems = "center" }) }
  H.flyout = UI.Column{ visible = false, style = panelStyle({ paddingLeft = 10, paddingRight = 10, paddingTop = 6, paddingBottom = 8,
    marginLeft = 2, width = 300, flexShrink = 0, alignSelf = "start" }) }
  hoverWatch(H.flyout, "fly", nil)
  H.row = UI.Row{ style = { alignItems = "start" }, children = { H.panel, H.strip, H.flyout } }
  hud = UI.HudFrame{ id = "tm_hud", x = HUD_X, y = HUD_Y, width = H.w, height = H.h, children = { H.row } }
  T.curW, T.curH = H.w, H.h
  hud:SetVisible(M.settings.hud)
  hudLayoutKey = nil
  rebuildTabs()
end

-- Shows the chosen lines and sizes the frame to them.
local function layoutHud(skillCount)
  local show = M.settings.hudShow
  local cols = 0
  for _, c in ipairs(H.cols) do
    c.head:SetVisible(show[c.key] == true)
    if show[c.key] then cols = cols + 1 end
  end
  local rows = 0
  for _, st in ipairs(H.stats) do
    st.row:SetVisible(show[st.key] == true)
    if show[st.key] then rows = rows + 1 end
  end
  local skills = cols > 0 and skillCount or 0
  H.skillHead:SetVisible(skills > 0)
  local loot = show.loot == true
  H.loot.section:SetVisible(loot)
  local clock = show.clock == true
  H.time.row:SetVisible(clock)
  local adv, prod = show.advXp == true, show.prodXp == true
  local xp = adv or prod
  H.xp.adv:SetVisible(adv); H.xp.prod:SetVisible(prod)
  local metrics = rows > 0 or skills > 0
  local gold = show.gold == true
  H.gold.row:SetVisible(gold)
  local bottom = loot or gold
  -- a line between two sections that are both shown
  H.sepTime:SetVisible(clock and (xp or metrics or bottom))
  H.sepXp:SetVisible(xp and (metrics or bottom))
  H.sepLoot:SetVisible(bottom and metrics)
  local key = rows .. ":" .. cols .. ":" .. skills .. ":" .. tostring(loot) .. ":" .. tostring(adv) .. tostring(prod) .. tostring(gold) .. tostring(clock)
  if key ~= hudLayoutKey then
    hudLayoutKey = key
    -- A generous first guess (lines are about 28 px tall in game); fitHud then
    -- sets the height the game actually laid out.
    -- 1.6.1: compact (owner): the XP and gold lines need about 230 px
    H.w = math.max(230, 176 + cols * 52)
    H.h = 60 + rows * 30 + (skills > 0 and (30 + skills * 30) or 0) + (loot and 34 or 0) + (adv and 28 or 0) + (prod and 28 or 0)
      + (gold and 28 or 0) + (clock and 34 or 0)
    H.minH = H.h
    H.panel:SetStyle({ width = H.w })
    applyHudSize()
  end
  return cols
end

-- Fits the frame to the panel's laid-out height (GetSize is nil before the
-- first layout). The game clips whatever doesn't fit a HUD frame.
-- 1.4.0: the tallest of the panel, the tab strip and the open DLC panel.
local function fitHud()
  if not H.panel then return end
  local h = measuredHeight(H.panel)
  if not h then return end
  if T.open then h = math.max(h, measuredHeight(H.flyout) or 0) end
  local pw = measuredWidth(H.panel)
  if pw then T.panelW = math.ceil(pw) end
  if #M.Tabs.order > 0 then
    h = math.max(h, measuredHeight(H.strip) or 0)
    -- 1.4.2: the strip's real width (1.4.1 cut its right edge off)
    local sw = measuredWidth(H.strip)
    if sw then T.stripW = math.ceil(sw) + 4 end
  end
  if T.open then
    local fw = measuredWidth(H.flyout)
    if fw then T.flyMeasured = math.ceil(fw) + 4 end
  end
  -- Never below the estimate for the lines shown: GetSize can report the
  -- clipped height of a frame that is too small, which then never grew back
  -- (1.5.0: the skills, gold and loot lines were cut off).
  local want = math.max(math.ceil(h) + 2, H.minH or 0)
  if math.abs(want - H.h) > 1 then H.h = want end
  applyHudSize()
end

local function refreshHud(now)
  if not hud or not M.settings.hud then return end
  fitHud()   -- the layout of the previous refresh is known by now
  local s, kind = hudSession()
  H.title:SetText(hudTitle(s, kind, now) .. ((M.errorCount or 0) > 0 and "  (!) /tota errors" or ""))
  local started = s and s.start
  for _, st in ipairs(H.stats) do
    local v = "-"
    if started then
      if st.key == "dps" then
        local live = kind == "fight" and Model.InCombat(s)
        local recent = live and Model.Recent(s, now) or nil
        v = M.Num(Model.Dps(s, now)) .. (recent and ("  (now " .. M.Num(recent) .. ")") or "")
      elseif st.key == "peak" then v = M.Num(Model.Peak(s, now))
      elseif st.key == "total" then v = M.Num(s.total)
      elseif st.key == "crit" then v = M.Pct(s.crits, s.damageLines) end
    end
    st.value:SetText(v)
  end
  local list = started and Model.Skills(s, now) or {}
  local count = math.min(#list, M.settings.hudSkills, HUD_SKILL_POOL)
  local cols = layoutHud(count)
  for i, r in ipairs(H.skills) do
    local k = list[i]
    local on = cols > 0 and k ~= nil and i <= count
    if on then
      r.name:SetText((k.owner == "Pet" and "Pet: " or "") .. k.name)
      setIcon(r, r.icon, M.SkillIcon(k), M.MetricIcon("rune"))
      for j, c in ipairs(H.cols) do
        local text = ""
        if c.key == "share" then text = M.Pct(k.share, 1)
        elseif c.key == "max" then text = M.Num(k.max)
        elseif c.key == "perMinute" then text = (k.uses > 0) and M.Dec(k.perMinute) or "-" end
        r.values[j]:SetText(text)
        r.values[j]:SetVisible(M.settings.hudShow[c.key] == true)
      end
    end
    r.row:SetVisible(on)
  end
  -- experience since the last reset: shown with or without a fight
  local function rate(total) local r = M.PerHour(total) return r and M.Short(r) or "-" end
  H.xp.advValue:SetText(M.Num(M.xp.adventurer)); H.xp.advRate:SetText(rate(M.xp.adventurer))
  H.xp.prodValue:SetText(M.Num(M.xp.producer)); H.xp.prodRate:SetText(rate(M.xp.producer))
  -- the game's date and time: icons and texts change only when the game's do
  if M.settings.hudShow.clock then
    local info = M.GameTimeInfo()
    local weather = M.WeatherInfo()   -- nil where the scene has no sky
    for _, c in ipairs(H.time.cells) do
      local part
      if c.part == "weather" or c.part == "wind" then
        part = weather and weather[c.part]
        local on = part ~= nil
        if on ~= c.on then c.cell:SetVisible(on); c.on = on end
      else
        part = info and info[c.part]
      end
      local text = part and part.text or "-"
      if text ~= c.shown then c.text:SetText(text); c.shown = text end
      local tip = part and part.tip or "The game clock is not ready yet"
      if tip ~= c.tip then c.cell:SetTooltip(tip); c.tip = tip end
      if part and part.icon then setIcon(c, c.img, M.TimeIcon(part.icon)) end
    end
  end
  if M.settings.hudShow.gold then
    H.gold.value:SetText(M.Num(M.xp.gold)); H.gold.rate:SetText(rate(M.xp.gold))
  end
  if M.settings.hudShow.loot then
    local L = H.loot
    local last = M.loot.items[1]
    if last then
      L.name:SetText(last.name .. (last.quantity > 1 and ("  x" .. last.quantity) or ""))

      local spec = last.icon and { tex = last.icon, uv = { 0, 0, 1, 1 }, key = "i:" .. last.icon } or M.MetricIcon("total")
      if not setIcon(L, L.img, spec, M.MetricIcon("total")) then last.icon = nil end
    else
      L.name:SetText("No artifact yet")

      setIcon(L, L.img, M.MetricIcon("total"))
    end
    -- The colour is set as a style only (0.8.1 also switched classes, which
    -- put the plain colour back over it): orange / yellow / normal / dim.
    local colour = last and M.LootColour(last) or "@text-dim"
    if colour ~= L.colour then L.name:SetStyle{ color = colour }; L.colour = colour end
    local tip = M.LootTooltip()
    if tip ~= L.tip then L.row:SetTooltip(tip); L.tip = tip end
  end
end

-- For /tota debug (1.6.2): what the HUD shows and how big the game laid it out.
function View.HudDebug()
  if not hud or not H.panel then return "HUD not built" end
  local function vis(el) local ok, v = pcall(el.IsVisible, el) return ok and tostring(v) or "?" end
  local function size(el) local ok, w, h = pcall(el.GetSize, el) return ok and string.format("%sx%s", tostring(w and math.floor(w)), tostring(h and math.floor(h))) or "?" end
  local show = M.settings.hudShow
  return string.format("HUD: frame %s (asked %sx%s, min %s) · panel %s · gold on %s shown %s %s · loot on %s shown %s %s · line %s · date on %s %s",
    size(hud), tostring(T.curW), tostring(T.curH), tostring(H.minH), size(H.panel),
    tostring(show.gold), vis(H.gold.row), size(H.gold.row), tostring(show.loot), vis(H.loot.section), size(H.loot.section),
    vis(H.sepLoot), tostring(show.clock), size(H.time.row))
end

function View.SetHudShown(on)
  M.settings.hud = on == true
  M.SaveSettings()
  if hud then hud:SetVisible(M.settings.hud) end
  hudLayoutKey = nil
end

function View.MoveHud(dx, dy)
  if not hud then return end
  if dx == nil then hud:SetPosition(HUD_X, HUD_Y) return end
  local x, y = hud:GetPosition()
  hud:SetPosition((x or HUD_X) + dx, (y or HUD_Y) + dy)
end

-- ---------------------------------------------------------------------------
-- Main window and tabs
-- ---------------------------------------------------------------------------

local win = nil
local host = nil
local tabs = {}
local pages = {}
local current = nil
local P = { meter = {}, export = {}, hud = {} }   -- page elements

local TABS = { { "meter", "Meter" }, { "export", "Export" }, { "hud", "Setup" } }

-- Meter --------------------------------------------------------------------

local METER_CARDS = { "DPS", "Peak DPS (5 s)", "Total damage", "Combat time", "Critical", "Casts / min", "Pet share", "Missed" }

local function buildMeter()
  local e = P.meter
  e.title = label("Meter", "title", { fontSize = 16 })
  e.state = label("", "dim", { fontSize = 12, marginLeft = 10 })
  e.since = label("Cumulative until you reset it", "dim", { fontSize = 12, flexGrow = 1, marginLeft = 10 })
  local top = UI.Row{ style = { alignItems = "center", marginBottom = 10 }, children = { e.title, e.state, e.since,
    button("Reset meter", function() M.ResetFight() end) } }
  local g1, c1 = cardRow({ "dps", "peak", "total", "duration" })
  local g2, c2 = cardRow({ "crit", "casts", "pet", "missed" })
  e.cards = {}
  for i, c in ipairs(c1) do e.cards[i] = c end
  for i, c in ipairs(c2) do e.cards[4 + i] = c end
  for i, c in ipairs(e.cards) do c.caption:SetText(METER_CARDS[i]) end
  local tbl, rows = grid(SKILL_COLS, 12, true)
  e.rows = rows
  e.more = label("", "dim", { marginTop = 4 })
  local det, values = kvBlock(DETAIL_KEYS)
  e.details = values
  e.empty = label("Nothing recorded yet: hit something and the meter starts on its own. It keeps adding every fight until you reset it.", "dim", { whiteSpace = "wrap", marginTop = 6 })
  e.body = UI.Column{ children = { g1, g2, heading("Skills and attacks"), tbl, e.more, heading("Details"), det } }
  return UI.Column{ children = { top, e.empty, e.body,
    label("Counts only you and your pet. Focus per cast is estimated from the focus you lose just before each hit.",
      "dim", { whiteSpace = "wrap", marginTop = 12, fontSize = 12 }) } }
end

local function fillCards(cards, sum, live)
  local v = {
    M.Num(sum.dps), M.Num(sum.peakDps), M.Num(sum.damage), M.Clock(sum.seconds),
    M.Pct(sum.critRate, 1), M.Dec(sum.castsPerMinute), M.Pct(sum.pet, sum.damage), M.Pct(sum.missRate, 1),
  }
  local fights = sum.fights and (sum.fights .. (sum.fights == 1 and " fight" or " fights")) or " "
  local notes = { live and ("now " .. M.Num(live)) or " ", "best 5 seconds", "you " .. M.Num(sum.you) .. (sum.pet > 0 and ("  ·  pet " .. M.Num(sum.pet)) or ""),
    fights, " ", " ", sum.pet > 0 and ("pet " .. M.Num(sum.pet)) or " ", " " }
  for i, c in ipairs(cards) do c.value:SetText(v[i]); c.note:SetText(notes[i]) end
end

local function refreshMeter(now)
  local e = P.meter
  local s = M.fight
  local started = s ~= nil and s.start ~= nil
  -- The metrics are always shown (owner, 2026-11-01): "-" until the first hit.
  e.empty:SetVisible(not started)
  e.body:SetVisible(true)
  e.state:SetVisible(started)
  if not started then
    for _, c in ipairs(e.cards) do c.value:SetText("-"); c.note:SetText(" ") end
    fillGrid(e.rows, {}, skillCells, M.SkillIcon)
    e.more:SetText(""); e.more:SetVisible(false)
    for _, l in ipairs(e.details) do l:SetText("-") end
    return
  end
  local live = Model.InCombat(s)
  e.state:SetText(live and "In combat" or "Out of combat")
  e.state:RemoveClass(live and "dim" or "good")
  e.state:AddClass(live and "good" or "dim")
  local sum = Model.Summary(s, now)
  sum.fights = s.segments
  fillCards(e.cards, sum, live and Model.Recent(s, now) or nil)
  fillGrid(e.rows, sum.skills, skillCells, M.SkillIcon)
  e.more:SetText(#sum.skills > #e.rows and ("... and " .. (#sum.skills - #e.rows) .. " more") or "")
  e.more:SetVisible(#sum.skills > #e.rows)
  local d = detailTexts(sum, s)
  for i, l in ipairs(e.details) do l:SetText(d[i]) end
end

-- Export -------------------------------------------------------------------

View.NO_ALT = "(no Alt deck)"
View.NO_DECK = "(no deck found)"

local function refreshAlt()
  local e = P.export
  local names = M.Export.DeckNames()
  local combat = e.combat:GetValue()
  local keep = e.alt:GetValue()
  local choices, present = { View.NO_ALT }, {}
  for _, n in ipairs(names) do
    if n ~= combat then choices[#choices + 1] = n; present[n] = true end
  end
  e.alt:SetChoices(choices)
  e.alt:SetValue(present[keep] and keep or View.NO_ALT)
end

local function rememberExport()
  local e = P.export
  local combat, alt = e.combat:GetValue(), e.alt:GetValue()
  M.settings.combatDeck = (combat ~= View.NO_DECK) and combat or nil
  M.settings.altDeck = (alt ~= View.NO_ALT) and alt or nil
  M.settings.includeSkills = e.skills:GetValue() == true
  M.SaveSettings()
end

-- Codes to copy (0.6.0): the game has no clipboard call, so each code sits in
-- a text box the player selects and copies (Ctrl+A, Ctrl+C).
local CODE_BOXES = {
  { "decks", "Decks", "Combat and Alt decks with their exact slots" },
  { "adventurer", "Adventurer XP", "adventurer skill levels, the XP inside them and your total adventurer XP" },
  { "producer", "Producer XP", "producer skill levels, the XP inside them and your total producer XP" },
}

local function setStatus(el, ok, msg)
  el:SetText(msg or "")
  el:RemoveClass(ok and "bad" or "good")
  el:AddClass(ok and "good" or "bad")
  el:SetVisible((msg or "") ~= "")
end

local function setCode(kind, code, note, ok)
  local box = P.export.codes[kind]
  box.value = code or ""
  box.field:SetText(box.value)
  box.note:SetText(note or "")
  box.note:RemoveClass(ok and "bad" or "dim")
  box.note:AddClass(ok and "dim" or "bad")
end

local function makeCodes()
  local e = P.export
  local combat, alt = e.combat:GetValue(), e.alt:GetValue()
  combat = (combat ~= View.NO_DECK) and combat or nil
  alt = (alt ~= View.NO_ALT) and alt or nil
  local d, why = M.Codes.Decks(combat, alt)
  setCode("decks", d, d and (#d .. " characters  ·  " .. (alt and "Combat and Alt decks" or "Combat deck")) or why, d ~= nil)
  local skills = ShroudGetSkills()
  for _, kind in ipairs({ "adventurer", "producer" }) do
    local okCall, code, info = pcall(M.Codes.Xp, kind, skills)
    if not okCall then code, info = nil, tostring(code) end
    if code then
      setCode(kind, code, #code .. " characters  ·  " .. info.skills .. " skills" ..
        ((info.missing > 0 and kind == "adventurer") and ("  ·  " .. info.missing .. " new game skill(s) the site can't take yet") or ""), true)
    else
      setCode(kind, nil, info, false)
    end
  end
  setStatus(e.status, true, "")
end

-- Deck lists change outside the add-on (no event), so they are read on every
-- open. Default: the decks picked last time, else the equipped deck as Combat
-- and the alternate deck (the swap key's) as Alt.
local function pickDecks(useCurrent)
  local e = P.export
  local names, dupes = M.Export.DeckNames()
  local has = {}
  for _, n in ipairs(names) do has[n] = true end
  local choices = (#names > 0) and names or { View.NO_DECK }
  e.combat:SetChoices(choices)
  local want = (not useCurrent and has[M.settings.combatDeck or ""]) and M.settings.combatDeck or M.Export.CurrentDeckName()
  e.combat:SetValue(has[want or ""] and want or choices[1])
  e.alt:SetChoices({ View.NO_ALT })
  e.alt:SetValue(View.NO_ALT)
  refreshAlt()
  local altWant = (not useCurrent and M.settings.altDeck) or M.Codes.AlternateDeckName()
  if altWant then
    for _, c in ipairs(e.alt:GetChoices()) do if c == altWant then e.alt:SetValue(c) end end
  end
  e.skills:SetValue(M.settings.includeSkills)
  e.warn:SetText(#dupes > 0 and ("Several decks share a name (" .. table.concat(dupes, ", ") ..
    "). The game can only tell them apart while one is equipped or set as your alternate deck: rename them in game if a code fails.") or "")
  e.warn:SetVisible(#dupes > 0)
  rememberExport()
end

local function refreshExportChoices()
  pickDecks(false)
  setStatus(P.export.fileStatus, true, "")
  makeCodes()
end

local function doExport()
  local e = P.export
  rememberExport()
  local combat, alt = e.combat:GetValue(), e.alt:GetValue()
  local ok, msg = M.Export.Run((combat ~= View.NO_DECK) and combat or nil, (alt ~= View.NO_ALT) and alt or nil, M.settings.includeSkills)
  setStatus(e.fileStatus, ok, msg)
  M.Say(msg)
end

local function field(caption, control)
  return UI.Column{ style = { marginTop = 10 }, children = { label(caption, "dim", { fontSize = 12, marginBottom = 2 }), control } }
end

local function codeBox(spec)
  local box = { value = "" }
  -- The box shows the code; anything typed in it is put back (copying doesn't change it).
  box.field = UI.TextField{ text = "", maxLength = M.Codes.MAX_LENGTH, placeholder = "Press Make codes",
    style = { width = "100%" }, onChange = function(el, v) if v ~= box.value then el:SetText(box.value) end end }
  box.note = label("", "dim", { fontSize = 11, marginTop = 2, whiteSpace = "wrap" })
  P.export.codes[spec[1]] = box
  return UI.Column{ style = { marginTop = 10 }, children = {
    UI.Row{ style = { alignItems = "center" }, children = {
      label(spec[2], "bright", { fontSize = 13 }),
      label("  " .. spec[3], "dim", { fontSize = 11, flexGrow = 1 }) } },
    box.field, box.note } }
end

-- A framed space with a title and a one-line hint.
local function section(title, hint, kids)
  local children = { label(title, "bright", { fontSize = 14 }), label(hint, "dim", { fontSize = 11, whiteSpace = "wrap", marginTop = 2 }) }
  for _, k in ipairs(kids) do children[#children + 1] = k end
  return UI.Column{ class = "inset", style = { padding = 12, marginTop = 10 }, children = children }
end

local function buildExport()
  local e = P.export
  e.codes = {}
  e.combat = UI.Dropdown{ choices = { View.NO_DECK }, value = View.NO_DECK, onChange = function() refreshAlt(); rememberExport(); makeCodes() end }
  e.alt = UI.Dropdown{ choices = { View.NO_ALT }, value = View.NO_ALT, onChange = function() rememberExport(); makeCodes() end }
  e.skills = UI.Toggle{ text = "Include skill levels, XP and specializations", value = true, onChange = function() rememberExport() end }
  e.warn = UI.Label{ text = "", class = "warning", visible = false, style = { whiteSpace = "wrap", marginTop = 8 } }
  e.status = label("", "text", { whiteSpace = "wrap", marginTop = 8 })
  e.fileStatus = label("", "text", { whiteSpace = "wrap", marginTop = 8 })
  local boxes = {}
  for i, spec in ipairs(CODE_BOXES) do boxes[i] = codeBox(spec) end
  return UI.Column{ children = {
    label("Export to Tools of the Avatar", "title", { fontSize = 16 }),
    label("Copy each code (click in its box, Ctrl+A, then Ctrl+C) and paste it in the same box of Import on your build (its ... menu). " ..
      "Each code replaces only its own part of the build. No character name is included.", "dim",
      { whiteSpace = "wrap", fontSize = 12, marginTop = 2 }),
    -- One space per part (owner, 2026-11-01): deck choice, Decks code, XP codes, the file.
    section("Decks", "Pick the decks to export, then Make codes (it makes the Decks and XP codes).", {
      UI.Row{ style = { marginTop = 8 }, children = {
        UI.Column{ style = { flexGrow = 1, marginRight = 8 }, children = { field("Combat deck", e.combat) } },
        UI.Column{ style = { flexGrow = 1 }, children = { field("Alt deck (optional)", e.alt) } } } },
      e.warn,
      UI.Row{ style = { marginTop = 12 }, children = {
        button("Make codes", makeCodes), button("Use equipped and alternate decks", function() pickDecks(true); makeCodes() end, { marginLeft = 6 }),
        button("Refresh decks", refreshExportChoices, { marginLeft = 6 }) } },
      e.status }),
    section("Deck code", "Paste it in the Decks box of Import on your build.", { boxes[1] }),
    section("XP codes", "Paste each in its own box of Import: Adventurer XP and Producer XP.", { boxes[2], boxes[3] }),
    UI.Column{ class = "inset", style = { padding = 12, marginTop = 10 }, children = {
      label("Or save a file", "dim", { fontSize = 12 }),
      UI.Row{ style = { alignItems = "center", marginTop = 6 }, children = { e.skills, label("", "dim", { flexGrow = 1 }),
        button("Save tota_export.json", doExport) } },
      label("Saved in your Lua folder (/lua path). On the site: Import, then \"Use the export file instead\".", "dim",
        { whiteSpace = "wrap", fontSize = 11, marginTop = 4 }),
      e.fileStatus,
    } },
  } }
end

-- HUD settings -------------------------------------------------------------

-- The slash commands, one per line: command, then what it does.
local function commandList()
  local rows = { label("Commands", "bright", { fontSize = 13, marginBottom = 4 }) }
  for _, c in ipairs(M.COMMAND_LIST) do
    rows[#rows + 1] = UI.Row{ style = { alignItems = "center", marginTop = 2 }, children = {
      label(c[1], "title", { fontSize = 12, width = 170, whiteSpace = "nowrap" }),
      label(c[2], "text", { fontSize = 12, flexGrow = 1, flexShrink = 1, whiteSpace = "wrap" }) } }
  end
  rows[#rows + 1] = label("Type them in the chat box.", "dim",
    { fontSize = 11, marginTop = 6, whiteSpace = "wrap" })
  return UI.Column{ class = "inset", style = { padding = 12, marginTop = 10 }, children = rows }
end

local function buildHudPage()
  local e = P.hud
  e.shown = UI.Toggle{ text = "Show the HUD", value = M.settings.hud, onChange = function(_, v) View.SetHudShown(v == true) end }
  local toggles = {}
  for _, item in ipairs(M.HUD_ITEMS) do
    toggles[#toggles + 1] = UI.Toggle{ text = item.label, value = M.settings.hudShow[item.key] == true, onChange = function(_, v)
      M.settings.hudShow[item.key] = v == true
      M.SaveSettings()
      hudLayoutKey = nil
      refreshHud(M.Now())
    end }
  end
  local count = UI.Dropdown{ choices = M.HUD_SKILL_CHOICES, value = tostring(M.settings.hudSkills), onChange = function(_, v)
    M.settings.hudSkills = tonumber(v) or 5
    M.SaveSettings()
    hudLayoutKey = nil
    refreshHud(M.Now())
  end }
  local nudge = { fontSize = 12, paddingLeft = 10, paddingRight = 10, marginRight = 4 }
  return UI.Column{ children = {
    label("Setup", "title", { fontSize = 16 }),
    UI.Column{ class = "inset", style = { padding = 12, marginTop = 10 }, children = {
      label("HUD", "bright", { fontSize = 13 }),
      e.shown,
      label("Lines shown", "dim", { fontSize = 12, marginTop = 10 }),
      UI.Grid{ columns = 2, children = toggles },
      UI.Row{ style = { alignItems = "center", marginTop = 10 }, children = { label("Skills listed", "dim", { fontSize = 12, marginRight = 8 }), count } },
    } },
    UI.Column{ class = "inset", style = { padding = 12, marginTop = 10 }, children = {
      label("Position", "dim", { fontSize = 12 }),
      label("Drag the HUD by the small grip at its top-left corner. The grip shows while Lock Status Movement is off (Interface options). Or move it here:",
        "text", { whiteSpace = "wrap", fontSize = 12, marginTop = 2 }),
      UI.Row{ style = { marginTop = 8 }, children = {
        button("Left", function() View.MoveHud(-20, 0) end, nudge), button("Up", function() View.MoveHud(0, -20) end, nudge),
        button("Down", function() View.MoveHud(0, 20) end, nudge), button("Right", function() View.MoveHud(20, 0) end, nudge),
        button("Reset position", function() View.MoveHud(nil, nil) end, nudge) } },
    } },
    commandList(),
  } }
end

local BUILDERS = { meter = buildMeter, export = buildExport, hud = buildHudPage }
local REFRESH = { meter = refreshMeter }

local function buildWindow()
  local bar = {}
  local icon = M.Icon()
  if icon then bar[1] = UI.Image{ texture = icon, width = 24, height = 24, style = { marginRight = 10, alignSelf = "center" } } end
  for _, t in ipairs(TABS) do
    tabs[t[1]] = button(t[2], function() View.Select(t[1]) end, { borderWidth = 1, borderColor = CLEAR, marginRight = 4 })
    bar[#bar + 1] = tabs[t[1]]
  end
  host = UI.Column{ style = { paddingLeft = 14, paddingRight = 14, paddingTop = 10, paddingBottom = 14 } }
  bar[#bar + 1] = label("", "dim", { flexGrow = 1 })
  bar[#bar + 1] = label("v" .. M.VERSION, "dim", { fontSize = 12, alignSelf = "center", marginRight = 12 })
  win = UI.Window{ id = "tm_main", title = "TotA Meter " .. M.VERSION, width = 800, height = 620, minWidth = 480, minHeight = 260,
    escCloses = true, children = {
      UI.Row{ style = { paddingLeft = 10, paddingTop = 6, paddingBottom = 6 }, children = bar },
      UI.Scroll{ style = { flexGrow = 1 }, children = { host } },
    } }
end

function View.Select(name)
  if not win then return end
  if not pages[name] then
    local ok, page = pcall(BUILDERS[name])
    if not ok then M.Say("The " .. name .. " page could not be built yet (" .. tostring(page) .. "); try again in a moment.") return end
    pages[name] = host:Add(page)
  end
  for key, page in pairs(pages) do page:SetVisible(key == name) end
  for key, b in pairs(tabs) do
    b:SetStyle({ borderColor = (key == name) and GOLD or CLEAR })
    if key == name then b:AddClass("bright") else b:RemoveClass("bright") end
  end
  current = name
  if name == "export" then refreshExportChoices() end
  View.Refresh(M.Now())
end

function View.Open(name)
  if not win then
    local ok, err = pcall(buildWindow)
    if not ok then win = nil; M.Say("The window could not be built yet (" .. tostring(err) .. "); try again in a moment.") return end
  end
  if not win:IsShown() and not win:Show() then M.Say("The window can't reopen right away; try again in a moment.") return end
  View.Select(name or current or "meter")
end

function View.Toggle()
  if win and win:IsShown() then win:Hide() else View.Open(current) end
end

function View.Refresh(now)
  if not win or not win:IsShown() or not current then return end
  local fn = REFRESH[current]
  if fn and pages[current] then fn(now) end
end

-- The HUD and the open page are refreshed separately, so a problem in one
-- never freezes the other (0.6.2), and an error never reaches the game.
local function guarded(where, fn, now)
  if M.Guard then return M.Guard(where, fn, now) end
  local ok, err = pcall(fn, now)
  if not ok then M.Say("Error in " .. where .. ": " .. tostring(err)) end
  return ok
end
function View.Tick(now)
  guarded("HUD", refreshHud, now)
  if M.settings.hud then guarded("DLC tabs", refreshTabs, now) end
  guarded("window", View.Refresh, now)
end
