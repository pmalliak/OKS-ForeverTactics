-- ForeverTactics: raid tactics you can post to chat.
-- Short, chat-length lines per raid boss (Data/Raids.lua, built from
-- data-src/raids.json). The Raids tab of the journal shows them with buttons
-- that post them to raid chat, or the first line as a raid warning.
-- Posting only ever happens on a click or a slash command typed by the
-- player. Nothing here reacts to combat.
local _, ns = ...

local R = {}
ns.RaidTactics = R

local LIST_W = 250
local ROW_H = 22
local SEND_GAP = 0.35 -- seconds between lines, to stay clear of chat throttling

local page, listChild, rows, detail, titleFS, subFS, lineFrames, emptyFS
local selected -- boss table

-- Lookup ---------------------------------------------------------------------

local function AllBosses()
  local out = {}
  for _, raid in ipairs(ns.Raids or {}) do
    for _, boss in ipairs(raid.bosses) do
      boss.raid = raid
      out[#out + 1] = boss
    end
  end
  return out
end

local function Norm(s)
  return (s or ""):lower():gsub("[^%w]", "")
end

-- Find a boss by key, name or part of a name.
function R.Find(text)
  local q = Norm(text)
  if q == "" then return nil end
  local bosses = AllBosses()
  for _, b in ipairs(bosses) do
    if Norm(b.key) == q or Norm(b.name) == q then return b end
    for _, m in ipairs(b.match or {}) do
      if Norm(m) == q then return b end
    end
  end
  for _, b in ipairs(bosses) do
    if Norm(b.name):find(q, 1, true) then return b end
    for _, m in ipairs(b.match or {}) do
      if Norm(m):find(q, 1, true) then return b end
    end
  end
end

-- The boss of the current encounter, if its name is readable and known.
local function EncounterBoss()
  local enc = ns.encounter
  if enc and enc.name and not ns.IsSecret(enc.name) then
    return R.Find(enc.name)
  end
end

-- Sending --------------------------------------------------------------------

local function Send(text, channel)
  if C_ChatInfo and C_ChatInfo.SendChatMessage then
    C_ChatInfo.SendChatMessage(text, channel)
  else
    SendChatMessage(text, channel)
  end
end

local function IsLeadOrAssist()
  return UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
end

-- The group channel to use, or nil when not in a group.
local function GroupChannel()
  local home = LE_PARTY_CATEGORY_HOME
  if IsInRaid(home) then return "RAID" end
  if IsInRaid() then return "INSTANCE_CHAT" end
  if IsInGroup(home) then return "PARTY" end
  if IsInGroup() then return "INSTANCE_CHAT" end
  return nil
end

local function Locked()
  if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
    local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
    if ok and locked == true then return true end
  end
  return false
end

-- Post lines of a boss. mode: "raid" (all lines to group chat), "rw" (first
-- line as raid warning, the rest to group chat), or a line index (one line).
function R.Post(boss, mode)
  if not boss then
    ns.Print("Pick a boss first: /ft post <boss name>")
    return
  end
  local lines = boss.lines
  if type(mode) == "number" then lines = { boss.lines[mode] } end
  local channel = GroupChannel()
  if not channel then
    ns.Print("You are not in a group. Preview of " .. boss.name .. ":")
    for _, l in ipairs(lines) do DEFAULT_CHAT_FRAME:AddMessage("  " .. l) end
    return
  end
  if Locked() then
    ns.Print("The game blocks addon chat right now (boss fight or lockdown). Post before the pull.")
    return
  end
  local first = channel
  if mode == "rw" then
    if channel == "RAID" and IsLeadOrAssist() then
      first = "RAID_WARNING"
    elseif channel == "RAID" then
      ns.Print("Raid warning needs lead or assist. Posting to raid chat instead.")
    end
  end
  for i, l in ipairs(lines) do
    local ch = (i == 1) and first or channel
    if i == 1 then
      Send(l, ch)
    else
      C_Timer.After((i - 1) * SEND_GAP, function() Send(l, ch) end)
    end
  end
end

-- Raids tab ------------------------------------------------------------------

local function Text(parent, font, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

local function Button(parent, label, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 22)
  b:SetText(label)
  b:SetScript("OnClick", onClick)
  return b
end

local function Tip(owner, title, body)
  owner:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(title)
    if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  owner:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function GetRow(i)
  local row = rows[i]
  if row then return row end
  row = CreateFrame("Button", nil, listChild)
  row:SetSize(LIST_W, ROW_H)
  row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
  row.bg = row:CreateTexture(nil, "BACKGROUND")
  row.bg:SetAllPoints()
  row.hl = row:CreateTexture(nil, "HIGHLIGHT")
  row.hl:SetAllPoints()
  row.hl:SetColorTexture(1, 1, 1, 0.08)
  row.text = Text(row, "GameFontHighlight")
  row.text:SetPoint("LEFT", 8, 0)
  row.text:SetPoint("RIGHT", -6, 0)
  row.text:SetWordWrap(false)
  rows[i] = row
  return row
end

local RenderDetail

local function RenderList()
  local n = 0
  for _, raid in ipairs(ns.Raids or {}) do
    n = n + 1
    local h = GetRow(n)
    h:Show()
    h.boss = nil
    h:SetScript("OnClick", nil)
    h.bg:SetColorTexture(0.25, 0.18, 0.02, 0.6)
    h.text:SetFontObject("GameFontNormal")
    h.text:SetText(raid.name .. "  |cff9d9d9d(" .. raid.size .. ")|r")
    for _, boss in ipairs(raid.bosses) do
      n = n + 1
      local row = GetRow(n)
      row:Show()
      row.boss = boss
      boss.raid = raid
      local sel = (boss == selected)
      if sel then
        row.bg:SetColorTexture(0.2, 0.4, 0.8, 0.45)
      elseif n % 2 == 0 then
        row.bg:SetColorTexture(1, 1, 1, 0.04)
      else
        row.bg:SetColorTexture(0, 0, 0, 0)
      end
      row.text:SetFontObject(sel and "GameFontHighlight" or "GameFontHighlight")
      row.text:SetText("    " .. boss.name)
      row:SetScript("OnClick", function()
        selected = boss
        RenderList()
        RenderDetail()
      end)
    end
  end
  for i = n + 1, #rows do rows[i]:Hide() end
  listChild:SetHeight(math.max(1, n * ROW_H))
end

local function GetLineFrame(i)
  local f = lineFrames[i]
  if f then return f end
  f = CreateFrame("Frame", nil, detail)
  f.bg = f:CreateTexture(nil, "BACKGROUND")
  f.bg:SetAllPoints()
  f.text = Text(f, "GameFontHighlight")
  f.text:SetPoint("TOPLEFT", 8, -6)
  f.text:SetPoint("TOPRIGHT", -78, -6)
  f.text:SetSpacing(2)
  f.post = Button(f, "Post", 64, function()
    if selected then R.Post(selected, i) end
  end)
  f.post:SetPoint("TOPRIGHT", -6, -4)
  Tip(f.post, "Post this line", "Sends only this line to raid chat (party chat in a party).")
  lineFrames[i] = f
  return f
end

RenderDetail = function()
  if not page then return end
  local boss = selected
  if not boss then
    titleFS:SetText("Raid tactics")
    subFS:SetText("Pick a boss on the left.")
    for _, f in ipairs(lineFrames) do f:Hide() end
    emptyFS:Show()
    page.postAll:Disable()
    page.postRW:Disable()
    return
  end
  emptyFS:Hide()
  page.postAll:Enable()
  page.postRW:Enable()
  titleFS:SetText(boss.name)
  subFS:SetText(boss.raid.name .. " (" .. boss.raid.size .. " players)  ·  " .. #boss.lines .. " lines")
  local y = 0
  local width = detail:GetWidth()
  for i, l in ipairs(boss.lines) do
    local f = GetLineFrame(i)
    f:Show()
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", 0, -y)
    f:SetWidth(width)
    f.text:SetWidth(width - 86)
    f.text:SetText(l)
    local h = math.max(30, f.text:GetStringHeight() + 14)
    f:SetHeight(h)
    f.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0.08)
    y = y + h + 4
  end
  for i = #boss.lines + 1, #lineFrames do lineFrames[i]:Hide() end
end

-- Build the tab page inside the journal window.
function R.BuildPage(parent)
  page = CreateFrame("Frame", nil, parent)
  page:SetAllPoints()
  page:Hide()
  rows, lineFrames = {}, {}

  local listBg = page:CreateTexture(nil, "BACKGROUND")
  listBg:SetColorTexture(0, 0, 0, 0.25)
  listBg:SetPoint("TOPLEFT", 12, -32)
  listBg:SetPoint("BOTTOMLEFT", 12, 10)
  listBg:SetWidth(LIST_W + 26)

  local listScroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
  listScroll:SetPoint("TOPLEFT", 14, -34)
  listScroll:SetPoint("BOTTOMLEFT", 14, 12)
  listScroll:SetWidth(LIST_W)
  listChild = CreateFrame("Frame", nil, listScroll)
  listChild:SetSize(LIST_W, 1)
  listScroll:SetScrollChild(listChild)

  local left = 12 + LIST_W + 26 + 14
  titleFS = Text(page, "GameFontNormalHuge")
  titleFS:SetPoint("TOPLEFT", left, -36)
  subFS = Text(page, "GameFontHighlight")
  subFS:SetPoint("TOPLEFT", titleFS, "BOTTOMLEFT", 0, -6)

  page.postAll = Button(page, "Post to raid", 120, function() R.Post(selected, "raid") end)
  page.postAll:SetPoint("TOPRIGHT", -18, -36)
  Tip(page.postAll, "Post to raid", "Sends every line to raid chat (party chat in a party). Not in a group: shows a preview in your chat window.")
  page.postRW = Button(page, "Raid warning", 120, function() R.Post(selected, "rw") end)
  page.postRW:SetPoint("RIGHT", page.postAll, "LEFT", -6, 0)
  Tip(page.postRW, "Raid warning", "First line as a raid warning (needs lead or assist), the rest to raid chat.")

  local hint = Text(page, "GameFontDisableSmall", "RIGHT")
  hint:SetPoint("TOPRIGHT", page.postAll, "BOTTOMRIGHT", 0, -8)
  hint:SetText("Macro: /ft post <boss>   or   /ft post <boss> rw")

  local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", left, -100)
  scroll:SetPoint("BOTTOMRIGHT", -34, 12)
  detail = CreateFrame("Frame", nil, scroll)
  detail:SetSize(parent:GetWidth() - left - 48, 1)
  detail:SetHeight(600)
  scroll:SetScrollChild(detail)

  emptyFS = Text(detail, "GameFontHighlight")
  emptyFS:SetPoint("TOPLEFT", 4, -4)
  emptyFS:SetWidth(detail:GetWidth() - 8)
  emptyFS:SetText("Short tactics for the WoW Forever raids, written to be pasted in raid chat before the pull. "
    .. "Each line fits one chat message. Based on the first kills (December 2026); fights may change with tuning.")

  page:SetScript("OnShow", function()
    selected = EncounterBoss() or selected
    RenderList()
    RenderDetail()
  end)
  return page
end

function R.Select(boss)
  selected = boss
  if page and page:IsShown() then
    RenderList()
    RenderDetail()
  end
end

ns.Command("raid", "Open the raid tactics tab. /ft raid <boss> opens that boss.", function(rest)
  local boss = R.Find(rest)
  if boss then selected = boss end
  if ns.Journal and ns.Journal.ShowRaids then ns.Journal.ShowRaids() end
end)

ns.Command("post", "Post raid tactics: /ft post <boss> to raid chat, add 'rw' for a raid warning first line.", function(rest)
  rest = strtrim(rest or "")
  local mode = "raid"
  local name = rest
  local stripped = rest:match("^(.-)%s+[rR][wW]$")
  if stripped then
    mode, name = "rw", stripped
  elseif rest:lower() == "rw" then
    mode, name = "rw", ""
  end
  local boss
  if name ~= "" then
    boss = R.Find(name)
    if not boss then
      ns.Print("No raid boss matches '" .. name .. "'. Type /ft raid to see the list.")
      return
    end
  else
    boss = EncounterBoss() or selected
  end
  R.Post(boss, mode)
end)
