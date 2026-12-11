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
local infoTexts -- font strings for the health, abilities and bring section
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

-- Edited lines ---------------------------------------------------------------
-- Players can change, add and remove lines. Edits are saved per boss in
-- ForeverTacticsDB.raidLines[bossKey]; a boss without edits uses the
-- built-in lines.

local function Store()
  if not ns.db then return nil end
  ns.db.raidLines = ns.db.raidLines or {}
  return ns.db.raidLines
end

function R.Lines(boss)
  local st = Store()
  return (st and st[boss.key]) or boss.lines
end

function R.IsEdited(boss)
  local st = Store()
  return st and st[boss.key] ~= nil
end

-- Copy of the current lines, to change and save back.
local function EditableLines(boss)
  local out = {}
  for i, l in ipairs(R.Lines(boss)) do out[i] = l end
  return out
end

local function SaveLines(boss, lines)
  local st = Store()
  if st then st[boss.key] = lines end
end

-- Chat text cannot hold "|" (escape code) or line breaks.
local function Clean(text)
  text = (text or ""):gsub("[\r\n]+", " "):gsub("|", "/")
  text = strtrim(text)
  if #text > 255 then text = text:sub(1, 255) end
  return text
end

function R.ResetBoss(boss)
  local st = Store()
  if st then st[boss.key] = nil end
end

function R.ResetAll()
  if ns.db then ns.db.raidLines = {} end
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
  local lines = R.Lines(boss)
  if type(mode) == "number" then lines = { lines[mode] } end
  if #lines == 0 or not lines[1] then
    ns.Print(boss.name .. " has no lines. Add one in /ft raid or reset the boss.")
    return
  end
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

-- Line editor: one box, Enter or Save keeps the text, Escape cancels.
local editor
local function OpenEditor(boss, index)
  if not editor then
    editor = CreateFrame("Frame", "ForeverTacticsRaidEditor", UIParent, "BasicFrameTemplateWithInset")
    editor:SetSize(560, 190)
    editor:SetPoint("CENTER", 0, 120)
    editor:SetFrameStrata("DIALOG")
    editor:SetToplevel(true)
    editor:EnableMouse(true)
    editor:SetMovable(true)
    editor:RegisterForDrag("LeftButton")
    editor:SetScript("OnDragStart", editor.StartMoving)
    editor:SetScript("OnDragStop", editor.StopMovingOrSizing)
    tinsert(UISpecialFrames, "ForeverTacticsRaidEditor")
    if type(editor.TitleText) ~= "table" then
      editor.TitleText = Text(editor, "GameFontNormal", "CENTER")
      editor.TitleText:SetPoint("TOP", 0, -5)
    end
    local bg = editor:CreateTexture(nil, "BACKGROUND")
    bg:SetColorTexture(0, 0, 0, 0.5)
    bg:SetPoint("TOPLEFT", 16, -34)
    bg:SetPoint("BOTTOMRIGHT", -16, 44)
    local box = CreateFrame("EditBox", nil, editor)
    box:SetMultiLine(true)
    box:SetAutoFocus(true)
    box:SetFontObject("ChatFontNormal")
    box:SetMaxLetters(255)
    box:SetPoint("TOPLEFT", 22, -40)
    box:SetPoint("BOTTOMRIGHT", -22, 50)
    box:SetTextInsets(2, 2, 2, 2)
    editor.box = box
    editor.count = Text(editor, "GameFontDisableSmall")
    editor.count:SetPoint("BOTTOMLEFT", 20, 18)
    box:SetScript("OnTextChanged", function(self)
      editor.count:SetText(#(self:GetText() or "") .. " / 255 characters (one chat message)")
    end)
    local function Save()
      local text = Clean(box:GetText())
      local b, i = editor.boss, editor.index
      local lines = EditableLines(b)
      if text == "" then
        if i <= #lines then table.remove(lines, i) end
      else
        lines[i] = text
      end
      SaveLines(b, lines)
      editor:Hide()
      R.Select(b)
    end
    box:SetScript("OnEnterPressed", Save)
    box:SetScript("OnEscapePressed", function() editor:Hide() end)
    local save = Button(editor, "Save", 90, Save)
    save:SetPoint("BOTTOMRIGHT", -112, 14)
    local cancel = Button(editor, "Cancel", 90, function() editor:Hide() end)
    cancel:SetPoint("LEFT", save, "RIGHT", 6, 0)
  end
  editor.boss, editor.index = boss, index
  local lines = R.Lines(boss)
  editor.TitleText:SetText(boss.name .. ": " .. (lines[index] and ("edit line " .. index) or "new line"))
  editor.box:SetText(lines[index] or "")
  editor:Show()
  editor.box:SetFocus()
  editor.box:HighlightText()
end

local function MoveLine(boss, i, dir)
  local lines = EditableLines(boss)
  local j = i + dir
  if j < 1 or j > #lines then return end
  lines[i], lines[j] = lines[j], lines[i]
  SaveLines(boss, lines)
  R.Select(boss)
end

local function DeleteLine(boss, i)
  local lines = EditableLines(boss)
  table.remove(lines, i)
  SaveLines(boss, lines)
  R.Select(boss)
end

StaticPopupDialogs["FOREVERTACTICS_RESET_ALL_RAID"] = {
  text = "Reset the tactics lines of ALL raid bosses to the built-in ones? Your edits will be lost.",
  button1 = YES or "Yes",
  button2 = NO or "No",
  OnAccept = function() R.ResetAll(); R.Select(selected) end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
}

local function SmallButton(parent, label, width, tip, onClick)
  local b = Button(parent, label, width, onClick)
  b:SetHeight(20)
  if tip then Tip(b, tip) end
  return b
end

local function GetLineFrame(i)
  local f = lineFrames[i]
  if f then return f end
  f = CreateFrame("Frame", nil, detail)
  f.bg = f:CreateTexture(nil, "BACKGROUND")
  f.bg:SetAllPoints()
  f.text = Text(f, "GameFontHighlight")
  f.text:SetPoint("TOPLEFT", 8, -6)
  f.text:SetSpacing(2)
  f.post = SmallButton(f, "Post", 50, "Post only this line to raid chat", function()
    if selected then R.Post(selected, i) end
  end)
  f.post:SetPoint("TOPRIGHT", -6, -4)
  f.edit = SmallButton(f, "Edit", 46, "Change this line", function()
    if selected then OpenEditor(selected, i) end
  end)
  f.edit:SetPoint("RIGHT", f.post, "LEFT", -2, 0)
  f.del = SmallButton(f, "X", 26, "Remove this line", function()
    if selected then DeleteLine(selected, i) end
  end)
  f.del:SetPoint("TOPRIGHT", f.post, "BOTTOMRIGHT", 0, -2)
  f.down = SmallButton(f, "v", 24, "Move down", function()
    if selected then MoveLine(selected, i, 1) end
  end)
  f.down:SetPoint("RIGHT", f.del, "LEFT", -2, 0)
  f.up = SmallButton(f, "^", 24, "Move up", function()
    if selected then MoveLine(selected, i, -1) end
  end)
  f.up:SetPoint("RIGHT", f.down, "LEFT", -2, 0)
  lineFrames[i] = f
  return f
end

-- Boss info: health, abilities, what to bring (Data/Raids.lua boss.info) ----

local TAG_COLOR = { tank = "|cff6fa8ff", healer = "|cff5fd35f", dps = "|cffff6060", all = "|cffd0d0d0" }
local TAG_LABEL = { tank = "Tank", healer = "Healer", dps = "DPS", all = "Everyone" }

local function InfoText(i)
  local fs = infoTexts[i]
  if not fs then
    fs = Text(detail, "GameFontHighlight")
    fs:SetSpacing(2)
    fs:SetWordWrap(true)
    fs.bg = detail:CreateTexture(nil, "BACKGROUND")
    infoTexts[i] = fs
  end
  return fs
end

local function Tags(tags)
  local out = {}
  for _, t in ipairs(tags or {}) do
    out[#out + 1] = (TAG_COLOR[t] or "|cffd0d0d0") .. (TAG_LABEL[t] or t) .. "|r"
  end
  return table.concat(out, " ")
end

-- Builds the list of { text, font, stripe } blocks for one boss.
function R.InfoBlocks(boss)
  local info = boss and boss.info
  if not info then return {} end
  local b = {}
  b[#b + 1] = { text = "The fight", font = "GameFontNormalLarge", gap = 14 }
  local head = "|cffffd100Health:|r " .. (info.health or "not known yet")
  if info.type then head = head .. "     |cffffd100Type:|r " .. info.type end
  b[#b + 1] = { text = head }
  if info.unkilled then
    b[#b + 1] = { text = "|cffff8040Not killed yet. Abilities come from the game files only; damage values and timers are not known.|r" }
  end
  if info.summary then b[#b + 1] = { text = info.summary } end
  if info.abilities and #info.abilities > 0 then
    b[#b + 1] = { text = "Abilities", font = "GameFontNormalLarge", gap = 14 }
    for i, a in ipairs(info.abilities) do
      local title = "|cffffd100" .. a.n .. "|r   " .. Tags(a.tags)
      if a.u then title = title .. "   |cffff8040(unconfirmed)|r" end
      b[#b + 1] = { text = title .. "\n" .. a.t, stripe = (i % 2 == 1) and 0.08 or 0.04 }
    end
  end
  if info.bring then
    b[#b + 1] = { text = "Bring", font = "GameFontNormalLarge", gap = 14 }
    b[#b + 1] = { text = info.bring }
  end
  b[#b + 1] = { text = "|cff9d9d9dSources: first-kill logs and the 1.60.1 game files (Umbral Market WoW Forever boss guides), checked 11 December 2026. Fights may change with hotfixes.|r", font = "GameFontHighlightSmall", gap = 10 }
  return b
end

local function RenderInfo(boss, y, width)
  local blocks = R.InfoBlocks(boss)
  for i, blk in ipairs(blocks) do
    local fs = InfoText(i)
    y = y + (blk.gap or 4)
    fs:SetFontObject(blk.font or "GameFontHighlight")
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", 8, -y - (blk.stripe and 5 or 0))
    fs:SetWidth(width - 16)
    fs:SetText(blk.text)
    fs:Show()
    local h = fs:GetStringHeight()
    if blk.stripe then
      h = h + 10
      fs.bg:ClearAllPoints()
      fs.bg:SetPoint("TOPLEFT", detail, "TOPLEFT", 0, -y)
      fs.bg:SetSize(width, h)
      fs.bg:SetColorTexture(1, 1, 1, blk.stripe)
      fs.bg:Show()
    else
      fs.bg:Hide()
    end
    y = y + h
  end
  for i = #blocks + 1, #infoTexts do
    infoTexts[i]:Hide()
    infoTexts[i].bg:Hide()
  end
  return y
end

local function SetButtons(on)
  for _, b in ipairs({ page.postAll, page.postRW, page.addLine, page.resetBoss }) do
    if on then b:Enable() else b:Disable() end
  end
end

RenderDetail = function()
  if not page then return end
  local boss = selected
  if not boss then
    titleFS:SetText("Raid tactics")
    subFS:SetText("Pick a boss on the left.")
    for _, f in ipairs(lineFrames) do f:Hide() end
    RenderInfo(nil, 0, detail:GetWidth())
    emptyFS:Show()
    SetButtons(false)
    return
  end
  emptyFS:Hide()
  SetButtons(true)
  local lines = R.Lines(boss)
  titleFS:SetText(boss.name)
  local hp = boss.info and boss.info.health
  if hp and not hp:match("^about [%d,]+$") then hp = nil end
  subFS:SetText(boss.raid.name .. " (" .. boss.raid.size .. " players)"
    .. (hp and ("  ·  " .. hp .. " health") or "") .. "  ·  " .. #lines .. " chat lines"
    .. (R.IsEdited(boss) and "  ·  |cffffd100edited|r" or ""))
  if R.IsEdited(boss) then page.resetBoss:Enable() else page.resetBoss:Disable() end
  local y = 0
  local width = detail:GetWidth()
  for i, l in ipairs(lines) do
    local f = GetLineFrame(i)
    f:Show()
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", 0, -y)
    f:SetWidth(width)
    f.text:SetWidth(width - 120)
    f.text:SetText(l)
    local h = math.max(52, f.text:GetStringHeight() + 14)
    f:SetHeight(h)
    f.bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0.08)
    if i == 1 then f.up:Disable() else f.up:Enable() end
    if i == #lines then f.down:Disable() else f.down:Enable() end
    y = y + h + 4
  end
  for i = #lines + 1, #lineFrames do lineFrames[i]:Hide() end
  y = RenderInfo(boss, y, width)
  detail:SetHeight(math.max(1, y + 12))
end

-- Build the tab page inside the journal window.
function R.BuildPage(parent)
  page = CreateFrame("Frame", nil, parent)
  page:SetAllPoints()
  page:Hide()
  rows, lineFrames, infoTexts = {}, {}, {}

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

  page.addLine = Button(page, "Add line", 90, function()
    if selected then OpenEditor(selected, #R.Lines(selected) + 1) end
  end)
  page.addLine:SetPoint("TOPRIGHT", page.postAll, "BOTTOMRIGHT", 0, -6)
  Tip(page.addLine, "Add line", "Write a new line for this boss. Your edits are saved for all your characters.")
  page.resetBoss = Button(page, "Reset boss", 90, function()
    if selected then R.ResetBoss(selected); R.Select(selected) end
  end)
  page.resetBoss:SetPoint("RIGHT", page.addLine, "LEFT", -6, 0)
  Tip(page.resetBoss, "Reset boss", "Go back to the built-in lines for this boss.")
  local resetAll = Button(page, "Reset all", 90, function() StaticPopup_Show("FOREVERTACTICS_RESET_ALL_RAID") end)
  resetAll:SetPoint("RIGHT", page.resetBoss, "LEFT", -6, 0)
  Tip(resetAll, "Reset all", "Go back to the built-in lines for every raid boss.")

  local hint = Text(page, "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", subFS, "BOTTOMLEFT", 0, -6)
  hint:SetText("Macro: /ft post <boss>  or  /ft post <boss> rw")

  local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", left, -112)
  scroll:SetPoint("BOTTOMRIGHT", -34, 12)
  detail = CreateFrame("Frame", nil, scroll)
  detail:SetSize(parent:GetWidth() - left - 48, 1)
  detail:SetHeight(600)
  scroll:SetScrollChild(detail)

  emptyFS = Text(detail, "GameFontHighlight")
  emptyFS:SetPoint("TOPLEFT", 4, -4)
  emptyFS:SetWidth(detail:GetWidth() - 8)
  emptyFS:SetText("Short tactics for the WoW Forever raids, written to be pasted in raid chat before the pull. "
    .. "Each line fits one chat message. Based on the first kills (December 2026); fights may change with tuning. "
    .. "Edit, add, move or remove lines as you like; Reset boss brings back the built-in lines. "
    .. "Below the lines each boss shows its health, every known ability with what to do, and what to bring.")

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

ns.Command("raid", "Open the raid tactics tab. /ft raid <boss> opens that boss. /ft raid reset [boss|all] restores the built-in lines.", function(rest)
  local sub, arg = (rest or ""):match("^(%S*)%s*(.-)$")
  if sub and sub:lower() == "reset" then
    if arg:lower() == "all" then
      R.ResetAll()
      ns.Print("All raid tactics lines are back to the built-in ones.")
    else
      local b = R.Find(arg) or selected
      if not b then ns.Print("Usage: /ft raid reset <boss>  or  /ft raid reset all"); return end
      R.ResetBoss(b)
      ns.Print(b.name .. " is back to the built-in lines.")
    end
    if page and page:IsShown() then R.Select(selected) end
    return
  end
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
