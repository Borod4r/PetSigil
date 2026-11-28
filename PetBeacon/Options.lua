-- PetBeacon: Native Options -> Addons configuration panel and embedded live preview stage
local _, PB = ...

local optionsPanel = nil
local controls = {}
local colorSwatches = {}
local previewStage = nil
local previewBeacon = nil
local previewMockPlate = nil
local previewPlaceholder = nil
local previewStateText = nil
local statusText = nil
local dropdownMenu = nil
local isRefreshingUI = false
local previewModeIndex = 1

local ICON_STYLE_OPTIONS = {
    { value = PB.ICON_STYLE_DEMON, label = "Active Demon" },
    { value = PB.ICON_STYLE_STATIC, label = "Static Marker" },
}

local PREVIEW_MODES = {
    { key = "LIVE", label = "Live" },
    { key = "NORMAL", label = "Normal / Assist" },
    { key = "ATTACKING", label = "Attacking" },
    { key = "OUT_OF_RANGE", label = "Out of Range (55%)" },
    { key = "LOW_HEALTH", label = "Low Health (Pulse)" },
    { key = "PASSIVE", label = "Passive (Out of Combat)" },
    { key = "PASSIVE_COMBAT", label = "Passive (Combat Pulse)" },
    { key = "CC", label = "Pet CC'd (Badge)" },
    { key = "IDLE", label = "Idle in Combat (Badge)" },
}

local RING_SWATCH_DEFS = {
    {
        group = "ring",
        key = PB.STATES.LOW_HEALTH,
        previewKey = "LOW_HEALTH",
        label = "1. Low Health (Pulse)",
        tooltip = "Pulsing ring at 100% opacity when your demon's health drops below the Low Health Alert threshold.",
    },
    {
        group = "ring",
        key = PB.STATES.ATTACKING,
        previewKey = "ATTACKING",
        label = "2. Attacking",
        tooltip = "Static ring while your demon is actively engaging a hostile target (overrides Passive when using /petattack).",
    },
    {
        group = "ring",
        key = PB.STATES.PASSIVE,
        previewKey = "PASSIVE",
        label = "3. Passive (Combat Pulse)",
        tooltip = "Static ring out of combat or on a Phase-Shifted Imp; pulses at 100% opacity during combat.",
    },
    {
        group = "ring",
        key = PB.STATES.NORMAL,
        previewKey = "NORMAL",
        label = "4. Normal / Assist",
        tooltip = "Default active ring when your demon is healthy and not attacking or Passive.",
    },
}

local BADGE_SWATCH_DEFS = {
    {
        group = "badge",
        key = PB.BADGES.CC,
        previewKey = "CC",
        label = "Pet CC'd",
        tooltip = "Top-right corner spiral badge when your demon is stunned, feared, banished, or otherwise crowd-controlled.",
    },
    {
        group = "badge",
        key = PB.BADGES.IDLE,
        previewKey = "IDLE",
        label = "Idle in Combat",
        tooltip = "Top-right corner clock badge when you are in combat and your demon has no target for 2 seconds.",
    },
}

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
    container:SetSize(310, 44)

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
    for i = 1, #ICON_STYLE_OPTIONS do
        if ICON_STYLE_OPTIONS[i].value == value then
            return ICON_STYLE_OPTIONS[i].label
        end
    end
    return "Active Demon"
end

local function CloseDropdownMenu()
    if dropdownMenu and dropdownMenu:IsShown() then
        dropdownMenu:Hide()
    end
end

local function CreateCustomDropdown(parent, labelText, onSelect)
    local container = CreateFrame("Frame", nil, parent)
    container:SetSize(310, 46)

    local label = container:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
    label:SetText(labelText)

    local button = CreateFrame("Button", nil, container)
    button:SetSize(200, 24)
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

    dropdownMenu = CreateFrame("Frame", nil, container)
    dropdownMenu:SetFrameStrata("DIALOG")
    dropdownMenu:SetFrameLevel(button:GetFrameLevel() + 20)
    dropdownMenu:SetSize(200, (#ICON_STYLE_OPTIONS * 24) + 6)
    dropdownMenu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
    dropdownMenu:Hide()

    local menuBg = dropdownMenu:CreateTexture(nil, "BACKGROUND")
    menuBg:SetAllPoints(dropdownMenu)
    menuBg:SetColorTexture(0.07, 0.07, 0.10, 0.98)
    ApplyBorderTextures(dropdownMenu, 0.55, 0.38, 0.78, 0.95)

    for i = 1, #ICON_STYLE_OPTIONS do
        local opt = ICON_STYLE_OPTIONS[i]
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
    stage:SetSize(235, 210)
    stage:SetClipsChildren(true)

    local bg = stage:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(stage)
    bg:SetColorTexture(0.06, 0.06, 0.09, 0.92)
    ApplyBorderTextures(stage, 0.35, 0.32, 0.44, 0.95)

    local header = stage:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    header:SetPoint("TOP", stage, "TOP", 0, -8)
    header:SetText("Live Preview")

    -- Mock friendly nameplate anchor positioned near lower center of stage
    local mockPlate = CreateFrame("Frame", nil, stage)
    mockPlate:SetSize(112, 16)
    mockPlate:SetPoint("CENTER", stage, "CENTER", 0, -44)
    mockPlate:Hide()

    local mockName = mockPlate:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mockName:SetPoint("BOTTOM", mockPlate, "TOP", 0, 2)
    mockName:SetText("|cff4dff79Active Demon|r")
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

    local function OnColorChanged()
        if not ColorPickerFrame or not ColorPickerFrame.GetColorRGB then
            return
        end
        local r, g, b = ColorPickerFrame:GetColorRGB()
        PB.SetColor(entry.group, entry.key, r, g, b)
    end

    local function OnCancel(previousValues)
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
            GameTooltip:AddLine("Current: " .. PB.FormatColorHex(color) .. PB.FormatColorCode(color) .. "|r — Click to customize.", 0.72, 0.72, 0.78, true)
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

local function FormatLiveStateLabel(stateKey, color, shouldPulse, isOutOfRange)
    local name
    if stateKey == PB.STATES.LOW_HEALTH then
        name = "Low Health (Pulse)"
    elseif stateKey == PB.STATES.ATTACKING then
        name = "Attacking"
    elseif stateKey == PB.STATES.PASSIVE then
        name = shouldPulse and "Passive (Combat Pulse)" or "Passive (Out of Combat)"
    else
        name = "Normal / Assist"
    end

    if isOutOfRange and not shouldPulse then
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
        previewBeacon:StopPulse()
        previewBeacon:ApplyBadge(PB.BADGES.NONE)
        previewBeacon:Hide()
        previewMockPlate:Hide()
        previewStateText:Hide()
        previewPlaceholder:Show()
        return
    end

    local db = PB.db or PB.DEFAULTS
    previewPlaceholder:Hide()
    previewMockPlate:Show()
    if db.hidePetNameplate then
        previewMockPlate:SetAlpha(0.28)
        if previewMockPlate.nameText then
            previewMockPlate.nameText:SetText("|cff9a9aa8Active Demon (Hidden)|r")
        end
    else
        previewMockPlate:SetAlpha(1.0)
        if previewMockPlate.nameText then
            previewMockPlate.nameText:SetText("|cff4dff79Active Demon|r")
        end
    end
    previewStateText:Show()

    previewBeacon:ApplySize(db.size)

    local texturePath, texCoords = PB.GetBeaconIconInfo(true)
    previewBeacon:ApplyIcon(texturePath, texCoords)

    local mode = PREVIEW_MODES[previewModeIndex] or PREVIEW_MODES[1]
    local stateKey = PB.STATES.NORMAL
    local color = PB.GetRingColor(PB.STATES.NORMAL)
    local alpha = db.opacity / 100
    local shouldPulse = false
    local isOutOfRange = false
    local useSecretLowHealth = false
    local secretOverlayAlpha = nil
    local secretBeaconAlpha = nil
    local badgeType = PB.BADGES.NONE
    local labelText = PB.FormatColorHex(color) .. "Normal / Assist|r"

    if mode.key == "LIVE" then
        if PB.HasActivePet() then
            stateKey, color, alpha, shouldPulse, isOutOfRange, useSecretLowHealth, secretOverlayAlpha, secretBeaconAlpha = PB.EvaluatePetState()
            badgeType = PB.EvaluatePetBadge(PB.IsPetPassive())
        end
        labelText = FormatLiveStateLabel(stateKey, color, shouldPulse, isOutOfRange)
        if badgeType == PB.BADGES.CC then
            labelText = labelText .. " + " .. PB.FormatColorHex(PB.GetBadgeColor(PB.BADGES.CC)) .. "CC|r"
        elseif badgeType == PB.BADGES.IDLE then
            labelText = labelText .. " + " .. PB.FormatColorHex(PB.GetBadgeColor(PB.BADGES.IDLE)) .. "Idle|r"
        end
    elseif mode.key == "ATTACKING" then
        stateKey = PB.STATES.ATTACKING
        color = PB.GetRingColor(PB.STATES.ATTACKING)
        labelText = PB.FormatColorHex(color) .. mode.label .. "|r"
    elseif mode.key == "OUT_OF_RANGE" then
        color = PB.GetRingColor(PB.STATES.NORMAL)
        alpha = PB.OUT_OF_RANGE_ALPHA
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
    previewBeacon:ClearAllPoints()
    previewBeacon:SetPoint("BOTTOM", previewMockPlate, "TOP", db.offsetX, db.offsetY)
    previewBeacon:Show()

    previewStateText:SetText(labelText)
end

function PB.RefreshStatusNote()
    if not statusText then
        return
    end
    local _, message = PB.GetFriendlyNameplateStatus()
    statusText:SetText(message)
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
end

function PB.RefreshOptionsUI()
    if not optionsPanel or not PB.db then
        return
    end

    isRefreshingUI = true
    local db = PB.db

    controls.enabled:SetChecked(db.enabled)
    controls.hidePetNameplate:SetChecked(db.hidePetNameplate)
    controls.showCCBadge:SetChecked(db.showCCBadge)
    controls.showIdleBadge:SetChecked(db.showIdleBadge)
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

function PB.InitOptions()
    if optionsPanel then
        return optionsPanel
    end

    local panel = CreateFrame("Frame", "PetBeaconOptionsPanel")
    panel.name = "PetBeacon"

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
    title:SetText("PetBeacon")

    local subtitle = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    subtitle:SetText("Circular world-space tracking beacon above your active Warlock demon.")

    -- Friendly Nameplates status banner
    local statusBox = CreateFrame("Frame", nil, panel)
    statusBox:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", 0, -10)
    statusBox:SetSize(575, 34)

    local statusBg = statusBox:CreateTexture(nil, "BACKGROUND")
    statusBg:SetAllPoints(statusBox)
    statusBg:SetColorTexture(0.08, 0.08, 0.11, 0.85)
    ApplyBorderTextures(statusBox, 0.30, 0.28, 0.38, 0.90)

    statusText = statusBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("LEFT", statusBox, "LEFT", 10, 0)
    statusText:SetPoint("RIGHT", statusBox, "RIGHT", -10, 0)
    statusText:SetJustifyH("LEFT")
    statusText:SetWordWrap(true)

    -- Enable PetBeacon checkbox
    local enableCheck = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    enableCheck:SetSize(26, 26)
    enableCheck:SetPoint("TOPLEFT", statusBox, "BOTTOMLEFT", -2, -10)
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
    local hidePlateCheck = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    hidePlateCheck:SetSize(26, 26)
    hidePlateCheck:SetPoint("TOPLEFT", enableCheck, "BOTTOMLEFT", 0, -1)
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
    local ccBadgeCheck = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    ccBadgeCheck:SetSize(26, 26)
    ccBadgeCheck:SetPoint("TOPLEFT", hidePlateCheck, "BOTTOMLEFT", 0, -1)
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
            "Displays a top-right spiral corner badge (default cyan) when your demon is stunned, feared, banished, or otherwise crowd-controlled.",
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
    local idleBadgeCheck = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    idleBadgeCheck:SetSize(26, 26)
    idleBadgeCheck:SetPoint("TOPLEFT", ccBadgeCheck, "BOTTOMLEFT", 0, -1)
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
        GameTooltip:AddLine(
            "Displays a top-right clock corner badge (default yellow) when you are in combat and your demon has no target for 2 seconds. Automatically suppressed while Passive, CC'd, or on a Phase-Shifted Imp.",
            0.85, 0.85, 0.90, true
        )
        GameTooltip:Show()
    end)
    idleBadgeCheck:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    controls.showIdleBadge = idleBadgeCheck
    controls.showIdleBadgeLabel = idleBadgeLabel

    -- Icon Style dropdown
    local iconStyleDrop = CreateCustomDropdown(panel, "Icon Style", function(value)
        PB.SetSetting("iconStyle", value)
    end)
    iconStyleDrop:SetPoint("TOPLEFT", idleBadgeCheck, "BOTTOMLEFT", 2, -6)
    controls.iconStyle = iconStyleDrop

    -- Beacon Size slider
    local sizeSlider = CreateCustomSlider(panel, "Beacon Size", PB.LIMITS.size, function(v)
        return string.format("%d px", v)
    end, function(v)
        PB.SetSetting("size", v)
    end)
    sizeSlider:SetPoint("TOPLEFT", iconStyleDrop, "BOTTOMLEFT", 0, -8)
    controls.size = sizeSlider

    -- Vertical Offset (Y) slider
    local offsetYSlider = CreateCustomSlider(panel, "Vertical Offset (Y)", PB.LIMITS.offsetY, function(v)
        return string.format("%d px", v)
    end, function(v)
        PB.SetSetting("offsetY", v)
    end)
    offsetYSlider:SetPoint("TOPLEFT", sizeSlider, "BOTTOMLEFT", 0, -6)
    controls.offsetY = offsetYSlider

    -- Horizontal Offset (X) slider
    local offsetXSlider = CreateCustomSlider(panel, "Horizontal Offset (X)", PB.LIMITS.offsetX, function(v)
        return string.format("%d px", v)
    end, function(v)
        PB.SetSetting("offsetX", v)
    end)
    offsetXSlider:SetPoint("TOPLEFT", offsetYSlider, "BOTTOMLEFT", 0, -6)
    controls.offsetX = offsetXSlider

    -- Normal Opacity slider
    local opacitySlider = CreateCustomSlider(panel, "Normal Opacity", PB.LIMITS.opacity, function(v)
        return string.format("%d%%", v)
    end, function(v)
        PB.SetSetting("opacity", v)
    end)
    opacitySlider:SetPoint("TOPLEFT", offsetXSlider, "BOTTOMLEFT", 0, -6)
    controls.opacity = opacitySlider

    -- Low Health Alert slider
    local lowHealthSlider = CreateCustomSlider(panel, "Low Health Alert", PB.LIMITS.lowHealthThreshold, function(v)
        if v <= 0 then
            return "Off (0%)"
        end
        return string.format("%d%%", v)
    end, function(v)
        PB.SetSetting("lowHealthThreshold", v)
    end)
    lowHealthSlider:SetPoint("TOPLEFT", opacitySlider, "BOTTOMLEFT", 0, -6)
    controls.lowHealth = lowHealthSlider

    -- Embedded Live Preview stage (right column)
    previewStage = CreatePreviewStage(panel)
    previewStage:SetPoint("TOPRIGHT", statusBox, "BOTTOMRIGHT", 0, -10)

    -- Preview toggle & state cycle buttons right below the preview stage
    local previewBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    previewBtn:SetSize(130, 24)
    previewBtn:SetPoint("TOPLEFT", previewStage, "BOTTOMLEFT", 0, -8)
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

    local cycleBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    cycleBtn:SetSize(99, 24)
    cycleBtn:SetPoint("TOPRIGHT", previewStage, "BOTTOMRIGHT", 0, -8)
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
    local ringHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ringHeader:SetPoint("TOPLEFT", previewBtn, "BOTTOMLEFT", 2, -10)
    ringHeader:SetText("|cffd8c8ffRing Colors (Priority):|r")

    local resetColorsBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    resetColorsBtn:SetSize(84, 18)
    resetColorsBtn:SetPoint("TOPRIGHT", cycleBtn, "BOTTOMRIGHT", 0, -7)
    resetColorsBtn:SetText("Reset Colors")
    if resetColorsBtn.GetFontString and resetColorsBtn:GetFontString() then
        resetColorsBtn:GetFontString():SetFontObject("GameFontHighlightSmall")
    end
    resetColorsBtn:SetScript("OnClick", function()
        CloseDropdownMenu()
        PB.ResetColors()
    end)
    controls.resetColorsButton = resetColorsBtn

    local prevAnchor = ringHeader
    for i = 1, #RING_SWATCH_DEFS do
        local row = CreateColorSwatchRow(panel, RING_SWATCH_DEFS[i])
        row:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", (i == 1) and -2 or 0, (i == 1) and -5 or -2)
        prevAnchor = row
    end

    local oorNote = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    oorNote:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", 2, -3)
    oorNote:SetWidth(232)
    oorNote:SetJustifyH("LEFT")
    oorNote:SetText("Out of Range dims static rings to 55%.")

    local badgeHeader = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    badgeHeader:SetPoint("TOPLEFT", oorNote, "BOTTOMLEFT", 0, -7)
    badgeHeader:SetText("|cffd8c8ffCorner Badges (Top-Right):|r")

    prevAnchor = badgeHeader
    for i = 1, #BADGE_SWATCH_DEFS do
        local row = CreateColorSwatchRow(panel, BADGE_SWATCH_DEFS[i])
        row:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", (i == 1) and -2 or 0, (i == 1) and -4 or -2)
        prevAnchor = row
    end

    -- Modern Settings API & legacy InterfaceOptions callbacks
    panel.OnDefault = function()
        CloseDropdownMenu()
        PB.ResetDefaults()
    end
    panel.default = panel.OnDefault

    panel.OnRefresh = function()
        PB.RefreshOptionsUI()
    end
    panel.refresh = panel.OnRefresh

    panel:SetScript("OnMouseDown", CloseDropdownMenu)

    panel:SetScript("OnShow", function()
        PB.RefreshOptionsUI()
    end)

    panel:SetScript("OnHide", function()
        CloseDropdownMenu()
        previewModeIndex = 1
        if PB.previewEnabled then
            PB.previewEnabled = false
            PB.RefreshPreview()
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
    if not PB.isWarlock then
        print(PB.PREFIX .. ": Active on Warlock characters only.")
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
