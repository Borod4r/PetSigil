-- PetSigil: Reusable Options UI widgets (borders, dropdown registry, checkboxes, sliders, and dropdowns)
local _, PS = ...

PS.OptionsUI = PS.OptionsUI or {}
if PS.optionsRefreshing == nil then
    PS.optionsRefreshing = false
end

local OptionsUI = PS.OptionsUI
local registeredMenus = {}

function OptionsUI.RegisterDropdownMenu(menu)
    if not menu then
        return
    end
    for i = 1, #registeredMenus do
        if registeredMenus[i] == menu then
            return
        end
    end
    registeredMenus[#registeredMenus + 1] = menu
end

function OptionsUI.CloseDropdownMenus(exceptMenu)
    for i = 1, #registeredMenus do
        local menu = registeredMenus[i]
        if menu ~= exceptMenu and menu:IsShown() then
            menu:Hide()
        end
    end
end

function OptionsUI.ApplyBorderTextures(frame, r, g, b, a)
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

function OptionsUI.GetOptionLabel(options, value)
    for i = 1, #options do
        if options[i].value == value then
            return options[i].label
        end
    end
    return options[1].label
end

function OptionsUI.CreateCheckbox(parent, opts)
    local size = opts.size or 24
    local labelGap = opts.labelGap or 6

    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(size, size)

    local label = check:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("LEFT", check, "RIGHT", labelGap, 0)
    label:SetText(opts.label or "")

    check:SetScript("OnClick", function(self)
        OptionsUI.CloseDropdownMenus()
        if opts.onClick then
            opts.onClick(self:GetChecked(), self)
        end
    end)

    if opts.tooltipTitle and opts.tooltipBody then
        if check.SetMotionScriptsWhileDisabled then
            check:SetMotionScriptsWhileDisabled(true)
        end
        check:SetScript("OnEnter", function(self)
            if not GameTooltip then
                return
            end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(opts.tooltipTitle, 1, 1, 1)
            GameTooltip:AddLine(opts.tooltipBody, 0.85, 0.85, 0.90, true)
            GameTooltip:Show()
        end)
        check:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
    end

    check.label = label

    function check:SetControlEnabled(isEnabled)
        local enabled = isEnabled == true
        self:SetEnabled(enabled)
        label:SetFontObject(enabled and "GameFontNormal" or "GameFontDisable")
    end

    return check
end

function OptionsUI.CreateSlider(parent, labelText, limits, formatFn, onValueChanged)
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
        if not PS.optionsRefreshing then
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

function OptionsUI.CreateDropdown(parent, labelText, options, onSelect, menuParent, tooltipTitle, tooltipBody)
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
    OptionsUI.ApplyBorderTextures(button, 0.42, 0.42, 0.48, 0.9)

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
    OptionsUI.RegisterDropdownMenu(menu)

    local menuBg = menu:CreateTexture(nil, "BACKGROUND")
    menuBg:SetAllPoints(menu)
    menuBg:SetColorTexture(0.07, 0.07, 0.10, 0.98)
    OptionsUI.ApplyBorderTextures(menu, 0.55, 0.38, 0.78, 0.95)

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
        OptionsUI.CloseDropdownMenus(menu)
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
