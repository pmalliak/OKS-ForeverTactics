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

-- "Duskwood 45.2, 60.1" or "The Deadmines", or nil.
local function Place(npcID)
  local hit = placeCache[npcID]
  if hit ~= nil then return hit or nil end
  local raw = ns.Loot.spawns and ns.Loot.spawns[npcID]
  if not raw then placeCache[npcID] = false return nil end
  local m, x, y = raw:match("^(%-?%d+),(%-?%d+),(%-?%d+)")
  m, x, y = tonumber(m), tonumber(x), tonumber(y)
  local text
  local npc = ns.Data.npcs[npcID]
  if npc and npc.instance and ns.Data.instances[npc.instance] then
    text = ns.Data.instances[npc.instance].name
  elseif m == 0 or m == 1 then
    if swap == nil and ns.db and ns.db.mapSwap ~= nil then swap = ns.db.mapSwap end
    local ok, uiMap, pos = pcall(C_Map.GetMapPosFromWorldPos, m, Vec(x, y))
    if ok and uiMap and pos then
      local info = C_Map.GetMapInfoAtPosition and C_Map.GetMapInfoAtPosition(uiMap, pos:GetXY())
      if info and info.mapID and info.mapID ~= uiMap then
        local ok2, uiMap2, pos2 = pcall(C_Map.GetMapPosFromWorldPos, m, Vec(x, y), info.mapID)
        if ok2 and uiMap2 and pos2 then uiMap, pos = uiMap2, pos2 end
      end
      local mi = C_Map.GetMapInfo(uiMap)
      local px, py = pos:GetXY()
      if mi and mi.name and px >= 0 and px <= 1 and py >= 0 and py <= 1 then
        text = string.format("%s %.1f, %.1f", mi.name, px * 100, py * 100)
      elseif mi and mi.name then
        text = mi.name
      end
    end
  else
    local key = ns.InstanceKeyByID and ns.InstanceKeyByID(m)
    if key then
      text = ns.Data.instances[key].name
    elseif GetRealZoneText then
      local ok, name = pcall(GetRealZoneText, m)
      if ok and type(name) == "string" and name ~= "" then text = name end
    end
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

-- Sources of an item in the order picked in Options.
function ns.ItemSources(itemID)
  if not ns.Loot then return nil end
  if not byItem then BuildIndex() end
  local t = byItem[itemID]
  if not t then return nil end
  local list = {}
  for i = 1, #t, 3 do
    list[#list + 1] = { npc = t[i], pct = t[i + 1], quest = t[i + 2] }
  end
  local near = ns.db and ns.db.srcSort == "near"
  local px, py, pinst
  if near then
    local ok, a, b, _, inst = pcall(UnitPosition, "player")
    if ok and Readable(a) and Readable(b) and Readable(inst) then px, py, pinst = a, b, inst end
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

function ns.AddSourceLines(tt, itemID)
  Calibrate()
  local max = FullDown() and 999 or ((ns.db and ns.db.srcCount) or 5)
  local sold = AddVendorLines(tt, itemID, max)
  local list = ns.ItemSources(itemID)
  if not list then return sold end
  tt:AddLine(" ")
  local sorted = (ns.db and ns.db.srcSort == "near") and "closest first" or "drop chance"
  tt:AddLine("|cffffd100Drops from|r  |cff888888" .. sorted .. "|r")
  for i = 1, math.min(#list, max) do
    local e = list[i]
    local npc = ns.Data.npcs[e.npc]
    local name = NameOf(e.npc)
    if npc and npc.kind == "boss" then name = "|cffff8040" .. name .. "|r" end
    local right = e.quest and "|cffffd100quest|r" or ns.LootChanceText(e)
    tt:AddDoubleLine(name, right, 1, 1, 1, 1, 1, 1)
    local place = Place(e.npc)
    if place then
      local extra = e.dist and string.format("   %d yd", math.floor(e.dist)) or ""
      tt:AddLine("   |cff9d9d9d" .. place .. extra .. "|r")
    end
  end
  if #list > max then
    local hint = ((ns.db and ns.db.srcKey) == "shift") and "" or ", hold Shift too to see all"
    tt:AddLine(string.format("|cff888888+%d more mobs%s|r", #list - max, hint))
  end
  return true
end

local function OnItemTooltip(tt, data)
  if (tt ~= GameTooltip and tt ~= ItemRefTooltip) or not ns.SrcKeyDown() then return end
  local id = data and data.id
  if type(id) ~= "number" or IsSecret(id) then return end
  ns.AddSourceLines(tt, id)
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
