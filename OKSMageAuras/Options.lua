-- OKS Mage Auras: the options window (/oma).
--
-- Left: every alert and shield. Right: the picked alert's own page (colour, size,
-- sound, what each stack does, running out, cooldown, missing, display), or the
-- General page (master sound, minimap, Test all, Move, Reset).
local ADDON, ns = ...
local U, A = ns.U, ns.Aura

local W, H = 760, 766
local LIST_W = 186
local frame

----------------------------------------------------------------------
-- Widgets
----------------------------------------------------------------------
local function Tip(w, text)
    if not text then return end
    w:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText(text, nil, nil, nil, nil, true); GameTooltip:Show()
    end)
    w:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Text(parent, text, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    fs:SetJustifyH("LEFT")
    fs:SetText(text or "")
    return fs
end

local function Check(parent, label, get, set, tip)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb.text = cb.text or cb.Text or cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    cb.text:ClearAllPoints()
    cb.text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    cb.text:SetFontObject("GameFontHighlight")
    cb.text:SetText(label)
    cb.Refresh = function(self) self:SetChecked(get() and true or false) end
    cb:SetScript("OnShow", cb.Refresh)
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    Tip(cb, tip)
    return cb
end

local function Button(parent, label, w, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetText(label)
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

local function SoundIndex(key)
    for i, s in ipairs(ns.SOUNDS) do if s.key == key then return i end end
    return #ns.SOUNDS
end

-- A dropdown: click opens a list (the game's menu), the pick is ticked.
-- items() returns { { value, text }, ... }
local function Dropdown(parent, w, items, get, set, onPick)
    local b = Button(parent, "", w)
    local arrow = b:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    arrow:SetSize(10, 10)
    arrow:SetPoint("RIGHT", -6, 0)
    arrow:SetRotation(-math.pi / 2)
    b.Refresh = function(self)
        local cur, txt = get(), nil
        for _, it in ipairs(items()) do if it[1] == cur then txt = it[2] end end
        self:SetText(txt or "?")
    end
    local function pick(v)
        set(v)
        b:Refresh()
        if onPick then onPick(v) end
    end
    b:SetScript("OnClick", function(self)
        if MenuUtil and MenuUtil.CreateContextMenu then
            MenuUtil.CreateContextMenu(self, function(_, root)
                -- items with a group (it[3]) go into a submenu of that name
                local subs = {}
                for _, it in ipairs(items()) do
                    local into = root
                    if it[3] then
                        if not subs[it[3]] then subs[it[3]] = root:CreateButton(it[3]) end
                        into = subs[it[3]]
                    end
                    into:CreateRadio(it[2], function() return get() == it[1] end, function() pick(it[1]) end)
                end
            end)
        else
            -- no menu API: step to the next one
            local list = items()
            local i = 1
            for k, it in ipairs(list) do if it[1] == get() then i = k end end
            pick(list[i % #list + 1][1])
        end
    end)
    b:SetScript("OnShow", b.Refresh)
    return b
end

local function SoundItems()
    local out = {}
    for _, s in ipairs(ns.SOUNDS) do out[#out + 1] = { s.key, s.name, s.group } end
    return out
end

-- Sound pick (dropdown), plays what you pick
local function SoundButton(parent, w, get, set, p)
    return Dropdown(parent, w, SoundItems, function() return get() or "none" end, set,
        function(v) ns.PlaySound(v, true, p) end)
end

-- A number with - and +
local function Stepper(parent, w, get, set, lo, hi, step, fmt)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w + 52, 22)
    local minus = Button(f, "-", 22)
    minus:SetPoint("LEFT")
    local t = Text(f, "")
    t:SetWidth(w)
    t:SetJustifyH("CENTER")
    t:SetPoint("LEFT", minus, "RIGHT", 2, 0)
    local plus = Button(f, "+", 22)
    plus:SetPoint("LEFT", t, "RIGHT", 2, 0)
    f.Refresh = function() t:SetText(fmt(get())) end
    local function go(d)
        local v = U.Clamp(math.floor(((get() or 0) + d) * 100 + 0.5) / 100, lo, hi)
        set(v)
        f.Refresh()
    end
    minus:SetScript("OnClick", function() go(-step) end)
    plus:SetScript("OnClick", function() go(step) end)
    f:SetScript("OnShow", f.Refresh)
    return f
end

-- Colour square: click to pick, right click back to the default
local function PickColor(r, g, b, onChange)
    local CPF = ColorPickerFrame
    if not CPF then return end
    local function apply()
        local nr, ng, nb = CPF:GetColorRGB()
        onChange(nr, ng, nb)
    end
    local function cancel() onChange(r, g, b) end
    if CPF.SetupColorPickerAndShow then
        CPF:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false, swatchFunc = apply, cancelFunc = cancel })
    else
        CPF.hasOpacity = false
        CPF.func, CPF.swatchFunc, CPF.cancelFunc = apply, apply, cancel
        CPF.previousValues = { r, g, b }
        if CPF.SetColorRGB then CPF:SetColorRGB(r, g, b) end
        if ShowUIPanel then ShowUIPanel(CPF) else CPF:Show() end
    end
end

local function Swatch(parent, getColor, set, isOwn)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(22, 22)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local border = b:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    local fill = b:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", -2, 2)
    b.Refresh = function()
        local c = getColor()
        fill:SetColorTexture(c[1], c[2], c[3], 1)
        if isOwn() then border:SetColorTexture(1, 0.85, 0.2, 1) else border:SetColorTexture(0.45, 0.45, 0.45, 1) end
    end
    b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then set(nil) b.Refresh() return end
        local c = getColor()
        PickColor(c[1], c[2], c[3], function(r, g, bl) set({ r, g, bl }) b.Refresh() end)
    end)
    b:SetScript("OnShow", b.Refresh)
    Tip(b, "Click: pick a colour. Right click: back to the default. A gold border means your own colour.")
    return b
end

-- The time strip: the same menu, in the same place, on every alert that has a time.
-- One button: the shape, then its design, section lines and direction.
local STRIP_SHAPES = { { "off", "No strip" }, { "line", "Line" }, { "bar", "Bar" }, { "arcL", "Arc left" }, { "arcR", "Arc right" }, { "arcBoth", "Arcs both sides" } }
local STRIP_DESIGNS = { { nil, "Plain" }, { "soft", "Soft (glossy)" }, { "stripes", "Stripes" } }
local STRIP_SIZES = { { 0.5, "50%" }, { 0.75, "75%" }, { nil, "100%" }, { 1.25, "125%" }, { 1.5, "150%" }, { 2, "200%" }, { 3, "300%" } }
local STRIP_LINES = { { nil, "No lines" }, { 4, "4 sections" }, { 5, "5 sections" }, { 10, "10 sections" } }
local function StripDropdown(page, p, cfg)
    local b = Button(page, "", 96)
    local arrow = b:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    arrow:SetSize(10, 10)
    arrow:SetPoint("RIGHT", -6, 0)
    arrow:SetRotation(-math.pi / 2)
    local function shape()
        local v = cfg().timeStrip
        if not v then return "off" end
        return v == true and "line" or v
    end
    local function done() ns.ApplyOne(p) ns.Tick() b:Refresh() end
    local function setShape(v)
        if v == "off" then cfg().timeStrip = nil elseif v == "line" then cfg().timeStrip = true else cfg().timeStrip = v end
        done()
    end
    b.Refresh = function(self)
        local cur = shape()
        for _, it in ipairs(STRIP_SHAPES) do
            if it[1] == cur then self:SetText(cur == "off" and "Time: no strip" or ("Time: " .. it[2]:lower())) end
        end
    end
    b.SetShape = setShape   -- (tests)
    b:SetScript("OnClick", function(self)
        if MenuUtil and MenuUtil.CreateContextMenu then
            MenuUtil.CreateContextMenu(self, function(_, root)
                root:CreateTitle("Shape")
                for _, it in ipairs(STRIP_SHAPES) do
                    root:CreateRadio(it[2], function() return shape() == it[1] end, function() setShape(it[1]) end)
                end
                root:CreateDivider()
                local dm = root:CreateButton("Design")
                for _, it in ipairs(STRIP_DESIGNS) do
                    dm:CreateRadio(it[2], function() return cfg().stripTex == it[1] end, function() cfg().stripTex = it[1] done() end)
                end
                local lm = root:CreateButton("Section lines")
                for _, it in ipairs(STRIP_LINES) do
                    lm:CreateRadio(it[2], function() return cfg().stripLines == it[1] end, function() cfg().stripLines = it[1] done() end)
                end
                local wm = root:CreateButton("Length")
                for _, it in ipairs(STRIP_SIZES) do
                    wm:CreateRadio(it[2], function() return cfg().stripLenK == it[1] end, function() cfg().stripLenK = it[1] done() end)
                end
                local hm = root:CreateButton("Thickness")
                for _, it in ipairs(STRIP_SIZES) do
                    hm:CreateRadio(it[2], function() return cfg().stripThickK == it[1] end, function() cfg().stripThickK = it[1] done() end)
                end
                root:CreateCheckbox("Other way round", function() return cfg().stripRev and true or false end,
                    function() cfg().stripRev = (not cfg().stripRev) or nil done() end)
                root:CreateCheckbox("Fill up instead of drain", function() return cfg().stripFill and true or false end,
                    function() cfg().stripFill = (not cfg().stripFill) or nil done() end)
            end)
        else
            -- no menu API: step to the next shape
            local i = 1
            for k, it in ipairs(STRIP_SHAPES) do if it[1] == shape() then i = k end end
            setShape(STRIP_SHAPES[i % #STRIP_SHAPES + 1][1])
        end
    end)
    b:SetScript("OnShow", b.Refresh)
    Tip(b, "The time left as something that drains: a thin line, a thicker bar, or a curved arc beside the icon. The same menu also has its length and thickness, its design (plain, soft, stripes), section lines like on the shield arcs, the other way round, and filling up instead of draining. Bar and arc stack marks take the same design." ..
        (p.kind == "shield" and " Shields are arcs already, so arc here draws the line." or "") ..
        (p.unit == "target" and " On the target a change needs a /reload." or ""))
    return b
end

----------------------------------------------------------------------
-- What an alert is, in words
----------------------------------------------------------------------
local function NameOf(p)
    if p.kind == "reminder" then return p.label end
    return U.SpellName(p.nameId) or p.key
end

local KIND_TEXT = {
    proc = "Proc: shows while the buff is up.",
    stacks = "Stacks: a dot per stack, the time left, and what each stack does.",
    spellcd = "Cooldown: a warning before it is ready, a burst when it is.",
    reminder = "Reminder: out of combat, when the buff is missing.",
    shield = "Shield: drains as it absorbs, with the amount and the time left.",
}

local DISPLAY = {
    proc = {
        { "icon", "Icon", "The spell icon. Untick to keep only the effects, marks and texts." }, { "labels", "Label" }, { "timers", "Time left" },
        { "timerNumbers", "Numbers on the timer", "Off: only the ring sweeping round the icon." },
        { "wings", "Side wings", nil, function(p) return not p.small end },
        { "estimate", "Estimated timer in combat", "When the real time left can't be read, count down the usual duration from when it was seen. It can't see refreshes." },
    },
    stacks = {
        { "icon", "Icon", "The spell icon. Untick to keep only the effects, marks and texts. Each stack can also hide it on its own below." },
        { "labels", "Label" }, { "timers", "Time left", "The seconds left as a number, and the sweep on the icon. The big red countdown has its own tick. For the game-drawn target stacks a change needs a /reload." },
        { "bigCountdown", "Big red countdown", "The last seconds as a big red number on the icon, in place of the normal time. For the game-drawn target stacks a change needs a /reload." },
        { "gameDraw", "Game draws target stacks", "Scorch and Winter's Chill on your target are hidden from addons in combat. On: the game draws their real dots and time with our art. Off: counted from your casts. Needs a /reload.",
            function(p) return p.unit == "target" end },
    },
    spellcd = {
        { "icon", "Icon", "The spell icon. Untick to keep only the effects and texts." }, { "labels", "Label", "The READY word." }, { "timers", "Time left" },
        { "showOnCd", "Show while on cooldown", "Off: hidden while on cooldown, except its warning seconds." },
        { "showReady", "Show while ready in combat" },
        { "cdOutOfCombat", "Also out of combat" },
    },
    reminder = { { "icon", "Icon", "The spell icon." }, { "labels", "Label" } },
    shield = { { "timers", "Time left" } },
}

-- the display settings copied by "Copy to all"
local COPY = { "icon", "labels", "timers", "timerNumbers", "wings", "estimate", "bigCountdown", "gameDraw", "cdOutOfCombat", "autoSpec", "scale" }

local function Flag(p, name)
    local v = ns.Cfg(p.key)[name]
    if v == nil then v = p[name] end
    if v == nil then v = ns.db[name] end
    if v == nil and (name == "showOnCd" or name == "showReady" or name == "icon") then v = true end
    return v
end

----------------------------------------------------------------------
-- One alert's page
----------------------------------------------------------------------
local function BuildPage(parent, p)
    local key = p.key
    local page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints()
    page:Hide()
    local widgets = {}
    local function add(w) widgets[#widgets + 1] = w return w end
    local function cfg() return ns.Cfg(key) end
    local function apply() ns.ApplyOne(p) ns.Tick() end
    local y = -8

    local title = Text(page, "", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 12, y)
    local sub = Text(page, KIND_TEXT[p.kind] or "", "GameFontDisableSmall")
    sub:SetPoint("TOPLEFT", 12, y - 22)
    page.Refresh = function()
        title:SetText(NameOf(p) .. (ns.Specced(p) and "" or "  |cff888888(not in this spec)|r"))
        for _, w in ipairs(widgets) do if w.Refresh then w:Refresh() end end
    end
    y = y - 46

    local function Head(text)
        y = y - 6
        local h = Text(page, text, "GameFontNormal")
        h:SetPoint("TOPLEFT", 12, y)
        local line = page:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, 0.82, 0, 0.25)
        line:SetHeight(1)
        line:SetPoint("LEFT", h, "RIGHT", 8, 0)
        line:SetPoint("RIGHT", page, "RIGHT", -12, 0)
        y = y - 20
    end

    -- Basics
    local en = add(Check(page, "On", function() return cfg().enabled end, function(v)
        cfg().enabled = v apply() if ns.RefreshOptions then ns.RefreshOptions() end
    end))
    en:SetPoint("TOPLEFT", 12, y)
    if p.talent or p.needs then
        local sp = add(Check(page, "Follow my talents", function() return ns.Opt(key, "autoSpec") end,
            function(v) cfg().autoSpec = v ns.ApplyOne(p) page.Refresh() ns.Tick() end,
            "On: shows only when you have its talent, so Fire and Frost each get their own alerts without ticking."))
        sp:SetPoint("TOPLEFT", 90, y)
    end
    -- (the page is about 540 wide: nothing may reach past x = 540)
    -- the same tick on every alert: nothing drawn, sounds kept
    local so = add(Check(page, "Sounds only", function() return cfg().soundOnly end,
        function(v) cfg().soundOnly = v or nil ns.ApplyOne(p) ns.Tick() end,
        "Draws nothing for this alert: no icon, rings, marks, texts or screen glow. Every sound still plays. While you move alerts it is shown so you can find it." ..
        (p.unit == "target" and " On the target a change needs a /reload out of a fight." or "")))
    so:SetPoint("TOPLEFT", 240, y)
    local test = Button(page, "Test", 70, function() ns.Test(8, key) end)
    test:SetPoint("TOPRIGHT", -14, y)
    local mv = add(Button(page, "Move", 70))
    mv:SetPoint("RIGHT", test, "LEFT", -6, 0)
    mv.Refresh = function(self) self:SetText((ns.unlocked and ns.moveOnly == key) and "Lock" or "Move") end
    mv:SetScript("OnClick", function(self)
        if ns.unlocked and ns.moveOnly == key then ns.SetUnlocked(false) else ns.SetUnlocked(true, key) end
        page.Refresh()
    end)
    Tip(mv, "Shows only this alert so you can drag it. Click again (Lock) when done. The X and Y buttons nudge it. To line it up with the others, use Move in General, which shows them all.")
    y = y - 28


    local sizeL = Text(page, "Size")
    sizeL:SetPoint("TOPLEFT", 16, y - 4)
    local size = add(Stepper(page, 46, function() return cfg().scale or 1 end, function(v) cfg().scale = v ns.ApplyOne(p) end,
        0.4, 2.5, 0.1, function(v) return ("%d%%"):format(math.floor((v or 1) * 100 + 0.5)) end))
    size:SetPoint("TOPLEFT", 52, y)
    local colL = Text(page, "Colour")
    colL:SetPoint("TOPLEFT", 186, y - 4)
    local sw = add(Swatch(page, function() return ns.ColorOf(p) end,
        function(c) cfg().color = c apply() end, function() return cfg().color ~= nil end))
    sw:SetPoint("TOPLEFT", 236, y)
    -- place: nudge by 1 (shift: 10)
    local function Nudge(axis)
        return add(Stepper(page, 40, function() return cfg()[axis] or 0 end, function(v) cfg()[axis] = v ns.ApplyOne(p) end,
            -2000, 2000, 1, function(v) return tostring(math.floor((v or 0) + 0.5)) end))
    end
    if p.kind ~= "stacks" and p.kind ~= "shield" then
        local sl = Text(page, p.kind == "spellcd" and "Ready sound" or "Sound")
        sl:SetPoint("TOPLEFT", 280, y - 4)
        local sb = add(SoundButton(page, 130, function() return cfg().sound end, function(v) cfg().sound = v end, p))
        sb:SetPoint("TOPLEFT", p.kind == "spellcd" and 366 or 330, y)
    end
    y = y - 30
    local pl = Text(page, "Place  X")
    pl:SetPoint("TOPLEFT", 16, y - 4)
    Nudge("x"):SetPoint("TOPLEFT", 74, y)
    local yl = Text(page, "Y")
    yl:SetPoint("TOPLEFT", 176, y - 4)
    Nudge("y"):SetPoint("TOPLEFT", 190, y)
    local rp = Button(page, "Reset place", 96, function()
        local c = cfg()
        c.x, c.y = p.defaults.x, p.defaults.y
        ns.ApplyOne(p)
        page.Refresh()
    end)
    rp:SetPoint("TOPLEFT", 300, y)
    y = y - 28
    if p.kind ~= "shield" then
        -- nudge the numbers on the icon (some fonts draw digits a little off the middle)
        local function NumStep(field)
            return add(Stepper(page, 30, function() return cfg()[field] or 0 end,
                function(v) cfg()[field] = (v ~= 0) and v or nil ns.ApplyOne(p) end,
                -10, 10, 1, function(v) return tostring(math.floor((v or 0) + 0.5)) end))
        end
        local nl = Text(page, "Numbers  X")
        nl:SetPoint("TOPLEFT", 16, y - 4)
        NumStep("numX"):SetPoint("TOPLEFT", 90, y)
        local nyl = Text(page, "Y")
        nyl:SetPoint("TOPLEFT", 186, y - 4)
        NumStep("numY"):SetPoint("TOPLEFT", 200, y)
        local nsl = Text(page, "Size")
        nsl:SetPoint("TOPLEFT", 296, y - 4)
        local nss = add(Stepper(page, 40, function() return cfg().numSize or 1 end,
            function(v) cfg().numSize = (math.abs(v - 1) > 0.001) and v or nil ns.ApplyOne(p) end,
            0.5, 1.5, 0.1, function(v) return ("%d%%"):format(math.floor((v or 1) * 100 + 0.5)) end))
        nss:SetPoint("TOPLEFT", 330, y)
        local nh = Text(page, p.kind == "stacks" and p.unit == "target" and "(target: /reload)" or "")
        nh:SetPoint("TOPLEFT", 430, y - 4)
        y = y - 28
    end
    if p.kind == "proc" or p.kind == "stacks" or p.kind == "spellcd" then
        local al = Text(page, "Animation speed")
        al:SetPoint("TOPLEFT", 16, y - 4)
        local as = add(Stepper(page, 46, function() return cfg().animSpeed or 1 end, function(v) cfg().animSpeed = v ns.ApplyOne(p) end,
            0, 2, 0.1, function(v) if (v or 1) <= 0 then return "static" end return ("%d%%"):format(math.floor((v or 1) * 100 + 0.5)) end))
        as:SetPoint("TOPLEFT", 130, y)
        if p.kind == "spellcd" then
            local rl = Text(page, "Rings")
            rl:SetPoint("TOPLEFT", 240, y - 4)
            local rd = add(Dropdown(page, 84, function()
                return { { "default", "Default" }, { "arcane", "Arcane" }, { "fire", "Fire" }, { "frost", "Frost" }, { "gold", "Gold" }, { "none", "None" } }
            end, function() return cfg().look or "default" end, function(v) cfg().look = v ~= "default" and v or nil ns.ApplyOne(p) ns.Tick() page.Refresh() end))
            rd:SetPoint("TOPLEFT", 282, y)
            Tip(rd, "The rings and glow around the icon. None: only the icon, no effect.")
        end
        if p.kind ~= "spellcd" then
            local rl = Text(page, "Rings")
            rl:SetPoint("TOPLEFT", 240, y - 4)
            local rd = add(Dropdown(page, 84, function()
                return { { "default", "Default" }, { "arcane", "Arcane" }, { "fire", "Fire" }, { "frost", "Frost" }, { "gold", "Gold" }, { "none", "None" } }
            end, function() return cfg().look or "default" end, function(v) cfg().look = v ~= "default" and v or nil ns.Tick() page.Refresh() end))
            rd:SetPoint("TOPLEFT", 282, y)
            Tip(rd, "The rings for the whole alert. None: only the icon and the dots, no glow or effects. Each stack can still pick its own below." ..
                (p.unit == "target" and " In combat the game draws this one: only this whole-alert choice counts there, and a change needs a /reload." or ""))
            local stl = Text(page, "Style")
            stl:SetPoint("TOPLEFT", 376, y - 4)
            local sd = add(Dropdown(page, 92, function()
                local t = { { "full", "Full" }, { "calm", "Calm" } }
                if p.maxStacks then t[3] = { "dots", "Stacks only" } end
                return t
            end, function() return cfg().style or "full" end, function(v) cfg().style = v ~= "full" and v or nil ns.Tick() page.Refresh() end))
            sd:SetPoint("TOPLEFT", 414, y)
            Tip(sd, "Full: everything moves. Calm: the art stands still. Stacks only: just the stack marks (dots or bar). Each stack can still pick its own below." ..
                (p.unit == "target" and " In combat the game draws this one: only this whole-alert choice counts there, and a change needs a /reload." or ""))
        end
        y = y - 28
        local bl = Text(page, "Brightness")
        bl:SetPoint("TOPLEFT", 16, y - 4)
        local bs = add(Stepper(page, 46, function() return ns.Bright(p) end, function(v) cfg().bright = v apply() end,
            0.1, 1, 0.1, function(v) return ("%d%%"):format(math.floor((v or 1) * 100 + 0.5)) end))
        bs:SetPoint("TOPLEFT", 130, y)
        Tip(bs, "How bright the rings, glow and embers are (the icon, texts and dots stay clear). Fire starts at 60%.")
        local el = Text(page, "Screen glow")
        el:SetPoint("TOPLEFT", 250, y - 4)
        local es = add(Stepper(page, 46, function() return ns.EdgeBright(p) end, function(v) cfg().edgeBright = v end,
            0.1, 1, 0.1, function(v) return ("%d%%"):format(math.floor((v or 1) * 100 + 0.5)) end))
        es:SetPoint("TOPLEFT", 330, y)
        Tip(es, "How strong the screen edge glow is, apart from Brightness. Fire starts at 60%.")
        y = y - 28
    end

    -- Stack marks: dots or a bar with sections, direction, size, goal, time strip
    if p.maxStacks and (p.kind == "stacks" or p.pips) then
        local function relay() ns.ApplyOne(p) ns.Tick() end
        local ml = Text(page, "Stack marks")
        ml:SetPoint("TOPLEFT", 16, y - 4)
        local md = add(Dropdown(page, 84, function()
            return { { "dot", "Dots" }, { "square", "Squares" }, { "diamond", "Diamonds" }, { "bar", "Bar" }, { "arc", "Arc" },
                { "flame", "Flames" }, { "ice", "Ice" }, { "ember", "Embers" }, { "spark", "Sparks" }, { "snow", "Snowflakes" } }
        end, function() return cfg().pipShape or "dot" end, function(v) cfg().pipShape = v ~= "dot" and v or nil relay() end))
        md:SetPoint("TOPLEFT", 100, y)
        Tip(md, "How the stacks are drawn. Bar: one section per stack that fills up. For a minimal alert, set Style to Stacks only." ..
            (p.unit == "target" and " On the target a change needs a /reload." or ""))
        local dl = Text(page, "Grow")
        dl:SetPoint("TOPLEFT", 196, y - 4)
        local dd = add(Dropdown(page, 70, function()
            -- (an arc sits on one side of the icon and fills up or down)
            if cfg().pipShape == "arc" then
                return { { "right", "Right, up" }, { "left", "Left, up" }, { "down", "Right, down" }, { "up", "Left, down" } }
            end
            return { { "right", "Right" }, { "left", "Left" }, { "up", "Up" }, { "down", "Down" } }
        end, function() return cfg().pipDir or "right" end, function(v) cfg().pipDir = v ~= "right" and v or nil relay() end))
        dd:SetPoint("TOPLEFT", 234, y)
        Tip(dd, "Which way the marks grow. For an Arc: the side of the icon it sits on (right or left), and whether it fills from the bottom up or from the top down.")
        local zl = Text(page, "Size")
        zl:SetPoint("TOPLEFT", 316, y - 4)
        local zs = add(Stepper(page, 40, function() return cfg().pipSize or 1 end,
            function(v) cfg().pipSize = (math.abs(v - 1) > 0.001) and v or nil relay() end,
            0.5, 2.5, 0.1, function(v) return ("%d%%"):format(math.floor((v or 1) * 100 + 0.5)) end))
        zs:SetPoint("TOPLEFT", 348, y)
        local gc = add(Check(page, "Bigger", function() return cfg().pipGrow end, function(v) cfg().pipGrow = v or nil relay() end,
            "Dots: each one a bit bigger than the one before."))
        gc:SetPoint("TOPLEFT", 446, y)
        y = y - 28
        local gl = Text(page, "Goal")
        gl:SetPoint("TOPLEFT", 16, y - 4)
        local gs = add(Stepper(page, 40, function() return cfg().goal or 0 end,
            function(v) cfg().goal = (v and v > 0) and v or nil relay() end,
            0, p.maxStacks, 1, function(v) return (v or 0) <= 0 and "off" or tostring(v) end))
        gs:SetPoint("TOPLEFT", 52, y)
        Tip(gs, "How many stacks you want. Only that many marks are drawn (1 = a single section). More stacks than that: the marks turn red with +1, +2." ..
            (p.unit == "target" and " On the target a change needs a /reload." or ""))
        if p.kind == "stacks" then
            local ol = Text(page, "Over it")
            ol:SetPoint("TOPLEFT", 150, y - 4)
            local os = add(SoundButton(page, 110, function() return cfg().goalSound or "alarm" end, function(v) cfg().goalSound = v end, p))
            os:SetPoint("TOPLEFT", 200, y)
        end
        y = y - 28
    end

    -- Shields: our art or a plain bar
    if p.kind == "shield" then
        local function relay() ns.ApplyOne(p) ns.Tick() end
        local ll = Text(page, "Look")
        ll:SetPoint("TOPLEFT", 16, y - 4)
        local ld = add(Dropdown(page, 110, function()
            return { { "art", "Shield art" }, { "bar", "Bar" }, { "barUp", "Bar, upright" } }
        end, function() return cfg().shLook or "art" end, function(v) cfg().shLook = v ~= "art" and v or nil relay() end))
        ld:SetPoint("TOPLEFT", 100, y)
        Tip(ld, "Bar: a plain straight bar that drains as the shield absorbs, with the amount and the time left.")
        local wl = Text(page, "Length")
        wl:SetPoint("TOPLEFT", 230, y - 4)
        local ws = add(Stepper(page, 46, function() return cfg().barW or 120 end, function(v) cfg().barW = v relay() end, 30, 400, 10, tostring))
        ws:SetPoint("TOPLEFT", 280, y)
        local hl = Text(page, "Thick")
        hl:SetPoint("TOPLEFT", 380, y - 4)
        local hs = add(Stepper(page, 46, function() return cfg().barH or 12 end, function(v) cfg().barH = v relay() end, 3, 60, 1, tostring))
        hs:SetPoint("TOPLEFT", 425, y)
        y = y - 28
    end

    -- PAGE ORDER, the same on every alert (Panos: keep every page consistent). A section
    -- that does not apply is left out; nothing moves or changes name per kind:
    --   top row (on/off, colour, size, place) > look (rings, style, speed) > stack marks
    --   (shields: look) > Display > Running out / Before it is ready > Each stack >
    --   While active > Missing > Copy.
    -- New options go in the section they belong to, for every kind that can use them; an
    -- option the game limits stays visible with the limit in its tooltip.
    -- Display
    Head("Display")
    local col = 0
    for _, d in ipairs(DISPLAY[p.kind] or {}) do
        if not d[4] or d[4](p) then
            local name = d[1]
            local cb = add(Check(page, d[2], function() return Flag(p, name) end, function(v) cfg()[name] = v apply() end, d[3]))
            cb:SetPoint("TOPLEFT", 12 + col * 186, y)
            col = col + 1
            if col == 3 then col = 0 y = y - 24 end
        end
    end
    if col ~= 0 then y = y - 24 end

    -- Colour by time left: the same row on every alert that has a time
    local function ColourRow()
        local own = p.kind == "stacks"
        local tc = add(Check(page, "Colour by time left", function() return cfg().timeColor end, function(v) cfg().timeColor = v or nil ns.ApplyOne(p) ns.Tick() end,
            "The stack marks, the time strip (line, bar or arc) and the time number change colour together as the time runs out."
            .. (p.unit == "target" and (p.refresh and " On the target the game hides the time in a fight, so it is counted from your own casts."
                or " On the target the game hides the time in a fight and this one can't be counted from your casts, so the colours only change out of a fight.") or "")
            .. ((p.kind == "proc") and " In a fight a proc's time is often only known near its end, so a change may come late." or "")))
        tc:SetPoint("TOPLEFT", 12, y)
        -- both steps have their own seconds and colour, on every alert with marks
        local secs = function(v) return (v or 0) <= 0 and "off" or ("%d sec"):format(v) end
        local ll = Text(page, "First")
        ll:SetPoint("TOPLEFT", 176, y - 4)
        local ls = add(Stepper(page, 40, function() return cfg().lowAt or 10 end, function(v) cfg().lowAt = v ns.Tick() end, 0, 60, 1, secs))
        ls:SetPoint("TOPLEFT", 208, y)
        Tip(ls, "First colour change: the marks take the first colour with this many seconds left. Off: only one change." ..
            "")
        local lsw = add(Swatch(page, function() return cfg().lowColor or { 1, 0.85, 0.2 } end,
            function(c) cfg().lowColor = c ns.Tick() end, function() return cfg().lowColor ~= nil end))
        lsw:SetPoint("TOPLEFT", 304, y)
        local rl = Text(page, "Then")
        rl:SetPoint("TOPLEFT", 340, y - 4)
        local rs = add(Stepper(page, 40, function() return cfg().lastAt or ns.WarnAt(p) end, function(v) cfg().lastAt = v ns.Tick() end, 0, 60, 1, secs))
        rs:SetPoint("TOPLEFT", 374, y)
        Tip(rs, "Second colour change: the marks take the second colour with this many seconds left. It starts at your Warn at time until you change it. Off: no second change.")
        local rsw = add(Swatch(page, function() return cfg().lastColor or { 1, 0.2, 0.15 } end,
            function(c) cfg().lastColor = c ns.Tick() end, function() return cfg().lastColor ~= nil end))
        rsw:SetPoint("TOPLEFT", 470, y)
        y = y - 28
    end

    -- Running out
    if p.kind == "stacks" or p.kind == "shield" or (p.kind == "proc" and p.duration) then
        Head(p.kind == "proc" and "Running out (when the real time left is known)" or "Running out")
        local wl = Text(page, "Warn at")
        wl:SetPoint("TOPLEFT", 16, y - 4)
        local ws = add(Stepper(page, 46, function() return ns.WarnAt(p) end, function(v) cfg().warnAt = v ns.ApplyOne(p) end,
            0, 20, 1, function(v) return (v or 0) <= 0 and "off" or ("%d sec"):format(v) end))
        ws:SetPoint("TOPLEFT", 74, y)
        local wsb = add(SoundButton(page, 130, function() return ns.WarnSound(p) end, function(v) cfg().warnSound = v end, p))
        wsb:SetPoint("TOPLEFT", 200, y)
        local wg = add(Check(page, "Screen glow", function() return cfg().warnGlow end, function(v) cfg().warnGlow = v end))
        wg:SetPoint("TOPLEFT", 342, y)
        -- the same switch on every alert that has a time
        local ts = add(StripDropdown(page, p, cfg))
        ts:SetPoint("TOPLEFT", 442, y)
        y = y - 28
        ColourRow()
    end

    -- Cooldown
    if p.kind == "spellcd" then
        Head("Before it is ready")
        local tl = Text(page, "Warn at")
        tl:SetPoint("TOPLEFT", 16, y - 4)
        local ts = add(Stepper(page, 46, function() return ns.Stacks.TickAt(p) end, function(v) cfg().tickAt = v end,
            0, 30, 1, function(v) return (v or 0) <= 0 and "off" or ("%d sec"):format(v) end))
        ts:SetPoint("TOPLEFT", 74, y)
        local tsb = add(SoundButton(page, 130, function() return cfg().tickSound or p.tickSound or "tick" end, function(v) cfg().tickSound = v end, p))
        tsb:SetPoint("TOPLEFT", 200, y)
        local ncl = Text(page, "Number")
        ncl:SetPoint("TOPLEFT", 346, y - 4)
        local ncs = add(Swatch(page, function() return ns.Stacks.SoonColor(p) end,
            function(c) cfg().soonColor = c end, function() return cfg().soonColor ~= nil end))
        ncs:SetPoint("TOPLEFT", 404, y)
        Tip(ncs, "The colour of the countdown number from the Warn at time until it is ready.")
        local ts = add(StripDropdown(page, p, cfg))
        ts:SetPoint("TOPLEFT", 442, y)
        y = y - 28
        ColourRow()
    end

    -- Per stack
    if p.maxStacks then
        Head("Each stack")
        local cols = { { "Show", 52 }, { "Sound when reached", 150 }, { "Screen", 252 }, { "Colour", 292 }, { "Rings", 330 }, { "Icon", 402 }, { "Marks", 425 }, { "Text", 458 } }
        for _, c in ipairs(cols) do
            local t = Text(page, c[1], "GameFontDisableSmall")
            t:SetPoint("TOPLEFT", c[2], y)
        end
        y = y - 14
        local function ShowItems()
            return { { "full", "Full" }, { "calm", "Calm" }, { "dots", "Stacks only" }, { "hidden", "Hidden" } }
        end
        local function LookItems()
            return { { "default", "Default" }, { "arcane", "Arcane" }, { "fire", "Fire" }, { "frost", "Frost" }, { "gold", "Gold" }, { "none", "None" } }
        end
        for n = 1, p.maxStacks do
            local l = Text(page, n == p.maxStacks and ("%d (full)"):format(n) or tostring(n))
            l:SetPoint("TOPLEFT", 16, y - 4)
            local sh = add(Dropdown(page, 94, ShowItems, function()
                local fx = ns.Fx(p, n)
                if fx.hide then return "hidden" end
                return fx.style or "full"
            end, function(v)
                ns.SetFx(key, n, "hide", v == "hidden" or nil)
                ns.SetFx(key, n, "style", v ~= "hidden" and v or nil)
            end))
            Tip(sh, "Full: everything moves. Calm: the art stands still. Stacks only: just the stack marks (dots or bar). Hidden: nothing on the alert (sounds and the screen glow still work).")
            sh:SetPoint("TOPLEFT", 50, y)
            local sb = add(SoundButton(page, 108, function() return ns.Fx(p, n).sound or "none" end,
                function(v) ns.SetFx(key, n, "sound", v) end, p))
            sb:SetPoint("TOPLEFT", 148, y)
            local gl = add(Check(page, "", function() return ns.Fx(p, n).glow end,
                function(v) ns.SetFx(key, n, "glow", v) end, "Screen glow: the edges of your screen glow in this stack's colour while you are at it. Works with the icon hidden too."))
            gl:SetPoint("TOPLEFT", 260, y)
            local cs = add(Swatch(page, function() return ns.ColorOf(p, n) end,
                function(c) ns.SetFx(key, n, "color", c) apply() end,
                function() local c = cfg() return c.fx and c.fx[n] and c.fx[n].color ~= nil end))
            cs:SetPoint("TOPLEFT", 296, y)
            local lb = add(Dropdown(page, 78, LookItems, function() return ns.Fx(p, n).look or "default" end,
                function(v) ns.SetFx(key, n, "look", v ~= "default" and v or nil) end))
            lb:SetPoint("TOPLEFT", 328, y)
            local ic = add(Check(page, "", function() return not ns.Fx(p, n).noIcon end,
                function(v) ns.SetFx(key, n, "noIcon", (not v) or nil) end, "Untick to hide the spell icon at this stack."))
            ic:SetPoint("TOPLEFT", 404, y)
            local mk = add(Check(page, "", function() return not ns.Fx(p, n).noMarks end,
                function(v) ns.SetFx(key, n, "noMarks", (not v) or nil) ns.ApplyOne(p) ns.Tick() end,
                "Untick to hide the stack marks at this stack: only the icon and the texts stay." ..
                (p.unit == "target" and " On the target, in a fight, the game draws the marks: they only go when every stack is unticked, after a /reload." or "")))
            mk:SetPoint("TOPLEFT", 430, y)
            local tx = add(Check(page, "", function() return not ns.Fx(p, n).quiet end,
                function(v) ns.SetFx(key, n, "noText", not v) ns.ApplyOne(p) ns.Tick() end,
                "The label and the numbers at this stack. Hiding the icon keeps them; untick this to hide them too." ..
                (p.unit == "target" and " On the target, in a fight, this only counts when every stack is unticked, after a /reload." or "")))
            tx:SetPoint("TOPLEFT", 456, y)
            local pv = Button(page, "Preview", 58, function() ns.PreviewStack(key, n) end)
            pv:SetPoint("TOPLEFT", 482, y)
            y = y - 26
        end
    end

    -- While active (Combustion, Arcane Power, Presence of Mind)
    if p.act then
        Head("While active")
        local ac = add(Check(page, p.activeStacks and "Show it while active, with its stacks"
            or (p.activeFor and "Show it while active, with the time left" or "Show it while active"),
            function() return cfg().activeShow ~= false end, function(v) if v then cfg().activeShow = nil else cfg().activeShow = false end ns.Tick() end))
        ac:SetPoint("TOPLEFT", 12, y)
        y = y - 26
        local arl = Text(page, "Rings")
        arl:SetPoint("TOPLEFT", 16, y - 4)
        local ard = add(Dropdown(page, 84, function()
            return { { "default", "Default" }, { "arcane", "Arcane" }, { "fire", "Fire" }, { "frost", "Frost" }, { "gold", "Gold" }, { "none", "None" } }
        end, function() return cfg().activeLook or "default" end, function(v) cfg().activeLook = v ~= "default" and v or nil end))
        ard:SetPoint("TOPLEFT", 58, y)
        local asl = Text(page, "Style")
        asl:SetPoint("TOPLEFT", 152, y - 4)
        local asd = add(Dropdown(page, 76, function() return { { "full", "Full" }, { "calm", "Calm" } } end,
            function() return cfg().activeStyle or "full" end, function(v) cfg().activeStyle = v ~= "full" and v or nil end))
        asd:SetPoint("TOPLEFT", 190, y)
        local acl = Text(page, "Colour")
        acl:SetPoint("TOPLEFT", 280, y - 4)
        local acs = add(Swatch(page, function() return cfg().activeColor or ns.ColorOf(p) end,
            function(c) cfg().activeColor = c end, function() return cfg().activeColor ~= nil end))
        acs:SetPoint("TOPLEFT", 328, y)
        local agl = add(Check(page, "Screen glow", function() return cfg().activeGlow end, function(v) cfg().activeGlow = v or nil end))
        agl:SetPoint("TOPLEFT", 370, y)
        y = y - 28
        local sl1 = Text(page, "Sound: starts")
        sl1:SetPoint("TOPLEFT", 16, y - 4)
        local s1 = add(SoundButton(page, 120, function() return cfg().activeSound or p.activeSound or "none" end,
            function(v) cfg().activeSound = v end, p))
        s1:SetPoint("TOPLEFT", 100, y)
        local sl2 = Text(page, "ends")
        sl2:SetPoint("TOPLEFT", 232, y - 4)
        local s2 = add(SoundButton(page, 120, function() return cfg().activeEndSound or "none" end,
            function(v) cfg().activeEndSound = v end, p))
        s2:SetPoint("TOPLEFT", 266, y)
        y = y - 28
    end

    -- Missing
    if p.kind == "shield" or (p.kind == "stacks" and p.unit == "target") then
        Head("Missing")
        local mc = add(Check(page, p.kind == "shield" and "In combat, show it empty when it is down and ready to cast"
            or "In combat, show it when your target has none", function() return cfg().missing end,
            function(v) cfg().missing = v ns.Tick() end))
        mc:SetPoint("TOPLEFT", 12, y)
        y = y - 26
        local ml = Text(page, "Sound")
        ml:SetPoint("TOPLEFT", 40, y - 4)
        local msb = add(SoundButton(page, 130, function() return cfg().missingSound or "none" end, function(v) cfg().missingSound = v end, p))
        msb:SetPoint("TOPLEFT", 90, y)
        y = y - 28
    end

    -- Copy
    y = y - 6
    local copy = Button(page, "Copy display settings to all alerts", 250, function()
        local c = cfg()
        for _, q in ipairs(ns.PROCS) do
            if q.key ~= key then
                local o = ns.Cfg(q.key)
                for _, name in ipairs(COPY) do
                    local v = c[name]
                    if v == nil then v = ns.db[name] end
                    if v ~= nil then o[name] = v end
                end
            end
        end
        ns.ApplyAll()
        U.Print("copied %s's display settings to every alert.", NameOf(p))
    end)
    copy:SetPoint("TOPLEFT", 12, y)
    Tip(copy, "Copies label, time left, numbers, wings, estimate, countdown, game drawing, out of combat, Follow my talents and size. Not colours or sounds.")
    page.bottom = -y + 30

    page:SetScript("OnShow", page.Refresh)
    return page
end

----------------------------------------------------------------------
-- The General page
----------------------------------------------------------------------
local function BuildGeneral(parent)
    local page = CreateFrame("Frame", nil, parent)
    page:SetAllPoints()
    page:Hide()
    local db = ns.db
    local widgets = {}
    local y = -8
    local title = Text(page, "General", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 12, y)
    y = y - 34
    local rows = {
        { "Sounds", "sound", "Every sound of the addon on or off." },
        { "Minimap button", "minimap" },
        { "Snap when moving", "snap", "Alerts snap to the screen centre, the other alerts' lines and the grid (green lines show while you drag). Hold Shift to place freely." },
        { "Grid when moving", "grid", "A faint grid with the centre lines while Move is on." },
    }
    for _, g in ipairs(rows) do
        local cb = Check(page, g[1], function() return db[g[2]] end, function(v)
            db[g[2]] = v
            if g[2] == "sound" and OKSMageAurasOptions and OKSMageAurasOptions.RefreshSoundsOff then OKSMageAurasOptions.RefreshSoundsOff() end
            if g[2] == "minimap" then ns.SetMinimap(v) end
            if g[2] == "grid" and ns.unlocked then ns.ShowGuides(true) end
        end, g[3])
        cb:SetPoint("TOPLEFT", 12, y)
        widgets[#widgets + 1] = cb
        y = y - 26
    end
    local sl = Text(page, "Size of all")
    sl:SetPoint("TOPLEFT", 16, y - 4)
    local st = Stepper(page, 46, function() return db.scale or 1 end, function(v) db.scale = v ns.ApplyAll() end,
        0.4, 2.5, 0.1, function(v) return ("%d%%"):format(math.floor((v or 1) * 100 + 0.5)) end)
    st:SetPoint("TOPLEFT", 90, y)
    widgets[#widgets + 1] = st
    y = y - 30

    -- spoken alerts ("Say ..." sounds): the game's text to speech, with your Windows voices
    local vl = Text(page, "Voice")
    vl:SetPoint("TOPLEFT", 16, y - 4)
    local function VoiceItems()
        local out = { { "default", "Game default" } }
        for _, v in ipairs(ns.Voices()) do out[#out + 1] = { v.voiceID, tostring(v.name or v.voiceID) } end
        return out
    end
    local vd = Dropdown(page, 160, VoiceItems, function() if db.voice == nil then return "default" end return db.voice end,
        function(v) if v == "default" then db.voice = nil else db.voice = v end end,
        function(v) local keep = db.voice if v == "default" then db.voice = nil else db.voice = v end
            ns.Speak("Pyroblast", true) db.voice = keep end)
    vd:SetPoint("TOPLEFT", 60, y)
    widgets[#widgets + 1] = vd
    local vol = Text(page, "Volume")
    vol:SetPoint("TOPLEFT", 236, y - 4)
    local vs = Stepper(page, 40, function() return db.voiceVolume or 100 end, function(v) db.voiceVolume = v end,
        0, 100, 10, function(v) return ("%d%%"):format(v or 100) end)
    vs:SetPoint("TOPLEFT", 288, y)
    widgets[#widgets + 1] = vs
    local spl = Text(page, "Speed")
    spl:SetPoint("TOPLEFT", 390, y - 4)
    local sp = Stepper(page, 30, function() return db.voiceRate or 0 end, function(v) db.voiceRate = v end,
        -5, 5, 1, function(v) return tostring(v or 0) end)
    sp:SetPoint("TOPLEFT", 432, y)
    widgets[#widgets + 1] = sp
    Tip(vd, "The voice for the \"Say\" sounds (pick one in any sound list, e.g. Say the spell). Picking a voice says Pyroblast.")
    y = y - 36

    local test = Button(page, "Test all", 100, function() ns.Test(8) end)
    test:SetPoint("TOPLEFT", 12, y)
    local move = Button(page, "Move", 100)
    move:SetPoint("LEFT", test, "RIGHT", 8, 0)
    move.Refresh = function() move:SetText(ns.unlocked and "Lock" or "Move") end
    move:SetScript("OnClick", function() ns.SetUnlocked(not ns.unlocked) move.Refresh() end)
    widgets[#widgets + 1] = move
    local reset = Button(page, "Reset places", 110, function() SlashCmdList.OKSMAGEAURAS("reset") end)
    reset:SetPoint("LEFT", move, "RIGHT", 8, 0)
    local fa = Button(page, "ForeverAuras pack", 140, function() ns.Pack.Import() end)
    fa:SetPoint("LEFT", reset, "RIGHT", 8, 0)
    y = y - 40

    local hint = Text(page, "Every alert has its own page on the left: colour, size, sound, what each stack does, running out, "
        .. "cooldown warnings and missing alerts. Gold-grey names are not in your current spec, grey ones are off.\n\n"
        .. "Tip: switch on the Cooldown Manager (Options > Gameplay Enhancements) and keep your procs in its Tracked Buffs: "
        .. "that is how procs are seen in combat. /oma status shows what works.", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", 14, y)
    hint:SetWidth(W - LIST_W - 50)
    page:SetScript("OnShow", function() for _, w in ipairs(widgets) do if w.Refresh then w:Refresh() end end end)
    return page
end

----------------------------------------------------------------------
-- The window
----------------------------------------------------------------------
local function Build()
    local ok, f = pcall(CreateFrame, "Frame", "OKSMageAurasOptions", UIParent, "BasicFrameTemplateWithInset")
    if not ok then
        f = CreateFrame("Frame", "OKSMageAurasOptions", UIParent, "BackdropTemplate")
        if f.SetBackdrop then
            f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
            f:SetBackdropColor(0, 0, 0, 0.9)
        end
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 2, 2)
    end
    f:SetSize(W, H)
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

    local area = CreateFrame("Frame", nil, f)
    area:SetPoint("TOPLEFT", LIST_W + 14, -30)
    area:SetPoint("BOTTOMRIGHT", -8, 8)
    local sep = f:CreateTexture(nil, "ARTWORK")
    sep:SetColorTexture(1, 1, 1, 0.12)
    sep:SetWidth(1)
    sep:SetPoint("TOPLEFT", LIST_W + 8, -30)
    sep:SetPoint("BOTTOMLEFT", LIST_W + 8, 10)

    local pages, buttons = {}, {}
    local entries = { { key = "_general", name = "General" } }
    for _, p in ipairs(ns.PROCS) do entries[#entries + 1] = { key = p.key, p = p } end
    for _, d in ipairs(ns.Shields.DEFS) do entries[#entries + 1] = { key = d.key, p = d } end
    f.pages = pages

    local function Select(k)
        f.selected = k
        for ek, pg in pairs(pages) do pg:SetShown(ek == k) end
        if not pages[k] then
            local e
            for _, x in ipairs(entries) do if x.key == k then e = x end end
            if not e then return end
            pages[k] = e.p and BuildPage(area, e.p) or BuildGeneral(area)
            pages[k]:Show()
        end
        for _, b in ipairs(buttons) do b:Refresh() end
    end
    f.Select = Select

    local y = -32
    local lastGroup
    for _, e in ipairs(entries) do
        local group = e.p and (e.p.kind == "shield" and "Shields" or e.p.kind == "spellcd" and "Cooldowns"
            or e.p.kind == "reminder" and "Reminders" or "Alerts") or nil
        if group and group ~= lastGroup then
            lastGroup = group
            local h = Text(f, group, "GameFontNormalSmall")
            h:SetPoint("TOPLEFT", 14, y - 4)
            y = y - 16
        end
        local b = CreateFrame("Button", nil, f)
        b:SetSize(LIST_W - 12, 20)
        b:SetPoint("TOPLEFT", 10, y)
        local hl = b:CreateTexture(nil, "BACKGROUND")
        hl:SetAllPoints()
        b.text = Text(b, "", "GameFontHighlightSmall")
        b.text:SetPoint("LEFT", 6, 0)
        b.Refresh = function()
            local name = e.p and NameOf(e.p) or e.name
            local on = not e.p or ns.Cfg(e.key).enabled
            local spec = not e.p or ns.Specced(e.p)
            local color = (not on) and "|cff777777" or (not spec) and "|cff9a8f6a" or "|cffffffff"
            b.text:SetText(color .. name .. "|r" .. ((e.p and not on) and " |cff555555off|r" or ""))
            if f.selected == e.key then hl:SetColorTexture(1, 0.82, 0, 0.22) else hl:SetColorTexture(1, 1, 1, 0.04) end
        end
        b:SetScript("OnClick", function() Select(e.key) end)
        buttons[#buttons + 1] = b
        y = y - 21
    end
    f.listBottom = -y
    -- Sounds off: a red line at the bottom (only Test plays them then)
    local off = CreateFrame("Frame", nil, f)
    off:SetSize(W - LIST_W - 20, 24)
    off:SetPoint("BOTTOMRIGHT", -12, 8)
    local offT = Text(off, "|cffff5555Sounds are off: only Test plays them, real alerts stay silent.|r")
    offT:SetPoint("LEFT", 4, 0)
    local offB = Button(off, "Turn on", 80, function() ns.db.sound = true f.RefreshSoundsOff()
        if pages._general then pages._general:Hide() pages._general:Show() end end)
    offB:SetPoint("RIGHT", 0, 0)
    f.RefreshSoundsOff = function() off:SetShown(not ns.db.sound) end
    f:SetScript("OnShow", function()
        f.RefreshSoundsOff()
        for _, b in ipairs(buttons) do b:Refresh() end
        if pages[f.selected] and pages[f.selected].Refresh then pages[f.selected]:Refresh() end
    end)
    f.RefreshList = function() for _, b in ipairs(buttons) do b:Refresh() end end
    Select("_general")
    f:Hide()
    return f
end

function ns.ToggleOptions(key)
    frame = frame or Build()
    ns.optionsFrame = frame
    if key then
        frame:Show()
        frame.Select(key)
        return
    end
    frame:SetShown(not frame:IsShown())
end

function ns.RefreshOptions()
    if frame and frame:IsShown() then frame.RefreshList() end
end
