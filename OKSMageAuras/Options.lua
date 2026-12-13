-- OKS Mage Auras: the options window (/oma).
local ADDON, ns = ...
local U, A = ns.U, ns.Aura

local W, ROW = 520, 26
local frame

local function Check(parent, label, get, set, tip)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb.text = cb.text or cb.Text or cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    cb.text:ClearAllPoints()
    cb.text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    cb.text:SetFontObject("GameFontHighlight")
    cb.text:SetText(label)
    cb:SetScript("OnShow", function(self) self:SetChecked(get() and true or false) end)
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    if tip then
        cb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(tip, nil, nil, nil, nil, true); GameTooltip:Show()
        end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return cb
end

local function Button(parent, label, w, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

local function SoundIndex(key)
    for i, s in ipairs(ns.SOUNDS) do if s.key == key then return i end end
    return #ns.SOUNDS
end

local function Build()
    local ok, f = pcall(CreateFrame, "Frame", "OKSMageAurasOptions", UIParent, "BasicFrameTemplateWithInset")
    if not ok then
        f = CreateFrame("Frame", "OKSMageAurasOptions", UIParent, "BackdropTemplate")
        f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0, 0, 0, 0.9)
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 2, 2)
    end
    f:SetFrameStrata("DIALOG")
    f:SetPoint("CENTER")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    tinsert(UISpecialFrames, "OKSMageAurasOptions")

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -6)
    title:SetText("|cff8a5cffOKS|r Mage Auras")

    local y = -32
    local function Head(text)
        local h = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        h:SetPoint("TOPLEFT", 16, y)
        h:SetText(text)
        y = y - 20
    end

    -- General
    Head("General")
    local db = ns.db
    local general = {
        { "Sounds", "sound" }, { "Labels under alerts", "labels" }, { "Time left", "timers", "The real time left where the game shows it, else none (unless estimated is on)." },
        { "Side wings", "wings" }, { "Estimated timer in combat", "estimate", "When the real time left can't be read, count down the proc's usual duration from when it was seen. It can't see refreshes." },
        { "Cooldowns only in combat", "combatOnlyCooldowns" },
        { "Numbers on timers", "timerNumbers", "Off: the time left is shown only as the ring sweeping round the icon." },
        { "Screen glow at 3 Heating Up", "edgeGlow", "The screen edges burn while Pyroblast is at its fastest." },
        { "Game draws target stacks", "gameDraw", "Scorch and Winter's Chill on your target are hidden from addons in combat. On: the game draws their real dots and time with our art. Off: Scorch is counted from your casts." },
        { "Fire Blast cooldown out of combat", "cdOutOfCombat" },
        { "Big red countdown", "bigCountdown", "Scorch, Winter's Chill and Arcane Blast: a big red number for their last seconds. Changing it for the game-drawn stacks needs a /reload." },
        { "Follow my talents", "autoSpec", "On: an alert shows only when you have its talent (Heating Up, Improved Scorch, Winter's Chill, Arcane Blast, Missile Barrage...), so switching between Fire and Frost needs no ticking. Off: every ticked alert can show." },
        { "Minimap button", "minimap" },
    }
    for i, g in ipairs(general) do
        local col = (i - 1) % 2
        local cb = Check(f, g[1], function() return db[g[2]] end, function(v) db[g[2]] = v if g[2] == "minimap" then ns.SetMinimap(v) end ns.ApplyAll() end, g[3])
        cb:SetPoint("TOPLEFT", 16 + col * 210, y)
        if col == 1 or i == #general then y = y - ROW end
    end

    -- Size
    local sizeText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    sizeText:SetPoint("TOPLEFT", 20, y - 4)
    local function UpdateSize() sizeText:SetText(("Size: %d%%"):format(math.floor(db.scale * 100 + 0.5))) end
    local minus = Button(f, "-", 26, function() db.scale = U.Clamp(db.scale - 0.1, 0.4, 2.5) UpdateSize() ns.ApplyAll() end)
    minus:SetPoint("TOPLEFT", 120, y)
    local plus = Button(f, "+", 26, function() db.scale = U.Clamp(db.scale + 0.1, 0.4, 2.5) UpdateSize() ns.ApplyAll() end)
    plus:SetPoint("LEFT", minus, "RIGHT", 4, 0)
    f:HookScript("OnShow", UpdateSize)
    y = y - ROW - 8

    -- Alerts
    Head("Alerts")
    for _, p in ipairs(ns.PROCS) do
        local key = p.key
        local name = U.SpellName(p.nameId) or key
        if p.kind == "cooldown" then name = name .. " |cff999999(cooldown)|r" end
        if p.kind == "stacks" then name = name .. " |cff999999(stacks)|r" end
        if p.kind == "spellcd" then name = name .. " |cff999999(ready)|r" end
        if p.kind == "reminder" then name = p.label .. " |cff999999(reminder)|r" end
        local cb = Check(f, name, function() return ns.Cfg(key).enabled end, function(v)
            ns.Cfg(key).enabled = v
            ns.Tick()
        end, (p.talent or p.needs) and "Follows your talents: it only shows when you have the talent for it." or nil)
        local spec = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        spec:SetPoint("TOPLEFT", 200, y - 6)
        f:HookScript("OnShow", function() spec:SetText(ns.Specced(p) and "" or "not in this spec") end)
        cb:SetPoint("TOPLEFT", 16, y)

        local snd = Button(f, "", 120, nil)
        snd:SetPoint("TOPLEFT", 250, y)
        local function Label() snd:SetText(ns.SOUNDS[SoundIndex(ns.Cfg(key).sound)].name) end
        snd:SetScript("OnClick", function()
            local i = SoundIndex(ns.Cfg(key).sound) % #ns.SOUNDS + 1
            ns.Cfg(key).sound = ns.SOUNDS[i].key
            Label()
            ns.PlaySound(ns.Cfg(key).sound, true)
        end)
        snd:SetScript("OnShow", Label)
        Label()

        local sm = Button(f, "-", 22, function()
            local c = ns.Cfg(key) c.scale = U.Clamp((c.scale or 1) - 0.1, 0.4, 2.5) ns.ApplyOne(p)
        end)
        sm:SetPoint("LEFT", snd, "RIGHT", 6, 0)
        local sp = Button(f, "+", 22, function()
            local c = ns.Cfg(key) c.scale = U.Clamp((c.scale or 1) + 0.1, 0.4, 2.5) ns.ApplyOne(p)
        end)
        sp:SetPoint("LEFT", sm, "RIGHT", 2, 0)
        local tb = Button(f, "Test", 56, function() ns.Test(8, key) end)
        tb:SetPoint("LEFT", sp, "RIGHT", 8, 0)
        y = y - ROW
    end
    Head("Shield arcs")
    for i, d in ipairs(ns.Shields.DEFS) do
        local key = d.key
        local col = (i - 1) % 2
        local cb = Check(f, U.SpellName(d.nameId) or key, function() return ns.Cfg(key).enabled end, function(v)
            ns.Cfg(key).enabled = v
            ns.Tick()
        end)
        cb:SetPoint("TOPLEFT", 16 + col * 250, y)
        local tb = Button(f, "Test", 50, function() ns.Test(8, key) end)
        tb:SetPoint("TOPLEFT", 186 + col * 250, y)
        if col == 1 or i == #ns.Shields.DEFS then y = y - ROW end
    end

    y = y - 8
    local test = Button(f, "Test", 90, function() ns.Test(8) end)
    test:SetPoint("TOPLEFT", 16, y)
    local move = Button(f, "Move", 90, nil)
    move:SetPoint("LEFT", test, "RIGHT", 8, 0)
    local function MoveLabel() move:SetText(ns.unlocked and "Lock" or "Move") end
    move:SetScript("OnClick", function() ns.SetUnlocked(not ns.unlocked) MoveLabel() end)
    move:SetScript("OnShow", MoveLabel)
    MoveLabel()
    local reset = Button(f, "Reset places", 110, function() SlashCmdList.OKSMAGEAURAS("reset") end)
    reset:SetPoint("LEFT", move, "RIGHT", 8, 0)
    local fa = Button(f, "ForeverAuras pack", 130, function() ns.Pack.Import() end)
    fa:SetPoint("LEFT", reset, "RIGHT", 8, 0)
    y = y - 30

    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", 16, y)
    hint:SetWidth(W - 32)
    hint:SetJustifyH("LEFT")
    hint:SetText("Tip: switch on the Cooldown Manager (Options > Gameplay Enhancements) and keep your procs in its Tracked Buffs: that is how procs are seen in combat. /oma status shows what works.")
    y = y - 34

    f:SetSize(W, -y + 8)
    f:Hide()
    return f
end

function ns.ToggleOptions()
    frame = frame or Build()
    frame:SetShown(not frame:IsShown())
end
