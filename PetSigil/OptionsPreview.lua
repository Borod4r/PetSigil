-- PetSigil: Embedded Options live preview stage, state cycling, and ring/badge color pickers
local _, PS = ...

local OptionsUI = PS.OptionsUI

local previewStage = nil
local previewBeacon = nil
local previewMockPlate = nil
local previewPlaceholder = nil
local previewStateText = nil
local previewButton = nil
local cyclePreviewButton = nil
local colorSwatches = {}
local previewModeIndex = 1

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

local function CreatePreviewStage(parent)
    local stage = CreateFrame("Frame", nil, parent)
    stage:SetSize(235, 224)
    stage:SetClipsChildren(true)

    local bg = stage:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(stage)
    bg:SetColorTexture(0.06, 0.06, 0.09, 0.92)
    OptionsUI.ApplyBorderTextures(stage, 0.35, 0.32, 0.44, 0.95)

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
    OptionsUI.ApplyBorderTextures(mockPlate, 0.25, 0.25, 0.30, 0.95)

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
    OptionsUI.CloseDropdownMenus()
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
        OptionsUI.ApplyBorderTextures(swatch, 0.55, 0.55, 0.62, 0.95)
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

    if previewButton then
        previewButton:SetText(PS.previewEnabled and "Preview: On" or "Preview: Off")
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

function OptionsUI.TriggerPreviewPulseDemo()
    if PS.previewEnabled and previewBeacon and previewBeacon:IsShown() and not previewBeacon._previewMounted then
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
end

function OptionsUI.ResetPreviewState()
    previewModeIndex = 1
    if PS.previewEnabled then
        PS.previewEnabled = false
        PS.RefreshPreview()
    end
end

function OptionsUI.CreatePreviewAndColorsSection(content, anchorFrame)
    colorSwatches = {}

    previewStage = CreatePreviewStage(content)
    previewStage:SetPoint("TOPRIGHT", anchorFrame, "BOTTOMRIGHT", 0, -8)

    local previewBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    previewBtn:SetSize(130, 22)
    previewBtn:SetPoint("TOPLEFT", previewStage, "BOTTOMLEFT", 0, -6)
    previewBtn:SetText("Preview: Off")
    previewBtn:SetScript("OnClick", function()
        OptionsUI.CloseDropdownMenus()
        PS.previewEnabled = not PS.previewEnabled
        if not PS.previewEnabled then
            previewModeIndex = 1
        end
        PS.RefreshPreview()
    end)
    previewButton = previewBtn

    local cycleBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    cycleBtn:SetSize(99, 22)
    cycleBtn:SetPoint("TOPRIGHT", previewStage, "BOTTOMRIGHT", 0, -6)
    cycleBtn:SetText("Cycle State")
    cycleBtn:SetScript("OnClick", function()
        OptionsUI.CloseDropdownMenus()
        if not PS.previewEnabled then
            PS.previewEnabled = true
            previewModeIndex = 2
        else
            previewModeIndex = (previewModeIndex % #PREVIEW_MODES) + 1
        end
        PS.RefreshPreview()
    end)
    cyclePreviewButton = cycleBtn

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
        OptionsUI.CloseDropdownMenus()
        PS.ResetColors()
    end)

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

    return {
        previewStage = previewStage,
        previewButton = previewButton,
        cyclePreviewButton = cyclePreviewButton,
        resetColorsButton = resetColorsBtn,
    }
end
