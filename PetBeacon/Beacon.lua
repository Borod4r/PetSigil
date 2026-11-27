-- PetBeacon: Circular world-space beacon widget, pulse animations, and nameplate anchoring
local _, PB = ...

local worldBeacon = nil
local anchoredPlate = nil
local anchoredOffsetX = nil
local anchoredOffsetY = nil

local function ApplyCircleMask(frame, texture)
    if not frame.CreateMaskTexture then
        return nil
    end
    local mask = frame:CreateMaskTexture()
    mask:SetTexture(PB.CIRCLE_MASK_PATH, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(texture)
    texture:AddMaskTexture(mask)
    return mask
end

function PB.CreateBeaconWidget(parent, strata, frameLevel)
    local f = CreateFrame("Frame", nil, parent)
    if strata then
        f:SetFrameStrata(strata)
    end
    if frameLevel then
        f:SetFrameLevel(frameLevel)
    end
    f:EnableMouse(false)

    -- Soft outer pulse halo for urgent alerts (Passive Red / Low Health Amber)
    local pulse = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    pulse:SetPoint("CENTER", f, "CENTER", 0, 0)
    pulse:SetColorTexture(1, 0.2, 0.2, 0)
    pulse:Hide()
    ApplyCircleMask(f, pulse)

    local pulseGroup = pulse:CreateAnimationGroup()
    pulseGroup:SetLooping("REPEAT")

    local scaleUp = pulseGroup:CreateAnimation("Scale")
    scaleUp:SetOrder(1)
    scaleUp:SetDuration(0.75)
    if scaleUp.SetOrigin then
        scaleUp:SetOrigin("CENTER", 0, 0)
    end
    if scaleUp.SetScaleFrom and scaleUp.SetScaleTo then
        scaleUp:SetScaleFrom(1.0, 1.0)
        scaleUp:SetScaleTo(1.26, 1.26)
    elseif scaleUp.SetFromScale and scaleUp.SetToScale then
        scaleUp:SetFromScale(1.0, 1.0)
        scaleUp:SetToScale(1.26, 1.26)
    else
        scaleUp:SetScale(1.26, 1.26)
    end
    scaleUp:SetSmoothing("OUT")

    local fadeIn = pulseGroup:CreateAnimation("Alpha")
    fadeIn:SetOrder(1)
    fadeIn:SetDuration(0.25)
    fadeIn:SetFromAlpha(0.15)
    fadeIn:SetToAlpha(0.70)
    fadeIn:SetSmoothing("OUT")

    local fadeOut = pulseGroup:CreateAnimation("Alpha")
    fadeOut:SetOrder(1)
    fadeOut:SetStartDelay(0.25)
    fadeOut:SetDuration(0.50)
    fadeOut:SetFromAlpha(0.70)
    fadeOut:SetToAlpha(0.0)
    fadeOut:SetSmoothing("IN")

    -- Outer dark outline for high contrast over bright spell effects and terrain
    local outline = f:CreateTexture(nil, "BACKGROUND", nil, 0)
    outline:SetPoint("CENTER", f, "CENTER", 0, 0)
    outline:SetColorTexture(0.04, 0.03, 0.06, 0.88)
    ApplyCircleMask(f, outline)

    -- Status color ring
    local ring = f:CreateTexture(nil, "BORDER", nil, 0)
    ring:SetPoint("CENTER", f, "CENTER", 0, 0)
    ring:SetColorTexture(0.68, 0.36, 0.98, 1.0)
    ApplyCircleMask(f, ring)

    -- Thin dark inner separator between ring and icon
    local innerRim = f:CreateTexture(nil, "BORDER", nil, 1)
    innerRim:SetPoint("CENTER", f, "CENTER", 0, 0)
    innerRim:SetColorTexture(0.05, 0.04, 0.08, 0.92)
    ApplyCircleMask(f, innerRim)

    -- Center demon / static marker icon
    local icon = f:CreateTexture(nil, "ARTWORK", nil, 0)
    icon:SetPoint("CENTER", f, "CENTER", 0, 0)
    ApplyCircleMask(f, icon)

    f.pulse = pulse
    f.pulseGroup = pulseGroup
    f.outline = outline
    f.ring = ring
    f.innerRim = innerRim
    f.icon = icon
    f._isPulsing = false

    function f:ApplySize(diameter)
        local d = math.max(16, math.min(64, math.floor((diameter or 34) + 0.5)))
        local ringThickness = math.max(2, math.floor(d * 0.11 + 0.5))
        local innerDiameter = math.max(8, d - (ringThickness * 2))

        self:SetSize(d, d)
        self.pulse:SetSize(d + 2, d + 2)
        self.outline:SetSize(d + 2, d + 2)
        self.ring:SetSize(d, d)
        self.innerRim:SetSize(innerDiameter + 2, innerDiameter + 2)
        self.icon:SetSize(innerDiameter, innerDiameter)
    end

    function f:ApplyIcon(texturePath, texCoords)
        if self._lastTexture ~= texturePath then
            self.icon:SetTexture(texturePath)
            self._lastTexture = texturePath
        end
        if texCoords then
            self.icon:SetTexCoord(texCoords[1], texCoords[2], texCoords[3], texCoords[4])
        else
            self.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
    end

    function f:ApplyVisualState(color, alpha, shouldPulse)
        self.ring:SetColorTexture(color.r, color.g, color.b, 1.0)
        self:SetAlpha(alpha)

        if shouldPulse then
            self.pulse:SetColorTexture(color.r, color.g, color.b, 0.75)
            self.pulse:Show()
            if not self._isPulsing then
                self._isPulsing = true
                self.pulseGroup:Play()
            end
        else
            if self._isPulsing then
                self._isPulsing = false
                self.pulseGroup:Stop()
            end
            self.pulse:Hide()
        end
    end

    function f:StopPulse()
        if self._isPulsing then
            self._isPulsing = false
            self.pulseGroup:Stop()
        end
        self.pulse:Hide()
    end

    f:ApplySize(PB.DEFAULTS.size)
    return f
end

local function EnsureWorldBeacon()
    if not worldBeacon then
        worldBeacon = PB.CreateBeaconWidget(UIParent, "BACKGROUND", 10)
        worldBeacon:Hide()
    end
    return worldBeacon
end

function PB.HideBeacon()
    anchoredPlate = nil
    anchoredOffsetX = nil
    anchoredOffsetY = nil
    if worldBeacon then
        worldBeacon:StopPulse()
        worldBeacon:Hide()
    end
end

function PB.FindPetNamePlate()
    PB.petPlateForbidden = false

    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then
        return nil
    end

    local plate = C_NamePlate.GetNamePlateForUnit("pet")
    if plate then
        if plate.IsForbidden and plate:IsForbidden() then
            PB.petPlateForbidden = true
            return nil
        end
        return plate
    end

    -- Check forbidden plates only to report instance restrictions in the Options status note
    local ok, rawPlate = pcall(C_NamePlate.GetNamePlateForUnit, "pet", true)
    if ok and rawPlate and rawPlate.IsForbidden and rawPlate:IsForbidden() then
        PB.petPlateForbidden = true
    end

    return nil
end

function PB.RefreshBeacon(forceLayout)
    if not PB.isWarlock or not PB.db then
        PB.HideBeacon()
        return
    end

    if not PB.db.enabled or not PB.HasActivePet() then
        PB.petPlate = nil
        PB.petPlateForbidden = false
        PB.HideBeacon()
        return
    end

    local plate = PB.FindPetNamePlate()
    PB.petPlate = plate

    if not plate or not plate:IsShown() then
        PB.HideBeacon()
        return
    end

    local beacon = EnsureWorldBeacon()
    local db = PB.db

    if forceLayout or beacon._appliedSize ~= db.size then
        beacon:ApplySize(db.size)
        beacon._appliedSize = db.size
    end

    local texturePath, texCoords = PB.GetBeaconIconInfo(false)
    beacon:ApplyIcon(texturePath, texCoords)

    local _, color, alpha, shouldPulse = PB.EvaluatePetState()
    beacon:ApplyVisualState(color, alpha, shouldPulse)

    if forceLayout or anchoredPlate ~= plate or anchoredOffsetX ~= db.offsetX or anchoredOffsetY ~= db.offsetY then
        beacon:ClearAllPoints()
        beacon:SetPoint("BOTTOM", plate, "TOP", db.offsetX, db.offsetY)
        anchoredPlate = plate
        anchoredOffsetX = db.offsetX
        anchoredOffsetY = db.offsetY
    end

    if not beacon:IsShown() then
        beacon:Show()
    end
end
