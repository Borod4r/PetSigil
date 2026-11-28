-- PetBeacon: Circular world-space beacon widget, pulse animations, nameplate anchoring, and own-pet plate hiding
local _, PB = ...

local worldBeacon = nil
local anchoredPlate = nil
local anchoredOffsetX = nil
local anchoredOffsetY = nil

-- Weak external tracking for own-pet nameplate suppression (never writes fields onto Blizzard/addon frames)
local suppressedPlate = nil
local suppressedChildren = setmetatable({}, { __mode = "k" })
local hookedPlates = setmetatable({}, { __mode = "k" })
local hookedChildren = setmetatable({}, { __mode = "k" })
local driverHooksInstalled = false
local alphaGuard = false

local function IsFrameAccessible(frame)
    if not frame then
        return false
    end
    if frame.IsForbidden and frame:IsForbidden() then
        return false
    end
    return true
end

local function SetAlphaGuarded(frame, alpha)
    if not IsFrameAccessible(frame) or not frame.SetAlpha then
        return
    end
    alphaGuard = true
    pcall(frame.SetAlpha, frame, alpha)
    alphaGuard = false
end

local function ShouldRestoreChildAlpha(child, oldPlate)
    if not IsFrameAccessible(child) then
        return false
    end
    local parent = child.GetParent and child:GetParent() or nil
    if parent == nil or parent == oldPlate or parent == UIParent then
        return true
    end
    if parent.IsShown and parent:IsShown() then
        return true
    end
    return false
end

local function HookSuppressedChild(child)
    if hookedChildren[child] or not hooksecurefunc then
        return
    end
    hookedChildren[child] = true

    if child.SetAlpha then
        hooksecurefunc(child, "SetAlpha", function(self)
            if alphaGuard then
                return
            end
            local ownerPlate = suppressedChildren[self]
            if ownerPlate and suppressedPlate == ownerPlate
                and self.GetParent and self:GetParent() == ownerPlate then
                SetAlphaGuarded(self, 0)
            end
        end)
    end

    if child.Show then
        hooksecurefunc(child, "Show", function(self)
            if alphaGuard then
                return
            end
            local ownerPlate = suppressedChildren[self]
            if ownerPlate and suppressedPlate == ownerPlate
                and self.GetParent and self:GetParent() == ownerPlate then
                SetAlphaGuarded(self, 0)
            end
        end)
    end

    if child.SetParent then
        hooksecurefunc(child, "SetParent", function(self, newParent)
            if alphaGuard then
                return
            end
            local ownerPlate = suppressedChildren[self]
            if ownerPlate and newParent ~= ownerPlate then
                suppressedChildren[self] = nil
                if newParent == UIParent or (newParent and newParent.IsShown and newParent:IsShown()) then
                    SetAlphaGuarded(self, 1)
                end
            end
        end)
    end
end

local function SuppressChildFrame(child, ownerPlate)
    if not IsFrameAccessible(child) or child == worldBeacon then
        return
    end
    suppressedChildren[child] = ownerPlate
    HookSuppressedChild(child)
    SetAlphaGuarded(child, 0)
end

local function HookSuppressedPlate(plate)
    if hookedPlates[plate] then
        return
    end
    hookedPlates[plate] = true

    if hooksecurefunc and plate.SetAlpha then
        hooksecurefunc(plate, "SetAlpha", function(self)
            if alphaGuard then
                return
            end
            if suppressedPlate == self then
                SetAlphaGuarded(self, 0)
            end
        end)
    end

    if plate.HookScript then
        pcall(plate.HookScript, plate, "OnHide", function(self)
            if suppressedPlate == self then
                PB.RestorePetNamePlate()
            end
        end)
    end
end

function PB.RestorePetNamePlate()
    local oldPlate = suppressedPlate
    suppressedPlate = nil

    local childrenToRestore = {}
    for child in pairs(suppressedChildren) do
        childrenToRestore[#childrenToRestore + 1] = child
        suppressedChildren[child] = nil
    end

    if oldPlate and IsFrameAccessible(oldPlate) then
        SetAlphaGuarded(oldPlate, 1)
    end

    for i = 1, #childrenToRestore do
        local child = childrenToRestore[i]
        if ShouldRestoreChildAlpha(child, oldPlate) then
            SetAlphaGuarded(child, 1)
        end
    end
end

function PB.SuppressPetNamePlate(plate)
    if not IsFrameAccessible(plate) then
        PB.RestorePetNamePlate()
        return
    end

    if suppressedPlate and suppressedPlate ~= plate then
        PB.RestorePetNamePlate()
    end

    suppressedPlate = plate
    HookSuppressedPlate(plate)
    SetAlphaGuarded(plate, 0)

    if plate.UnitFrame and IsFrameAccessible(plate.UnitFrame)
        and plate.UnitFrame.GetParent and plate.UnitFrame:GetParent() == plate then
        SuppressChildFrame(plate.UnitFrame, plate)
    end

    if plate.GetChildren then
        local numChildren = select("#", plate:GetChildren())
        for i = 1, numChildren do
            local child = select(i, plate:GetChildren())
            SuppressChildFrame(child, plate)
        end
    end
end

function PB.InstallNamePlateDriverHooks()
    if driverHooksInstalled or not (NamePlateDriverFrame and hooksecurefunc) then
        return
    end
    driverHooksInstalled = true

    if NamePlateDriverFrame.OnNamePlateAdded then
        hooksecurefunc(NamePlateDriverFrame, "OnNamePlateAdded", function(_, unit)
            if not PB.isSupportedClass or not PB.db or not PB.IsSafeValue(unit) or type(unit) ~= "string" then
                return
            end

            local ok, isPet = pcall(UnitIsUnit, unit, "pet")
            local isOwnPet = ok and PB.IsSafeValue(isPet) and isPet == true

            -- If Blizzard recycled our previously suppressed plate for a different unit, restore immediately
            if suppressedPlate and not isOwnPet and C_NamePlate and C_NamePlate.GetNamePlateForUnit then
                local addedPlate = C_NamePlate.GetNamePlateForUnit(unit)
                if addedPlate == suppressedPlate then
                    PB.RestorePetNamePlate()
                end
            end

            if isOwnPet and PB.db.enabled and PB.db.hidePetNameplate and PB.HasActivePet() then
                PB.petPlateUnit = unit
                local plate = PB.FindPetNamePlate()
                if plate then
                    PB.SuppressPetNamePlate(plate)
                end
            end
        end)
    end

    if NamePlateDriverFrame.OnNamePlateRemoved then
        hooksecurefunc(NamePlateDriverFrame, "OnNamePlateRemoved", function(_, unit)
            if not suppressedPlate or not PB.IsSafeValue(unit) then
                return
            end
            if unit == PB.petPlateUnit then
                PB.RestorePetNamePlate()
                return
            end
            if C_NamePlate and C_NamePlate.GetNamePlateForUnit then
                local livePetPlate = C_NamePlate.GetNamePlateForUnit("pet")
                if livePetPlate ~= suppressedPlate then
                    PB.RestorePetNamePlate()
                end
            end
        end)
    end
end

local PULSE_DURATION = 1.05
local PULSE_PEAK_FRACTION = 0.16
local PULSE_GLOW_END_FRACTION = 0.65
local PULSE_HALO_START_ALPHA = 0.30
local PULSE_HALO_MAX_ALPHA = 0.88
local PULSE_GLOW_MAX_ALPHA = 0.35

local function ApplyCircleMask(frame, texture, useCenterAnchor)
    if not frame.CreateMaskTexture then
        return nil
    end
    local mask = frame:CreateMaskTexture()
    mask:SetTexture(PB.CIRCLE_MASK_PATH, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    if useCenterAnchor then
        mask:SetPoint("CENTER", texture, "CENTER", 0, 0)
    else
        mask:SetAllPoints(texture)
    end
    texture:AddMaskTexture(mask)
    return mask
end

local function SetTextureColorCached(texture, color)
    if texture._cr == color.r and texture._cg == color.g and texture._cb == color.b then
        return
    end
    texture._cr = color.r
    texture._cg = color.g
    texture._cb = color.b
    texture:SetColorTexture(color.r, color.g, color.b, 1.0)
end

-- Drives both the expanding outer circular halo (updating texture + mask layout sizes in lockstep
-- so MaskTexture never clips a Scale animation) and a synchronized additive highlight on the ring.
local function CreatePulseController(widget, pulseLayer, pulseTexture, pulseMask, ringGlow)
    local ctrl = {
        phase = 0,
        active = false,
    }

    local function ApplyFrame()
        local d = widget._diameter or PB.DEFAULTS.size
        local p = ctrl.phase / PULSE_DURATION
        if p < 0 or p >= 1 then
            p = 0
        end

        local inv = 1 - p
        local easeOut = 1 - (inv * inv)
        local baseSize = d + 2
        local expandPx = math.max(14, math.floor(d * 0.56 + 0.5))
        local curSize = baseSize + (expandPx * easeOut)

        local haloAlpha
        if p < PULSE_PEAK_FRACTION then
            local rise = p / PULSE_PEAK_FRACTION
            haloAlpha = PULSE_HALO_START_ALPHA + ((PULSE_HALO_MAX_ALPHA - PULSE_HALO_START_ALPHA) * rise)
        else
            local fall = (p - PULSE_PEAK_FRACTION) / (1 - PULSE_PEAK_FRACTION)
            local rem = 1 - fall
            haloAlpha = PULSE_HALO_MAX_ALPHA * (rem * rem)
        end

        local glowAlpha = 0
        if p < PULSE_PEAK_FRACTION then
            glowAlpha = PULSE_GLOW_MAX_ALPHA * (p / PULSE_PEAK_FRACTION)
        elseif p < PULSE_GLOW_END_FRACTION then
            local fall = (p - PULSE_PEAK_FRACTION) / (PULSE_GLOW_END_FRACTION - PULSE_PEAK_FRACTION)
            local rem = 1 - fall
            glowAlpha = PULSE_GLOW_MAX_ALPHA * (rem * rem)
        end

        pulseTexture:SetSize(curSize, curSize)
        if pulseMask then
            pulseMask:SetSize(curSize, curSize)
        end
        pulseLayer:SetAlpha(haloAlpha)
        if ringGlow then
            ringGlow:SetAlpha(glowAlpha)
        end
    end

    local function OnUpdate(_, elapsed)
        if not ctrl.active then
            return
        end
        if elapsed and elapsed > 0 then
            ctrl.phase = (ctrl.phase + elapsed) % PULSE_DURATION
        end
        ApplyFrame()
    end

    function ctrl:ApplyRestingSize()
        local baseSize = (widget._diameter or PB.DEFAULTS.size) + 2
        pulseTexture:SetSize(baseSize, baseSize)
        if pulseMask then
            pulseMask:SetSize(baseSize, baseSize)
        end
    end

    function ctrl:Refresh()
        if self.active then
            ApplyFrame()
        else
            self:ApplyRestingSize()
        end
    end

    function ctrl:Start()
        if self.active then
            if not pulseLayer:IsShown() then
                pulseLayer:Show()
            end
            if ringGlow and not ringGlow:IsShown() then
                ringGlow:Show()
            end
            return
        end
        self.active = true
        self.phase = 0
        ApplyFrame()
        pulseLayer:Show()
        if ringGlow then
            ringGlow:Show()
        end
        pulseLayer:SetScript("OnUpdate", OnUpdate)
    end

    function ctrl:Stop()
        self.active = false
        self.phase = 0
        pulseLayer:SetScript("OnUpdate", nil)
        pulseLayer:SetAlpha(0)
        pulseLayer:Hide()
        if ringGlow then
            ringGlow:SetAlpha(0)
            ringGlow:Hide()
        end
        self:ApplyRestingSize()
    end

    return ctrl
end

function PB.CreateBeaconWidget(parent, strata, frameLevel)
    local f = CreateFrame("Frame", nil, parent)
    if strata then
        f:SetFrameStrata(strata)
    end
    local baseLevel = frameLevel or f:GetFrameLevel()
    f:SetFrameLevel(baseLevel)
    f:EnableMouse(false)

    -- Soft outer pulse halo for urgent alerts (Passive in combat / non-secret Low Health)
    local pulseLayer = CreateFrame("Frame", nil, f)
    pulseLayer:SetAllPoints(f)
    pulseLayer:SetFrameLevel(baseLevel)
    pulseLayer:EnableMouse(false)
    pulseLayer:SetAlpha(0)
    pulseLayer:Hide()

    local pulse = pulseLayer:CreateTexture(nil, "BACKGROUND", nil, -1)
    pulse:SetPoint("CENTER", pulseLayer, "CENTER", 0, 0)
    pulse:SetColorTexture(1, 0.2, 0.2, 1.0)
    local pulseMask = ApplyCircleMask(pulseLayer, pulse, true)

    -- Curve-driven Low Health pulse layer (above base pulse, behind bodyLayer so halo never covers icon)
    local lowHealthColor = PB.GetRingColor(PB.STATES.LOW_HEALTH)
    local lowHealthPulseFrame = CreateFrame("Frame", nil, f)
    lowHealthPulseFrame:SetAllPoints(f)
    lowHealthPulseFrame:SetFrameLevel(baseLevel + 1)
    lowHealthPulseFrame:EnableMouse(false)
    lowHealthPulseFrame:SetAlpha(0)
    lowHealthPulseFrame:Hide()

    local lowHealthPulseLayer = CreateFrame("Frame", nil, lowHealthPulseFrame)
    lowHealthPulseLayer:SetAllPoints(lowHealthPulseFrame)
    lowHealthPulseLayer:SetFrameLevel(baseLevel + 1)
    lowHealthPulseLayer:EnableMouse(false)
    lowHealthPulseLayer:SetAlpha(0)
    lowHealthPulseLayer:Hide()

    local lowHealthPulse = lowHealthPulseLayer:CreateTexture(nil, "BACKGROUND", nil, -1)
    lowHealthPulse:SetPoint("CENTER", lowHealthPulseLayer, "CENTER", 0, 0)
    SetTextureColorCached(lowHealthPulse, lowHealthColor)
    local lowHealthPulseMask = ApplyCircleMask(lowHealthPulseLayer, lowHealthPulse, true)

    -- Foreground body layer ensures both pulse halos always render behind the ring and icon
    local bodyLayer = CreateFrame("Frame", nil, f)
    bodyLayer:SetAllPoints(f)
    bodyLayer:SetFrameLevel(baseLevel + 2)
    bodyLayer:EnableMouse(false)

    -- Outer dark outline for high contrast over bright spell effects and terrain
    local outline = bodyLayer:CreateTexture(nil, "BACKGROUND", nil, 0)
    outline:SetPoint("CENTER", bodyLayer, "CENTER", 0, 0)
    outline:SetColorTexture(0.04, 0.03, 0.06, 0.88)
    ApplyCircleMask(bodyLayer, outline)

    -- Base status color ring
    local normalColor = PB.GetRingColor(PB.STATES.NORMAL)
    local ring = bodyLayer:CreateTexture(nil, "BORDER", nil, 0)
    ring:SetPoint("CENTER", bodyLayer, "CENTER", 0, 0)
    SetTextureColorCached(ring, normalColor)
    ApplyCircleMask(bodyLayer, ring)

    -- Synchronized additive ring highlight during base pulse states
    local ringGlow = bodyLayer:CreateTexture(nil, "BORDER", nil, 1)
    ringGlow:SetPoint("CENTER", bodyLayer, "CENTER", 0, 0)
    ringGlow:SetColorTexture(1.0, 1.0, 1.0, 1.0)
    ringGlow:SetBlendMode("ADD")
    ringGlow:SetAlpha(0)
    ringGlow:Hide()
    ApplyCircleMask(bodyLayer, ringGlow)

    -- Curve-driven Low Health ring overlay (parent frame accepts secret alpha from UnitHealthPercent)
    local lowHealthRingFrame = CreateFrame("Frame", nil, f)
    lowHealthRingFrame:SetAllPoints(f)
    lowHealthRingFrame:SetFrameLevel(baseLevel + 3)
    lowHealthRingFrame:EnableMouse(false)
    lowHealthRingFrame:SetAlpha(0)
    lowHealthRingFrame:Hide()

    local lowHealthRing = lowHealthRingFrame:CreateTexture(nil, "BORDER", nil, 0)
    lowHealthRing:SetPoint("CENTER", lowHealthRingFrame, "CENTER", 0, 0)
    SetTextureColorCached(lowHealthRing, lowHealthColor)
    ApplyCircleMask(lowHealthRingFrame, lowHealthRing)

    local lowHealthRingGlow = lowHealthRingFrame:CreateTexture(nil, "BORDER", nil, 1)
    lowHealthRingGlow:SetPoint("CENTER", lowHealthRingFrame, "CENTER", 0, 0)
    lowHealthRingGlow:SetColorTexture(1.0, 1.0, 1.0, 1.0)
    lowHealthRingGlow:SetBlendMode("ADD")
    lowHealthRingGlow:SetAlpha(0)
    lowHealthRingGlow:Hide()
    ApplyCircleMask(lowHealthRingFrame, lowHealthRingGlow)

    -- Center icon layer sits above both status rings so ring glow never washes out the pet icon
    local iconLayer = CreateFrame("Frame", nil, f)
    iconLayer:SetAllPoints(f)
    iconLayer:SetFrameLevel(baseLevel + 4)
    iconLayer:EnableMouse(false)

    -- Thin dark inner separator between ring and icon
    local innerRim = iconLayer:CreateTexture(nil, "BORDER", nil, 0)
    innerRim:SetPoint("CENTER", iconLayer, "CENTER", 0, 0)
    innerRim:SetColorTexture(0.05, 0.04, 0.08, 0.92)
    ApplyCircleMask(iconLayer, innerRim)

    -- Center demon / static marker icon
    local icon = iconLayer:CreateTexture(nil, "ARTWORK", nil, 0)
    icon:SetPoint("CENTER", iconLayer, "CENTER", 0, 0)
    ApplyCircleMask(iconLayer, icon)

    -- Top-Right circular corner badge overlay with auto-contrast glyph (Pet CC'd / Idle in Combat)
    local badgeFrame = CreateFrame("Frame", nil, iconLayer)
    badgeFrame:SetFrameLevel(baseLevel + 5)
    badgeFrame:EnableMouse(false)
    badgeFrame:Hide()

    local badgeOutline = badgeFrame:CreateTexture(nil, "BACKGROUND", nil, 0)
    badgeOutline:SetPoint("CENTER", badgeFrame, "CENTER", 0, 0)
    badgeOutline:SetColorTexture(0.04, 0.03, 0.06, 0.95)
    ApplyCircleMask(badgeFrame, badgeOutline)

    local ccColor = PB.GetBadgeColor(PB.BADGES.CC)
    local badgeDot = badgeFrame:CreateTexture(nil, "ARTWORK", nil, 0)
    badgeDot:SetPoint("CENTER", badgeFrame, "CENTER", 0, 0)
    badgeDot:SetColorTexture(ccColor.r, ccColor.g, ccColor.b, 1.0)
    ApplyCircleMask(badgeFrame, badgeDot)

    local badgeIcon = badgeFrame:CreateTexture(nil, "ARTWORK", nil, 1)
    badgeIcon:SetPoint("CENTER", badgeFrame, "CENTER", 0, 0)
    badgeIcon:SetTexCoord(0, 1, 0, 1)
    badgeIcon:Hide()

    f.pulseLayer = pulseLayer
    f.pulse = pulse
    f.pulseMask = pulseMask
    f.lowHealthPulseFrame = lowHealthPulseFrame
    f.lowHealthPulseLayer = lowHealthPulseLayer
    f.lowHealthPulse = lowHealthPulse
    f.lowHealthPulseMask = lowHealthPulseMask
    f.bodyLayer = bodyLayer
    f.outline = outline
    f.ring = ring
    f.ringGlow = ringGlow
    f.lowHealthRingFrame = lowHealthRingFrame
    f.lowHealthRing = lowHealthRing
    f.lowHealthRingGlow = lowHealthRingGlow
    f.iconLayer = iconLayer
    f.innerRim = innerRim
    f.icon = icon
    f.badgeFrame = badgeFrame
    f.badgeOutline = badgeOutline
    f.badgeDot = badgeDot
    f.badgeIcon = badgeIcon
    f._diameter = PB.DEFAULTS.size
    f._badgeSize = 0
    f._lastBadgeTexture = nil
    f._currentBadgeType = PB.BADGES.NONE
    f._isPulsing = false
    f._isLowHealthPulsing = false
    f._pulseCtrl = CreatePulseController(f, pulseLayer, pulse, pulseMask, ringGlow)
    f._lowHealthPulseCtrl = CreatePulseController(f, lowHealthPulseLayer, lowHealthPulse, lowHealthPulseMask, lowHealthRingGlow)

    function f:ApplySize(diameter)
        local d = math.max(16, math.min(64, math.floor((diameter or 34) + 0.5)))
        local ringThickness = math.max(2, math.floor(d * 0.11 + 0.5))
        local innerDiameter = math.max(8, d - (ringThickness * 2))

        self._diameter = d
        self:SetSize(d, d)
        self.outline:SetSize(d + 2, d + 2)
        self.ring:SetSize(d, d)
        self.ringGlow:SetSize(d, d)
        self.lowHealthRing:SetSize(d, d)
        self.lowHealthRingGlow:SetSize(d, d)
        self.innerRim:SetSize(innerDiameter + 2, innerDiameter + 2)
        self.icon:SetSize(innerDiameter, innerDiameter)
        self._pulseCtrl:Refresh()
        self._lowHealthPulseCtrl:Refresh()

        local badgeSize = math.max(10, math.min(24, math.floor(d * 0.44 + 0.5)))
        local outlinePad = (badgeSize >= 14) and 4 or 3
        local badgeInset = math.floor(d * 0.12 + 0.5)

        self._badgeSize = badgeSize
        self.badgeFrame:SetSize(badgeSize, badgeSize)
        self.badgeFrame:ClearAllPoints()
        self.badgeFrame:SetPoint("CENTER", self, "TOPRIGHT", -badgeInset, -badgeInset)
        self.badgeOutline:SetSize(badgeSize + outlinePad, badgeSize + outlinePad)
        self.badgeDot:SetSize(badgeSize, badgeSize)
        self.badgeIcon:SetSize(badgeSize, badgeSize)

        if self._currentBadgeType and self._currentBadgeType ~= PB.BADGES.NONE then
            self:ApplyBadge(self._currentBadgeType)
        end
    end

    function f:ApplyBadge(badgeType)
        self._currentBadgeType = badgeType or PB.BADGES.NONE
        local color = badgeType and PB.GetBadgeColor(badgeType)
        if not color then
            self.badgeIcon:Hide()
            self.badgeFrame:Hide()
            return
        end

        self.badgeDot:SetColorTexture(color.r, color.g, color.b, 1.0)

        local iconPath = PB.GetBadgeIconPath(badgeType)
        if iconPath and (self._badgeSize or 0) >= (PB.BADGE_ICON_MIN_SIZE or 12) then
            if self._lastBadgeTexture ~= iconPath then
                self.badgeIcon:SetTexture(iconPath)
                self._lastBadgeTexture = iconPath
            end
            local ink = PB.GetBadgeIconColor(color)
            self.badgeIcon:SetVertexColor(ink.r, ink.g, ink.b, 1.0)
            self.badgeIcon:Show()
        else
            self.badgeIcon:Hide()
        end

        self.badgeFrame:Show()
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

    function f:StopLowHealthOverlay()
        if not self._isLowHealthPulsing
            and not self.lowHealthPulseFrame:IsShown()
            and not self.lowHealthRingFrame:IsShown() then
            return
        end
        self._isLowHealthPulsing = false
        self._lowHealthPulseCtrl:Stop()
        self.lowHealthPulseFrame:SetAlpha(0)
        self.lowHealthPulseFrame:Hide()
        self.lowHealthRingFrame:SetAlpha(0)
        self.lowHealthRingFrame:Hide()
    end

    function f:ApplyVisualState(color, alpha, shouldPulse, useSecretLowHealth, secretOverlayAlpha, secretBeaconAlpha)
        SetTextureColorCached(self.ring, color)

        if shouldPulse then
            SetTextureColorCached(self.pulse, color)
            if not self._isPulsing then
                self._isPulsing = true
            end
            self._pulseCtrl:Start()
        else
            if self._isPulsing then
                self._isPulsing = false
                self._pulseCtrl:Stop()
            end
        end

        if useSecretLowHealth then
            local lhColor = PB.GetRingColor(PB.STATES.LOW_HEALTH)
            SetTextureColorCached(self.lowHealthRing, lhColor)
            SetTextureColorCached(self.lowHealthPulse, lhColor)

            local okRing = pcall(self.lowHealthRingFrame.SetAlpha, self.lowHealthRingFrame, secretOverlayAlpha)
            local okPulse = pcall(self.lowHealthPulseFrame.SetAlpha, self.lowHealthPulseFrame, secretOverlayAlpha)
            local okSelf = pcall(self.SetAlpha, self, secretBeaconAlpha)

            if okRing and okPulse then
                self.lowHealthRingFrame:Show()
                self.lowHealthPulseFrame:Show()
                if not self._isLowHealthPulsing then
                    self._isLowHealthPulsing = true
                end
                self._lowHealthPulseCtrl:Start()
                if not okSelf then
                    self:SetAlpha(alpha)
                end
                return
            end

            -- Fallback if secret alpha sink is unsupported on this client build
            self:StopLowHealthOverlay()
        else
            self:StopLowHealthOverlay()
        end

        self:SetAlpha(alpha)
    end

    function f:StopPulse()
        self._isPulsing = false
        self._pulseCtrl:Stop()
        self:StopLowHealthOverlay()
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
    PB.RestorePetNamePlate()
    anchoredPlate = nil
    anchoredOffsetX = nil
    anchoredOffsetY = nil
    if worldBeacon then
        worldBeacon:StopPulse()
        worldBeacon:ApplyBadge(PB.BADGES.NONE)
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
    if not PB.isSupportedClass or not PB.db then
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

    if PB.db.hidePetNameplate then
        PB.SuppressPetNamePlate(plate)
    else
        PB.RestorePetNamePlate()
    end

    local beacon = EnsureWorldBeacon()
    local db = PB.db

    if forceLayout or beacon._appliedSize ~= db.size then
        beacon:ApplySize(db.size)
        beacon._appliedSize = db.size
    end

    local texturePath, texCoords = PB.GetBeaconIconInfo(false)
    beacon:ApplyIcon(texturePath, texCoords)

    local _, color, alpha, shouldPulse, _, useSecretLowHealth, secretOverlayAlpha, secretBeaconAlpha, _, isPassive = PB.EvaluatePetState()
    beacon:ApplyVisualState(color, alpha, shouldPulse, useSecretLowHealth, secretOverlayAlpha, secretBeaconAlpha)

    local badgeType = PB.EvaluatePetBadge(isPassive)
    beacon:ApplyBadge(badgeType)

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
