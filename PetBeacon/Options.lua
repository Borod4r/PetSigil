-- PetBeacon: Native Options -> Addons configuration panel and embedded live preview stage
local _, PB = ...

local optionsPanel = nil
local optionsScrollFrame = nil
local optionsScrollChild = nil
local optionsScrollBar = nil
local optionsScrollThumb = nil
local controls = {}
local colorSwatches = {}
local previewStage = nil
local previewBeacon = nil
local previewMockPlate = nil
local previewPlaceholder = nil
local previewStateText = nil
local statusText = nil
local dropdownMenu = nil
local profileDropdownMenu = nil
local profileMenuButtons = {}
local popupsRegistered = false
local isRefreshingUI = false
local isUpdatingScroll = false
local previewModeIndex = 1

local OPTIONS_CONTENT_WIDTH = 600
local OPTIONS_CONTENT_HEIGHT = 656
local OPTIONS_SCROLL_STEP = 36

local PREVIEW_MODES = {
    { key = "LIVE", label = "Live" },
    { key = "NORMAL", label = "Normal / Assist" },
    { key = "DEFENSIVE", label = "Defensive" },
    { key = "ATTACKING", label = "Attacking" },
    { key = "OUT_OF_RANGE", label = "Out of Range (55%)" },
    { key = "MOUNTED", label = "Mounted (45%)" },
    { key = "LOW_HEALTH", label = "Low Health (Pulse)" },
    { key = "PASSIVE", label = "Passive (Out of Combat)" },
    { key = "PASSIVE_COMBAT", label = "Passive (Combat Pulse)" },
    { key = "CC", label = "Pet CC'd (Badge)" },
    { key = "IDLE", label = "Idle in Combat (Badge)" },
}

local function GetIconStyleOptions()
    local cfg = PB.GetClassConfig()
    return {
        { value = PB.ICON_STYLE_PET, label = cfg.activePetLabel },
        { value = PB.ICON_STYLE_STATIC, label = "Static Marker" },
    }
end

local function BuildRingSwatchDefs()
    local cfg = PB.GetClassConfig()
    local noun = cfg.petNoun or "pet"
    local passiveTip = cfg.supportsPhaseShift
        and "Static ring out of combat or on a Phase-Shifted Imp; pulses at 100% opacity during combat."
        or "Static ring out of combat; pulses at 100% opacity during combat."

    return {
        {
            group = "ring",
            key = PB.STATES.LOW_HEALTH,
            previewKey = "LOW_HEALTH",
            label = "1. Low Health (Pulse)",
            tooltip = "Pulsing ring at 100% opacity when your " .. noun .. "'s health drops below the Low Health Alert threshold.",
        },
        {
            group = "ring",
            key = PB.STATES.ATTACKING,
            previewKey = "ATTACKING",
            label = "2. Attacking",
            tooltip = "Static ring while your " .. noun .. " is actively engaging a hostile target (overrides Passive when using /petattack).",
        },
        {
            group = "ring",
            key = PB.STATES.PASSIVE,
            previewKey = "PASSIVE_COMBAT",
            label = "3. Passive (Combat Pulse)",
            tooltip = passiveTip,
        },
        {
            group = "ring",
            key = PB.STATES.DEFENSIVE,
            previewKey = "DEFENSIVE",
            label = "4. Defensive",
            tooltip = "Static ring while your " .. noun .. " is set to Defensive stance and not attacking or at low health.",
        },
        {
            group = "ring",
            key = PB.STATES.NORMAL,
            previewKey = "NORMAL",
            label = "5. Normal / Assist",
            tooltip = "Default active ring when your " .. noun .. " is healthy and not attacking, Passive, or Defensive. Uses your class color by default until customized.",
        },
    }
end

local function BuildBadgeSwatchDefs()
    local cfg = PB.GetClassConfig()
    local noun = cfg.petNoun or "pet"

    return {
        {
            group = "badge",
            key = PB.BADGES.CC,
            previewKey = "CC",
            label = "Pet CC'd",
            tooltip = "Top-right corner spiral badge when your " .. noun .. " is stunned, feared, banished, or otherwise crowd-controlled.",
        },
        {
            group = "badge",
            key = PB.BADGES.IDLE,
            previewKey = "IDLE",
            label = "Idle in Combat",
            tooltip = "Top-right corner clock badge when you are in combat and your " .. noun .. " has no target for 2 seconds.",
        },
    }
end

local function ApplyBorderTextures(frame, r, g, b, a)
    local top = frame:CreateTexture(nil, "BORDER")
    top:SetColorTexture(r, g, b, a)
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    top:SetHeight(1)

    local bottom = frame:CreateTexture(nil, "BORDER")
    bottom:SetColorTexture(r, g, b, a)
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(1)

    local left = frame:CreateTexture(nil, "BORDER")
    left:SetColorTexture(r, g, b, a)
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    left:SetWidth(1)

    local right = frame:CreateTexture(nil, "BORDER")
    right:SetColorTexture(r, g, b, a)
    right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    right:SetWidth(1)
end

local function CreateCustomSlider(parent, labelText, limits, formatFn, onValueChanged)
    local container = CreateFrame("Frame", nil, parent)
    container:SetSize(310, 42)

    local label = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
    label:SetText(labelText)

    local valueText = container:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valueText:SetPoint("TOPRIGHT", container, "TOPRIGHT", 0, -1)

    local slider = CreateFrame("Slider", nil, container)
    slider:SetOrientation("HORIZONTAL")
    slider:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -6)
    slider:SetPoint("TOPRIGHT", valueText, "BOTTOMRIGHT", 0, -6)
    slider:SetHeight(16)
    slider:SetMinMaxValues(limits.min, limits.max)
    slider:SetValueStep(limits.step)
    slider:SetObeyStepOnDrag(true)
    slider:EnableMouseWheel(true)

    local trackBg = slider:CreateTexture(nil, "BACKGROUND")
    trackBg:SetColorTexture(0.08, 0.08, 0.11, 0.92)
    trackBg:SetPoint("LEFT", slider, "LEFT", 0, 0)
    trackBg:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
    trackBg:SetHeight(6)

    local trackTop = slider:CreateTexture(nil, "BORDER")
    trackTop:SetColorTexture(0.35, 0.35, 0.42, 0.85)
    trackTop:SetPoint("TOPLEFT", trackBg, "TOPLEFT", 0, 0)
    trackTop:SetPoint("TOPRIGHT", trackBg, "TOPRIGHT", 0, 0)
    trackTop:SetHeight(1)

    local trackBottom = slider:CreateTexture(nil, "BORDER")
    trackBottom:SetColorTexture(0.35, 0.35, 0.42, 0.85)
    trackBottom:SetPoint("BOTTOMLEFT", trackBg, "BOTTOMLEFT", 0, 0)
    trackBottom:SetPoint("BOTTOMRIGHT", trackBg, "BOTTOMRIGHT", 0, 0)
    trackBottom:SetHeight(1)

    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    thumb:SetSize(24, 24)
    slider:SetThumbTexture(thumb)

    local minText = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    minText:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, -1)
    minText:SetText(formatFn(limits.min))

    local maxText = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    maxText:SetPoint("TOPRIGHT", slider, "BOTTOMRIGHT", 0, -1)
    maxText:SetText(formatFn(limits.max))

    slider:SetScript("OnValueChanged", function(_, rawVal)
        local stepped = math.floor((rawVal / limits.step) + 0.5) * limits.step
        if stepped < limits.min then
            stepped = limits.min
        elseif stepped > limits.max then
            stepped = limits.max
        end
        valueText:SetText(formatFn(stepped))
        if not isRefreshingUI then
            onValueChanged(stepped)
        end
    end)

    slider:SetScript("OnMouseWheel", function(self, delta)
        local cur = self:GetValue()
        local nextVal = cur + (delta * limits.step)
        if nextVal < limits.min then
            nextVal = limits.min
        elseif nextVal > limits.max then
            nextVal = limits.max
        end
        self:SetValue(nextVal)
    end)

    container.slider = slider
    container.valueText = valueText
    container.formatFn = formatFn
    return container
end

local function GetIconStyleLabel(value)
    local options = GetIconStyleOptions()
    for i = 1, #options do
        if options[i].value == value then
            return options[i].label
        end
    end
    return options[1].label
end

local function CloseDropdownMenu()
    if dropdownMenu and dropdownMenu:IsShown() then
        dropdownMenu:Hide()
    end
    if profileDropdownMenu and profileDropdownMenu:IsShown() then
        profileDropdownMenu:Hide()
    end
end

local function GetPopupEditBox(dialog)
    if not dialog then
        return nil
    end
    if dialog.GetEditBox then
        local eb = dialog:GetEditBox()
        if eb then
            return eb
        end
    end
    if dialog.editBox then
        return dialog.editBox
    end
    if dialog.GetName then
        local name = dialog:GetName()
        if name then
            return _G[name .. "EditBox"]
        end
    end
    return nil
end

local function HandleCreateProfileInput(rawName, copyCurrent)
    local ok, err = PB.CreateProfile(rawName, copyCurrent)
    if not ok and err then
        print(PB.PREFIX .. ": " .. err)
    end
end

local function EnsureProfilePopups()
    if popupsRegistered or not StaticPopupDialogs then
        return
    end
    popupsRegistered = true

    StaticPopupDialogs["PETBEACON_NEW_PROFILE"] = {
        text = "Create a new PetBeacon profile with default settings:",
        button1 = ACCEPT or "Create",
        button2 = CANCEL or "Cancel",
        hasEditBox = true,
        maxLetters = PB.MAX_PROFILE_NAME_LENGTH,
        OnShow = function(self)
            local eb = GetPopupEditBox(self)
            if eb then
                eb:SetText("")
                eb:SetFocus()
            end
        end,
        OnAccept = function(self)
            local eb = GetPopupEditBox(self)
            HandleCreateProfileInput(eb and eb:GetText() or "", false)
        end,
        EditBoxOnEnterPressed = function(self)
            local parent = self:GetParent()
            HandleCreateProfileInput(self:GetText() or "", false)
            if parent then
                parent:Hide()
            end
        end,
        EditBoxOnEscapePressed = function(self)
            local parent = self:GetParent()
            if parent then
                parent:Hide()
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }

    StaticPopupDialogs["PETBEACON_COPY_PROFILE"] = {
        text = "Create a copy of profile '%s' named:",
        button1 = ACCEPT or "Copy",
        button2 = CANCEL or "Cancel",
        hasEditBox = true,
        maxLetters = PB.MAX_PROFILE_NAME_LENGTH,
        OnShow = function(self)
            local eb = GetPopupEditBox(self)
            if eb then
                local suggested = (PB.GetActiveProfileName() or PB.DEFAULT_PROFILE_NAME) .. " Copy"
                if #suggested > PB.MAX_PROFILE_NAME_LENGTH then
                    suggested = string.sub(suggested, 1, PB.MAX_PROFILE_NAME_LENGTH)
                end
                eb:SetText(suggested)
                eb:HighlightText()
                eb:SetFocus()
            end
        end,
        OnAccept = function(self)
            local eb = GetPopupEditBox(self)
            HandleCreateProfileInput(eb and eb:GetText() or "", true)
        end,
        EditBoxOnEnterPressed = function(self)
            local parent = self:GetParent()
            HandleCreateProfileInput(self:GetText() or "", true)
            if parent then
                parent:Hide()
            end
        end,
        EditBoxOnEscapePressed = function(self)
            local parent = self:GetParent()
            if parent then
                parent:Hide()
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }

    StaticPopupDialogs["PETBEACON_DELETE_PROFILE"] = {
        text = "Delete PetBeacon profile '%s'?\n\nAny characters using it will switch back to Default.",
        button1 = DELETE or "Delete",
        button2 = CANCEL or "Cancel",
        OnAccept = function()
            local ok, err = PB.DeleteProfile(PB.GetActiveProfileName())
            if not ok and err then
                print(PB.PREFIX .. ": " .. err)
            end
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
end

local function RebuildProfileDropdownMenu()
    if not profileDropdownMenu then
        return
    end

    local names = PB.GetProfileNames()
    local activeName = PB.GetActiveProfileName()
    local menuWidth = 185

    profileDropdownMenu:SetSize(menuWidth, (#names * 22) + 6)

    for i = 1, #names do
        local profName = names[i]
        local item = profileMenuButtons[i]
        if not item then
            item = CreateFrame("Button", nil, profileDropdownMenu)
            item:SetSize(menuWidth - 6, 20)

            local itemHL = item:CreateTexture(nil, "HIGHLIGHT")
            itemHL:SetAllPoints(item)
            itemHL:SetColorTexture(0.68, 0.36, 0.98, 0.28)

            local itemText = item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            itemText:SetPoint("LEFT", item, "LEFT", 8, 0)
            itemText:SetPoint("RIGHT", item, "RIGHT", -8, 0)
            itemText:SetJustifyH("LEFT")
            item.text = itemText

            profileMenuButtons[i] = item
        end

        item:ClearAllPoints()
        item:SetPoint("TOPLEFT", profileDropdownMenu, "TOPLEFT", 3, -3 - ((i - 1) * 22))
        item.text:SetText(profName)
        item.text:SetFontObject((profName == activeName) and "GameFontNormalSmall" or "GameFontHighlightSmall")
        item:SetScript("OnClick", function()
            profileDropdownMenu:Hide()
            PB.SelectProfile(profName)
        end)
        item:Show()
    end

    for i = #names + 1, #profileMenuButtons do
        profileMenuButtons[i]:Hide()
    end
end

local function CreateProfileBar(parent, menuParent)
    EnsureProfilePopups()

    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(575, 28)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bar)
    bg:SetColorTexture(0.08, 0.08, 0.11, 0.85)
    ApplyBorderTextures(bar, 0.30, 0.28, 0.38, 0.90)

    local label = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", bar, "LEFT", 10, 0)
    label:SetText("Profile:")

    local button = CreateFrame("Button", nil, bar)
    button:SetSize(185, 20)
    button:SetPoint("LEFT", label, "RIGHT", 8, 0)

    local btnBg = button:CreateTexture(nil, "BACKGROUND")
    btnBg:SetAllPoints(button)
    btnBg:SetColorTexture(0.09, 0.09, 0.12, 0.95)
    ApplyBorderTextures(button, 0.42, 0.42, 0.48, 0.9)

    local btnText = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    btnText:SetPoint("LEFT", button, "LEFT", 8, 0)
    btnText:SetPoint("RIGHT", button, "RIGHT", -22, 0)
    btnText:SetJustifyH("LEFT")

    local arrow = button:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(14, 14)
    arrow:SetPoint("RIGHT", button, "RIGHT", -4, 0)
    arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(button)
    highlight:SetColorTexture(0.68, 0.36, 0.98, 0.18)

    profileDropdownMenu = CreateFrame("Frame", nil, menuParent or bar)
    profileDropdownMenu:SetFrameStrata("DIALOG")
    profileDropdownMenu:SetFrameLevel(button:GetFrameLevel() + 20)
    profileDropdownMenu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
    profileDropdownMenu:Hide()

    local menuBg = profileDropdownMenu:CreateTexture(nil, "BACKGROUND")
    menuBg:SetAllPoints(profileDropdownMenu)
    menuBg:SetColorTexture(0.07, 0.07, 0.10, 0.98)
    ApplyBorderTextures(profileDropdownMenu, 0.55, 0.38, 0.78, 0.95)

    button:SetScript("OnClick", function()
        if dropdownMenu and dropdownMenu:IsShown() then
            dropdownMenu:Hide()
        end
        if profileDropdownMenu:IsShown() then
            profileDropdownMenu:Hide()
        else
            RebuildProfileDropdownMenu()
            profileDropdownMenu:Show()
        end
    end)

    local newBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    newBtn:SetSize(54, 20)
    newBtn:SetPoint("LEFT", button, "RIGHT", 6, 0)
    newBtn:SetText("New")
    if newBtn.GetFontString and newBtn:GetFontString() then
        newBtn:GetFontString():SetFontObject("GameFontHighlightSmall")
    end
    newBtn:SetScript("OnClick", function()
        CloseDropdownMenu()
        if StaticPopup_Show then
            StaticPopup_Show("PETBEACON_NEW_PROFILE")
        end
    end)

    local copyBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    copyBtn:SetSize(54, 20)
    copyBtn:SetPoint("LEFT", newBtn, "RIGHT", 4, 0)
    copyBtn:SetText("Copy")
    if copyBtn.GetFontString and copyBtn:GetFontString() then
        copyBtn:GetFontString():SetFontObject("GameFontHighlightSmall")
    end
    copyBtn:SetScript("OnClick", function()
        CloseDropdownMenu()
        if StaticPopup_Show then
            StaticPopup_Show("PETBEACON_COPY_PROFILE", PB.GetActiveProfileName())
        end
    end)

    local deleteBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    deleteBtn:SetSize(58, 20)
    deleteBtn:SetPoint("LEFT", copyBtn, "RIGHT", 4, 0)
    deleteBtn:SetText("Delete")
    if deleteBtn.GetFontString and deleteBtn:GetFontString() then
        deleteBtn:GetFontString():SetFontObject("GameFontHighlightSmall")
    end
    deleteBtn:SetScript("OnClick", function()
        CloseDropdownMenu()
        local active = PB.GetActiveProfileName()
        if active == PB.DEFAULT_PROFILE_NAME then
            return
        end
        if StaticPopup_Show then
            StaticPopup_Show("PETBEACON_DELETE_PROFILE", active)
        end
    end)

    local cfg = PB.GetClassConfig()
    local classTag = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    classTag:SetPoint("RIGHT", bar, "RIGHT", -10, 0)
    classTag:SetText(PB.FormatColorHex(PB.GetClassNormalColor()) .. cfg.className .. "|r")

    bar.dropdownButton = button
    bar.dropdownText = btnText
    bar.newButton = newBtn
    bar.copyButton = copyBtn
    bar.deleteButton = deleteBtn
    return bar
end

local function CreateCustomDropdown(parent, labelText, onSelect, menuParent)
    local options = GetIconStyleOptions()
    local container = CreateFrame("Frame", nil, parent)
    container:SetSize(310, 44)

    local label = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
    label:SetText(labelText)

    local button = CreateFrame("Button", nil, container)
    button:SetSize(200, 22)
    button:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4)

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(button)
    bg:SetColorTexture(0.09, 0.09, 0.12, 0.95)
    ApplyBorderTextures(button, 0.42, 0.42, 0.48, 0.9)

    local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("LEFT", button, "LEFT", 8, 0)
    text:SetPoint("RIGHT", button, "RIGHT", -24, 0)
    text:SetJustifyH("LEFT")

    local arrow = button:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(16, 16)
    arrow:SetPoint("RIGHT", button, "RIGHT", -4, 0)
    arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(button)
    highlight:SetColorTexture(0.68, 0.36, 0.98, 0.18)

    dropdownMenu = CreateFrame("Frame", nil, menuParent or container)
    dropdownMenu:SetFrameStrata("DIALOG")
    dropdownMenu:SetFrameLevel(button:GetFrameLevel() + 20)
    dropdownMenu:SetSize(200, (#options * 24) + 6)
    dropdownMenu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
    dropdownMenu:Hide()

    local menuBg = dropdownMenu:CreateTexture(nil, "BACKGROUND")
    menuBg:SetAllPoints(dropdownMenu)
    menuBg:SetColorTexture(0.07, 0.07, 0.10, 0.98)
    ApplyBorderTextures(dropdownMenu, 0.55, 0.38, 0.78, 0.95)

    for i = 1, #options do
        local opt = options[i]
        local item = CreateFrame("Button", nil, dropdownMenu)
        item:SetSize(194, 22)
        item:SetPoint("TOPLEFT", dropdownMenu, "TOPLEFT", 3, -3 - ((i - 1) * 24))

        local itemHL = item:CreateTexture(nil, "HIGHLIGHT")
        itemHL:SetAllPoints(item)
        itemHL:SetColorTexture(0.68, 0.36, 0.98, 0.28)

        local itemText = item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        itemText:SetPoint("LEFT", item, "LEFT", 8, 0)
        itemText:SetText(opt.label)

        item:SetScript("OnClick", function()
            dropdownMenu:Hide()
            text:SetText(opt.label)
            onSelect(opt.value)
        end)
    end

    button:SetScript("OnClick", function()
        if profileDropdownMenu and profileDropdownMenu:IsShown() then
            profileDropdownMenu:Hide()
        end
        if dropdownMenu:IsShown() then
            dropdownMenu:Hide()
        else
            dropdownMenu:Show()
        end
    end)

    container.button = button
    container.text = text
    return container
end

local function CreatePreviewStage(parent)
    local stage = CreateFrame("Frame", nil, parent)
    stage:SetSize(235, 224)
    stage:SetClipsChildren(true)

    local bg = stage:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(stage)
    bg:SetColorTexture(0.06, 0.06, 0.09, 0.92)
    ApplyBorderTextures(stage, 0.35, 0.32, 0.44, 0.95)

    local header = stage:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    header:SetPoint("TOP", stage, "TOP", 0, -7)
    header:SetText("Live Preview")

    -- Mock friendly nameplate anchor positioned near lower center of stage
    local mockPlate = CreateFrame("Frame", nil, stage)
    mockPlate:SetSize(112, 16)
    mockPlate:SetPoint("CENTER", stage, "CENTER", 0, -62)
    mockPlate:Hide()

    local mockName = mockPlate:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mockName:SetPoint("BOTTOM", mockPlate, "TOP", 0, 2)
    mockName:SetText("|cff4dff79" .. PB.GetClassConfig().activePetLabel .. "|r")
    mockPlate.nameText = mockName

    local mockBarBg = mockPlate:CreateTexture(nil, "BACKGROUND")
    mockBarBg:SetAllPoints(mockPlate)
    mockBarBg:SetColorTexture(0.05, 0.05, 0.07, 0.95)

    local mockBarFill = mockPlate:CreateTexture(nil, "ARTWORK")
    mockBarFill:SetPoint("TOPLEFT", mockPlate, "TOPLEFT", 1, -1)
    mockBarFill:SetPoint("BOTTOMRIGHT", mockPlate, "BOTTOMRIGHT", -1, 1)
    mockBarFill:SetColorTexture(0.18, 0.68, 0.30, 0.95)
    ApplyBorderTextures(mockPlate, 0.25, 0.25, 0.30, 0.95)

    local placeholder = stage:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    placeholder:SetPoint("CENTER", stage, "CENTER", 0, 0)
    placeholder:SetWidth(200)
    placeholder:SetJustifyH("CENTER")
    placeholder:SetText("Click 'Preview', 'Cycle State', or any color swatch below to inspect rings and badges.")

    local stateLabel = stage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    stateLabel:SetPoint("BOTTOM", stage, "BOTTOM", 0, 8)
    stateLabel:SetWidth(218)
    stateLabel:SetJustifyH("CENTER")
    stateLabel:Hide()

    previewMockPlate = mockPlate
    previewPlaceholder = placeholder
    previewStateText = stateLabel
    previewBeacon = PB.CreateBeaconWidget(stage, nil, stage:GetFrameLevel() + 2)
    previewBeacon:Hide()

    return stage
end

local function SelectPreviewModeByKey(modeKey)
    for i = 1, #PREVIEW_MODES do
        if PREVIEW_MODES[i].key == modeKey then
            previewModeIndex = i
            PB.previewEnabled = true
            PB.RefreshPreview()
            return
        end
    end
end

local function GetSwatchColor(entry)
    if entry.group == "ring" then
        return PB.GetRingColor(entry.key)
    end
    return PB.GetBadgeColor(entry.key)
end

local function OpenColorPicker(entry)
    CloseDropdownMenu()
    if entry.previewKey then
        SelectPreviewModeByKey(entry.previewKey)
    end

    local current = GetSwatchColor(entry)
    if not current then
        return
    end
    local origR, origG, origB = current.r, current.g, current.b
    local wasAutoNormal = (entry.group == "ring" and entry.key == PB.STATES.NORMAL and not PB.IsNormalColorCustom())

    local function OnColorChanged()
        if not ColorPickerFrame or not ColorPickerFrame.GetColorRGB then
            return
        end
        local r, g, b = ColorPickerFrame:GetColorRGB()
        PB.SetColor(entry.group, entry.key, r, g, b)
    end

    local function OnCancel(previousValues)
        if wasAutoNormal then
            PB.ClearNormalColorOverride()
            return
        end
        local r, g, b = origR, origG, origB
        if type(previousValues) == "table" then
            r = previousValues.r or previousValues[1] or origR
            g = previousValues.g or previousValues[2] or origG
            b = previousValues.b or previousValues[3] or origB
        end
        PB.SetColor(entry.group, entry.key, r, g, b)
    end

    if ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow({
            r = origR,
            g = origG,
            b = origB,
            hasOpacity = false,
            swatchFunc = OnColorChanged,
            cancelFunc = OnCancel,
        })
    elseif ColorPickerFrame then
        ColorPickerFrame.hasOpacity = false
        ColorPickerFrame.previousValues = { origR, origG, origB }
        ColorPickerFrame.func = OnColorChanged
        ColorPickerFrame.opacityFunc = nil
        ColorPickerFrame.cancelFunc = OnCancel
        ColorPickerFrame:SetColorRGB(origR, origG, origB)
        ColorPickerFrame:Hide()
        ColorPickerFrame:Show()
    end
end

local function ApplySwatchCircleMask(frame, texture)
    if not frame.CreateMaskTexture then
        return nil
    end
    local mask = frame:CreateMaskTexture()
    mask:SetTexture(PB.CIRCLE_MASK_PATH, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(texture)
    texture:AddMaskTexture(mask)
    return mask
end

local function CreateColorSwatchRow(parent, entry)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(235, 18)

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(row)
    hl:SetColorTexture(0.68, 0.36, 0.98, 0.16)

    local swatch = CreateFrame("Frame", nil, row)
    swatch:SetSize(14, 14)
    swatch:SetPoint("LEFT", row, "LEFT", 2, 0)

    local fill
    local badgeIcon = nil
    if entry.group == "badge" then
        local outline = swatch:CreateTexture(nil, "BACKGROUND", nil, 0)
        outline:SetPoint("CENTER", swatch, "CENTER", 0, 0)
        outline:SetSize(16, 16)
        outline:SetColorTexture(0.04, 0.03, 0.06, 0.95)
        ApplySwatchCircleMask(swatch, outline)

        fill = swatch:CreateTexture(nil, "ARTWORK", nil, 0)
        fill:SetPoint("CENTER", swatch, "CENTER", 0, 0)
        fill:SetSize(14, 14)
        ApplySwatchCircleMask(swatch, fill)

        local iconPath = PB.GetBadgeIconPath(entry.key)
        if iconPath then
            badgeIcon = swatch:CreateTexture(nil, "ARTWORK", nil, 1)
            badgeIcon:SetPoint("CENTER", swatch, "CENTER", 0, 0)
            badgeIcon:SetSize(14, 14)
            badgeIcon:SetTexture(iconPath)
            badgeIcon:SetTexCoord(0, 1, 0, 1)
        end
    else
        fill = swatch:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("TOPLEFT", swatch, "TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", swatch, "BOTTOMRIGHT", -1, 1)
        ApplyBorderTextures(swatch, 0.55, 0.55, 0.62, 0.95)
    end

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", swatch, "RIGHT", 7, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    label:SetJustifyH("LEFT")
    label:SetText(entry.label)

    row:SetScript("OnClick", function()
        OpenColorPicker(entry)
    end)

    row:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        local color = GetSwatchColor(entry)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(entry.label, 1, 1, 1)
        GameTooltip:AddLine(entry.tooltip, 0.85, 0.85, 0.90, true)
        if color then
            local suffix = ""
            if entry.group == "ring" and entry.key == PB.STATES.NORMAL then
                suffix = PB.IsNormalColorCustom() and " (Custom)" or " (Class Default)"
            end
            GameTooltip:AddLine("Current: " .. PB.FormatColorHex(color) .. PB.FormatColorCode(color) .. "|r" .. suffix .. " — Click to customize.", 0.72, 0.72, 0.78, true)
        end
        GameTooltip:Show()
    end)

    row:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    row.entry = entry
    row.fill = fill
    row.badgeIcon = badgeIcon
    colorSwatches[#colorSwatches + 1] = row
    return row
end

function PB.RefreshColorSwatches()
    for i = 1, #colorSwatches do
        local row = colorSwatches[i]
        local color = GetSwatchColor(row.entry)
        if color then
            row.fill:SetColorTexture(color.r, color.g, color.b, 1.0)
            if row.badgeIcon then
                local ink = PB.GetBadgeIconColor(color)
                row.badgeIcon:SetVertexColor(ink.r, ink.g, ink.b, 1.0)
            end
        end
    end
end

local function FormatLiveStateLabel(stateKey, color, shouldPulse, isOutOfRange, isMounted)
    local name
    if stateKey == PB.STATES.LOW_HEALTH then
        name = "Low Health (Pulse)"
    elseif stateKey == PB.STATES.ATTACKING then
        name = "Attacking"
    elseif stateKey == PB.STATES.PASSIVE then
        name = shouldPulse and "Passive (Combat Pulse)" or "Passive (Out of Combat)"
    elseif stateKey == PB.STATES.DEFENSIVE then
        name = "Defensive"
    else
        name = "Normal / Assist"
    end

    if isMounted and not shouldPulse then
        name = name .. " (45% Mounted)"
    elseif isOutOfRange and not shouldPulse then
        name = name .. " (55% OoR)"
    end
    return PB.FormatColorHex(color) .. name .. "|r"
end

function PB.RefreshPreview()
    if not previewStage or not previewBeacon then
        return
    end

    if controls.previewButton then
        controls.previewButton:SetText(PB.previewEnabled and "Preview: On" or "Preview: Off")
    end

    if not PB.previewEnabled then
        previewBeacon:ResetTransitionTracking()
        previewBeacon:StopPulse()
        previewBeacon:ApplyBadge(PB.BADGES.NONE)
        previewBeacon:Hide()
        previewMockPlate:Hide()
        previewStateText:Hide()
        previewPlaceholder:Show()
        return
    end

    local db = PB.db or PB.DEFAULTS
    local activePetLabel = PB.GetClassConfig().activePetLabel
    previewPlaceholder:Hide()
    previewMockPlate:Show()
    if db.hidePetNameplate then
        previewMockPlate:SetAlpha(0.28)
        if previewMockPlate.nameText then
            previewMockPlate.nameText:SetText("|cff9a9aa8" .. activePetLabel .. " (Hidden)|r")
        end
    else
        previewMockPlate:SetAlpha(1.0)
        if previewMockPlate.nameText then
            previewMockPlate.nameText:SetText("|cff4dff79" .. activePetLabel .. "|r")
        end
    end
    previewStateText:Show()

    if previewBeacon._appliedSize ~= db.size then
        previewBeacon:ApplySize(db.size)
        previewBeacon._appliedSize = db.size
    end

    local texturePath, texCoords = PB.GetBeaconIconInfo(true)
    previewBeacon:ApplyIcon(texturePath, texCoords)

    local mode = PREVIEW_MODES[previewModeIndex] or PREVIEW_MODES[1]
    local stateKey = PB.STATES.NORMAL
    local color = PB.GetRingColor(PB.STATES.NORMAL)
    local alpha = db.opacity / 100
    local shouldPulse = false
    local isOutOfRange = false
    local isMounted = false
    local isPassive = false
    local useSecretLowHealth = false
    local secretOverlayAlpha = nil
    local secretBeaconAlpha = nil
    local badgeType = PB.BADGES.NONE
    local labelText = PB.FormatColorHex(color) .. "Normal / Assist|r"

    if mode.key == "LIVE" then
        if PB.HasActivePet() then
            stateKey, color, alpha, shouldPulse, isOutOfRange, useSecretLowHealth, secretOverlayAlpha, secretBeaconAlpha, isMounted, isPassive = PB.EvaluatePetState()
            badgeType = PB.EvaluatePetBadge(isPassive)
        end
        labelText = FormatLiveStateLabel(stateKey, color, shouldPulse, isOutOfRange, isMounted)
        if badgeType == PB.BADGES.CC then
            labelText = labelText .. " + " .. PB.FormatColorHex(PB.GetBadgeColor(PB.BADGES.CC)) .. "CC|r"
        elseif badgeType == PB.BADGES.IDLE then
            labelText = labelText .. " + " .. PB.FormatColorHex(PB.GetBadgeColor(PB.BADGES.IDLE)) .. "Idle|r"
        end
    elseif mode.key == "DEFENSIVE" then
        stateKey = PB.STATES.DEFENSIVE
        color = PB.GetRingColor(PB.STATES.DEFENSIVE)
        labelText = PB.FormatColorHex(color) .. mode.label .. "|r"
    elseif mode.key == "ATTACKING" then
        stateKey = PB.STATES.ATTACKING
        color = PB.GetRingColor(PB.STATES.ATTACKING)
        labelText = PB.FormatColorHex(color) .. mode.label .. "|r"
    elseif mode.key == "OUT_OF_RANGE" then
        color = PB.GetRingColor(PB.STATES.NORMAL)
        alpha = math.min(alpha, PB.OUT_OF_RANGE_ALPHA)
        labelText = PB.FormatColorHex(color) .. mode.label .. "|r"
    elseif mode.key == "MOUNTED" then
        color = PB.GetRingColor(PB.STATES.NORMAL)
        alpha = math.min(alpha, PB.MOUNTED_ALPHA)
        isMounted = true
        labelText = PB.FormatColorHex(color) .. mode.label .. "|r"
    elseif mode.key == "LOW_HEALTH" then
        stateKey = PB.STATES.LOW_HEALTH
        color = PB.GetRingColor(PB.STATES.LOW_HEALTH)
        alpha = 1.0
        shouldPulse = true
        labelText = PB.FormatColorHex(color) .. mode.label .. "|r"
    elseif mode.key == "PASSIVE" then
        stateKey = PB.STATES.PASSIVE
        color = PB.GetRingColor(PB.STATES.PASSIVE)
        labelText = PB.FormatColorHex(color) .. mode.label .. "|r"
    elseif mode.key == "PASSIVE_COMBAT" then
        stateKey = PB.STATES.PASSIVE
        color = PB.GetRingColor(PB.STATES.PASSIVE)
        alpha = 1.0
        shouldPulse = true
        labelText = PB.FormatColorHex(color) .. mode.label .. "|r"
    elseif mode.key == "CC" then
        badgeType = PB.BADGES.CC
        local ccColor = PB.GetBadgeColor(PB.BADGES.CC)
        labelText = PB.FormatColorHex(ccColor) .. mode.label .. "|r"
        if not db.showCCBadge then
            labelText = labelText .. " |cff9a9aa8(Off)|r"
        end
    elseif mode.key == "IDLE" then
        badgeType = PB.BADGES.IDLE
        local idleColor = PB.GetBadgeColor(PB.BADGES.IDLE)
        labelText = PB.FormatColorHex(idleColor) .. mode.label .. "|r"
        if not db.showIdleBadge then
            labelText = labelText .. " |cff9a9aa8(Off)|r"
        end
    else
        labelText = PB.FormatColorHex(color) .. mode.label .. "|r"
    end

    previewBeacon:ApplyVisualState(color, alpha, shouldPulse, useSecretLowHealth, secretOverlayAlpha, secretBeaconAlpha)
    previewBeacon:ApplyBadge(badgeType)
    previewBeacon:UpdateTransitionPulses(stateKey, color, shouldPulse, isMounted, badgeType, db.pulseOnStateChange ~= false, false)
    previewBeacon._previewColor = color
    previewBeacon._previewBadge = badgeType
    previewBeacon._previewMounted = isMounted
    if previewBeacon._appliedOffsetX ~= db.offsetX or previewBeacon._appliedOffsetY ~= db.offsetY then
        previewBeacon:ClearAllPoints()
        previewBeacon:SetPoint("BOTTOM", previewMockPlate, "TOP", db.offsetX, db.offsetY)
        previewBeacon._appliedOffsetX = db.offsetX
        previewBeacon._appliedOffsetY = db.offsetY
    end
    if not previewBeacon:IsShown() then
        previewBeacon:Show()
    end

    previewStateText:SetText(labelText)
end

function PB.RefreshStatusNote()
    if not statusText then
        return
    end
    local _, message = PB.GetFriendlyNameplateStatus()
    statusText:SetText(message)
end

local function SyncFallbackControlsUI()
    if not PB.db then
        return
    end
    local db = PB.db
    local active = db.enabled == true and db.fallbackEnabled == true

    if controls.fallbackLockButton then
        controls.fallbackLockButton:SetText(db.fallbackLocked and "Unlock Position" or "Lock Position")
        controls.fallbackLockButton:SetEnabled(active)
    end
    if controls.fallbackResetButton then
        controls.fallbackResetButton:SetEnabled(active)
    end
    if controls.fallbackHintText then
        if not active then
            controls.fallbackHintText:SetText("|cff8e8e9cDisabled — beacon hides whenever your pet's nameplate is unavailable.|r")
        elseif not db.fallbackLocked then
            controls.fallbackHintText:SetText("|cffd8c8ffUnlocked:|r Drag the mover on screen — Right-Click it or run |cffffffff/pb lock|r when done.")
        else
            controls.fallbackHintText:SetText("Used in instances or when pet nameplate is unavailable (0.3s open-world hold). Slash: /pb unlock, /pb lock, /pb resetpos.")
        end
    end
end

local function SyncDependentCheckboxLabels(enabled)
    local fontObj = enabled and "GameFontNormal" or "GameFontDisable"
    if controls.hidePetNameplateLabel then
        controls.hidePetNameplateLabel:SetFontObject(fontObj)
    end
    if controls.showCCBadgeLabel then
        controls.showCCBadgeLabel:SetFontObject(fontObj)
    end
    if controls.showIdleBadgeLabel then
        controls.showIdleBadgeLabel:SetFontObject(fontObj)
    end
    if controls.pulseOnStateChangeLabel then
        controls.pulseOnStateChangeLabel:SetFontObject(fontObj)
    end
    if controls.fallbackEnabledLabel then
        controls.fallbackEnabledLabel:SetFontObject(fontObj)
    end
    SyncFallbackControlsUI()
end

local function CreateStaticFallbackBar(parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(575, 58)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bar)
    bg:SetColorTexture(0.08, 0.08, 0.11, 0.85)
    ApplyBorderTextures(bar, 0.30, 0.28, 0.38, 0.90)

    local check = CreateFrame("CheckButton", nil, bar, "UICheckButtonTemplate")
    check:SetSize(22, 22)
    check:SetPoint("TOPLEFT", bar, "TOPLEFT", 8, -4)

    local label = check:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("LEFT", check, "RIGHT", 5, 0)
    label:SetText("Static Fallback (Instances / No Nameplate)")

    check:SetScript("OnClick", function(self)
        CloseDropdownMenu()
        PB.SetSetting("fallbackEnabled", self:GetChecked())
        SyncFallbackControlsUI()
    end)

    check:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Static Fallback Beacon", 1, 1, 1)
        GameTooltip:AddLine(
            "Displays the beacon at a configurable static screen position whenever your pet's nameplate is unavailable (instances, behind camera, beyond range, or Friendly Nameplates disabled). Holds the last open-world position for 0.3 seconds before fading to the static spot.",
            0.85, 0.85, 0.90, true
        )
        GameTooltip:Show()
    end)

    check:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    local resetBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    resetBtn:SetSize(100, 20)
    resetBtn:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -8, -5)
    resetBtn:SetText("Reset Position")
    if resetBtn.GetFontString and resetBtn:GetFontString() then
        resetBtn:GetFontString():SetFontObject("GameFontHighlightSmall")
    end
    resetBtn:SetScript("OnClick", function()
        CloseDropdownMenu()
        PB.ResetFallbackPosition()
    end)

    local lockBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    lockBtn:SetSize(116, 20)
    lockBtn:SetPoint("RIGHT", resetBtn, "LEFT", -6, 0)
    lockBtn:SetText("Unlock Position")
    if lockBtn.GetFontString and lockBtn:GetFontString() then
        lockBtn:GetFontString():SetFontObject("GameFontHighlightSmall")
    end
    lockBtn:SetScript("OnClick", function()
        CloseDropdownMenu()
        if PB.db then
            PB.SetFallbackLocked(not PB.db.fallbackLocked)
        end
    end)

    local hint = bar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", bar, "TOPLEFT", 10, -29)
    hint:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -10, -29)
    hint:SetJustifyH("LEFT")
    hint:SetJustifyV("TOP")
    hint:SetWordWrap(true)

    controls.fallbackEnabled = check
    controls.fallbackEnabledLabel = label
    controls.fallbackLockButton = lockBtn
    controls.fallbackResetButton = resetBtn
    controls.fallbackHintText = hint
    return bar
end

function PB.RefreshOptionsUI()
    if not optionsPanel or not PB.db then
        return
    end

    isRefreshingUI = true
    local db = PB.db

    if controls.profileBar then
        local activeProfile = PB.GetActiveProfileName()
        controls.profileBar.dropdownText:SetText(activeProfile)
        if controls.profileBar.deleteButton then
            controls.profileBar.deleteButton:SetEnabled(activeProfile ~= PB.DEFAULT_PROFILE_NAME)
        end
    end

    controls.enabled:SetChecked(db.enabled)
    controls.hidePetNameplate:SetChecked(db.hidePetNameplate)
    controls.showCCBadge:SetChecked(db.showCCBadge)
    controls.showIdleBadge:SetChecked(db.showIdleBadge)
    controls.pulseOnStateChange:SetChecked(db.pulseOnStateChange)
    if controls.fallbackEnabled then
        controls.fallbackEnabled:SetChecked(db.fallbackEnabled)
    end
    SyncDependentCheckboxLabels(db.enabled)
    controls.iconStyle.text:SetText(GetIconStyleLabel(db.iconStyle))
    controls.size.slider:SetValue(db.size)
    controls.size.valueText:SetText(controls.size.formatFn(db.size))
    controls.offsetY.slider:SetValue(db.offsetY)
    controls.offsetY.valueText:SetText(controls.offsetY.formatFn(db.offsetY))
    controls.offsetX.slider:SetValue(db.offsetX)
    controls.offsetX.valueText:SetText(controls.offsetX.formatFn(db.offsetX))
    controls.opacity.slider:SetValue(db.opacity)
    controls.opacity.valueText:SetText(controls.opacity.formatFn(db.opacity))
    controls.lowHealth.slider:SetValue(db.lowHealthThreshold)
    controls.lowHealth.valueText:SetText(controls.lowHealth.formatFn(db.lowHealthThreshold))

    isRefreshingUI = false

    PB.RefreshStatusNote()
    PB.RefreshColorSwatches()
    PB.RefreshPreview()
end

local function UpdateOptionsScrollLayout()
    if not optionsScrollFrame or not optionsScrollChild or not optionsScrollBar then
        return
    end

    local viewHeight = optionsScrollFrame:GetHeight() or 0
    if viewHeight <= 0 then
        return
    end

    local viewWidth = optionsScrollFrame:GetWidth() or OPTIONS_CONTENT_WIDTH
    optionsScrollChild:SetWidth(math.max(OPTIONS_CONTENT_WIDTH, viewWidth))
    optionsScrollChild:SetHeight(OPTIONS_CONTENT_HEIGHT)

    local maxScroll = math.max(0, math.ceil(OPTIONS_CONTENT_HEIGHT - viewHeight))
    isUpdatingScroll = true

    if maxScroll <= 0 then
        optionsScrollBar:SetMinMaxValues(0, 0)
        optionsScrollBar:SetValue(0)
        optionsScrollBar:Hide()
        optionsScrollFrame:SetVerticalScroll(0)
    else
        local current = optionsScrollFrame:GetVerticalScroll() or 0
        if current < 0 then
            current = 0
        elseif current > maxScroll then
            current = maxScroll
        end
        optionsScrollBar:SetMinMaxValues(0, maxScroll)
        optionsScrollBar:SetValue(current)
        optionsScrollFrame:SetVerticalScroll(current)

        if optionsScrollThumb then
            local trackHeight = optionsScrollBar:GetHeight() or viewHeight
            local thumbHeight = math.max(28, math.floor((trackHeight * (viewHeight / OPTIONS_CONTENT_HEIGHT)) + 0.5))
            if thumbHeight > trackHeight then
                thumbHeight = trackHeight
            end
            optionsScrollThumb:SetHeight(thumbHeight)
        end
        optionsScrollBar:Show()
    end

    isUpdatingScroll = false
end

local function CreateOptionsScrollContainer(panel)
    local scrollFrame = CreateFrame("ScrollFrame", nil, panel)
    scrollFrame:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    scrollFrame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -18, 0)
    scrollFrame:EnableMouseWheel(true)

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetSize(OPTIONS_CONTENT_WIDTH, OPTIONS_CONTENT_HEIGHT)
    scrollFrame:SetScrollChild(scrollChild)

    local scrollBar = CreateFrame("Slider", nil, panel)
    scrollBar:SetOrientation("VERTICAL")
    scrollBar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -4, -6)
    scrollBar:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -4, 6)
    scrollBar:SetWidth(10)
    scrollBar:SetMinMaxValues(0, 0)
    scrollBar:SetValue(0)
    scrollBar:SetValueStep(1)
    scrollBar:SetObeyStepOnDrag(false)
    scrollBar:EnableMouseWheel(true)
    scrollBar:Hide()

    local trackBg = scrollBar:CreateTexture(nil, "BACKGROUND")
    trackBg:SetAllPoints(scrollBar)
    trackBg:SetColorTexture(0.06, 0.06, 0.09, 0.85)
    ApplyBorderTextures(scrollBar, 0.30, 0.28, 0.38, 0.80)

    local thumb = scrollBar:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(0.55, 0.38, 0.78, 0.85)
    thumb:SetSize(8, 48)
    scrollBar:SetThumbTexture(thumb)

    scrollBar:SetScript("OnEnter", function()
        thumb:SetColorTexture(0.72, 0.50, 0.96, 0.95)
    end)

    scrollBar:SetScript("OnLeave", function()
        thumb:SetColorTexture(0.55, 0.38, 0.78, 0.85)
    end)

    scrollBar:SetScript("OnValueChanged", function(_, value)
        if isUpdatingScroll then
            return
        end
        CloseDropdownMenu()
        scrollFrame:SetVerticalScroll(value)
    end)

    local function OnScrollWheel(_, delta)
        if not scrollBar:IsShown() then
            return
        end
        local minVal, maxVal = scrollBar:GetMinMaxValues()
        if maxVal <= minVal then
            return
        end
        local nextVal = (scrollBar:GetValue() or 0) - (delta * OPTIONS_SCROLL_STEP)
        if nextVal < minVal then
            nextVal = minVal
        elseif nextVal > maxVal then
            nextVal = maxVal
        end
        scrollBar:SetValue(nextVal)
    end

    scrollFrame:SetScript("OnMouseWheel", OnScrollWheel)
    scrollBar:SetScript("OnMouseWheel", OnScrollWheel)
    scrollFrame:SetScript("OnSizeChanged", UpdateOptionsScrollLayout)
    scrollChild:SetScript("OnMouseDown", CloseDropdownMenu)

    optionsScrollFrame = scrollFrame
    optionsScrollChild = scrollChild
    optionsScrollBar = scrollBar
    optionsScrollThumb = thumb
    return scrollChild
end

function PB.InitOptions()
    if optionsPanel then
        return optionsPanel
    end

    local cfg = PB.GetClassConfig()
    local noun = cfg.petNoun or "pet"
    local panel = CreateFrame("Frame", "PetBeaconOptionsPanel")
    panel.name = "PetBeacon"

    local content = CreateOptionsScrollContainer(panel)

    local title = content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", content, "TOPLEFT", 16, -12)
    title:SetText("PetBeacon")

    local subtitle = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    subtitle:SetText("Circular world-space & static fallback tracking beacon for your active Warlock or Hunter pet.")

    -- Friendly Nameplates status banner
    local statusBox = CreateFrame("Frame", nil, content)
    statusBox:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, -8)
    statusBox:SetSize(575, 32)

    local statusBg = statusBox:CreateTexture(nil, "BACKGROUND")
    statusBg:SetAllPoints(statusBox)
    statusBg:SetColorTexture(0.08, 0.08, 0.11, 0.85)
    ApplyBorderTextures(statusBox, 0.30, 0.28, 0.38, 0.90)

    statusText = statusBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("LEFT", statusBox, "LEFT", 10, 0)
    statusText:SetPoint("RIGHT", statusBox, "RIGHT", -10, 0)
    statusText:SetJustifyH("LEFT")
    statusText:SetWordWrap(true)

    -- Account-wide Profile bar
    local profileBar = CreateProfileBar(content, panel)
    profileBar:SetPoint("TOPLEFT", statusBox, "BOTTOMLEFT", 0, -6)
    controls.profileBar = profileBar

    -- Enable PetBeacon checkbox
    local enableCheck = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
    enableCheck:SetSize(24, 24)
    enableCheck:SetPoint("TOPLEFT", profileBar, "BOTTOMLEFT", -2, -8)
    local enableLabel = enableCheck:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    enableLabel:SetPoint("LEFT", enableCheck, "RIGHT", 6, 0)
    enableLabel:SetText("Enable PetBeacon")
    enableCheck:SetScript("OnClick", function(self)
        CloseDropdownMenu()
        local checked = self:GetChecked()
        PB.SetSetting("enabled", checked)
        SyncDependentCheckboxLabels(checked)
    end)
    controls.enabled = enableCheck

    -- Hide Own Pet Nameplate checkbox
    local hidePlateCheck = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
    hidePlateCheck:SetSize(24, 24)
    hidePlateCheck:SetPoint("TOPLEFT", enableCheck, "BOTTOMLEFT", 0, 0)
    local hidePlateLabel = hidePlateCheck:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hidePlateLabel:SetPoint("LEFT", hidePlateCheck, "RIGHT", 6, 0)
    hidePlateLabel:SetText("Hide Own Pet Nameplate")
    hidePlateCheck:SetScript("OnClick", function(self)
        CloseDropdownMenu()
        PB.SetSetting("hidePetNameplate", self:GetChecked())
    end)
    hidePlateCheck:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Hide Own Pet Nameplate", 1, 1, 1)
        GameTooltip:AddLine(
            "Hides your own pet's Blizzard or EllesmereUI nameplate while PetBeacon is enabled so only the beacon appears. Other players' pets and NPCs are unaffected.",
            0.85, 0.85, 0.90, true
        )
        GameTooltip:Show()
    end)
    hidePlateCheck:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    controls.hidePetNameplate = hidePlateCheck
    controls.hidePetNameplateLabel = hidePlateLabel

    -- Show CC Badge checkbox
    local ccBadgeCheck = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
    ccBadgeCheck:SetSize(24, 24)
    ccBadgeCheck:SetPoint("TOPLEFT", hidePlateCheck, "BOTTOMLEFT", 0, 0)
    local ccBadgeLabel = ccBadgeCheck:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    ccBadgeLabel:SetPoint("LEFT", ccBadgeCheck, "RIGHT", 6, 0)
    ccBadgeLabel:SetText("Show CC Badge")
    ccBadgeCheck:SetScript("OnClick", function(self)
        CloseDropdownMenu()
        PB.SetSetting("showCCBadge", self:GetChecked())
    end)
    ccBadgeCheck:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Show CC Badge", 1, 1, 1)
        GameTooltip:AddLine(
            "Displays a top-right spiral corner badge (default cyan) when your " .. noun .. " is stunned, feared, banished, or otherwise crowd-controlled.",
            0.85, 0.85, 0.90, true
        )
        GameTooltip:Show()
    end)
    ccBadgeCheck:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    controls.showCCBadge = ccBadgeCheck
    controls.showCCBadgeLabel = ccBadgeLabel

    -- Show Idle in Combat Badge checkbox
    local idleBadgeCheck = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
    idleBadgeCheck:SetSize(24, 24)
    idleBadgeCheck:SetPoint("TOPLEFT", ccBadgeCheck, "BOTTOMLEFT", 0, 0)
    local idleBadgeLabel = idleBadgeCheck:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    idleBadgeLabel:SetPoint("LEFT", idleBadgeCheck, "RIGHT", 6, 0)
    idleBadgeLabel:SetText("Show Idle in Combat Badge")
    idleBadgeCheck:SetScript("OnClick", function(self)
        CloseDropdownMenu()
        PB.SetSetting("showIdleBadge", self:GetChecked())
    end)
    idleBadgeCheck:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Show Idle in Combat Badge", 1, 1, 1)
        local idleTip = cfg.supportsPhaseShift
            and "Displays a top-right clock corner badge (default yellow) when you are in combat and your demon has no target for 2 seconds. Automatically suppressed while Passive, CC'd, mounted, or on a Phase-Shifted Imp."
            or "Displays a top-right clock corner badge (default yellow) when you are in combat and your pet has no target for 2 seconds. Automatically suppressed while Passive, CC'd, or mounted."
        GameTooltip:AddLine(idleTip, 0.85, 0.85, 0.90, true)
        GameTooltip:Show()
    end)
    idleBadgeCheck:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    controls.showIdleBadge = idleBadgeCheck
    controls.showIdleBadgeLabel = idleBadgeLabel

    -- Pulse on State Change checkbox
    local pulseChangeCheck = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
    pulseChangeCheck:SetSize(24, 24)
    pulseChangeCheck:SetPoint("TOPLEFT", idleBadgeCheck, "BOTTOMLEFT", 0, 0)
    local pulseChangeLabel = pulseChangeCheck:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pulseChangeLabel:SetPoint("LEFT", pulseChangeCheck, "RIGHT", 6, 0)
    pulseChangeLabel:SetText("Pulse on State Change")
    pulseChangeCheck:SetScript("OnClick", function(self)
        CloseDropdownMenu()
        local checked = self:GetChecked()
        PB.SetSetting("pulseOnStateChange", checked)
        if checked and PB.previewEnabled and previewBeacon and previewBeacon:IsShown() and not previewBeacon._previewMounted then
            if not previewBeacon._isPulsing and previewBeacon._previewColor then
                previewBeacon:TriggerRingTransitionPulse(previewBeacon._previewColor)
            end
            if previewBeacon._previewBadge and previewBeacon._previewBadge ~= PB.BADGES.NONE then
                local badgeColor = PB.GetBadgeColor(previewBeacon._previewBadge)
                if badgeColor then
                    previewBeacon:TriggerBadgeTransitionPulse(badgeColor)
                end
            end
        end
    end)
    pulseChangeCheck:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Pulse on State Change", 1, 1, 1)
        GameTooltip:AddLine(
            "Plays a brief single halo pulse whenever your " .. noun .. "'s ring state changes, plus an independent mini-pulse on the top-right badge when CC or Idle appears. Skipped on initial summon and while mounted, with a 0.25s in-combat target-swap debounce when leaving Attacking.",
            0.85, 0.85, 0.90, true
        )
        GameTooltip:Show()
    end)
    pulseChangeCheck:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    controls.pulseOnStateChange = pulseChangeCheck
    controls.pulseOnStateChangeLabel = pulseChangeLabel

    -- Icon Style dropdown
    local iconStyleDrop = CreateCustomDropdown(content, "Icon Style", function(value)
        PB.SetSetting("iconStyle", value)
    end, panel)
    iconStyleDrop:SetPoint("TOPLEFT", pulseChangeCheck, "BOTTOMLEFT", 2, -6)
    controls.iconStyle = iconStyleDrop

    -- Beacon Size slider
    local sizeSlider = CreateCustomSlider(content, "Beacon Size", PB.LIMITS.size, function(v)
        return string.format("%d px", v)
    end, function(v)
        PB.SetSetting("size", v)
    end)
    sizeSlider:SetPoint("TOPLEFT", iconStyleDrop, "BOTTOMLEFT", 0, -6)
    controls.size = sizeSlider

    -- Vertical Offset (Y) slider
    local offsetYSlider = CreateCustomSlider(content, "Vertical Offset (Y)", PB.LIMITS.offsetY, function(v)
        return string.format("%d px", v)
    end, function(v)
        PB.SetSetting("offsetY", v)
    end)
    offsetYSlider:SetPoint("TOPLEFT", sizeSlider, "BOTTOMLEFT", 0, -4)
    controls.offsetY = offsetYSlider

    -- Horizontal Offset (X) slider
    local offsetXSlider = CreateCustomSlider(content, "Horizontal Offset (X)", PB.LIMITS.offsetX, function(v)
        return string.format("%d px", v)
    end, function(v)
        PB.SetSetting("offsetX", v)
    end)
    offsetXSlider:SetPoint("TOPLEFT", offsetYSlider, "BOTTOMLEFT", 0, -4)
    controls.offsetX = offsetXSlider

    -- Normal Opacity slider
    local opacitySlider = CreateCustomSlider(content, "Normal Opacity", PB.LIMITS.opacity, function(v)
        return string.format("%d%%", v)
    end, function(v)
        PB.SetSetting("opacity", v)
    end)
    opacitySlider:SetPoint("TOPLEFT", offsetXSlider, "BOTTOMLEFT", 0, -4)
    controls.opacity = opacitySlider

    -- Low Health Alert slider
    local lowHealthSlider = CreateCustomSlider(content, "Low Health Alert", PB.LIMITS.lowHealthThreshold, function(v)
        if v <= 0 then
            return "Off (0%)"
        end
        return string.format("%d%%", v)
    end, function(v)
        PB.SetSetting("lowHealthThreshold", v)
    end)
    lowHealthSlider:SetPoint("TOPLEFT", opacitySlider, "BOTTOMLEFT", 0, -4)
    controls.lowHealth = lowHealthSlider

    -- Embedded Live Preview stage (right column)
    previewStage = CreatePreviewStage(content)
    previewStage:SetPoint("TOPRIGHT", profileBar, "BOTTOMRIGHT", 0, -8)

    -- Preview toggle & state cycle buttons right below the preview stage
    local previewBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    previewBtn:SetSize(130, 22)
    previewBtn:SetPoint("TOPLEFT", previewStage, "BOTTOMLEFT", 0, -6)
    previewBtn:SetText("Preview: Off")
    previewBtn:SetScript("OnClick", function()
        CloseDropdownMenu()
        PB.previewEnabled = not PB.previewEnabled
        if not PB.previewEnabled then
            previewModeIndex = 1
        end
        PB.RefreshPreview()
    end)
    controls.previewButton = previewBtn

    local cycleBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    cycleBtn:SetSize(99, 22)
    cycleBtn:SetPoint("TOPRIGHT", previewStage, "BOTTOMRIGHT", 0, -6)
    cycleBtn:SetText("Cycle State")
    cycleBtn:SetScript("OnClick", function()
        CloseDropdownMenu()
        if not PB.previewEnabled then
            PB.previewEnabled = true
            previewModeIndex = 2
        else
            previewModeIndex = (previewModeIndex % #PREVIEW_MODES) + 1
        end
        PB.RefreshPreview()
    end)
    controls.cyclePreviewButton = cycleBtn

    -- Interactive Ring Colors (Priority Order) & Reset Colors button
    local ringHeader = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ringHeader:SetPoint("TOPLEFT", previewBtn, "BOTTOMLEFT", 2, -8)
    ringHeader:SetText("|cffd8c8ffRing Colors (Priority):|r")

    local resetColorsBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    resetColorsBtn:SetSize(84, 18)
    resetColorsBtn:SetPoint("TOPRIGHT", cycleBtn, "BOTTOMRIGHT", 0, -5)
    resetColorsBtn:SetText("Reset Colors")
    if resetColorsBtn.GetFontString and resetColorsBtn:GetFontString() then
        resetColorsBtn:GetFontString():SetFontObject("GameFontHighlightSmall")
    end
    resetColorsBtn:SetScript("OnClick", function()
        CloseDropdownMenu()
        PB.ResetColors()
    end)
    controls.resetColorsButton = resetColorsBtn

    local ringDefs = BuildRingSwatchDefs()
    local prevAnchor = ringHeader
    for i = 1, #ringDefs do
        local row = CreateColorSwatchRow(content, ringDefs[i])
        row:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", (i == 1) and -2 or 0, (i == 1) and -4 or -1)
        prevAnchor = row
    end

    local oorNote = content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    oorNote:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", 2, -3)
    oorNote:SetWidth(232)
    oorNote:SetJustifyH("LEFT")
    oorNote:SetText("Static rings dim to 55% (OoR) or 45% (Mounted).")

    local badgeHeader = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    badgeHeader:SetPoint("TOPLEFT", oorNote, "BOTTOMLEFT", 0, -6)
    badgeHeader:SetText("|cffd8c8ffCorner Badges (Top-Right):|r")

    local badgeDefs = BuildBadgeSwatchDefs()
    prevAnchor = badgeHeader
    for i = 1, #badgeDefs do
        local row = CreateColorSwatchRow(content, badgeDefs[i])
        row:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", (i == 1) and -2 or 0, (i == 1) and -3 or -1)
        prevAnchor = row
    end

    -- Static Fallback section bar across bottom
    local fallbackBar = CreateStaticFallbackBar(content)
    fallbackBar:SetPoint("TOPLEFT", profileBar, "BOTTOMLEFT", 0, -463)
    controls.fallbackBar = fallbackBar

    -- Modern Settings API & legacy InterfaceOptions callbacks
    panel.OnDefault = function()
        CloseDropdownMenu()
        PB.ResetDefaults()
    end
    panel.default = panel.OnDefault

    panel.OnRefresh = function()
        PB.RefreshOptionsUI()
        UpdateOptionsScrollLayout()
    end
    panel.refresh = panel.OnRefresh

    panel:SetScript("OnMouseDown", CloseDropdownMenu)
    panel:SetScript("OnSizeChanged", UpdateOptionsScrollLayout)

    panel:SetScript("OnShow", function()
        PB.RefreshOptionsUI()
        UpdateOptionsScrollLayout()
        if C_Timer and C_Timer.After then
            C_Timer.After(0, UpdateOptionsScrollLayout)
        end
    end)

    panel:SetScript("OnHide", function()
        CloseDropdownMenu()
        previewModeIndex = 1
        if PB.previewEnabled then
            PB.previewEnabled = false
            PB.RefreshPreview()
        end
        if optionsScrollBar then
            optionsScrollBar:SetValue(0)
        end
    end)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, "PetBeacon")
        if not category.ID then
            category.ID = "PetBeacon"
        end
        Settings.RegisterAddOnCategory(category)
        PB.settingsCategory = category
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end

    optionsPanel = panel
    PB.RefreshOptionsUI()
    return panel
end

function PB.OpenOptions()
    if not PB.isSupportedClass then
        print(PB.PREFIX .. ": Active on Warlock and Hunter characters only.")
        return
    end

    if not optionsPanel then
        PB.InitOptions()
    end

    if Settings and Settings.OpenToCategory and PB.settingsCategory then
        local ok = pcall(Settings.OpenToCategory, PB.settingsCategory:GetID())
        if not ok then
            print(PB.PREFIX .. ": Unable to open Options panel right now (try again out of combat).")
        end
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(optionsPanel)
        InterfaceOptionsFrame_OpenToCategory(optionsPanel)
    end
end
