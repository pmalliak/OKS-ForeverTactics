-- ForeverTactics: loot and drop chances, in unit tooltips and the journal.
--
-- Data comes from Data/Loot.lua (Classic server values, generated). It is
-- kept as one string per mob and parsed only when someone looks at that mob.
--
-- Hold the loot key (Ctrl by default) while hovering a mob to see its loot.
-- That needs the mob's NPC ID, which the game only gives us when the unit
-- identity is not secret: the open world out of combat. Inside dungeons the
-- tooltip points to the journal instead. Display only, no decisions.
local _, ns = ...

local IsSecret = ns.IsSecret
local TOOLTIP_MAX = 10

local QUALITY_HEX = {
  [0] = "ff9d9d9d", [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd",
  [4] = "ffa335ee", [5] = "ffff8000", [6] = "ffe6cc80",
}
ns.QUALITY_HEX = QUALITY_HEX

local cache = {}
local GuessLoot -- defined below the tooltip helpers

local function NameOf(npcID)
  local npc = ns.Data.npcs[npcID]
  return (npc and npc.name) or (ns.Loot and ns.Loot.names and ns.Loot.names[npcID]) or ("NPC " .. npcID)
end

-- Loot list for an NPC ID: { { id, pct, quest, quality, name }, ... } sorted
-- by chance, or nil when we have no data for it.
function ns.LootFor(npcID)
  if type(npcID) ~= "number" or not ns.Loot then return nil end
  local hit = cache[npcID]
  if hit ~= nil then return hit or nil end
  local raw = ns.Loot.npcs[npcID]
  if not raw then
    cache[npcID] = false
    return nil
  end
  local list = {}
  for sid, pct, q in raw:gmatch("(%d+),([%d%.]+)(q?)") do
    local id = tonumber(sid)
    local item = ns.Loot.items[id] or "1?"
    list[#list + 1] = {
      id = id,
      pct = tonumber(pct),
      quest = q == "q",
      quality = tonumber(item:sub(1, 1)) or 1,
      name = item:sub(2),
    }
  end
  cache[npcID] = list
  return list
end

-- Prices -----------------------------------------------------------------------
-- Auction price from TSM, Naowh or Auctionator (whichever is installed and
-- knows the item), else the vendor sell price. Display only.

local function Positive(v)
  return type(v) == "number" and v > 0 and v or nil
end

function ns.ItemPrice(id)
  if TSM_API and TSM_API.GetCustomPriceValue then
    for _, source in ipairs({ "dbmarket", "dbminbuyout" }) do
      local ok, v = pcall(TSM_API.GetCustomPriceValue, source, "i:" .. id)
      if ok and Positive(v) then return v, "TSM" end
    end
  end
  local nf = _G.NaowhForever
  if type(nf) == "table" and type(nf.AuctionPrice) == "function" then
    local ok, v = pcall(nf.AuctionPrice, id)
    if ok and Positive(v) then return v, "Naowh" end
  end
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if api and api.GetAuctionPriceByItemID then
    local ok, v = pcall(api.GetAuctionPriceByItemID, "ForeverTactics", id)
    if ok and Positive(v) then return v, "Auctionator" end
  end
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if get then
    local ok, sell = pcall(function() return select(11, get(id)) end)
    if ok and Positive(sell) then return sell, "vendor" end
  end
end

-- "12g 30s", "45s 10c", "8c". Drops copper once there is gold.
function ns.ShortMoney(c)
  c = math.floor(c + 0.5)
  local g, si, co = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local G, S, Cc = "|cffffd700%dg|r", "|cffc7c7cf%ds|r", "|cffeda55f%dc|r"
  if g >= 100 then return G:format(g) end
  if g > 0 then return si > 0 and (G:format(g) .. " " .. S:format(si)) or G:format(g) end
  if si > 0 then return co > 0 and (S:format(si) .. " " .. Cc:format(co)) or S:format(si) end
  return Cc:format(co)
end

-- Right side of a loot line: drop chance, then the price when we know one.
function ns.LootRightText(e)
  local chance = e.quest and "|cffffd100quest|r" or ns.LootChanceText(e)
  if ns.db and ns.db.lootPrices == false then return chance end
  local p, src = ns.ItemPrice(e.id)
  if not p then return chance end
  local money = ns.ShortMoney(p)
  if src == "vendor" then money = "|cff888888vendor|r " .. money end
  return money .. "   " .. chance
end

function ns.LootChanceText(e)
  if e.quest then return "quest" end
  local p = e.pct
  if p >= 10 then return string.format("%d%%", math.floor(p + 0.5)) end
  if p < 0.01 then return "<0.01%" end
  local t = string.format(p >= 1 and "%.1f" or "%.2f", p):gsub("0+$", ""):gsub("%.$", "")
  return t .. "%"
end

function ns.LootItemIcon(id)
  local get = C_Item and C_Item.GetItemIconByID or GetItemIcon
  local ok, icon = pcall(get, id)
  return ok and icon or 134400 -- question mark
end

-- Loot key ---------------------------------------------------------------------

ns.LOOT_KEYS = { "ctrl", "alt", "shift", "always", "off" }
ns.LOOT_KEY_LABEL = { ctrl = "Ctrl", alt = "Alt", shift = "Shift", always = "Always", off = "Off" }

function ns.LootKeyDown()
  local k = (ns.db and ns.db.lootKey) or "ctrl"
  if k == "off" then return false end
  if k == "always" then return true end
  if k == "alt" then return IsAltKeyDown() end
  if k == "shift" then return IsShiftKeyDown() end
  return IsControlKeyDown()
end

-- Shift on top of the loot key shows the whole list in the tooltip.
function ns.LootFullKeyDown()
  local k = (ns.db and ns.db.lootKey) or "ctrl"
  return k ~= "shift" and IsShiftKeyDown()
end

-- Tooltip ----------------------------------------------------------------------

-- Adds loot lines for npcID to a tooltip. Returns true when it added any.
-- The loot list in the order picked in Options: by drop chance (default) or
-- by price, highest first. Items without a price keep chance order after them.
function ns.LootSorted(npcID)
  local list = ns.LootFor(npcID)
  if not list or not ns.db or ns.db.lootSort ~= "price" or ns.db.lootPrices == false then return list end
  local out, price = {}, {}
  for i, e in ipairs(list) do
    out[i] = e
    price[e] = (not e.quest) and ns.ItemPrice(e.id) or 0
  end
  local order = {}
  for i, e in ipairs(list) do order[e] = i end
  table.sort(out, function(a, b)
    if price[a] ~= price[b] then return price[a] > price[b] end
    return order[a] < order[b]
  end)
  return out
end

function ns.LootCount()
  return (ns.db and ns.db.lootCount) or TOOLTIP_MAX
end

function ns.AddLootLines(tt, npcID, max, label)
  local list = ns.LootSorted(npcID)
  tt:AddLine(" ")
  if not list then
    tt:AddLine("|cffffd100Loot|r  |cff888888no loot data for this mob|r")
    return false
  end
  tt:AddLine("|cffffd100Loot|r  |cff888888" .. (label or ((ns.db and ns.db.lootSort == "price" and ns.db.lootPrices ~= false) and "sorted by price" or "drop chance")) .. "|r")
  max = max or ns.LootCount()
  for i = 1, math.min(#list, max) do
    local e = list[i]
    local left = "|T" .. ns.LootItemIcon(e.id) .. ":14:14:0:0:64:64:5:59:5:59|t |c"
      .. (QUALITY_HEX[e.quality] or QUALITY_HEX[1]) .. e.name .. "|r"
    local right = ns.LootRightText(e)
    tt:AddDoubleLine(left, right, 1, 1, 1, 1, 1, 1)
  end
  if #list > max then
    local hint = ((ns.db and ns.db.lootKey) == "shift") and "type /ft loot" or "hold Shift too"
    tt:AddLine(string.format("|cff888888+%d more, %s to see all|r", #list - max, hint))
  end
  return true
end

local function UnitGUIDFromTooltip(tt, data)
  local guid = data and data.guid
  if guid == nil then
    local ok, _, unit = pcall(tt.GetUnit, tt)
    if ok and unit and not IsSecret(unit) then
      guid = UnitGUID(unit)
    end
  end
  return guid
end

local function Readable(v)
  if IsSecret(v) then return nil end
  return v
end

-- Inside dungeons the game hides which mob a unit is. Use what we can read
-- (the boss fight, the dungeon, level, classification) to make the same best
-- guess as the target button, and say clearly that it is a guess.
GuessLoot = function(tt)
  local ok, _, unit = pcall(tt.GetUnit, tt)
  if not ok or not unit or IsSecret(unit) then return false end
  local full = ns.LootFullKeyDown() and 999 or nil
  local level = Readable(UnitLevel(unit))
  local class = Readable(UnitClassification(unit))
  local enc = ns.encounter and ns.encounter.npcID
  local encNpc = enc and ns.Data.npcs[enc]
  local bossLike = level == -1 or class == "worldboss"
    or ((class == "elite" or class == "rareelite") and encNpc and ns.GuessScore
      and ns.GuessScore(encNpc, { level = level, classification = class }) >= 2)
  if enc and bossLike then
    ns.AddLootLines(tt, enc, full, "boss fight: " .. NameOf(enc))
    return true
  end
  local key = ns.CurrentInstanceKey and ns.CurrentInstanceKey()
  if not key or not ns.GuessScore then return false end
  local guess = { level = level, classification = class }
  local best, likely = 0, {}
  for _, id in ipairs(ns.Data.instances[key].order) do
    local sc = ns.GuessScore(ns.Data.npcs[id], guess)
    if sc > best then best, likely = sc, { id } elseif sc == best and sc > 0 then likely[#likely + 1] = id end
  end
  if best < 2 then return false end
  if #likely == 1 then
    ns.AddLootLines(tt, likely[1], full, "likely " .. NameOf(likely[1]))
    return true
  end
  -- Several mobs fit: show each name with its best drop.
  tt:AddLine(" ")
  tt:AddLine("|cffffd100Loot|r  |cff888888the game hides which mob this is, it could be:|r")
  for i = 1, math.min(#likely, 6) do
    local id = likely[i]
    local list = ns.LootFor(id)
    local top
    for _, e in ipairs(list or {}) do
      if e.quality >= 2 then top = e break end
    end
    top = top or (list and list[1])
    local right = top and ("|c" .. (QUALITY_HEX[top.quality] or QUALITY_HEX[1]) .. top.name .. "|r " .. ns.LootChanceText(top)) or "|cff888888no data|r"
    tt:AddDoubleLine(NameOf(id), right, 1, 1, 1, 1, 1, 1)
  end
  if #likely > 6 then tt:AddLine(string.format("|cff888888+%d more|r", #likely - 6)) end
  tt:AddLine("|cff888888/ft loot <name> shows a whole table|r")
  return true
end

-- Tooltips get rebuilt many times a second while you hover. Work out the
-- lines once, keep them for a few seconds, and replay them on each rebuild.
local lineCache, lineCount = {}, 0
local recorder = {}
recorder.__index = recorder
function recorder:AddLine(...) self[#self + 1] = { 1, ... } end
function recorder:AddDoubleLine(...) self[#self + 1] = { 2, ... } end

function ns.CachedLines(tt, key, build)
  local now = GetTime()
  local hit = lineCache[key]
  if not hit or now - hit.t > 3 then
    if lineCount > 100 then wipe(lineCache); lineCount = 0 end
    local rec = setmetatable({}, recorder)
    build(rec)
    hit = { t = now, lines = rec }
    if not lineCache[key] then lineCount = lineCount + 1 end
    lineCache[key] = hit
  end
  for _, l in ipairs(hit.lines) do
    if l[1] == 1 then tt:AddLine(unpack(l, 2)) else tt:AddDoubleLine(unpack(l, 2)) end
  end
end

local function OnUnitTooltip(tt, data)
  if tt ~= GameTooltip or not ns.LootKeyDown() then return end
  local guid = UnitGUIDFromTooltip(tt, data)
  if guid == nil then return end
  if IsSecret(guid) then
    if not GuessLoot(tt) then
      tt:AddLine(" ")
      tt:AddLine("|cffffd100Loot|r  |cff888888the game hides which mob this is right now. Try /ft loot <name>|r", 1, 1, 1, true)
    end
    return
  end
  local npcID = ns.NpcIDFromGUID(guid)
  if npcID then
    local full = ns.LootFullKeyDown()
    ns.CachedLines(tt, "u" .. npcID .. (full and "f" or ""), function(rec)
      ns.AddLootLines(rec, npcID, full and 999 or nil)
    end)
  end
end

-- Pressing or releasing the key while a unit tooltip is up redraws it.
local function RefreshTooltip()
  if not GameTooltip:IsShown() then return end
  local ok, _, unit = pcall(GameTooltip.GetUnit, GameTooltip)
  if ok and unit and not IsSecret(unit) then
    pcall(GameTooltip.SetUnit, GameTooltip, unit)
    return
  end
  local owner = GameTooltip:GetOwner()
  if owner and owner.ftLootTooltip then
    local onEnter = owner:GetScript("OnEnter")
    if onEnter then onEnter(owner) end
  end
end

ns.On("PLAYER_LOGIN", function()
  if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt, data)
      local ok, err = pcall(OnUnitTooltip, tt, data)
      if not ok and ns.db and ns.db.debug then ns.Print("loot tooltip:", err) end
    end)
  elseif GameTooltip:HasScript("OnTooltipSetUnit") then
    GameTooltip:HookScript("OnTooltipSetUnit", function(tt) pcall(OnUnitTooltip, tt, nil) end)
  end
end)

ns.On("MODIFIER_STATE_CHANGED", function()
  if (ns.db and ns.db.lootKey) == "always" then return end
  RefreshTooltip()
end)

-- Loot window ------------------------------------------------------------------
-- A small window with the whole loot table of one mob: /ft loot, a right click
-- on the target button, or a macro bound to a key.

local win, rows = nil, {}
local ROW_H = 24

local function Row(i)
  local b = rows[i]
  if b then return b end
  b = CreateFrame("Button", nil, win.child)
  b:SetSize(win.child:GetWidth(), ROW_H)
  b:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints()
  b.bg:SetColorTexture(1, 1, 1, i % 2 == 1 and 0.04 or 0)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(20, 20)
  b.icon:SetPoint("LEFT", 4, 0)
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.right = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.right:SetPoint("RIGHT", -6, 0)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  b.text:SetJustifyH("LEFT")
  b.text:SetWordWrap(false)
  b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
  b.text:SetPoint("RIGHT", b.right, "LEFT", -6, 0)
  b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID) then
      GameTooltip:AddLine(self.itemName or "?")
    end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  rows[i] = b
  return b
end

local function BuildWindow()
  win = CreateFrame("Frame", "ForeverTacticsLoot", UIParent, "BasicFrameTemplateWithInset")
  win:SetSize(320, 420)
  win:SetPoint("CENTER", 300, 0)
  win:SetFrameStrata("HIGH")
  win:SetMovable(true)
  win:SetClampedToScreen(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  tinsert(UISpecialFrames, "ForeverTacticsLoot") -- close with Escape
  if type(win.TitleText) ~= "table" then
    win.TitleText = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    win.TitleText:SetPoint("TOP", 0, -5)
  end
  win.sub = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  win.sub:SetPoint("TOPLEFT", 14, -32)
  win.sub:SetPoint("TOPRIGHT", -14, -32)
  win.sub:SetJustifyH("LEFT")
  local scroll = CreateFrame("ScrollFrame", nil, win, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 10, -50)
  scroll:SetPoint("BOTTOMRIGHT", -30, 30)
  win.child = CreateFrame("Frame", nil, scroll)
  win.child:SetSize(280, 10)
  scroll:SetScrollChild(win.child)
  win.scroll = scroll
  win.journal = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
  win.journal:SetSize(110, 22)
  win.journal:SetPoint("BOTTOMRIGHT", -10, 6)
  win.journal:SetText("Journal page")
  win.journal:SetScript("OnClick", function()
    if win.npc and ns.Data.npcs[win.npc] and ns.Journal then ns.Journal.Open({ npc = win.npc }) end
  end)
  win.note = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  win.note:SetPoint("BOTTOMLEFT", 14, 12)
  win.note:SetText("Classic drop rates")
end

function ns.ShowLootWindow(npcID)
  if not win then BuildWindow() end
  win.npc = npcID
  win.TitleText:SetText("Loot: " .. NameOf(npcID))
  local list = ns.LootSorted(npcID) or {}
  win.sub:SetText(#list > 0 and (#list .. " items, sorted by drop chance") or "No loot data for this mob.")
  for i, e in ipairs(list) do
    local b = Row(i)
    b.itemID, b.itemName = e.id, e.name
    b.icon:SetTexture(ns.LootItemIcon(e.id))
    b.text:SetText("|c" .. (QUALITY_HEX[e.quality] or QUALITY_HEX[1]) .. e.name .. "|r")
    b.right:SetText(ns.LootRightText(e))
    b:Show()
  end
  for i = #list + 1, #rows do rows[i]:Hide() end
  win.child:SetHeight(math.max(10, #list * ROW_H))
  win.scroll:SetVerticalScroll(0)
  win.journal:SetShown(ns.Data.npcs[npcID] ~= nil)
  win:Show()
end

-- NPC ID of a unit, or nil when the game hides it.
local function UnitNpcID(unit)
  local exists = UnitExists(unit)
  if IsSecret(exists) or not exists then return nil end
  return ns.NpcIDFromGUID(UnitGUID(unit))
end

-- Mobs whose name contains text, exact matches first. Journal names win
-- over Classic names (some mobs were renamed in Forever).
local function FindByName(text)
  local q = text:lower()
  local exact, partial, seen = {}, {}, {}
  local function test(id, name)
    if seen[id] or not ns.LootFor(id) then return end
    local n = name:lower()
    if n == q then exact[#exact + 1] = id; seen[id] = true
    elseif n:find(q, 1, true) then partial[#partial + 1] = id; seen[id] = true end
  end
  for id, npc in pairs(ns.Data.npcs) do test(id, npc.name) end
  for id, name in pairs(ns.Loot and ns.Loot.names or {}) do
    if not ns.Data.npcs[id] then test(id, name) end
  end
  table.sort(partial, function(a, b) return NameOf(a) < NameOf(b) end)
  return exact, partial
end

ns.Command("loot", "[mob name]  Show the whole loot table of your target, the mob under the mouse, the current boss, or a mob by name.", function(arg)
  if arg and arg ~= "" then
    local exact, partial = FindByName(arg)
    local id = exact[1] or (#partial == 1 and partial[1])
    if id then ns.ShowLootWindow(id); return end
    if #partial == 0 then ns.Print("No mob with loot matches \"" .. arg .. "\".") return end
    ns.Print(#partial .. " mobs match, be more specific:")
    for i = 1, math.min(#partial, 10) do DEFAULT_CHAT_FRAME:AddMessage("  " .. NameOf(partial[i])) end
    if #partial > 10 then DEFAULT_CHAT_FRAME:AddMessage("  ...") end
    return
  end
  local id = UnitNpcID("target") or UnitNpcID("mouseover") or (ns.encounter and ns.encounter.npcID)
  if id then ns.ShowLootWindow(id); return end
  ns.Print("The game hides which mob this is right now (dungeons, combat). Try /ft loot <name>, or open /ft.")
end)
