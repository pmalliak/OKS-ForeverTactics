----------------------------------------------------------------------
-- OKS Mage Auras: the options window.
--
-- Our own window, drawn here from flat colours only, following the design logic of
-- EllesmereUI's options (nothing of it is copied): a list of pages on the left, and
-- on the right the page as sections with a CAPS header, two settings to a row.
--
-- Rules (Panos): the same sections, names and order on every alert; a list to pick
-- from is always a dropdown; a number is a slider; an option that cannot work right
-- now is greyed out with the reason, never hidden on some alerts only.
-- The older window (Options.lua) stays as "/oma old".
----------------------------------------------------------------------
local ADDON, ns = ...
local U = ns.U

local WHITE = "Interface\\Buttons\\WHITE8X8"
local W, H, SIDE, PAD = 960, 660, 184, 16
local ROW_H, HEAD_H = 32, 36
local CONTENT_W = W - SIDE - PAD * 2 - 10
local HALF_W = CONTENT_W / 2

-- Colours. The accent follows EllesmereUI's when it is loaded (its public helper,
-- asked at run time), else our purple.
local C = {
    bg = { 0.055, 0.06, 0.075 }, side = { 0.04, 0.045, 0.058 }, row = { 1, 1, 1, 0.025 },
    line = { 1, 1, 1, 0.08 }, field = { 0.11, 0.12, 0.145 }, text = { 0.92, 0.93, 0.95 }, dim = { 0.6, 0.62, 0.67 },
}
local function Accent()
    local E = _G.EllesmereUI
    if E and type(E.GetAccentColor) == "function" then
        local ok, r, g, b = pcall(E.GetAccentColor)
        if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then return r, g, b end
    end
    return 0.54, 0.36, 1
end
local function FontPath()
    local E = _G.EllesmereUI
    if E and type(E.GetFontPath) == "function" then
        local ok, path = pcall(E.GetFontPath)
        if ok and type(path) == "string" and path ~= "" then return path end
    end
    return STANDARD_TEXT_FONT
end

----------------------------------------------------------------------
-- Kit: the few widgets every page is made of
----------------------------------------------------------------------
local Kit = {}
ns.OptionsRefresh = ns.OptionsRefresh or function() end

local function Fill(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetTexture(WHITE)
    t:SetVertexColor(r, g, b, a or 1)
    return t
end
local function Border(f, r, g, b, a)
    local t = {}
    for i = 1, 4 do t[i] = Fill(f, "BORDER", r, g, b, a) end
    t[1]:SetPoint("TOPLEFT"); t[1]:SetPoint("TOPRIGHT"); t[1]:SetHeight(1)
    t[2]:SetPoint("BOTTOMLEFT"); t[2]:SetPoint("BOTTOMRIGHT"); t[2]:SetHeight(1)
    t[3]:SetPoint("TOPLEFT"); t[3]:SetPoint("BOTTOMLEFT"); t[3]:SetWidth(1)
    t[4]:SetPoint("TOPRIGHT"); t[4]:SetPoint("BOTTOMRIGHT"); t[4]:SetWidth(1)
    f.border = t
    return t
end
local function BorderColor(f, r, g, b, a)
    for _, t in ipairs(f.border or {}) do t:SetVertexColor(r, g, b, a or 1) end
end
local function Label(parent, size, text, col)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    if not fs:SetFont(FontPath(), size or 12, "") then fs:SetFont(STANDARD_TEXT_FONT, size or 12, "") end
    col = col or C.text
    fs:SetTextColor(col[1], col[2], col[3])
    fs:SetJustifyH("LEFT")
    if text then fs:SetText(text) end
    return fs
end
local function Tip(frame, title, text)
    frame:HookScript("OnEnter", function(self)
        local body = type(text) == "function" and text() or text
        if not body or body == "" or not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        if title and title ~= "" then GameTooltip:AddLine(title, 1, 1, 1) end
        GameTooltip:AddLine(body, 0.82, 0.84, 0.88, true)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

-- A flat button
function Kit.Button(parent, text, w, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w or 90, 22)
    b.bg = Fill(b, "BACKGROUND", C.field[1], C.field[2], C.field[3], 1)
    b.bg:SetAllPoints()
    Border(b, 1, 1, 1, 0.12)
    b.label = Label(b, 12, text)
    b.label:SetPoint("CENTER")
    b.label:SetJustifyH("CENTER")
    b:SetScript("OnEnter", function(self) local r, g, bl = Accent() BorderColor(self, r, g, bl, 0.9) end)
    b:SetScript("OnLeave", function(self) BorderColor(self, 1, 1, 1, 0.12) end)
    if onClick then b:SetScript("OnClick", onClick) end
    b.SetLabel = function(self, t) self.label:SetText(t) end
    return b
end

-- The one shared dropdown list
local menu
local function Menu(owner)
    if menu then return menu end
    -- (not a child of the page: a scrolling area clips everything inside it)
    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:SetAllPoints(UIParent)
    catcher:Hide()
    menu = CreateFrame("Frame", nil, catcher)
    menu.catcher = catcher
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetFrameLevel(catcher:GetFrameLevel() + 5)
    menu.bg = Fill(menu, "BACKGROUND", 0.07, 0.075, 0.095, 0.98)
    menu.bg:SetAllPoints()
    Border(menu, 1, 1, 1, 0.18)
    menu.rows = {}
    menu.VISIBLE = 14
    menu.offset = 0
    menu:EnableMouseWheel(true)
    catcher:SetScript("OnClick", function() catcher:Hide() end)
    catcher:SetScript("OnHide", function() menu.owner = nil end)
    function menu:Draw()
        local items = self.items or {}
        local shown = math.min(#items, self.VISIBLE)
        self.offset = math.max(0, math.min(self.offset, #items - shown))
        local ar, ag, ab = Accent()
        for i = 1, math.max(shown, #self.rows) do
            local row = self.rows[i]
            if i <= shown then
                if not row then
                    row = CreateFrame("Button", nil, self)
                    row:SetHeight(20)
                    row.hl = Fill(row, "BACKGROUND", 1, 1, 1, 0)
                    row.hl:SetAllPoints()
                    row.text = Label(row, 12)
                    row.text:SetPoint("LEFT", 8, 0)
                    row.text:SetPoint("RIGHT", -8, 0)
                    row:SetScript("OnEnter", function(r) r.hl:SetVertexColor(1, 1, 1, 0.08) end)
                    row:SetScript("OnLeave", function(r) r.hl:SetVertexColor(1, 1, 1, 0) end)
                    row:SetScript("OnClick", function(r)
                        local pick = menu.onPick
                        menu.catcher:Hide()
                        if pick and r.value ~= nil then pick(r.value) end
                    end)
                    self.rows[i] = row
                end
                local it = items[i + self.offset]
                row.value = it[1]
                row.text:SetText(it[2])
                if it[1] == self.current then row.text:SetTextColor(ar, ag, ab) else row.text:SetTextColor(C.text[1], C.text[2], C.text[3]) end
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 20)
                row:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * 20)
                row:Show()
            elseif row then
                row:Hide()
            end
        end
        self:SetHeight(shown * 20 + 2)
        self.more:SetShown(#items > shown)
        if #items > shown then
            self.more:SetText(("%d-%d of %d (scroll)"):format(self.offset + 1, self.offset + shown, #items))
        end
    end
    menu.more = Label(menu, 10, "", C.dim)
    menu.more:SetPoint("TOPRIGHT", menu, "BOTTOMRIGHT", -2, -2)
    menu:SetScript("OnMouseWheel", function(self, d)
        self.offset = self.offset - d * 3
        self:Draw()
    end)
    return menu
end
function Kit.OpenMenu(button, items, current, onPick)
    local m = Menu(button:GetParent())
    if m.owner == button then m.catcher:Hide() return end
    m.owner, m.items, m.current, m.onPick = button, items, current, onPick
    m.offset = 0
    for i, it in ipairs(items) do if it[1] == current then m.offset = math.max(0, i - 7) end end
    m:ClearAllPoints()
    m:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
    m:SetWidth(math.max(button:GetWidth() or 160, 190))
    m.catcher:Show()
    m:Draw()
end
function Kit.CloseMenu() if menu then menu.catcher:Hide() end end

-- One half of a row. spec.type: toggle | slider | dropdown | colorpicker |
-- labeledButton | blank. Common: text, tooltip, getValue, setValue, disabled (a
-- function: true greys it out), disabledTooltip (why).
local CONTROL_W = 150
function Kit.Half(parent, spec, onChange)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(HALF_W - 12, ROW_H)
    f.spec = spec
    if spec.type == "blank" then f.Refresh = function() end return f end
    f:EnableMouse(true)
    local label = Label(f, 12, spec.text)
    label:SetPoint("LEFT", 8, 0)
    -- (the label gets what the control leaves: about 6 px a letter at this size)
    local cw = (spec.type == "toggle" or spec.type == "colorpicker") and 36 or (spec.type == "labeledButton" and (spec.width or 110) or CONTROL_W)
    label:SetWidth(HALF_W - 12 - cw - 24)
    f.labelW = HALF_W - 12 - cw - 24
    label:SetWordWrap(false)
    f.label = label
    local function changed() if onChange then onChange() end end
    local function off() return spec.disabled and spec.disabled() and true or false end
    Tip(f, spec.text, function()
        if off() then return (spec.disabledTooltip or "Not available right now.") end
        return spec.tooltip
    end)
    local refresh

    if spec.type == "toggle" then
        local sw = CreateFrame("Button", nil, f)
        sw:SetSize(36, 16)
        sw:SetPoint("RIGHT", -8, 0)
        sw.track = Fill(sw, "BACKGROUND", C.field[1], C.field[2], C.field[3], 1)
        sw.track:SetAllPoints()
        Border(sw, 1, 1, 1, 0.14)
        sw.knob = Fill(sw, "ARTWORK", 0.75, 0.77, 0.8, 1)
        sw.knob:SetSize(14, 12)
        refresh = function()
            local on = spec.getValue() and true or false
            sw.knob:ClearAllPoints()
            if on then
                local r, g, b = Accent()
                sw.track:SetVertexColor(r * 0.55, g * 0.55, b * 0.55, 1)
                sw.knob:SetVertexColor(r, g, b, 1)
                sw.knob:SetPoint("RIGHT", -2, 0)
            else
                sw.track:SetVertexColor(C.field[1], C.field[2], C.field[3], 1)
                sw.knob:SetVertexColor(0.5, 0.52, 0.56, 1)
                sw.knob:SetPoint("LEFT", 2, 0)
            end
            f.value = on
        end
        local function click()
            if off() then return end
            spec.setValue(not (spec.getValue() and true or false))
            changed()
        end
        sw:SetScript("OnClick", click)
        f:SetScript("OnMouseUp", click)
        f.Click = click
        f.control = sw
    elseif spec.type == "slider" then
        local box = CreateFrame("EditBox", nil, f)
        box:SetSize(44, 20)
        box:SetPoint("RIGHT", -8, 0)
        box:SetAutoFocus(false)
        if not box:SetFont(FontPath(), 12, "") then box:SetFont(STANDARD_TEXT_FONT, 12, "") end
        box:SetJustifyH("CENTER")
        box:SetTextColor(C.text[1], C.text[2], C.text[3])
        box.bg = Fill(box, "BACKGROUND", C.field[1], C.field[2], C.field[3], 1)
        box.bg:SetAllPoints()
        Border(box, 1, 1, 1, 0.12)
        local s = CreateFrame("Slider", nil, f)
        s:SetOrientation("HORIZONTAL")
        s:EnableMouse(true)
        s:SetSize(CONTROL_W - 54, 14)
        s:SetPoint("RIGHT", box, "LEFT", -8, 0)
        s.track = Fill(s, "BACKGROUND", C.field[1], C.field[2], C.field[3], 1)
        s.track:SetPoint("LEFT"); s.track:SetPoint("RIGHT"); s.track:SetHeight(4)
        local thumb = s:CreateTexture(nil, "OVERLAY")
        thumb:SetTexture(WHITE)
        thumb:SetSize(8, 14)
        s:SetThumbTexture(thumb)
        s.thumb = thumb
        s:SetMinMaxValues(spec.min, spec.max)
        s:SetValueStep(spec.step or 1)
        if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
        local step = spec.step or 1
        local function snap(v)
            v = tonumber(v) or spec.min
            v = math.floor((v - spec.min) / step + 0.5) * step + spec.min
            return U.Clamp(math.floor(v * 1000 + 0.5) / 1000, spec.min, spec.max)
        end
        local setting
        local function set(v)
            if off() then return end
            v = snap(v)
            if v ~= f.value then spec.setValue(v) changed() end
        end
        f.Set = set
        refresh = function()
            local v = snap(spec.getValue() or spec.min)
            f.value = v
            setting = true
            s:SetValue(v)
            setting = false
            if not box:HasFocus() then box:SetText(tostring(v)) end
            local r, g, b = Accent()
            thumb:SetVertexColor(r, g, b, 1)
        end
        s:SetScript("OnValueChanged", function(_, v) if not setting then set(v) end end)
        s:EnableMouseWheel(false)
        box:SetScript("OnEnterPressed", function(self) set(self:GetText()) self:ClearFocus() end)
        box:SetScript("OnEscapePressed", function(self) self:ClearFocus() refresh() end)
        box:SetScript("OnEditFocusLost", function() refresh() end)
        f.control, f.box = s, box
    elseif spec.type == "dropdown" then
        local d = Kit.Button(f, "", CONTROL_W)
        d:SetPoint("RIGHT", -8, 0)
        d.label:ClearAllPoints()
        d.label:SetPoint("LEFT", 8, 0)
        d.label:SetPoint("RIGHT", -18, 0)
        d.label:SetJustifyH("LEFT")
        d.label:SetWordWrap(false)
        local arrow = Label(d, 10, "v", C.dim)
        arrow:SetPoint("RIGHT", -6, 0)
        local function items() return type(spec.items) == "function" and spec.items() or spec.items or {} end
        f.Items = items
        refresh = function()
            local cur, txt = spec.getValue(), nil
            for _, it in ipairs(items()) do if it[1] == cur then txt = it[2] end end
            d.label:SetText(txt or "?")
            f.value = cur
        end
        local function pick(v)
            if off() then return end
            spec.setValue(v)
            changed()
        end
        f.Set = pick
        d:SetScript("OnClick", function(self)
            if off() then return end
            Kit.OpenMenu(self, items(), spec.getValue(), pick)
        end)
        f.control = d
    elseif spec.type == "colorpicker" then
        local sw = CreateFrame("Button", nil, f)
        sw:SetSize(36, 16)
        sw:SetPoint("RIGHT", -8, 0)
        sw:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        sw.fill = Fill(sw, "ARTWORK", 1, 1, 1, 1)
        sw.fill:SetAllPoints()
        Border(sw, 1, 1, 1, 0.3)
        refresh = function()
            local r, g, b = spec.getValue()
            sw.fill:SetVertexColor(r or 1, g or 1, b or 1, 1)
        end
        local function set(r, g, b)
            if off() then return end
            spec.setValue(r, g, b)
            changed()
        end
        f.Set = set
        sw:SetScript("OnClick", function(_, button)
            if off() then return end
            if button == "RightButton" then
                if spec.reset then spec.reset() changed() end
                return
            end
            local r, g, b = spec.getValue()
            local CPF = ColorPickerFrame
            if not CPF then return end
            local function apply() local nr, ng, nb = CPF:GetColorRGB() set(nr, ng, nb) end
            local function cancel() set(r, g, b) end
            if CPF.SetupColorPickerAndShow then
                CPF:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false, swatchFunc = apply, cancelFunc = cancel })
            else
                CPF.hasOpacity = false
                CPF.func, CPF.swatchFunc, CPF.cancelFunc = apply, apply, cancel
                CPF.previousValues = { r, g, b }
                if CPF.SetColorRGB then CPF:SetColorRGB(r, g, b) end
                if ShowUIPanel then ShowUIPanel(CPF) else CPF:Show() end
            end
        end)
        if spec.reset then
            local old = spec.tooltip
            spec.tooltip = (old and (old .. " ") or "") .. "Click: pick a colour. Right click: back to the default."
        end
        f.control = sw
    elseif spec.type == "labeledButton" then
        local btn = Kit.Button(f, spec.buttonText or "", spec.width or 110, function()
            if off() then return end
            spec.onClick()
            changed()
        end)
        btn:SetPoint("RIGHT", -8, 0)
        refresh = function() end
        f.Click = function() spec.onClick() changed() end
        f.control = btn
    end

    f.Refresh = function()
        if refresh then refresh() end
        local dis = off()
        f.off = dis
        f:SetAlpha(dis and 0.35 or 1)
        if f.control and f.control.EnableMouse then f.control:EnableMouse(not dis) end
        if f.box then f.box:EnableMouse(not dis) end
    end
    return f
end

-- A page builder: halves are queued and laid out two to a row; a header starts a section
local function Builder(parent, onChange)
    local b = { y = 0, queue = {}, halves = {}, n = 0 }
    function b.Flush()
        local q = b.queue
        b.queue = {}
        for i = 1, #q, 2 do
            b.n = b.n + 1
            local row = CreateFrame("Frame", nil, parent)
            row:SetSize(CONTENT_W, ROW_H)
            row:SetPoint("TOPLEFT", 0, b.y)
            if b.n % 2 == 1 then
                local band = Fill(row, "BACKGROUND", C.row[1], C.row[2], C.row[3], C.row[4])
                band:SetAllPoints()
            end
            for k = 0, 1 do
                local spec = q[i + k] or { type = "blank" }
                local h = Kit.Half(row, spec, onChange)
                h:SetPoint("LEFT", k * HALF_W + (k == 1 and 12 or 0), 0)
                b.halves[#b.halves + 1] = h
            end
            b.y = b.y - ROW_H
        end
    end
    function b.Header(text, tip)
        b.Flush()
        b.n = 0
        local h = CreateFrame("Frame", nil, parent)
        h:SetSize(CONTENT_W, HEAD_H)
        h:SetPoint("TOPLEFT", 0, b.y)
        local t = Label(h, 12, text)
        t:SetPoint("BOTTOMLEFT", 6, 8)
        local r, g, bl = Accent()
        t:SetTextColor(r, g, bl)
        local line = Fill(h, "ARTWORK", C.line[1], C.line[2], C.line[3], C.line[4])
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT", 0, 3)
        line:SetPoint("BOTTOMRIGHT", 0, 3)
        if tip then
            h:EnableMouse(true)
            local q = Label(h, 11, "(?)", C.dim)
            q:SetPoint("LEFT", t, "RIGHT", 6, 0)
            Tip(h, text, tip)
        end
        b.y = b.y - HEAD_H
    end
    function b.Add(half) b.queue[#b.queue + 1] = half return half end
    function b.Height() b.Flush() return math.abs(b.y) + 12 end
    return b
end

----------------------------------------------------------------------
-- The pages: names, groups and lists
----------------------------------------------------------------------
-- Plain names for the sidebar tabs (spell names are not always loaded this early)
local NAMES = {
    heatingUp = "Heating Up", clearcasting = "Clearcasting", missileBarrage = "Missile Barrage",
    fingersOfFrost = "Fingers of Frost", presenceOfMind = "Presence of Mind",
    scorch = "Scorch", wintersChill = "Winter's Chill", arcaneBlast = "Arcane Blast",
    fireBlast = "Fire Blast", cdPresenceOfMind = "Presence of Mind", cdArcanePower = "Arcane Power",
    cdCombustion = "Combustion", cdCounterspell = "Counterspell",
    remArmor = "Armor", remIntellect = "Intellect",
    shIceBarrier = "Ice Barrier", shManaShield = "Mana Shield", shFireWard = "Fire Ward", shFrostWard = "Frost Ward",
}
local function NameOf(p) return NAMES[p.key] or p.label or p.key end

-- The groups of the sidebar, in order
local GROUPS = {
    { key = "Procs", title = "Procs", kind = "proc", description = "Shown while the buff is up: Heating Up, Clearcasting, Missile Barrage, Fingers of Frost, Presence of Mind." },
    { key = "Stacks", title = "Stacks", kind = "stacks", description = "Stacks with their time left: Scorch and Winter's Chill on your target, Arcane Blast on you." },
    { key = "Cooldowns", title = "Cooldowns", kind = "spellcd", description = "A warning before a spell is ready and a burst when it is." },
    { key = "Shields", title = "Shields", kind = "shield", description = "Absorb shields that drain as they soak damage." },
    { key = "Reminders", title = "Reminders", kind = "reminder", description = "Out of combat, when a buff is missing." },
}

local function AlertsOf(kind)
    local out = {}
    if kind == "shield" then
        for _, d in ipairs(ns.Shields.DEFS) do out[#out + 1] = d end
    else
        for _, p in ipairs(ns.PROCS) do if p.kind == kind then out[#out + 1] = p end end
    end
    return out
end

----------------------------------------------------------------------
-- Lists (always dropdowns)
----------------------------------------------------------------------
local RINGS = { { "default", "Default" }, { "arcane", "Arcane" }, { "fire", "Fire" }, { "frost", "Frost" }, { "gold", "Gold" }, { "none", "None (icon only)" } }
local STYLES = { { "full", "Full (everything moves)" }, { "calm", "Calm (stands still)" } }
local STYLES_STACKS = { { "full", "Full (everything moves)" }, { "calm", "Calm (stands still)" }, { "dots", "Stacks only" } }
local STACK_SHOW = { { "full", "Full" }, { "calm", "Calm" }, { "dots", "Stacks only" }, { "hidden", "Hidden" } }
local MARKS = { { "dot", "Dots" }, { "square", "Squares" }, { "diamond", "Diamonds" }, { "bar", "Bar" }, { "arc", "Arc" },
    { "flame", "Flames" }, { "ice", "Ice" }, { "ember", "Embers" }, { "spark", "Sparks" }, { "snow", "Snowflakes" } }
local GROW = { { "right", "Right" }, { "left", "Left" }, { "up", "Up" }, { "down", "Down" } }
local GROW_ARC = { { "right", "Right side, fills up" }, { "left", "Left side, fills up" }, { "down", "Right side, fills down" }, { "up", "Left side, fills down" } }
local STRIP_SHAPES = { { "off", "None" }, { "line", "Line" }, { "bar", "Bar" }, { "arcL", "Arc, left" }, { "arcR", "Arc, right" }, { "arcBoth", "Arcs, both sides" } }
local STRIP_SIDE = { { "under", "Under, lying" }, { "right", "Right side, upright" }, { "left", "Left side, upright" } }
local STRIP_DESIGNS = { { "plain", "Plain" }, { "soft", "Soft (glossy)" }, { "stripes", "Stripes" } }
local STRIP_LINES = { { 0, "None" }, { 4, "4 sections" }, { 5, "5 sections" }, { 10, "10 sections" } }
local STRIP_WAY = { { "drain", "Drains" }, { "drainRev", "Drains, other way round" }, { "fill", "Fills up" }, { "fillRev", "Fills up, other way round" } }
local SHIELD_LOOK = { { "art", "Shield art" }, { "bar", "Bar" }, { "barUp", "Bar, upright" } }

local function SoundList()
    local items = {}
    for _, s in ipairs(ns.SOUNDS) do
        items[#items + 1] = { s.key, s.group and (s.group .. ": " .. s.name) or s.name }
    end
    return items
end

local function Pct(v) return math.floor((v or 1) * 100 + 0.5) end

local KIND_TEXT = {
    proc = "Proc: shows while the buff is up.",
    stacks = "Stacks: a mark per stack, the time left, and what each stack does.",
    spellcd = "Cooldown: a warning before it is ready, a burst when it is.",
    reminder = "Reminder: out of combat, when the buff is missing.",
    shield = "Shield: drains as it absorbs, with the amount and the time left.",
}

local function Flag(p, name)
    local v = ns.Cfg(p.key)[name]
    if v == nil then v = p[name] end
    if v == nil then v = ns.db[name] end
    if v == nil and (name == "showOnCd" or name == "showReady" or name == "icon") then v = true end
    return v and true or false
end

local COPY = { "icon", "labels", "timers", "timerNumbers", "wings", "estimate", "bigCountdown", "gameDraw", "cdOutOfCombat", "autoSpec", "scale" }

-- which stack the "Each stack" section shows, per alert (this session only)
local stackPick = {}

----------------------------------------------------------------------
-- One alert
----------------------------------------------------------------------
local function BuildAlert(b, p)
    local key = p.key
    local function cfg() return ns.Cfg(key) end
    local function apply() ns.ApplyOne(p) ns.Tick() end
    local target = p.unit == "target"
    local RELOAD = target and " On the target a change needs a /reload out of a fight." or ""
    -- (every alert but a reminder has the time sections; one with no time to show has
    -- them greyed out with the reason)
    local hasTime = p.kind ~= "reminder"
    local timeless = p.kind == "proc" and not p.duration
    local secOff, secWhy
    local hasMarks = p.maxStacks and (p.kind == "stacks" or p.pips)

    -- greyed out while "Sounds only" is on: nothing is drawn then
    local function quiet() return cfg().soundOnly and true or false end
    local QUIET_WHY = "Sounds only is on for this alert: nothing is drawn."
    local function Half(h, noQuiet)
        if secOff then h.disabled, h.disabledTooltip = secOff, secWhy
        elseif not noQuiet and not h.disabled then h.disabled, h.disabledTooltip = quiet, QUIET_WHY end
        return b.Add(h)
    end
    local function Toggle(text, get, set, tip, noQuiet, dis, why)
        return Half({ type = "toggle", text = text, tooltip = tip, getValue = get, setValue = set, disabled = dis, disabledTooltip = why }, noQuiet)
    end
    local function Slider(text, lo, hi, step, get, set, tip, noQuiet, dis, why)
        return Half({ type = "slider", text = text, tooltip = tip, min = lo, max = hi, step = step, getValue = get, setValue = set,
            disabled = dis, disabledTooltip = why }, noQuiet)
    end
    local function Drop(text, items, get, set, tip, noQuiet, dis, why)
        return Half({ type = "dropdown", text = text, tooltip = tip, items = items, getValue = get, setValue = set,
            disabled = dis, disabledTooltip = why }, noQuiet)
    end
    local function Sound(text, get, set, tip)
        return Half({ type = "dropdown", text = text, tooltip = tip or "Picking one plays it.", items = SoundList,
            getValue = function() return get() or "none" end,
            setValue = function(v) set(v) ns.PlaySound(v, true, p) end }, true)
    end
    local function Colour(text, get, set, tip, noQuiet)
        return Half({ type = "colorpicker", text = text, tooltip = tip,
            getValue = function() local c = get() return c[1], c[2], c[3] end,
            setValue = function(r, g, bl) set({ r, g, bl }) end,
            reset = function() set(nil) end }, noQuiet)
    end
    local function Button(text, buttonText, onClick, tip)
        return b.Add({ type = "labeledButton", text = text, buttonText = buttonText, onClick = onClick, tooltip = tip })
    end

    ------------------------------------------------------------------
    b.Header("GENERAL", (not ns.Specced(p)) and "This alert is not in your current spec." or nil)
    Toggle("On", function() return cfg().enabled and true or false end,
        function(v) cfg().enabled = v and true or false apply() if ns.RefreshOptions then ns.RefreshOptions() end end, nil, true)
    Toggle("Follow my talents", function() return ns.Opt(key, "autoSpec") and true or false end,
        function(v) cfg().autoSpec = v and true or false apply() end,
        "On: shows only when you have its talent, so Fire and Frost each get their own alerts without ticking.", true,
        function() return not (p.talent or p.needs) end, "This alert does not depend on a talent.")
    Toggle("Sounds only", function() return cfg().soundOnly and true or false end,
        function(v) cfg().soundOnly = v or nil apply() ns.OptionsRefresh() end,
        "Draws nothing for this alert: no icon, rings, marks, texts or screen glow. Every sound still plays. While you move alerts it is shown so you can find it." .. RELOAD, true)
    Slider("Size (%)", 40, 250, 10, function() return Pct(cfg().scale) end, function(v) cfg().scale = v / 100 ns.ApplyOne(p) end)
    if p.kind ~= "stacks" and p.kind ~= "shield" then
        Sound(p.kind == "spellcd" and "Sound when ready" or "Sound", function() return cfg().sound end, function(v) cfg().sound = v end)
    end
    Colour("Colour", function() return ns.ColorOf(p) end, function(c) cfg().color = c apply() end)
    Button("Colours", "Back to default", function()
        local c = cfg()
        c.color, c.lowColor, c.lastColor, c.soonColor, c.activeColor = nil, nil, nil, nil, nil
        if c.fx then for _, fx in pairs(c.fx) do if type(fx) == "table" then fx.color = nil end end end
        apply() ns.OptionsRefresh()
    end, "Puts every colour of this alert back: its own, each stack's, the time colours.")

    ------------------------------------------------------------------
    b.Header("POSITION", "The Move button at the top shows only this alert so you can drag it. It snaps to the screen centre, the other alerts and the grid; hold Shift to place it freely.")
    Button("Place", "Reset", function()
        local c = cfg()
        c.x, c.y = p.defaults.x, p.defaults.y
        ns.ApplyOne(p) ns.OptionsRefresh()
    end, "Back to where this alert started.")
    b.Add({ type = "blank" })
    Slider("X", -1200, 1200, 1, function() return math.floor((cfg().x or 0) + 0.5) end, function(v) cfg().x = v ns.ApplyOne(p) end, nil, true)
    Slider("Y", -700, 700, 1, function() return math.floor((cfg().y or 0) + 0.5) end, function(v) cfg().y = v ns.ApplyOne(p) end, nil, true)

    ------------------------------------------------------------------
    if p.kind == "proc" or p.kind == "stacks" or p.kind == "spellcd" then
        b.Header("LOOK")
        Drop("Rings", RINGS, function() return cfg().look or "default" end,
            function(v) cfg().look = v ~= "default" and v or nil apply() end,
            "The rings and glow around the icon. None: only the icon and the marks." .. (p.maxStacks and " Each stack can pick its own below." or "") ..
            (target and " In a fight the game draws this one: only this whole-alert choice counts there." .. RELOAD or ""))
        Drop("Style", p.maxStacks and STYLES_STACKS or STYLES, function() return cfg().style or "full" end,
            function(v) cfg().style = v ~= "full" and v or nil apply() end,
            "Full: everything moves. Calm: the art stands still." .. (p.maxStacks and " Stacks only: just the stack marks." or "") .. RELOAD,
            nil, p.kind == "spellcd" and function() return true end or nil, "A cooldown has one style. Animation speed 0 makes it stand still.")
        Slider("Animation speed (%)", 0, 200, 10, function() return Pct(cfg().animSpeed) end,
            function(v) cfg().animSpeed = v / 100 ns.ApplyOne(p) end, "0 = nothing moves.")
        Slider("Brightness (%)", 10, 100, 10, function() return Pct(ns.Bright(p)) end, function(v) cfg().bright = v / 100 apply() end,
            "How bright the rings, glow and embers are (the icon, texts and marks stay clear). Fire starts at 60%.")
        Slider("Screen glow (%)", 10, 100, 10, function() return Pct(ns.EdgeBright(p)) end, function(v) cfg().edgeBright = v / 100 end,
            "How strong the glow on the edges of your screen is.")
    elseif p.kind == "shield" then
        b.Header("LOOK")
        Drop("Look", SHIELD_LOOK, function() return cfg().shLook or "art" end,
            function(v) cfg().shLook = v ~= "art" and v or nil apply() ns.OptionsRefresh() end,
            "Bar: a plain straight bar that drains as the shield absorbs, with the amount and the time left.")
        local function notBar() return (cfg().shLook or "art") == "art" end
        Drop("Shield art", ns.Shields.ART_LIST, function() return ns.Shields.ArtKey(p) end,
            function(v) cfg().shArt = v apply() end,
            "Which of our shield pictures this shield uses, and on which side it curves. Every shield can use every picture.", nil,
            function() return not notBar() end, "Only for the Shield art look.")
        Slider("Bar length", 30, 400, 10, function() return cfg().barW or 120 end, function(v) cfg().barW = v apply() end, nil, nil, notBar, "Only for the Bar looks.")
        Slider("Bar thickness", 3, 60, 1, function() return cfg().barH or 12 end, function(v) cfg().barH = v apply() end, nil, nil, notBar, "Only for the Bar looks.")
    end

    ------------------------------------------------------------------
    if hasMarks then
        b.Header("STACK MARKS", "How the stacks are drawn. For a minimal alert set Style to Stacks only." .. RELOAD)
        Drop("Marks", MARKS, function() return cfg().pipShape or "dot" end,
            function(v) cfg().pipShape = v ~= "dot" and v or nil apply() end,
            "Bar: one section per stack that fills up. Arc: a curved arc beside the icon, a slice per stack.")
        Drop("Grow", function() return cfg().pipShape == "arc" and GROW_ARC or GROW end, function() return cfg().pipDir or "right" end,
            function(v) cfg().pipDir = v ~= "right" and v or nil apply() end,
            "Which way the marks grow. For an Arc: the side of the icon it sits on, and whether it fills from the bottom up or from the top down.")
        Slider("Marks size (%)", 50, 250, 10, function() return Pct(cfg().pipSize) end,
            function(v) cfg().pipSize = (v ~= 100) and v / 100 or nil apply() end)
        Toggle("Each one bigger", function() return cfg().pipGrow and true or false end, function(v) cfg().pipGrow = v or nil apply() end,
            "Each mark a bit bigger than the one before.")
        Slider("Goal", 0, p.maxStacks, 1, function() return cfg().goal or 0 end,
            function(v) cfg().goal = (v and v > 0) and v or nil apply() end,
            "0 = off. How many stacks you want. Only that many marks are drawn (1 = a single section). More stacks than that: the marks turn red with +1, +2.")
        if p.kind == "stacks" then
            Sound("Sound over the goal", function() return cfg().goalSound or "alarm" end, function(v) cfg().goalSound = v end)
        end
    end

    ------------------------------------------------------------------
    b.Header("TEXTS AND ICON")
    local function Tick(name, text, tip, dis, why)
        Toggle(text, function() return Flag(p, name) end, function(v) cfg()[name] = v and true or false apply() end, tip, nil, dis, why)
    end
    if p.kind ~= "shield" then
        Tick("icon", "Icon", "The spell icon. Off: only the effects, marks and texts.")
        Tick("labels", "Label", p.kind == "spellcd" and "The READY word." or "The short text under the alert.")
    end
    if p.kind ~= "reminder" then
        Tick("timers", "Time left", "The seconds left as a number, and the sweep on the icon." .. RELOAD)
    end
    if p.kind == "proc" then
        Tick("timerNumbers", "Numbers on the timer", "Off: only the ring sweeping round the icon.")
        Tick("wings", "Side wings", nil, p.small and function() return true end or nil, "This alert is a small one: no wings.")
        Tick("estimate", "Estimated timer in combat", "When the real time left can't be read, count down the usual duration from when it was seen.")
    elseif p.kind == "stacks" then
        Tick("bigCountdown", "Big red countdown", "The last seconds as a big red number on the icon, in place of the normal time." .. RELOAD)
        Tick("gameDraw", "Game draws target stacks",
            "Scorch and Winter's Chill on your target are hidden from addons in combat. On: the game draws their real marks and time with our art. Off: counted from your casts. Needs a /reload.",
            (not target) and function() return true end or nil, "Only for stacks on your target.")
    elseif p.kind == "spellcd" then
        Tick("showOnCd", "Show while on cooldown", "Off: hidden while on cooldown, except its warning seconds.")
        Tick("showReady", "Show while ready in combat")
        Tick("cdOutOfCombat", "Also out of combat")
    end
    if p.kind ~= "shield" then
        Slider("Numbers size (%)", 50, 150, 10, function() return Pct(cfg().numSize) end,
            function(v) cfg().numSize = (v ~= 100) and v / 100 or nil ns.ApplyOne(p) end, "The numbers on the icon." .. RELOAD)
        Slider("Numbers X", -10, 10, 1, function() return cfg().numX or 0 end, function(v) cfg().numX = (v ~= 0) and v or nil ns.ApplyOne(p) end,
            "Nudges the numbers on the icon: some fonts draw digits a little off the middle." .. RELOAD)
        Slider("Numbers Y", -10, 10, 1, function() return cfg().numY or 0 end, function(v) cfg().numY = (v ~= 0) and v or nil ns.ApplyOne(p) end, RELOAD ~= "" and RELOAD or nil)
    end

    ------------------------------------------------------------------
    if hasTime then
        if timeless then secOff, secWhy = function() return true end, "This proc has no fixed time: it lasts until you use it." end
        if p.kind == "spellcd" then
            b.Header("BEFORE IT IS READY")
            Slider("Warn at (sec)", 0, 30, 1, function() return ns.Stacks.TickAt(p) or 0 end, function(v) cfg().tickAt = v end, "0 = off.", true)
            Sound("Warning sound", function() return cfg().tickSound or p.tickSound or "tick" end, function(v) cfg().tickSound = v end)
            Colour("Number colour while warning", function() return ns.Stacks.SoonColor(p) end, function(c) cfg().soonColor = c end,
                "The colour of the countdown number from the Warn at time until it is ready.")
        else
            b.Header("RUNNING OUT", p.kind == "proc" and "For a proc this needs the real time left, which the game often hides in a fight." or nil)
            Slider("Warn at (sec)", 0, 20, 1, function() return ns.WarnAt(p) end, function(v) cfg().warnAt = v ns.ApplyOne(p) end, "0 = off." .. RELOAD, true)
            Sound("Warning sound", function() return ns.WarnSound(p) end, function(v) cfg().warnSound = v end)
            Toggle("Screen glow while warning", function() return cfg().warnGlow and true or false end, function(v) cfg().warnGlow = v or nil end)
        end

        b.Header("TIME BAR", "The time left as something that drains: a line, a bar, or an arc beside the icon. Arcs, both sides: an arc on the left and one on the right that both drain; with stacks the left arc is the first stack and the right arc the second (empty until you have two; when the game hides the stack number in a fight, only the left arc runs). Bar and arc stack marks take the same design." ..
            (p.kind == "shield" and " Shields are arcs already, so Arc here draws the line." or "") .. RELOAD)
        local function noStrip() return not cfg().timeStrip end
        local NOSTRIP = "Pick a shape first."
        Drop("Shape", STRIP_SHAPES, function()
            local v = cfg().timeStrip
            if not v then return "off" end
            return v == true and "line" or v
        end, function(v)
            if v == "off" then cfg().timeStrip = nil elseif v == "line" then cfg().timeStrip = true else cfg().timeStrip = v end
            apply() ns.OptionsRefresh()
        end)
        Drop("Position", STRIP_SIDE, function() return cfg().stripSide or "under" end,
            function(v) cfg().stripSide = v ~= "under" and v or nil apply() end,
            "A line or bar lies under the alert, or stands upright on its left or right side.", nil,
            function() local v = cfg().timeStrip return (not v) or U.StripIsArc(v) end, "For a line or a bar. An arc has its own sides: pick it in Shape.")
        Drop("Design", STRIP_DESIGNS, function() return cfg().stripTex or "plain" end,
            function(v) cfg().stripTex = v ~= "plain" and v or nil apply() end, "The fill of the bar or arc, and of bar and arc stack marks.")
        Slider("Length (%)", 50, 300, 25, function() return Pct(cfg().stripLenK) end,
            function(v) cfg().stripLenK = (v ~= 100) and v / 100 or nil apply() end, "On an arc: its height.", nil, noStrip, NOSTRIP)
        Slider("Thickness (%)", 50, 300, 25, function() return Pct(cfg().stripThickK) end,
            function(v) cfg().stripThickK = (v ~= 100) and v / 100 or nil apply() end, "On an arc: its width.", nil, noStrip, NOSTRIP)
        Drop("Section lines", STRIP_LINES, function() return cfg().stripLines or 0 end,
            function(v) cfg().stripLines = (v ~= 0) and v or nil apply() end, "Cuts it into equal sections with gaps between them, like the shield arcs.", nil, noStrip, NOSTRIP)
        Drop("Direction", STRIP_WAY, function()
            local c = cfg()
            return (c.stripFill and "fill" or "drain") .. (c.stripRev and "Rev" or "")
        end, function(v)
            local c = cfg()
            c.stripFill = (v == "fill" or v == "fillRev") or nil
            c.stripRev = (v == "drainRev" or v == "fillRev") or nil
            apply()
        end, "Drains as the time runs out, or fills up as it passes; from either end.", nil, noStrip, NOSTRIP)

        b.Header("COLOUR BY TIME LEFT", "The stack marks, the time bar and the time number change colour together as the time runs out." ..
            (target and (p.refresh and " On the target the game hides the time in a fight, so it is counted from your own casts."
                or " On the target the game hides the time in a fight and this one can't be counted from your casts, so the colours only change out of a fight.") or "") ..
            (p.kind == "proc" and " In a fight a proc's time is often only known near its end, so a change may come late." or ""))
        local function noTc() return not cfg().timeColor end
        local NOTC = "Turn on Colour by time left first."
        Toggle("Colour by time left", function() return cfg().timeColor and true or false end,
            function(v) cfg().timeColor = v or nil apply() ns.OptionsRefresh() end)
        b.Add({ type = "blank" })
        Slider("First change (sec)", 0, 60, 1, function() return cfg().lowAt or 10 end, function(v) cfg().lowAt = v ns.Tick() end, "0 = off.", nil, noTc, NOTC)
        Colour("First colour", function() return cfg().lowColor or { 1, 0.85, 0.2 } end, function(c) cfg().lowColor = c ns.Tick() end)
        Slider("Second change (sec)", 0, 60, 1, function() return cfg().lastAt or ns.WarnAt(p) end, function(v) cfg().lastAt = v ns.Tick() end,
            "0 = off. It starts at your Warn at time until you change it.", nil, noTc, NOTC)
        Colour("Second colour", function() return cfg().lastColor or { 1, 0.2, 0.15 } end, function(c) cfg().lastColor = c ns.Tick() end)
    end

    secOff, secWhy = nil, nil

    ------------------------------------------------------------------
    if p.maxStacks then
        b.Header("EACH STACK", "Pick a stack, then set what happens when you reach it." ..
            (target and " On the target, in a fight, the game draws the alert: Icon, Marks and Texts only count there when every stack has them off, after a /reload." or ""))
        local function n() return math.min(stackPick[key] or p.maxStacks, p.maxStacks) end
        local items = {}
        for i = 1, p.maxStacks do items[i] = { i, i == p.maxStacks and ("Stack %d (full)"):format(i) or ("Stack %d"):format(i) } end
        Drop("Stack", items, n, function(v) stackPick[key] = v ns.OptionsRefresh() end, "Which stack the settings below are for.", true)
        Button("See it", "Preview", function() ns.PreviewStack(key, n()) end, "Shows the alert at this stack.")
        Drop("Show", STACK_SHOW, function()
            local fx = ns.Fx(p, n())
            if fx.hide then return "hidden" end
            return fx.style or "full"
        end, function(v)
            ns.SetFx(key, n(), "hide", v == "hidden" or nil)
            ns.SetFx(key, n(), "style", v ~= "hidden" and v or nil)
            apply()
        end, "Full: everything moves. Calm: the art stands still. Stacks only: just the stack marks. Hidden: nothing on the alert (sounds and the screen glow still work).")
        Drop("Rings", RINGS, function() return ns.Fx(p, n()).look or "default" end,
            function(v) ns.SetFx(key, n(), "look", v ~= "default" and v or nil) apply() end)
        Sound("Sound when reached", function() return ns.Fx(p, n()).sound or "none" end, function(v) ns.SetFx(key, n(), "sound", v) end)
        Colour("Colour", function() return ns.ColorOf(p, n()) end, function(c) ns.SetFx(key, n(), "color", c) apply() end)
        Toggle("Screen glow", function() return ns.Fx(p, n()).glow and true or false end, function(v) ns.SetFx(key, n(), "glow", v) end,
            "The edges of your screen glow in this stack's colour while you are at it. Works with the icon hidden too.")
        Toggle("Icon", function() return not ns.Fx(p, n()).noIcon end, function(v) ns.SetFx(key, n(), "noIcon", (not v) or nil) apply() end,
            "Off: the spell icon is hidden at this stack.")
        Toggle("Marks", function() return not ns.Fx(p, n()).noMarks end, function(v) ns.SetFx(key, n(), "noMarks", (not v) or nil) apply() end,
            "Off: the stack marks are hidden at this stack: only the icon and the texts stay.")
        Toggle("Texts", function() return not ns.Fx(p, n()).quiet end, function(v) ns.SetFx(key, n(), "noText", not v) apply() end,
            "The label and the numbers at this stack. Hiding the icon keeps them; turn this off to hide them too.")
    end

    ------------------------------------------------------------------
    if p.act then
        b.Header("WHILE ACTIVE", "What the alert looks like while the spell's effect is running.")
        Toggle(p.activeStacks and "Show it while active, with its stacks" or (p.activeFor and "Show it while active, with the time left" or "Show it while active"),
            function() return cfg().activeShow ~= false end, function(v) cfg().activeShow = (not v) and false or nil ns.Tick() end)
        Toggle("Screen glow", function() return cfg().activeGlow and true or false end, function(v) cfg().activeGlow = v or nil end)
        Drop("Rings", RINGS, function() return cfg().activeLook or "default" end, function(v) cfg().activeLook = v ~= "default" and v or nil end)
        Drop("Style", STYLES, function() return cfg().activeStyle or "full" end, function(v) cfg().activeStyle = v ~= "full" and v or nil end)
        Colour("Colour", function() return cfg().activeColor or ns.ColorOf(p) end, function(c) cfg().activeColor = c end)
        b.Add({ type = "blank" })
        Sound("Sound when it starts", function() return cfg().activeSound or p.activeSound or "none" end, function(v) cfg().activeSound = v end)
        Sound("Sound when it ends", function() return cfg().activeEndSound or "none" end, function(v) cfg().activeEndSound = v end)
    end

    ------------------------------------------------------------------
    if p.kind == "shield" or (p.kind == "stacks" and target) then
        b.Header("MISSING")
        Toggle(p.kind == "shield" and "Show it empty in combat when it is down" or "Show it in combat when the target has none",
            function() return cfg().missing and true or false end, function(v) cfg().missing = v or nil ns.Tick() end)
        Sound("Sound", function() return cfg().missingSound or "none" end, function(v) cfg().missingSound = v end)
    end

    ------------------------------------------------------------------
    b.Header("COPY")
    Button("Texts, timers, size to all alerts", "Copy", function()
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
    end, "Copies icon, label, time left, numbers, wings, estimate, countdown, game drawing, out of combat, Follow my talents and size. Not colours or sounds.")
end

----------------------------------------------------------------------
-- General
----------------------------------------------------------------------
local function BuildGeneral(b)
    local db = ns.db
    local function T(text, name, tip, after)
        b.Add({ type = "toggle", text = text, tooltip = tip, getValue = function() return db[name] and true or false end,
            setValue = function(v) db[name] = v and true or false if after then after(v) end end })
    end
    b.Header("GENERAL")
    T("Sounds", "sound", "Every sound of the addon on or off. Off: only Test plays them.")
    T("Minimap button", "minimap", nil, function(v) ns.SetMinimap(v) end)
    b.Add({ type = "slider", text = "Size of all alerts (%)", min = 40, max = 250, step = 10,
        getValue = function() return Pct(db.scale) end, setValue = function(v) db.scale = v / 100 ns.ApplyAll() end })
    b.Add({ type = "dropdown", text = "Layer", tooltip = "How high the alerts are drawn. Low and Lowest keep them under the map, bags and every other window. While Move is on they come to the top so you can drag them.",
        items = { { "BACKGROUND", "Lowest" }, { "LOW", "Low (under windows)" }, { "MEDIUM", "Same as windows" }, { "HIGH", "Above windows" } },
        getValue = function() return db.strata or "LOW" end,
        setValue = function(v) db.strata = v ns.ApplyStrata() end })

    b.Header("MOVING ALERTS", "The Move button at the top shows every alert so you can drag them. Each alert's own page has a Move for that one alone.")
    b.Add({ type = "labeledButton", text = "All places", buttonText = "Reset", onClick = function() SlashCmdList.OKSMAGEAURAS("reset") end })
    b.Add({ type = "blank" })
    T("Snap when moving", "snap", "Alerts snap to the screen centre, the other alerts' lines and the grid (green lines show while you drag). Hold Shift to place freely.")
    T("Grid when moving", "grid", "A faint grid with the centre lines while Move is on.", function() if ns.unlocked then ns.ShowGuides(true) end end)

    b.Header("SPOKEN SOUNDS", "For the Say sounds that use the game's text to speech. The spoken spell names in the sound lists are our own recordings and need none of this.")
    local items = { { "default", "Game default" } }
    for _, v in ipairs(ns.Voices() or {}) do items[#items + 1] = { v.voiceID, tostring(v.name or v.voiceID) } end
    b.Add({ type = "dropdown", text = "Voice", items = items,
        getValue = function() if db.voice == nil then return "default" end return db.voice end,
        setValue = function(v) if v == "default" then db.voice = nil else db.voice = v end ns.Speak("Pyroblast", true) end })
    b.Add({ type = "slider", text = "Voice volume (%)", min = 0, max = 100, step = 10,
        getValue = function() return db.voiceVolume or 100 end, setValue = function(v) db.voiceVolume = v end })
    b.Add({ type = "slider", text = "Voice speed", min = -5, max = 5, step = 1,
        getValue = function() return db.voiceRate or 0 end, setValue = function(v) db.voiceRate = v end })

    b.Header("MORE", "Tip: switch on the game's Cooldown Manager and keep your procs in its Tracked Buffs: that is how procs and their real time are seen in combat. /oma status shows what works.")
    b.Add({ type = "labeledButton", text = "ForeverAuras pack", buttonText = "Import", onClick = function() ns.Pack.Import() end })
end

----------------------------------------------------------------------
-- The window
----------------------------------------------------------------------
local frame

local function Entries()
    local out = { { key = "_general", name = "General" } }
    for _, g in ipairs(GROUPS) do
        local first = true
        for _, p in ipairs(AlertsOf(g.kind)) do
            out[#out + 1] = { key = p.key, p = p, group = first and g.title or nil, kind = g.title }
            first = false
        end
    end
    return out
end

local function Build()
    local f = CreateFrame("Frame", "OKSMageAurasWindow", UIParent)
    f:SetSize(W, H)
    f:SetFrameStrata("DIALOG")
    f:SetPoint("CENTER")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    -- (fits on small screens)
    local sh = UIParent.GetHeight and UIParent:GetHeight()
    if type(sh) == "number" and sh > 0 and sh < H + 40 then f:SetScale((sh - 40) / H) end
    tinsert(UISpecialFrames, "OKSMageAurasWindow")
    local bg = Fill(f, "BACKGROUND", C.bg[1], C.bg[2], C.bg[3], 0.97)
    bg:SetAllPoints()
    Border(f, 0, 0, 0, 1)

    -- sidebar
    local side = CreateFrame("Frame", nil, f)
    side:SetPoint("TOPLEFT", 1, -1)
    side:SetPoint("BOTTOMLEFT", 1, 1)
    side:SetWidth(SIDE)
    local sbg = Fill(side, "BACKGROUND", C.side[1], C.side[2], C.side[3], 1)
    sbg:SetAllPoints()
    local ar, ag, ab = Accent()
    local brand = Label(side, 15, "OKS Mage Auras")
    brand:SetPoint("TOPLEFT", 14, -14)
    local ver = Label(side, 10, "", C.dim)
    ver:SetPoint("TOPLEFT", brand, "BOTTOMLEFT", 0, -3)
    local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local okV, v = pcall(function() return meta and meta(ADDON, "Version") end)
    ver:SetText((okV and v) and ("version " .. tostring(v)) or "")

    -- header of the page
    local head = CreateFrame("Frame", nil, f)
    head:SetPoint("TOPLEFT", SIDE + 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(58)
    local title = Label(head, 17, "")
    title:SetPoint("TOPLEFT", PAD, -12)
    local sub = Label(head, 11, "", C.dim)
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetWidth(CONTENT_W - 250)
    sub:SetWordWrap(false)
    local hline = Fill(head, "ARTWORK", C.line[1], C.line[2], C.line[3], C.line[4])
    hline:SetHeight(1)
    hline:SetPoint("BOTTOMLEFT", PAD, 0)
    hline:SetPoint("BOTTOMRIGHT", -PAD, 0)
    local close = Kit.Button(head, "X", 24, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -10, -10)
    -- the two actions every page has, always in the same place
    local move = Kit.Button(head, "Move", 76)
    move:SetPoint("RIGHT", close, "LEFT", -10, 0)
    local test = Kit.Button(head, "Test", 76)
    test:SetPoint("RIGHT", move, "LEFT", -6, 0)
    Tip(test, "Test", "Shows this alert for a few seconds with its sounds. On General: every alert.")
    Tip(move, "Move", "Shows this alert so you can drag it; click again to lock. On General: every alert.")
    f.test, f.move = test, move

    -- the page: a scrolling area
    local scroll = CreateFrame("ScrollFrame", nil, f)
    scroll:SetPoint("TOPLEFT", SIDE + 1 + PAD, -64)
    scroll:SetPoint("BOTTOMRIGHT", -PAD - 6, 34)
    scroll:EnableMouseWheel(true)
    local bar = Fill(f, "OVERLAY", 1, 1, 1, 0.18)
    bar:SetWidth(3)
    local function PlaceBar()
        local page = f.page
        local view = scroll:GetHeight() or 0
        local total = page and page.height or 0
        if total <= view or view <= 0 then bar:Hide() return end
        local pos = scroll:GetVerticalScroll() or 0
        local len = math.max(24, view * view / total)
        bar:SetHeight(len)
        bar:ClearAllPoints()
        bar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 8, -(view - len) * (pos / (total - view)))
        bar:Show()
    end
    scroll:SetScript("OnMouseWheel", function(self, d)
        local page = f.page
        if not page then return end
        local max = math.max(0, page.height - (self:GetHeight() or 0))
        self:SetVerticalScroll(U.Clamp((self:GetVerticalScroll() or 0) - d * 48, 0, max))
        Kit.CloseMenu()
        PlaceBar()
    end)

    -- footer: sounds off
    local foot = CreateFrame("Frame", nil, f)
    foot:SetPoint("BOTTOMLEFT", SIDE + 1 + PAD, 6)
    foot:SetPoint("BOTTOMRIGHT", -PAD, 6)
    foot:SetHeight(24)
    local footT = Label(foot, 12, "Sounds are off: only Test plays them, real alerts stay silent.", { 1, 0.4, 0.4 })
    footT:SetPoint("LEFT", 0, 0)
    local footB = Kit.Button(foot, "Turn on", 80, function() ns.db.sound = true ns.OptionsRefresh() end)
    footB:SetPoint("RIGHT", 0, 0)

    local entries = Entries()
    local pages, buttons = {}, {}
    f.pages, f.entries = pages, entries

    local function EntryOf(k) for _, e in ipairs(entries) do if e.key == k then return e end end end

    local function Refresh()
        foot:SetShown(not ns.db.sound)
        for _, b in ipairs(buttons) do b:Refresh() end
        local e = EntryOf(f.selected)
        if e then
            if e.p then
                title:SetText(NameOf(e.p))
                sub:SetText((KIND_TEXT[e.p.kind] or "") .. (ns.Specced(e.p) and "" or "  (not in your current spec)"))
                move:SetLabel((ns.unlocked and ns.moveOnly == e.key) and "Lock" or "Move")
                test:SetLabel("Test")
            else
                title:SetText("General")
                sub:SetText("Every alert has its own page on the left, with the same sections in the same order.")
                move:SetLabel(ns.unlocked and "Lock" or "Move all")
                test:SetLabel("Test all")
            end
        end
        if f.page then for _, h in ipairs(f.page.halves) do h.Refresh() end end
        PlaceBar()
    end
    f.Refresh = Refresh
    ns.OptionsRefresh = function() if frame and frame:IsShown() then Refresh() end end

    test:SetScript("OnClick", function()
        local e = EntryOf(f.selected)
        if e and e.p then ns.Test(8, e.key) else ns.Test(8) end
    end)
    move:SetScript("OnClick", function()
        local e = EntryOf(f.selected)
        if e and e.p then
            if ns.unlocked and ns.moveOnly == e.key then ns.SetUnlocked(false) else ns.SetUnlocked(true, e.key) end
        else
            ns.SetUnlocked(not ns.unlocked)
        end
        Refresh()
    end)

    local function Select(k)
        local e = EntryOf(k)
        if not e then return end
        Kit.CloseMenu()
        f.selected = k
        if not pages[k] then
            local page = CreateFrame("Frame", nil, scroll)
            page:SetSize(CONTENT_W, 10)
            local b = Builder(page, function() Refresh() end)
            if e.p then BuildAlert(b, e.p) else BuildGeneral(b) end
            page.height = b.Height()
            page.halves = b.halves
            page:SetHeight(page.height)
            pages[k] = page
        end
        for ek, pg in pairs(pages) do pg:SetShown(ek == k) end
        f.page = pages[k]
        scroll:SetScrollChild(f.page)
        scroll:SetVerticalScroll(0)
        Refresh()
    end
    f.Select = Select

    -- the list
    local y = -52
    for _, e in ipairs(entries) do
        if e.group then
            y = y - 8
            local h = Label(side, 10, e.group:upper(), C.dim)
            h:SetPoint("TOPLEFT", 14, y)
            y = y - 16
        end
        local b = CreateFrame("Button", nil, side)
        b:SetSize(SIDE, 22)
        b:SetPoint("TOPLEFT", 0, y)
        b.hl = Fill(b, "BACKGROUND", 1, 1, 1, 0)
        b.hl:SetAllPoints()
        b.mark = Fill(b, "ARTWORK", ar, ag, ab, 1)
        b.mark:SetWidth(3)
        b.mark:SetPoint("TOPLEFT"); b.mark:SetPoint("BOTTOMLEFT")
        b.text = Label(b, 12, "")
        b.text:SetPoint("LEFT", 14, 0)
        b.state = Label(b, 10, "", C.dim)
        b.state:SetPoint("RIGHT", -10, 0)
        b.Refresh = function()
            local on = not e.p or ns.Cfg(e.key).enabled
            local spec = not e.p or ns.Specced(e.p)
            b.text:SetText(e.p and NameOf(e.p) or e.name)
            if not on then b.text:SetTextColor(0.42, 0.44, 0.48)
            elseif not spec then b.text:SetTextColor(0.62, 0.58, 0.44)
            else b.text:SetTextColor(C.text[1], C.text[2], C.text[3]) end
            b.state:SetText((e.p and not on) and "off" or ((e.p and not spec) and "other spec" or ""))
            local sel = f.selected == e.key
            b.mark:SetShown(sel)
            b.hl:SetVertexColor(1, 1, 1, sel and 0.07 or 0)
        end
        b:SetScript("OnEnter", function() if f.selected ~= e.key then b.hl:SetVertexColor(1, 1, 1, 0.04) end end)
        b:SetScript("OnLeave", function() b:Refresh() end)
        b:SetScript("OnClick", function() Select(e.key) end)
        buttons[#buttons + 1] = b
        y = y - 22
    end
    f.listBottom = -y

    f:SetScript("OnShow", Refresh)
    f:SetScript("OnHide", function() Kit.CloseMenu() end)
    f:Hide()
    Select("_general")
    return f
end

-- /oma and the minimap button open this window; the older one is "/oma old"
local oldToggle = ns.ToggleOptions
ns.OldOptions = function() oldToggle() end
ns.ToggleOptions = function(key)
    frame = frame or Build()
    ns.optionsWindow = frame
    if key then
        frame:Show()
        frame.Select(key)
        return
    end
    frame:SetShown(not frame:IsShown())
end
ns.OptionsKit = Kit   -- (tests)
