-- PetSigil: Native Options -> Addons configuration panel, profile bar, status banner, and layout
local _, PS = ...

local OptionsUI = PS.OptionsUI

local optionsPanel = nil
local optionsScrollFrame = nil
local optionsScrollChild = nil
local optionsScrollBar = nil
local optionsScrollThumb = nil
local controls = {}
local statusText = nil
local profileDropdownMenu = nil
local profileMenuButtons = {}
local popupsRegistered = false
local isUpdatingScroll = false

local OPTIONS_CONTENT_WIDTH = 600
local OPTIONS_CONTENT_HEIGHT = 684
local OPTIONS_SCROLL_STEP = 36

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

local function GetIconStyleLabel(value)
    return OptionsUI.GetOptionLabel(GetIconStyleOptions(), value)
end

local function GetExtraPetsLabel(value)
    return OptionsUI.GetOptionLabel(GetExtraPetsOptions(), value)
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
    OptionsUI.ApplyBorderTextures(bar, 0.30, 0.28, 0.38, 0.90)

    local label = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", bar, "LEFT", 10, 0)
    label:SetText("Profile:")

    local button = CreateFrame("Button", nil, bar)
    button:SetSize(185, 20)
    button:SetPoint("LEFT", label, "RIGHT", 8, 0)

    local btnBg = button:CreateTexture(nil, "BACKGROUND")
    btnBg:SetAllPoints(button)
    btnBg:SetColorTexture(0.09, 0.09, 0.12, 0.95)
    OptionsUI.ApplyBorderTextures(button, 0.42, 0.42, 0.48, 0.9)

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
    OptionsUI.RegisterDropdownMenu(profileDropdownMenu)

    local menuBg = profileDropdownMenu:CreateTexture(nil, "BACKGROUND")
    menuBg:SetAllPoints(profileDropdownMenu)
    menuBg:SetColorTexture(0.07, 0.07, 0.10, 0.98)
    OptionsUI.ApplyBorderTextures(profileDropdownMenu, 0.55, 0.38, 0.78, 0.95)

    button:SetScript("OnClick", function()
        OptionsUI.CloseDropdownMenus(profileDropdownMenu)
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
        OptionsUI.CloseDropdownMenus()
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
        OptionsUI.CloseDropdownMenus()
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
        OptionsUI.CloseDropdownMenus()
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

local function SyncDependentControls(enabled)
    local isEnabled = not not enabled
    local dependentCheckboxes = {
        controls.hidePetNameplate,
        controls.showCCBadge,
        controls.showIdleBadge,
        controls.pulseOnStateChange,
        controls.fallbackEnabled,
    }
    for i = 1, #dependentCheckboxes do
        local check = dependentCheckboxes[i]
        if check and check.SetControlEnabled then
            check:SetControlEnabled(isEnabled)
        end
    end

    local dependentContainers = {
        controls.iconStyle,
        controls.extraPetsMode,
        controls.size,
        controls.offsetY,
        controls.offsetX,
        controls.opacity,
        controls.lowHealth,
    }
    for i = 1, #dependentContainers do
        local widget = dependentContainers[i]
        if widget and widget.SetEnabled then
            widget:SetEnabled(isEnabled)
        end
    end

    SyncFallbackControlsUI()
end

local function CreateStaticFallbackBar(parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(575, 58)

    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bar)
    bg:SetColorTexture(0.08, 0.08, 0.11, 0.85)
    OptionsUI.ApplyBorderTextures(bar, 0.30, 0.28, 0.38, 0.90)

    local check = OptionsUI.CreateCheckbox(bar, {
        size = 22,
        labelGap = 5,
        label = "Static Fallback (Instances / No Nameplate)",
        tooltipTitle = "Static Fallback Beacon",
        tooltipBody = "Displays the beacon at a configurable static screen position whenever your pet's nameplate is unavailable (instances, behind camera, beyond range, or Friendly Nameplates disabled). Holds the last open-world position for 0.3 seconds before fading to the static spot.",
        onClick = function(checked)
            PS.SetSetting("fallbackEnabled", checked)
            SyncFallbackControlsUI()
        end,
    })
    check:SetPoint("TOPLEFT", bar, "TOPLEFT", 8, -4)

    local resetBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    resetBtn:SetSize(100, 20)
    resetBtn:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -8, -5)
    resetBtn:SetText("Reset Position")
    if resetBtn.GetFontString and resetBtn:GetFontString() then
        resetBtn:GetFontString():SetFontObject("GameFontHighlightSmall")
    end
    resetBtn:SetScript("OnClick", function()
        OptionsUI.CloseDropdownMenus()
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
        OptionsUI.CloseDropdownMenus()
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
    controls.fallbackLockButton = lockBtn
    controls.fallbackResetButton = resetBtn
    controls.fallbackHintText = hint
    return bar
end

function PS.RefreshOptionsUI()
    if not optionsPanel or not PS.db then
        return
    end

    PS.optionsRefreshing = true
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

    PS.optionsRefreshing = false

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
    OptionsUI.ApplyBorderTextures(scrollBar, 0.30, 0.28, 0.38, 0.80)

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
        OptionsUI.CloseDropdownMenus()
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
    scrollChild:SetScript("OnMouseDown", function()
        OptionsUI.CloseDropdownMenus()
    end)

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
    OptionsUI.ApplyBorderTextures(statusBox, 0.30, 0.28, 0.38, 0.90)

    statusText = statusBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    statusText:SetPoint("LEFT", statusBox, "LEFT", 10, 0)
    statusText:SetPoint("RIGHT", statusBox, "RIGHT", -10, 0)
    statusText:SetJustifyH("LEFT")
    statusText:SetWordWrap(true)

    -- Account-wide Profile bar
    local profileBar = CreateProfileBar(content, panel)
    profileBar:SetPoint("TOPLEFT", statusBox, "BOTTOMLEFT", 0, -6)
    controls.profileBar = profileBar

    -- Left column checkboxes
    local enableCheck = OptionsUI.CreateCheckbox(content, {
        label = "Enable PetSigil",
        onClick = function(checked)
            PS.SetSetting("enabled", checked)
            SyncDependentControls(checked)
        end,
    })
    enableCheck:SetPoint("TOPLEFT", profileBar, "BOTTOMLEFT", -2, -8)
    controls.enabled = enableCheck

    local hidePlateCheck = OptionsUI.CreateCheckbox(content, {
        label = "Hide Own Pet Nameplate",
        tooltipTitle = "Hide Own Pet Nameplate",
        tooltipBody = "Hides your own pet's Blizzard or EllesmereUI nameplate (and secondary pet/guardian nameplates when Extra Pets & Guardians is set to Secondary Beacons) while PetSigil is enabled so only beacons appear. Other players' pets and NPCs are unaffected.",
        onClick = function(checked)
            PS.SetSetting("hidePetNameplate", checked)
        end,
    })
    hidePlateCheck:SetPoint("TOPLEFT", enableCheck, "BOTTOMLEFT", 0, 0)
    controls.hidePetNameplate = hidePlateCheck

    local ccBadgeCheck = OptionsUI.CreateCheckbox(content, {
        label = "Show CC Badge",
        tooltipTitle = "Show CC Badge",
        tooltipBody = "Displays a top-right spiral corner badge (default cyan) when your " .. noun .. " is stunned, feared, banished, or otherwise crowd-controlled.",
        onClick = function(checked)
            PS.SetSetting("showCCBadge", checked)
        end,
    })
    ccBadgeCheck:SetPoint("TOPLEFT", hidePlateCheck, "BOTTOMLEFT", 0, 0)
    controls.showCCBadge = ccBadgeCheck

    local idleTip = cfg.supportsPhaseShift
        and "Displays a top-right clock corner badge (default yellow) when you are in combat and your demon has no target for 2 seconds. Automatically suppressed while Passive, CC'd, mounted, or on a Phase-Shifted Imp."
        or "Displays a top-right clock corner badge (default yellow) when you are in combat and your pet has no target for 2 seconds. Automatically suppressed while Passive, CC'd, or mounted."
    local idleBadgeCheck = OptionsUI.CreateCheckbox(content, {
        label = "Show Idle in Combat Badge",
        tooltipTitle = "Show Idle in Combat Badge",
        tooltipBody = idleTip,
        onClick = function(checked)
            PS.SetSetting("showIdleBadge", checked)
        end,
    })
    idleBadgeCheck:SetPoint("TOPLEFT", ccBadgeCheck, "BOTTOMLEFT", 0, 0)
    controls.showIdleBadge = idleBadgeCheck

    local pulseChangeCheck = OptionsUI.CreateCheckbox(content, {
        label = "Pulse on State Change",
        tooltipTitle = "Pulse on State Change",
        tooltipBody = "Plays a brief single halo pulse whenever your " .. noun .. "'s ring state changes, plus an independent mini-pulse on the top-right badge when CC or Idle appears. Skipped on initial summon and while mounted, with a 0.25s in-combat target-swap debounce when leaving Attacking.",
        onClick = function(checked)
            PS.SetSetting("pulseOnStateChange", checked)
            if checked and OptionsUI.TriggerPreviewPulseDemo then
                OptionsUI.TriggerPreviewPulseDemo()
            end
        end,
    })
    pulseChangeCheck:SetPoint("TOPLEFT", idleBadgeCheck, "BOTTOMLEFT", 0, 0)
    controls.pulseOnStateChange = pulseChangeCheck

    -- Dropdowns
    local iconStyleDrop = OptionsUI.CreateDropdown(content, "Icon Style", GetIconStyleOptions(), function(value)
        PS.SetSetting("iconStyle", value)
    end, panel)
    iconStyleDrop:SetPoint("TOPLEFT", pulseChangeCheck, "BOTTOMLEFT", 2, -6)
    controls.iconStyle = iconStyleDrop

    local extraPetsDrop = OptionsUI.CreateDropdown(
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

    -- Sliders
    local sizeSlider = OptionsUI.CreateSlider(content, "Beacon Size", PS.LIMITS.size, function(v)
        return string.format("%d px", v)
    end, function(v)
        PS.SetSetting("size", v)
    end)
    sizeSlider:SetPoint("TOPLEFT", extraPetsDrop, "BOTTOMLEFT", 0, -6)
    controls.size = sizeSlider

    local offsetYSlider = OptionsUI.CreateSlider(content, "Vertical Offset (Y)", PS.LIMITS.offsetY, function(v)
        return string.format("%d px", v)
    end, function(v)
        PS.SetSetting("offsetY", v)
    end)
    offsetYSlider:SetPoint("TOPLEFT", sizeSlider, "BOTTOMLEFT", 0, -4)
    controls.offsetY = offsetYSlider

    local offsetXSlider = OptionsUI.CreateSlider(content, "Horizontal Offset (X)", PS.LIMITS.offsetX, function(v)
        return string.format("%d px", v)
    end, function(v)
        PS.SetSetting("offsetX", v)
    end)
    offsetXSlider:SetPoint("TOPLEFT", offsetYSlider, "BOTTOMLEFT", 0, -4)
    controls.offsetX = offsetXSlider

    local opacitySlider = OptionsUI.CreateSlider(content, "Normal Opacity", PS.LIMITS.opacity, function(v)
        return string.format("%d%%", v)
    end, function(v)
        PS.SetSetting("opacity", v)
    end)
    opacitySlider:SetPoint("TOPLEFT", offsetXSlider, "BOTTOMLEFT", 0, -4)
    controls.opacity = opacitySlider

    local lowHealthSlider = OptionsUI.CreateSlider(content, "Low Health Alert", PS.LIMITS.lowHealthThreshold, function(v)
        if v <= 0 then
            return "Off (0%)"
        end
        return string.format("%d%%", v)
    end, function(v)
        PS.SetSetting("lowHealthThreshold", v)
    end)
    lowHealthSlider:SetPoint("TOPLEFT", opacitySlider, "BOTTOMLEFT", 0, -4)
    controls.lowHealth = lowHealthSlider

    -- Embedded Live Preview & Color Pickers (right column)
    OptionsUI.CreatePreviewAndColorsSection(content, profileBar)

    -- Static Fallback section bar across bottom
    local fallbackBar = CreateStaticFallbackBar(content)
    fallbackBar:SetPoint("TOPLEFT", profileBar, "BOTTOMLEFT", 0, -482)
    controls.fallbackBar = fallbackBar

    -- Modern Settings API & legacy InterfaceOptions callbacks
    panel.OnDefault = function()
        OptionsUI.CloseDropdownMenus()
        PS.ResetDefaults()
    end
    panel.default = panel.OnDefault

    panel.OnRefresh = function()
        PS.RefreshOptionsUI()
        UpdateOptionsScrollLayout()
    end
    panel.refresh = panel.OnRefresh

    panel:SetScript("OnMouseDown", function()
        OptionsUI.CloseDropdownMenus()
    end)
    panel:SetScript("OnSizeChanged", UpdateOptionsScrollLayout)

    panel:SetScript("OnShow", function()
        PS.RefreshOptionsUI()
        UpdateOptionsScrollLayout()
        if C_Timer and C_Timer.After then
            C_Timer.After(0, UpdateOptionsScrollLayout)
        end
    end)

    panel:SetScript("OnHide", function()
        OptionsUI.CloseDropdownMenus()
        if OptionsUI.ResetPreviewState then
            OptionsUI.ResetPreviewState()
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
