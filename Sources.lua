-- ForeverTactics: "drops from" in item tooltips.
--
-- Hold the item key (Ctrl by default, set apart from the mob loot key in
-- Options) over any item to see which mobs drop it, how often, where the mob
-- lives and its map coordinates. Built from the same Data/Loot.lua tables,
-- turned around the first time an item tooltip asks. Display only.
local _, ns = ...

local IsSecret = ns.IsSecret
local byItem -- itemID -> { npcID, pct, quest, npcID, pct, quest, ... }

local function Readable(v)
  if IsSecret(v) then return nil end
  return v
end

local function NameOf(npcID)
  local npc = ns.Data.npcs[npcID]
  return (npc and npc.name) or (ns.Loot.names and ns.Loot.names[npcID]) or ("NPC " .. npcID)
end

local function BuildIndex()
  byItem = {}
  for npcID, raw in pairs(ns.Loot.npcs) do
    for sid, pct, q in raw:gmatch("(%d+),([%d%.]+)(q?)") do
      local id = tonumber(sid)
      local t = byItem[id]
      if not t then t = {}; byItem[id] = t end
      t[#t + 1] = npcID
      t[#t + 1] = tonumber(pct)
      t[#t + 1] = q == "q"
    end
  end
end

-- Locations ---------------------------------------------------------------------
-- Spawns ship as server world coordinates. The game converts them to a zone
-- and map coordinates. Which way round the two numbers go is checked once
-- against the player's own position (UNVERIFIED until seen in game).

local swap -- nil = not checked yet, false = (x, y), true = (y, x)

local function Vec(x, y)
  if swap then x, y = y, x end
  return CreateVector2D(x, y)
end

local function Calibrate()
  if swap ~= nil then return end
  if not (UnitPosition and C_Map and C_Map.GetMapPosFromWorldPos and C_Map.GetPlayerMapPosition and CreateVector2D) then return end
  local ok, a, b, _, inst = pcall(UnitPosition, "player")
  if not ok or not Readable(a) or not Readable(b) or not Readable(inst) then return end
  local map = C_Map.GetBestMapForUnit("player")
  local pos = map and C_Map.GetPlayerMapPosition(map, "player")
  if not pos then return end
  local px, py = pos:GetXY()
  for _, s in ipairs({ false, true }) do
    local x, y = a, b
    if s then x, y = b, a end
    local ok2, _, mp = pcall(C_Map.GetMapPosFromWorldPos, inst, CreateVector2D(x, y), map)
    if ok2 and mp then
      local mx, my = mp:GetXY()
      if math.abs(mx - px) < 0.01 and math.abs(my - py) < 0.01 then
        swap = s
        if ns.db then ns.db.mapSwap = s end
        return
      end
    end
  end
end

local placeCache = {}

-- "Duskwood 45.2, 60.1" for a world position, or the dungeon name.
local function WorldPlace(m, x, y)
  if m == 0 or m == 1 then
    if swap == nil and ns.db and ns.db.mapSwap ~= nil then swap = ns.db.mapSwap end
    local ok, uiMap, pos = pcall(C_Map.GetMapPosFromWorldPos, m, Vec(x, y))
    if not (ok and uiMap and pos) then return nil end
    local info = C_Map.GetMapInfoAtPosition and C_Map.GetMapInfoAtPosition(uiMap, pos:GetXY())
    if info and info.mapID and info.mapID ~= uiMap then
      local ok2, uiMap2, pos2 = pcall(C_Map.GetMapPosFromWorldPos, m, Vec(x, y), info.mapID)
      if ok2 and uiMap2 and pos2 then uiMap, pos = uiMap2, pos2 end
    end
    local mi = C_Map.GetMapInfo(uiMap)
    if not (mi and mi.name) then return nil end
    local px, py = pos:GetXY()
    if px >= 0 and px <= 1 and py >= 0 and py <= 1 then
      return string.format("%s %.1f, %.1f", mi.name, px * 100, py * 100)
    end
    return mi.name
  end
  local key = ns.InstanceKeyByID and ns.InstanceKeyByID(m)
  if key then return ns.Data.instances[key].name end
  if GetRealZoneText then
    local ok, name = pcall(GetRealZoneText, m)
    if ok and type(name) == "string" and name ~= "" then return name end
  end
end

-- Where a mob lives, or nil.
local function Place(npcID)
  local hit = placeCache[npcID]
  if hit ~= nil then return hit or nil end
  local raw = ns.Loot.spawns and ns.Loot.spawns[npcID]
  local text
  local npc = ns.Data.npcs[npcID]
  if npc and npc.instance and ns.Data.instances[npc.instance] then
    text = ns.Data.instances[npc.instance].name
  elseif raw then
    local m, x, y = raw:match("^(%-?%d+),(%-?%d+),(%-?%d+)")
    text = WorldPlace(tonumber(m), tonumber(x), tonumber(y))
  end
  placeCache[npcID] = text or false
  return text
end

-- Distance in yards from the player to the mob's typical spawn, or nil.
local function Distance(npcID, px, py, pinst)
  local raw = px and ns.Loot.spawns and ns.Loot.spawns[npcID]
  if not raw then return nil end
  local m, x, y = raw:match("^(%-?%d+),(%-?%d+),(%-?%d+)")
  if tonumber(m) ~= pinst then return nil end
  local dx, dy = tonumber(x) - px, tonumber(y) - py
  return math.sqrt(dx * dx + dy * dy)
end

-- Every other source of an item, by kind letter (see tools/build_loot.py):
-- { n = {{id, pct}, ...}, s = ..., p = ..., f = ..., o = ..., c = ..., q = ..., w = ... }
local otherCache = {}
function ns.ItemOther(itemID)
  local hit = otherCache[itemID]
  if hit ~= nil then return hit or nil end
  local raw = ns.Loot and ns.Loot.other and ns.Loot.other[itemID]
  if not raw then otherCache[itemID] = false return nil end
  local t = {}
  for k, id, c in raw:gmatch("(%a)([%d%-]+),([%d%.]+)") do
    t[k] = t[k] or {}
    t[k][#t[k] + 1] = { id = (k == "w") and id or tonumber(id), pct = tonumber(c) }
  end
  otherCache[itemID] = t
  return t
end

local function PlayerPos()
  local ok, a, b, _, inst = pcall(UnitPosition, "player")
  if ok and Readable(a) and Readable(b) and Readable(inst) then return a, b, inst end
end

-- Sort mob entries ({ npc, pct }) by the Options choice.
local function SortMobs(list)
  local near = ns.db and ns.db.srcSort == "near"
  if near then
    local px, py, pinst = PlayerPos()
    for _, e in ipairs(list) do e.dist = Distance(e.npc, px, py, pinst) end
  end
  table.sort(list, function(a, b)
    if near and (a.dist or b.dist) then
      if not a.dist then return false end
      if not b.dist then return true end
      if a.dist ~= b.dist then return a.dist < b.dist end
    end
    if a.pct ~= b.pct then return a.pct > b.pct end
    return a.npc < b.npc
  end)
  return list
end

-- Mobs that drop an item: the main loot lists plus rarer drops.
function ns.ItemSources(itemID)
  if not ns.Loot then return nil end
  if not byItem then BuildIndex() end
  local list, seen = {}, {}
  local t = byItem[itemID]
  if t then
    for i = 1, #t, 3 do
      list[#list + 1] = { npc = t[i], pct = t[i + 1], quest = t[i + 2] }
      seen[t[i]] = true
    end
  end
  local o = ns.ItemOther(itemID)
  for _, e in ipairs(o and o.n or {}) do
    if not seen[e.id] then list[#list + 1] = { npc = e.id, pct = e.pct } end
  end
  if #list == 0 then return nil end
  return SortMobs(list)
end

-- Vendors selling an item, closest first when we know where the player is.
function ns.ItemVendors(itemID)
  local raw = ns.Loot and ns.Loot.vendors and ns.Loot.vendors[itemID]
  if not raw then return nil end
  local list = {}
  for sid, l in raw:gmatch("(%d+)(l?)") do
    list[#list + 1] = { npc = tonumber(sid), limited = l == "l" }
  end
  local ok, a, b, _, inst = pcall(UnitPosition, "player")
  if ok and Readable(a) and Readable(b) and Readable(inst) then
    for _, e in ipairs(list) do e.dist = Distance(e.npc, a, b, inst) end
  end
  table.sort(list, function(x, y)
    if x.dist or y.dist then
      if not x.dist then return false end
      if not y.dist then return true end
      if x.dist ~= y.dist then return x.dist < y.dist end
    end
    return NameOf(x.npc) < NameOf(y.npc)
  end)
  return list
end

-- "25c" or "25c for 5".
function ns.VendorCost(itemID)
  local raw = ns.Loot and ns.Loot.buy and ns.Loot.buy[itemID]
  if not raw then return nil end
  local p, n = raw:match("^(%d+),?(%d*)")
  local text = ns.ShortMoney(tonumber(p))
  if n ~= "" then text = text .. " |cffaaaaaafor " .. n .. "|r" end
  return text
end

-- Item key -------------------------------------------------------------------------

function ns.SrcKeyDown()
  local k = (ns.db and ns.db.srcKey) or "ctrl"
  if k == "off" then return false end
  if k == "always" then return true end
  if k == "alt" then return IsAltKeyDown() end
  if k == "shift" then return IsShiftKeyDown() end
  return IsControlKeyDown()
end

local function FullDown()
  return ((ns.db and ns.db.srcKey) or "ctrl") ~= "shift" and IsShiftKeyDown()
end

local function AddVendorLines(tt, itemID, max)
  local list = ns.ItemVendors(itemID)
  if not list then return false end
  tt:AddLine(" ")
  local cost = ns.VendorCost(itemID)
  tt:AddLine("|cffffd100Sold by|r  " .. (cost or "") .. "  |cff888888" .. (list[1].dist and "closest first" or "") .. "|r")
  for i = 1, math.min(#list, max) do
    local e = list[i]
    local place = Place(e.npc)
    local right = place and ("|cff9d9d9d" .. place .. (e.dist and string.format("   %d yd", math.floor(e.dist)) or "") .. "|r") or ""
    tt:AddDoubleLine(NameOf(e.npc) .. (e.limited and "  |cffff8040limited stock|r" or ""), right, 1, 1, 1, 1, 1, 1)
  end
  if #list > max then
    local hint = ((ns.db and ns.db.srcKey) == "shift") and "" or ", hold Shift too to see all"
    tt:AddLine(string.format("|cff888888+%d more vendors%s|r", #list - max, hint))
  end
  return true
end

local function More(tt, n, what)
  local hint = ((ns.db and ns.db.srcKey) == "shift") and "" or ", hold Shift too to see all"
  tt:AddLine(string.format("|cff888888+%d more %s%s|r", n, what, hint))
end

local function Header(tt, title, note)
  tt:AddLine(" ")
  tt:AddLine("|cffffd100" .. title .. "|r" .. (note and ("  |cff888888" .. note .. "|r") or ""))
end

local function Grey(text) return "|cff9d9d9d" .. text .. "|r" end

local function MobSection(tt, title, list, max)
  if not list or #list == 0 then return end
  Header(tt, title, (ns.db and ns.db.srcSort == "near") and "closest first" or "chance")
  for i = 1, math.min(#list, max) do
    local e = list[i]
    local npc = ns.Data.npcs[e.npc]
    local name = NameOf(e.npc)
    if npc and npc.kind == "boss" then name = "|cffff8040" .. name .. "|r" end
    local right = e.quest and "|cffffd100quest|r" or ns.LootChanceText(e)
    tt:AddDoubleLine(name, right, 1, 1, 1, 1, 1, 1)
    local place = Place(e.npc)
    if place then
      tt:AddLine("   " .. Grey(place .. (e.dist and string.format("   %d yd", math.floor(e.dist)) or "")))
    end
  end
  if #list > max then More(tt, #list - max, "mobs") end
end

local function AreaName(id)
  local info = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)
  if type(info) == "string" then return info end
  return nil
end

local function FishingSkill(area)
  local base = ns.Loot.fishing and ns.Loot.fishing[area]
  if not base then return nil end
  return string.format("skill %d, no fish get away at %d", math.max(1, base), math.max(1, base + 95))
end

local function ObjectInfo(id)
  local raw = ns.Loot.objects and ns.Loot.objects[id]
  if not raw then return nil end
  local name, spots, count = raw:match("^(.-)|(.-)|(%d+)$")
  local places, seen = {}, {}
  for m, x, y in (spots or ""):gmatch("(%-?%d+),(%-?%d+),(%-?%d+)") do
    local p = WorldPlace(tonumber(m), tonumber(x), tonumber(y))
    local zone = p and p:match("^(.-) %d") or p
    if p and not seen[zone] then seen[zone] = true; places[#places + 1] = p end
  end
  return name, places, tonumber(count)
end

local function ItemName(id)
  local raw = ns.Loot.items[id]
  if raw then return "|c" .. (ns.QUALITY_HEX[tonumber(raw:sub(1, 1))] or "ffffffff") .. raw:sub(2) .. "|r" end
  local get = C_Item and C_Item.GetItemNameByID
  local ok, n = pcall(get or function() end, id)
  if ok and n then return n end
  if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
  return "item " .. id
end

-- Crafting -----------------------------------------------------------------------
-- Recipes and reagents are read live from Naowh's Professions module when it is
-- installed (its data is not ours to copy). Without it there is no craft info.

local craftIndex

local function NaowhCrafting()
  local nf = _G.NaowhForever
  if type(nf) ~= "table" or type(nf.RecipeData) ~= "table" then return nil end
  local p = nf.Professions
  if type(p) ~= "table" or type(p.RecipeReagents) ~= "table" then return nil end
  return nf, p.RecipeReagents
end

function ns.ItemRecipes(itemID)
  local nf, reagents = NaowhCrafting()
  if not nf then return nil end
  if not craftIndex then
    craftIndex = {}
    for _, data in pairs(nf.RecipeData) do
      if type(data) == "table" and type(data.recipes) == "table" then
        for _, r in ipairs(data.recipes) do
          if type(r) == "table" and r.item and r.spell and reagents[r.spell] then
            local t = craftIndex[r.item]
            if not t then t = {}; craftIndex[r.item] = t end
            t[#t + 1] = { recipe = r, prof = data.skillSpell, mats = reagents[r.spell] }
          end
        end
      end
    end
  end
  return craftIndex[itemID]
end

local function SpellName(id)
  if not id then return nil end
  if C_Spell and C_Spell.GetSpellName then
    local ok, n = pcall(C_Spell.GetSpellName, id)
    if ok and n then return n end
  end
  if GetSpellInfo then
    local ok, n = pcall(GetSpellInfo, id)
    if ok and n then return n end
  end
end

local SOURCE_TEXT = { trainer = "a trainer", vendor = "a recipe from a vendor", drop = "a recipe that drops",
  quest = "a quest", teacher = "a teacher" }

-- What one reagent costs to get: the price at a vendor with unlimited stock,
-- or the auction price, whichever is lower. Never the vendor sell price.
local function ReagentPrice(id)
  local buy
  local raw = ns.Loot and ns.Loot.buy and ns.Loot.buy[id]
  -- Only count vendors with unlimited stock: a vendor with 1 or 2 in stock
  -- does not make 30 Dreamfoil cost 4s each.
  local sellers = ns.Loot and ns.Loot.vendors and ns.Loot.vendors[id]
  local unlimited = sellers and (";" .. sellers .. ";"):find(";%d+;") ~= nil
  if raw and unlimited then
    local p, n = raw:match("^(%d+),?(%d*)")
    buy = tonumber(p) / (tonumber(n) or 1)
  end
  local ah, src = ns.ItemPrice(id)
  if src == "vendor" then ah = nil end
  if buy and ah then return math.min(buy, ah) end
  return buy or ah
end

local function AddCraftLines(tt, itemID)
  local list = ns.ItemRecipes(itemID)
  if not list then return false end
  for n = 1, math.min(#list, 2) do
    local c = list[n]
    local r, mats = c.recipe, c.mats
    local prof = SpellName(c.prof) or "Crafted"
    Header(tt, "Crafted with " .. prof, r.skill and ("skill " .. r.skill) or nil)
    local total, priced = 0, true
    for i = 1, #mats, 2 do
      local id, count = mats[i], mats[i + 1] or 1
      local name = ItemName(id)
      local left = "|T" .. ns.LootItemIcon(id) .. ":14:14:0:0:64:64:5:59:5:59|t " .. name .. "  |cffffffffx" .. count .. "|r"
      local price = ReagentPrice(id)
      local right = ""
      if price then
        total = total + price * count
        right = ns.ShortMoney(price * count)
      else
        priced = false
      end
      tt:AddDoubleLine(left, right, 1, 1, 1, 1, 1, 1)
    end
    local made = mats.made and mats.made > 1 and mats.made or 1
    if total > 0 then
      local each = made > 1 and string.format("   |cffaaaaaa(%s each, makes %d)|r", ns.ShortMoney(total / made), made) or ""
      tt:AddDoubleLine("   " .. Grey(priced and "Materials cost" or "Materials cost (some unpriced)"), ns.ShortMoney(total) .. each, 1, 1, 1, 1, 1, 1)
    elseif made > 1 then
      tt:AddLine("   " .. Grey("makes " .. made))
    end
    local src = r.source and SOURCE_TEXT[r.source]
    if src then tt:AddLine("   " .. Grey("Learned from " .. src .. (r.cost and r.source == "trainer" and (" for " .. ns.ShortMoney(r.cost)) or ""))) end
  end
  return true
end

function ns.AddSourceLines(tt, itemID)
  Calibrate()
  local max = FullDown() and 999 or ((ns.db and ns.db.srcCount) or 5)
  local any = AddVendorLines(tt, itemID, max)
  if AddCraftLines(tt, itemID) then any = true end
  local o = ns.ItemOther(itemID) or {}

  if o.q then
    any = true
    Header(tt, "Quest reward")
    for i = 1, math.min(#o.q, max) do
      local raw = ns.Loot.quests[o.q[i].id]
      if raw then
        local level, side, giver, title = raw:match("^(%-?%d+)|(%a*)|(%d+)|(.*)$")
        local sideText = side == "A" and "  |cff4080ffAlliance|r" or side == "H" and "  |cffff4040Horde|r" or ""
        tt:AddDoubleLine(title .. sideText, "level " .. level, 1, 1, 1, 0.7, 0.7, 0.7)
        giver = tonumber(giver)
        local place = giver and Place(giver)
        tt:AddLine("   " .. Grey("from " .. NameOf(giver) .. (place and (", " .. place) or "")))
      end
    end
    if #o.q > max then More(tt, #o.q - max, "quests") end
  end

  local drops = ns.ItemSources(itemID)
  if drops then any = true; MobSection(tt, "Drops from", drops, max) end
  if o.w then
    any = true
    for _, e in ipairs(o.w) do
      Header(tt, "World drop")
      tt:AddDoubleLine("any mob level " .. e.id, ns.LootChanceText(e), 1, 1, 1, 1, 1, 1)
    end
  end
  for _, k in ipairs({ { "s", "Skinned from" }, { "p", "Pickpocketed from" } }) do
    if o[k[1]] then
      any = true
      local list = {}
      for _, e in ipairs(o[k[1]]) do list[#list + 1] = { npc = e.id, pct = e.pct } end
      MobSection(tt, k[2], SortMobs(list), max)
    end
  end

  if o.f then
    any = true
    Header(tt, "Fishing", "chance per catch")
    -- One line per zone, with the smaller fishing spots inside it below.
    local zones, list = {}, {}
    for _, e in ipairs(o.f) do
      local zoneID = (ns.Loot.zoneOf and ns.Loot.zoneOf[e.id]) or e.id
      local zname = AreaName(zoneID)
      if zname then
        local z = zones[zname]
        if not z then
          z = { name = zname, pct = e.pct, skill = FishingSkill(e.id), subs = {}, seen = {} }
          zones[zname] = z
          list[#list + 1] = z
        end
        z.pct = math.max(z.pct, e.pct)
        if zoneID ~= e.id then
          local sub = AreaName(e.id)
          if sub and not z.seen[sub] then z.seen[sub] = true; z.subs[#z.subs + 1] = sub end
        elseif FishingSkill(e.id) then
          z.skill = FishingSkill(e.id)
        end
      end
    end
    table.sort(list, function(a, b)
      if a.pct ~= b.pct then return a.pct > b.pct end
      return a.name < b.name
    end)
    for i = 1, math.min(#list, max) do
      local z = list[i]
      tt:AddDoubleLine(z.name, ns.LootChanceText(z), 1, 1, 1, 1, 1, 1)
      if z.skill then tt:AddLine("   " .. Grey(z.skill)) end
      if #z.subs > 0 then
        local subs = table.concat(z.subs, ", ", 1, math.min(#z.subs, 5))
        if #z.subs > 5 then subs = subs .. string.format(" and %d more", #z.subs - 5) end
        tt:AddLine("   " .. Grey("at " .. subs), 1, 1, 1, true)
      end
    end
    if #list > max then More(tt, #list - max, "places") end
  end

  if o.o then
    any = true
    Header(tt, "Found in", "nodes, pools and chests")
    -- Objects with the same name (three kinds of Copper Vein) are merged.
    local groups, order = {}, {}
    for _, e in ipairs(o.o) do
      local name, places, count = ObjectInfo(e.id)
      if name then
        local g = groups[name]
        if not g then
          g = { name = name, pct = e.pct, places = {}, seen = {}, count = 0 }
          groups[name] = g
          order[#order + 1] = g
        end
        g.pct = math.max(g.pct, e.pct)
        g.count = g.count + (count or 0)
        for _, p in ipairs(places) do
          local zone = p:match("^(.-) %d") or p
          if not g.seen[zone] then g.seen[zone] = true; g.places[#g.places + 1] = p end
        end
      end
    end
    for i = 1, math.min(#order, max) do
      local g = order[i]
      tt:AddDoubleLine(g.name, ns.LootChanceText(g), 1, 1, 1, 1, 1, 1)
      if #g.places > 0 then
        local where = table.concat(g.places, ", ", 1, math.min(#g.places, 4))
        if g.count > 1 then where = where .. string.format("  (%d spots)", g.count) end
        tt:AddLine("   " .. Grey(where), 1, 1, 1, true)
      end
    end
    if #order > max then More(tt, #order - max, "places") end
  end

  if o.c then
    any = true
    Header(tt, "Inside")
    for i = 1, math.min(#o.c, max) do
      tt:AddDoubleLine(ItemName(o.c[i].id), ns.LootChanceText(o.c[i]), 1, 1, 1, 1, 1, 1)
    end
    if #o.c > max then More(tt, #o.c - max, "containers") end
  end
  return any
end

local function OnItemTooltip(tt, data)
  if (tt ~= GameTooltip and tt ~= ItemRefTooltip) or not ns.SrcKeyDown() then return end
  local id = data and data.id
  if type(id) ~= "number" or IsSecret(id) then return end
  local key = "i" .. id .. (FullDown() and "f" or "")
  ns.CachedLines(tt, key, function(rec) ns.AddSourceLines(rec, id) end)
end

ns.On("PLAYER_LOGIN", function()
  if ns.db and ns.db.mapSwap ~= nil then swap = ns.db.mapSwap end
  if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
      local ok, err = pcall(OnItemTooltip, tt, data)
      if not ok and ns.db and ns.db.debug then ns.Print("item tooltip:", err) end
    end)
  end
end)

-- Pressing the key while an item tooltip is up redraws it.
ns.On("MODIFIER_STATE_CHANGED", function()
  if (ns.db and ns.db.srcKey) == "always" then return end
  for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
    if tt and tt:IsShown() and tt.GetPrimaryTooltipData and tt.RefreshData then
      local ok, d = pcall(tt.GetPrimaryTooltipData, tt)
      if ok and d and Enum and Enum.TooltipDataType and d.type == Enum.TooltipDataType.Item then
        pcall(tt.RefreshData, tt)
      end
    end
  end
end)

-- Re-check the map orientation on each login, in case the first check missed.
ns.On("PLAYER_ENTERING_WORLD", function()
  if ns.db and ns.db.mapSwap == nil then swap = nil; Calibrate(); wipe(placeCache) end
end)
