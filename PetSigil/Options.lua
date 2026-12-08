-- PetSigil: Native Options -> Addons configuration panel and embedded live preview stage
local _, PS = ...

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
local customDropdownMenus = {}
local profileDropdownMenu = nil
local profileMenuButtons = {}
local popupsRegistered = false
local isRefreshingUI = false
local isUpdatingScroll = false
local previewModeIndex = 1

local OPTIONS_CONTENT_WIDTH = 600
local OPTIONS_CONTENT_HEIGHT = 684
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
    local cfg = PS.GetClassConfig()
    return {
        { value = PS.ICON_STYLE_PET, label = cfg.activePetLabel },
        { value = PS.ICON_STYLE_STATIC, label = "Static Marker" },
    }
end

local function GetExtraPetsOptions()
    return {
        { value = PS.EXTRA_PETS_BEACON, label = "Secondary Beacons" },
        { value = PS.EXTRA_PETS_HIDE, label = "Hide Nameplates Only" },
        { value = PS.EXTRA_PETS_IGNORE, label = "Default (Ignore)" },
    }
end

local function BuildRingSwatchDefs()
    local cfg = PS.GetClassConfig()
    local noun = cfg.petNoun or "pet"
    local passiveTip = cfg.supportsPhaseShift
        and "Static ring out of combat or on a Phase-Shifted Imp; pulses at 100% opacity during combat."
        or "Static ring out of combat; pulses at 100% opacity during combat."

    return {
        {
            group = "ring",
            key = PS.STATES.LOW_HEALTH,
            previewKey = "LOW_HEALTH",
            label = "1. Low Health (Pulse)",
            tooltip = "Pulsing ring at 100% opacity when your " .. noun .. "'s health drops below the Low Health Alert threshold.",
        },
        {
            group = "ring",
            key = PS.STATES.ATTACKING,
            previewKey = "ATTACKING",
            label = "2. Attacking",
            tooltip = "Static ring while your " .. noun .. " is actively engaging a hostile target (overrides Passive when using /petattack).",
        },
        {
            group = "ring",
            key = PS.STATES.PASSIVE,
            previewKey = "PASSIVE_COMBAT",
            label = "3. Passive (Combat Pulse)",
            tooltip = passiveTip,
        },
        {
            group = "ring",
            key = PS.STATES.DEFENSIVE,
            previewKey = "DEFENSIVE",
            label = "4. Defensive",
            tooltip = "Static ring while your " .. noun .. " is set to Defensive stance and not attacking or at low health.",
        },
        {
            group = "ring",
            key = PS.STATES.NORMAL,
            previewKey = "NORMAL",
            label = "5. Normal / Assist",
            tooltip = "Default active ring when your " .. noun .. " is healthy and not attacking, Passive, or Defensive. Uses your class color by default until customized.",
        },
    }
end

local function BuildBadgeSwatchDefs()
    local cfg = PS.GetClassConfig()
    local noun = cfg.petNoun or "pet"

    return {
        {
            group = "badge",
            key = PS.BADGES.CC,
            previewKey = "CC",
            label = "Pet CC'd",
            tooltip = "Top-right corner spiral badge when your " .. noun .. " is stunned, feared, banished, or otherwise crowd-controlled.",
        },
        {
            group = "badge",
            key = PS.BADGES.IDLE,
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
        if not self:IsEnabled() then
            return
        end
        local cur = self:GetValue()
        local nextVal = cur + (delta * limits.step)
        if nextVal < limits.min then
            nextVal = limits.min
        elseif nextVal > limits.max then
            nextVal = limits.max
        end
        self:SetValue(nextVal)
    end)

    container.label = label
    container.slider = slider
    container.thumb = thumb
    container.valueText = valueText
    container.formatFn = formatFn

    function container:SetEnabled(isEnabled)
        local enabled = isEnabled == true
        label:SetFontObject(enabled and "GameFontNormal" or "GameFontDisable")
        valueText:SetFontObject(enabled and "GameFontHighlightSmall" or "GameFontDisableSmall")
        slider:SetEnabled(enabled)
        slider:EnableMouseWheel(enabled)
        slider:SetAlpha(enabled and 1.0 or 0.45)
        thumb:SetDesaturated(not enabled)
    end

    return container
end

local function GetOptionLabel(options, value)
    for i = 1, #options do
        if options[i].value == value then
            return options[i].label
        end
    end
    return options[1].label
end

local function GetIconStyleLabel(value)
    return GetOptionLabel(GetIconStyleOptions(), value)
end

local function GetExtraPetsLabel(value)
    return GetOptionLabel(GetExtraPetsOptions(), value)
end

local function CloseDropdownMenu(exceptMenu)
    for i = 1, #customDropdownMenus do
        local menu = customDropdownMenus[i]
        if menu ~= exceptMenu and menu:IsShown() then
            menu:Hide()
        end
    end
    if profileDropdownMenu and profileDropdownMenu ~= exceptMenu and profileDropdownMenu:IsShown() then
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
    local ok, err = PS.CreateProfile(rawName, copyCurrent)
    if not ok and err then
        print(PS.PREFIX .. ": " .. err)
    end
end

local function EnsureProfilePopups()
    if popupsRegistered or not StaticPopupDialogs then
        return
    end
    popupsRegistered = true

    StaticPopupDialogs["PETSIGIL_NEW_PROFILE"] = {
        text = "Create a new PetSigil profile with default settings:",
        button1 = ACCEPT or "Create",
        button2 = CANCEL or "Cancel",
        hasEditBox = true,
        maxLetters = PS.MAX_PROFILE_NAME_LENGTH,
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

    StaticPopupDialogs["PETSIGIL_COPY_PROFILE"] = {
        text = "Create a copy of profile '%s' named:",
        button1 = ACCEPT or "Copy",
        button2 = CANCEL or "Cancel",
        hasEditBox = true,
        maxLetters = PS.MAX_PROFILE_NAME_LENGTH,
        OnShow = function(self, sourceProfile)
            local eb = GetPopupEditBox(self)
            if eb then
                local baseName = (type(sourceProfile) == "string" and sourceProfile ~= "")
                    and sourceProfile
                    or PS.GetActiveProfileName()
                    or PS.DEFAULT_PROFILE_NAME
                local suggested = PS.GetSuggestedCopyProfileName
                    and PS.GetSuggestedCopyProfileName(baseName)
                    or (baseName .. " Copy")
                if #suggested > PS.MAX_PROFILE_NAME_LENGTH then
                    suggested = string.sub(suggested, 1, PS.MAX_PROFILE_NAME_LENGTH)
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

    StaticPopupDialogs["PETSIGIL_DELETE_PROFILE"] = {
        text = "Delete PetSigil profile '%s'?\n\nAny characters using it will switch back to Default.",
        button1 = DELETE or "Delete",
        button2 = CANCEL or "Cancel",
        OnAccept = function(_, targetProfile)
            local profileToDelete = (type(targetProfile) == "string" and targetProfile ~= "")
                and targetProfile
                or PS.GetActiveProfileName()
            local ok, err = PS.DeleteProfile(profileToDelete)
            if not ok and err then
                print(PS.PREFIX .. ": " .. err)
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

    local names = PS.GetProfileNames()
    local activeName = PS.GetActiveProfileName()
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
            PS.SelectProfile(profName)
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
        CloseDropdownMenu(profileDropdownMenu)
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
            StaticPopup_Show("PETSIGIL_NEW_PROFILE")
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
        local active = PS.GetActiveProfileName()
        if StaticPopup_Show then
            StaticPopup_Show("PETSIGIL_COPY_PROFILE", active, nil, active)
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
        local active = PS.GetActiveProfileName()
        if active == PS.DEFAULT_PROFILE_NAME then
            return
        end
        if StaticPopup_Show then
            StaticPopup_Show("PETSIGIL_DELETE_PROFILE", active, nil, active)
        end
    end)

    local cfg = PS.GetClassConfig()
    local classTag = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    classTag:SetPoint("RIGHT", bar, "RIGHT", -10, 0)
    classTag:SetText(PS.FormatColorHex(PS.GetClassNormalColor()) .. cfg.className .. "|r")

    bar.dropdownButton = button
    bar.dropdownText = btnText
    bar.newButton = newBtn
    bar.copyButton = copyBtn
    bar.deleteButton = deleteBtn
    return bar
end

local function CreateCustomDropdown(parent, labelText, options, onSelect, menuParent, tooltipTitle, tooltipBody)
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

    local menu = CreateFrame("Frame", nil, menuParent or container)
    menu:SetFrameStrata("DIALOG")
    menu:SetFrameLevel(button:GetFrameLevel() + 20)
    menu:SetSize(200, (#options * 24) + 6)
    menu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
    menu:Hide()
    customDropdownMenus[#customDropdownMenus + 1] = menu

    local menuBg = menu:CreateTexture(nil, "BACKGROUND")
    menuBg:SetAllPoints(menu)
    menuBg:SetColorTexture(0.07, 0.07, 0.10, 0.98)
    ApplyBorderTextures(menu, 0.55, 0.38, 0.78, 0.95)

    for i = 1, #options do
        local opt = options[i]
        local item = CreateFrame("Button", nil, menu)
        item:SetSize(194, 22)
        item:SetPoint("TOPLEFT", menu, "TOPLEFT", 3, -3 - ((i - 1) * 24))

        local itemHL = item:CreateTexture(nil, "HIGHLIGHT")
        itemHL:SetAllPoints(item)
        itemHL:SetColorTexture(0.68, 0.36, 0.98, 0.28)

        local itemText = item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        itemText:SetPoint("LEFT", item, "LEFT", 8, 0)
        itemText:SetText(opt.label)

        item:SetScript("OnClick", function()
            menu:Hide()
            text:SetText(opt.label)
            onSelect(opt.value)
        end)
    end

    button:SetScript("OnClick", function()
        CloseDropdownMenu(menu)
        if menu:IsShown() then
            menu:Hide()
        else
            menu:Show()
        end
    end)

    if tooltipTitle and tooltipBody then
        if button.SetMotionScriptsWhileDisabled then
            button:SetMotionScriptsWhileDisabled(true)
        end
        button:SetScript("OnEnter", function(self)
            if not GameTooltip then
                return
            end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(tooltipTitle, 1, 1, 1)
            GameTooltip:AddLine(tooltipBody, 0.85, 0.85, 0.90, true)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
    end

    container.label = label
    container.button = button
    container.text = text
    container.arrow = arrow
    container.menu = menu

    function container:SetEnabled(isEnabled)
        local enabled = isEnabled == true
        label:SetFontObject(enabled and "GameFontNormal" or "GameFontDisable")
        text:SetFontObject(enabled and "GameFontHighlightSmall" or "GameFontDisableSmall")
        button:SetEnabled(enabled)
        button:SetAlpha(enabled and 1.0 or 0.55)
        arrow:SetDesaturated(not enabled)
        if not enabled and menu:IsShown() then
            menu:Hide()
        end
    end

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
    mockName:SetText("|cff4dff79" .. PS.GetClassConfig().activePetLabel .. "|r")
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
    previewBeacon = PS.CreateBeaconWidget(stage, nil, stage:GetFrameLevel() + 2)
    previewBeacon:Hide()

    return stage
end

local function SelectPreviewModeByKey(modeKey)
    for i = 1, #PREVIEW_MODES do
        if PREVIEW_MODES[i].key == modeKey then
            previewModeIndex = i
            PS.previewEnabled = true
            PS.RefreshPreview()
            return
        end
    end
end

local function GetSwatchColor(entry)
    if entry.group == "ring" then
        return PS.GetRingColor(entry.key)
    end
    return PS.GetBadgeColor(entry.key)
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
    local wasAutoNormal = (entry.group == "ring" and entry.key == PS.STATES.NORMAL and not PS.IsNormalColorCustom())
    local isInitializing = true

    local function OnColorChanged()
        if isInitializing or not ColorPickerFrame or not ColorPickerFrame.GetColorRGB then
            return
        end
        local r, g, b = ColorPickerFrame:GetColorRGB()
        PS.SetColor(entry.group, entry.key, r, g, b)
    end

    local function OnCancel(previousValues)
        if wasAutoNormal then
            PS.ClearNormalColorOverride()
            return
        end
        local r, g, b = origR, origG, origB
        if type(previousValues) == "table" then
            r = previousValues.r or previousValues[1] or origR
            g = previousValues.g or previousValues[2] or origG
            b = previousValues.b or previousValues[3] or origB
        end
        PS.SetColor(entry.group, entry.key, r, g, b)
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
    isInitializing = false
end

local function ApplySwatchCircleMask(frame, texture)
    if not frame.CreateMaskTexture then
        return nil
    end
    local mask = frame:CreateMaskTexture()
    mask:SetTexture(PS.CIRCLE_MASK_PATH, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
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

        local iconPath = PS.GetBadgeIconPath(entry.key)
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
            if entry.group == "ring" and entry.key == PS.STATES.NORMAL then
                suffix = PS.IsNormalColorCustom() and " (Custom)" or " (Class Default)"
            end
            GameTooltip:AddLine("Current: " .. PS.FormatColorHex(color) .. PS.FormatColorCode(color) .. "|r" .. suffix .. " — Click to customize.", 0.72, 0.72, 0.78, true)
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

function PS.RefreshColorSwatches()
    for i = 1, #colorSwatches do
        local row = colorSwatches[i]
        local color = GetSwatchColor(row.entry)
        if color then
            row.fill:SetColorTexture(color.r, color.g, color.b, 1.0)
            if row.badgeIcon then
                local ink = PS.GetBadgeIconColor(color)
                row.badgeIcon:SetVertexColor(ink.r, ink.g, ink.b, 1.0)
            end
        end
    end
end

local function FormatLiveStateLabel(stateKey, color, shouldPulse, isOutOfRange, isMounted)
    local name
    if stateKey == PS.STATES.LOW_HEALTH then
        name = "Low Health (Pulse)"
    elseif stateKey == PS.STATES.ATTACKING then
        name = "Attacking"
    elseif stateKey == PS.STATES.PASSIVE then
        name = shouldPulse and "Passive (Combat Pulse)" or "Passive (Out of Combat)"
    elseif stateKey == PS.STATES.DEFENSIVE then
        name = "Defensive"
    else
        name = "Normal / Assist"
    end

    if isMounted and not shouldPulse then
        name = name .. " (45% Mounted)"
    elseif isOutOfRange and not shouldPulse then
        name = name .. " (55% OoR)"
    end
    return PS.FormatColorHex(color) .. name .. "|r"
end

function PS.RefreshPreview()
    if not previewStage or not previewBeacon then
        return
    end

    if controls.previewButton then
        controls.previewButton:SetText(PS.previewEnabled and "Preview: On" or "Preview: Off")
    end

    if not PS.previewEnabled then
        previewBeacon:ResetTransitionTracking()
        previewBeacon:StopPulse()
        previewBeacon:ApplyBadge(PS.BADGES.NONE)
        previewBeacon:Hide()
        previewMockPlate:Hide()
        previewStateText:Hide()
        previewPlaceholder:Show()
        return
    end

    local db = PS.db or PS.DEFAULTS
    local activePetLabel = PS.GetClassConfig().activePetLabel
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

    local texturePath, texCoords = PS.GetBeaconIconInfo(true)
    previewBeacon:ApplyIcon(texturePath, texCoords)

    local mode = PREVIEW_MODES[previewModeIndex] or PREVIEW_MODES[1]
    local stateKey = PS.STATES.NORMAL
    local color = PS.GetRingColor(PS.STATES.NORMAL)
    local alpha = db.opacity / 100
    local shouldPulse = false
    local isOutOfRange = false
    local isMounted = false
    local isPassive = false
    local useSecretLowHealth = false
    local secretOverlayAlpha = nil
    local secretBeaconAlpha = nil
    local badgeType = PS.BADGES.NONE
    local labelText = PS.FormatColorHex(color) .. "Normal / Assist|r"

    if mode.key == "LIVE" then
        if PS.HasActivePet() then
            stateKey, color, alpha, shouldPulse, isOutOfRange, useSecretLowHealth, secretOverlayAlpha, secretBeaconAlpha, isMounted, isPassive = PS.EvaluatePetState()
            badgeType = PS.EvaluatePetBadge(isPassive)
        end
        labelText = FormatLiveStateLabel(stateKey, color, shouldPulse, isOutOfRange, isMounted)
        if badgeType == PS.BADGES.CC then
            labelText = labelText .. " + " .. PS.FormatColorHex(PS.GetBadgeColor(PS.BADGES.CC)) .. "CC|r"
        elseif badgeType == PS.BADGES.IDLE then
            labelText = labelText .. " + " .. PS.FormatColorHex(PS.GetBadgeColor(PS.BADGES.IDLE)) .. "Idle|r"
        end
    elseif mode.key == "DEFENSIVE" then
        stateKey = PS.STATES.DEFENSIVE
        color = PS.GetRingColor(PS.STATES.DEFENSIVE)
        labelText = PS.FormatColorHex(color) .. mode.label .. "|r"
    elseif mode.key == "ATTACKING" then
        stateKey = PS.STATES.ATTACKING
        color = PS.GetRingColor(PS.STATES.ATTACKING)
        labelText = PS.FormatColorHex(color) .. mode.label .. "|r"
    elseif mode.key == "OUT_OF_RANGE" then
        color = PS.GetRingColor(PS.STATES.NORMAL)
        alpha = math.min(alpha, PS.OUT_OF_RANGE_ALPHA)
        labelText = PS.FormatColorHex(color) .. mode.label .. "|r"
    elseif mode.key == "MOUNTED" then
        color = PS.GetRingColor(PS.STATES.NORMAL)
        alpha = math.min(alpha, PS.MOUNTED_ALPHA)
        isMounted = true
        labelText = PS.FormatColorHex(color) .. mode.label .. "|r"
    elseif mode.key == "LOW_HEALTH" then
        stateKey = PS.STATES.LOW_HEALTH
        color = PS.GetRingColor(PS.STATES.LOW_HEALTH)
        alpha = 1.0
        shouldPulse = true
        labelText = PS.FormatColorHex(color) .. mode.label .. "|r"
    elseif mode.key == "PASSIVE" then
        stateKey = PS.STATES.PASSIVE
        color = PS.GetRingColor(PS.STATES.PASSIVE)
        labelText = PS.FormatColorHex(color) .. mode.label .. "|r"
    elseif mode.key == "PASSIVE_COMBAT" then
        stateKey = PS.STATES.PASSIVE
        color = PS.GetRingColor(PS.STATES.PASSIVE)
        alpha = 1.0
        shouldPulse = true
        labelText = PS.FormatColorHex(color) .. mode.label .. "|r"
    elseif mode.key == "CC" then
        badgeType = PS.BADGES.CC
        local ccColor = PS.GetBadgeColor(PS.BADGES.CC)
        labelText = PS.FormatColorHex(ccColor) .. mode.label .. "|r"
        if not db.showCCBadge then
            labelText = labelText .. " |cff9a9aa8(Off)|r"
        end
    elseif mode.key == "IDLE" then
        badgeType = PS.BADGES.IDLE
        local idleColor = PS.GetBadgeColor(PS.BADGES.IDLE)
        labelText = PS.FormatColorHex(idleColor) .. mode.label .. "|r"
        if not db.showIdleBadge then
            labelText = labelText .. " |cff9a9aa8(Off)|r"
        end
    else
        labelText = PS.FormatColorHex(color) .. mode.label .. "|r"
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

function PS.RefreshStatusNote()
    if not statusText then
        return
    end
    local _, message = PS.GetFriendlyNameplateStatus()
    statusText:SetText(message)
end

local function SyncFallbackControlsUI()
    if not PS.db then
        return
    end
    local db = PS.db
    local active = db.enabled == true and db.fallbackEnabled == true

    if controls.fallbackLockButton then
        controls.fallbackLockButton:SetText(db.fallbackLocked and "Unlock Position" or "Lock Position")
        controls.fallbackLockButton:SetEnabled(active)
    end
    if controls.fallbackResetButton then
        controls.fallbackResetButton:SetEnabled(active)
    end
    if controls.fallbackHintText then
        if not db.enabled then
            controls.fallbackHintText:SetText("|cff8e8e9cPetSigil is disabled — enable PetSigil above to use the static fallback beacon.|r")
        elseif not active then
            controls.fallbackHintText:SetText("|cff8e8e9cDisabled — beacon hides whenever your pet's nameplate is unavailable.|r")
        elseif not db.fallbackLocked then
            controls.fallbackHintText:SetText("|cffd8c8ffUnlocked:|r Drag the mover on screen — Right-Click it or run |cffffffff/psi lock|r when done.")
        else
            controls.fallbackHintText:SetText("Used in instances or when pet nameplate is unavailable (0.3s open-world hold). Slash: /psi unlock, /psi lock, /psi resetpos.")
        end
    end
end

local function SetDependentCheckboxEnabled(check, label, enabled)
    if check then
        if check.SetMotionScriptsWhileDisabled then
            check:SetMotionScriptsWhileDisabled(true)
        end
        check:SetEnabled(enabled)
    end
    if label then
        label:SetFontObject(enabled and "GameFontNormal" or "GameFontDisable")
    end
end

local function SyncDependentControls(enabled)
    local isEnabled = not not enabled
    SetDependentCheckboxEnabled(controls.hidePetNameplate, controls.hidePetNameplateLabel, isEnabled)
    SetDependentCheckboxEnabled(controls.showCCBadge, controls.showCCBadgeLabel, isEnabled)
    SetDependentCheckboxEnabled(controls.showIdleBadge, controls.showIdleBadgeLabel, isEnabled)
    SetDependentCheckboxEnabled(controls.pulseOnStateChange, controls.pulseOnStateChangeLabel, isEnabled)
    SetDependentCheckboxEnabled(controls.fallbackEnabled, controls.fallbackEnabledLabel, isEnabled)

    if controls.iconStyle and controls.iconStyle.SetEnabled then
        controls.iconStyle:SetEnabled(isEnabled)
    end
    if controls.extraPetsMode and controls.extraPetsMode.SetEnabled then
        controls.extraPetsMode:SetEnabled(isEnabled)
    end

    if controls.size and controls.size.SetEnabled then
        controls.size:SetEnabled(isEnabled)
    end
    if controls.offsetY and controls.offsetY.SetEnabled then
        controls.offsetY:SetEnabled(isEnabled)
    end
    if controls.offsetX and controls.offsetX.SetEnabled then
        controls.offsetX:SetEnabled(isEnabled)
    end
    if controls.opacity and controls.opacity.SetEnabled then
        controls.opacity:SetEnabled(isEnabled)
    end
    if controls.lowHealth and controls.lowHealth.SetEnabled then
        controls.lowHealth:SetEnabled(isEnabled)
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
        PS.SetSetting("fallbackEnabled", self:GetChecked())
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
        PS.ResetFallbackPosition()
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
        if PS.db then
            PS.SetFallbackLocked(not PS.db.fallbackLocked)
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

function PS.RefreshOptionsUI()
    if not optionsPanel or not PS.db then
        return
    end

    isRefreshingUI = true
    local db = PS.db

    if controls.profileBar then
        local activeProfile = PS.GetActiveProfileName()
        controls.profileBar.dropdownText:SetText(activeProfile)
        if controls.profileBar.deleteButton then
            controls.profileBar.deleteButton:SetEnabled(activeProfile ~= PS.DEFAULT_PROFILE_NAME)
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
    SyncDependentControls(db.enabled)
    controls.iconStyle.text:SetText(GetIconStyleLabel(db.iconStyle))
    if controls.extraPetsMode then
        controls.extraPetsMode.text:SetText(GetExtraPetsLabel(db.extraPetsMode))
    end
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

    PS.RefreshStatusNote()
    PS.RefreshColorSwatches()
    PS.RefreshPreview()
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

function PS.InitOptions()
    if optionsPanel then
        return optionsPanel
    end

    local cfg = PS.GetClassConfig()
    local noun = cfg.petNoun or "pet"
    local panel = CreateFrame("Frame", "PetSigilOptionsPanel")
    panel.name = "PetSigil"

    local content = CreateOptionsScrollContainer(panel)

    local title = content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", content, "TOPLEFT", 16, -12)
    title:SetText("PetSigil")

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

    -- Enable PetSigil checkbox
    local enableCheck = CreateFrame("CheckButton", nil, content, "UICheckButtonTemplate")
    enableCheck:SetSize(24, 24)
    enableCheck:SetPoint("TOPLEFT", profileBar, "BOTTOMLEFT", -2, -8)
    local enableLabel = enableCheck:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    enableLabel:SetPoint("LEFT", enableCheck, "RIGHT", 6, 0)
    enableLabel:SetText("Enable PetSigil")
    enableCheck:SetScript("OnClick", function(self)
        CloseDropdownMenu()
        local checked = self:GetChecked()
        PS.SetSetting("enabled", checked)
        SyncDependentControls(checked)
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
        PS.SetSetting("hidePetNameplate", self:GetChecked())
    end)
    hidePlateCheck:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Hide Own Pet Nameplate", 1, 1, 1)
        GameTooltip:AddLine(
            "Hides your own pet's Blizzard or EllesmereUI nameplate (and secondary pet/guardian nameplates when Extra Pets & Guardians is set to Secondary Beacons) while PetSigil is enabled so only beacons appear. Other players' pets and NPCs are unaffected.",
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
        PS.SetSetting("showCCBadge", self:GetChecked())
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
        PS.SetSetting("showIdleBadge", self:GetChecked())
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
        PS.SetSetting("pulseOnStateChange", checked)
        if checked and PS.previewEnabled and previewBeacon and previewBeacon:IsShown() and not previewBeacon._previewMounted then
            if not previewBeacon._isPulsing and previewBeacon._previewColor then
                previewBeacon:TriggerRingTransitionPulse(previewBeacon._previewColor)
            end
            if previewBeacon._previewBadge and previewBeacon._previewBadge ~= PS.BADGES.NONE then
                local badgeColor = PS.GetBadgeColor(previewBeacon._previewBadge)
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
    local iconStyleDrop = CreateCustomDropdown(content, "Icon Style", GetIconStyleOptions(), function(value)
        PS.SetSetting("iconStyle", value)
    end, panel)
    iconStyleDrop:SetPoint("TOPLEFT", pulseChangeCheck, "BOTTOMLEFT", 2, -6)
    controls.iconStyle = iconStyleDrop

    -- Extra Pets & Guardians dropdown
    local extraPetsDrop = CreateCustomDropdown(
        content,
        "Extra Pets & Guardians",
        GetExtraPetsOptions(),
        function(value)
            PS.SetSetting("extraPetsMode", value)
        end,
        panel,
        "Extra Pets & Guardians",
        "Controls how PetSigil handles additional owned combat pets and guardians (e.g., Hunter's Hawk, Animal Companion, Dire Beasts, or Warlock minions; excludes non-combat vanity pets).\n\nSecondary Beacons: Displays a compact 70% world-space beacon (live 2D portrait, Low Health, Attacking, and CC alerts) and hides their nameplate when Hide Own Pet Nameplate is enabled.\nHide Nameplates Only: Suppresses their default/EllesmereUI nameplates without showing secondary beacons.\nDefault (Ignore): Leaves extra pets and guardians untouched."
    )
    extraPetsDrop:SetPoint("TOPLEFT", iconStyleDrop, "BOTTOMLEFT", 0, -4)
    controls.extraPetsMode = extraPetsDrop

    -- Beacon Size slider
    local sizeSlider = CreateCustomSlider(content, "Beacon Size", PS.LIMITS.size, function(v)
        return string.format("%d px", v)
    end, function(v)
        PS.SetSetting("size", v)
    end)
    sizeSlider:SetPoint("TOPLEFT", extraPetsDrop, "BOTTOMLEFT", 0, -6)
    controls.size = sizeSlider

    -- Vertical Offset (Y) slider
    local offsetYSlider = CreateCustomSlider(content, "Vertical Offset (Y)", PS.LIMITS.offsetY, function(v)
        return string.format("%d px", v)
    end, function(v)
        PS.SetSetting("offsetY", v)
    end)
    offsetYSlider:SetPoint("TOPLEFT", sizeSlider, "BOTTOMLEFT", 0, -4)
    controls.offsetY = offsetYSlider

    -- Horizontal Offset (X) slider
    local offsetXSlider = CreateCustomSlider(content, "Horizontal Offset (X)", PS.LIMITS.offsetX, function(v)
        return string.format("%d px", v)
    end, function(v)
        PS.SetSetting("offsetX", v)
    end)
    offsetXSlider:SetPoint("TOPLEFT", offsetYSlider, "BOTTOMLEFT", 0, -4)
    controls.offsetX = offsetXSlider

    -- Normal Opacity slider
    local opacitySlider = CreateCustomSlider(content, "Normal Opacity", PS.LIMITS.opacity, function(v)
        return string.format("%d%%", v)
    end, function(v)
        PS.SetSetting("opacity", v)
    end)
    opacitySlider:SetPoint("TOPLEFT", offsetXSlider, "BOTTOMLEFT", 0, -4)
    controls.opacity = opacitySlider

    -- Low Health Alert slider
    local lowHealthSlider = CreateCustomSlider(content, "Low Health Alert", PS.LIMITS.lowHealthThreshold, function(v)
        if v <= 0 then
            return "Off (0%)"
        end
        return string.format("%d%%", v)
    end, function(v)
        PS.SetSetting("lowHealthThreshold", v)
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
        PS.previewEnabled = not PS.previewEnabled
        if not PS.previewEnabled then
            previewModeIndex = 1
        end
        PS.RefreshPreview()
    end)
    controls.previewButton = previewBtn

    local cycleBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    cycleBtn:SetSize(99, 22)
    cycleBtn:SetPoint("TOPRIGHT", previewStage, "BOTTOMRIGHT", 0, -6)
    cycleBtn:SetText("Cycle State")
    cycleBtn:SetScript("OnClick", function()
        CloseDropdownMenu()
        if not PS.previewEnabled then
            PS.previewEnabled = true
            previewModeIndex = 2
        else
            previewModeIndex = (previewModeIndex % #PREVIEW_MODES) + 1
        end
        PS.RefreshPreview()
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
        PS.ResetColors()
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
    fallbackBar:SetPoint("TOPLEFT", profileBar, "BOTTOMLEFT", 0, -482)
    controls.fallbackBar = fallbackBar

    -- Modern Settings API & legacy InterfaceOptions callbacks
    panel.OnDefault = function()
        CloseDropdownMenu()
        PS.ResetDefaults()
    end
    panel.default = panel.OnDefault

    panel.OnRefresh = function()
        PS.RefreshOptionsUI()
        UpdateOptionsScrollLayout()
    end
    panel.refresh = panel.OnRefresh

    panel:SetScript("OnMouseDown", CloseDropdownMenu)
    panel:SetScript("OnSizeChanged", UpdateOptionsScrollLayout)

    panel:SetScript("OnShow", function()
        PS.RefreshOptionsUI()
        UpdateOptionsScrollLayout()
        if C_Timer and C_Timer.After then
            C_Timer.After(0, UpdateOptionsScrollLayout)
        end
    end)

    panel:SetScript("OnHide", function()
        CloseDropdownMenu()
        previewModeIndex = 1
        if PS.previewEnabled then
            PS.previewEnabled = false
            PS.RefreshPreview()
        end
        if optionsScrollBar then
            optionsScrollBar:SetValue(0)
        end
    end)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, "PetSigil")
        if not category.ID then
            category.ID = "PetSigil"
        end
        Settings.RegisterAddOnCategory(category)
        PS.settingsCategory = category
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end

    optionsPanel = panel
    PS.RefreshOptionsUI()
    return panel
end

function PS.OpenOptions()
    if not PS.isSupportedClass then
        print(PS.PREFIX .. ": Active on Warlock and Hunter characters only.")
        return
    end

    if InCombatLockdown and InCombatLockdown() then
        print(PS.PREFIX .. ": Unable to open Options panel during combat (try again out of combat).")
        return
    end

    if not optionsPanel then
        PS.InitOptions()
    end

    if Settings and Settings.OpenToCategory and PS.settingsCategory then
        local ok = pcall(Settings.OpenToCategory, PS.settingsCategory:GetID())
        if not ok then
            print(PS.PREFIX .. ": Unable to open Options panel right now (try again out of combat).")
        end
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(optionsPanel)
        InterfaceOptionsFrame_OpenToCategory(optionsPanel)
    end
end
