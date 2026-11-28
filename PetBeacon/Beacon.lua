-- PetBeacon: Circular world-space & static fallback beacon widget, transitions, mover, and own-pet plate hiding
local _, PB = ...

local beaconContainer = nil
local worldBeacon = nil
local fallbackMover = nil
local moverPreviewBeacon = nil

local displayMode = "HIDDEN" -- "HIDDEN" | "WORLD" | "HOLD" | "STATIC"
local anchoredMode = nil     -- "WORLD" | "HOLD" | "STATIC" | "STATIC_MOVER"
local anchoredPlate = nil
local anchoredOffsetX = nil
local anchoredOffsetY = nil
local anchoredFallbackX = nil
local anchoredFallbackY = nil
local appliedStrata = nil

local lastWorldX = nil
local lastWorldY = nil
local hasLastWorldPos = false
local holdStartTime = nil

local transitionPhase = nil  -- nil | "FADE_OUT" | "FADE_IN"
local transitionTarget = nil -- nil | "WORLD" | "STATIC"
local transitionAlpha = 1.0
local isDraggingMover = false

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
    if not IsFrameAccessible(child) or child == worldBeacon or child == beaconContainer or child == fallbackMover then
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

local PULSE_PROFILE_URGENT = {
    duration = 1.05,
    peakFraction = 0.16,
    glowEndFraction = 0.65,
    haloStartAlpha = 0.30,
    haloMaxAlpha = 0.88,
    glowMaxAlpha = 0.35,
    expandRatio = 0.56,
    expandMin = 14,
    basePad = 2,
}

local PULSE_PROFILE_TRANSITION = {
    duration = 0.58,
    peakFraction = 0.18,
    glowEndFraction = 0.62,
    haloStartAlpha = 0.24,
    haloMaxAlpha = 0.72,
    glowMaxAlpha = 0.26,
    expandRatio = 0.44,
    expandMin = 11,
    basePad = 2,
}

local PULSE_PROFILE_BADGE = {
    duration = 0.55,
    peakFraction = 0.18,
    glowEndFraction = 0,
    haloStartAlpha = 0.32,
    haloMaxAlpha = 0.82,
    glowMaxAlpha = 0,
    expandRatio = 0.85,
    expandMin = 10,
    basePad = 2,
}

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
-- so MaskTexture never clips a Scale animation) and an optional synchronized additive ring highlight.
-- Supports continuous looping (urgent alerts) and single one-shot pulses (state/badge transitions).
local function CreatePulseController(getBaseDiameter, pulseLayer, pulseTexture, pulseMask, ringGlow, defaultProfile)
    local fallbackProfile = defaultProfile or PULSE_PROFILE_URGENT
    local ctrl = {
        phase = 0,
        active = false,
        loop = false,
        profile = fallbackProfile,
    }

    local function ApplyFrame()
        local prof = ctrl.profile or fallbackProfile
        local d = getBaseDiameter() or PB.DEFAULTS.size
        local p = ctrl.phase / prof.duration
        if p < 0 then
            p = 0
        elseif p > 1 then
            p = 1
        end

        local inv = 1 - p
        local easeOut = 1 - (inv * inv)
        local baseSize = d + (prof.basePad or 2)
        local expandPx = math.max(prof.expandMin, math.floor(d * prof.expandRatio + 0.5))
        local curSize = baseSize + (expandPx * easeOut)

        local haloAlpha
        if p < prof.peakFraction then
            local rise = p / prof.peakFraction
            haloAlpha = prof.haloStartAlpha + ((prof.haloMaxAlpha - prof.haloStartAlpha) * rise)
        else
            local fall = (p - prof.peakFraction) / (1 - prof.peakFraction)
            local rem = 1 - fall
            haloAlpha = prof.haloMaxAlpha * (rem * rem)
        end

        local glowAlpha = 0
        if ringGlow and prof.glowMaxAlpha and prof.glowMaxAlpha > 0 then
            if p < prof.peakFraction then
                glowAlpha = prof.glowMaxAlpha * (p / prof.peakFraction)
            elseif p < prof.glowEndFraction then
                local fall = (p - prof.peakFraction) / (prof.glowEndFraction - prof.peakFraction)
                local rem = 1 - fall
                glowAlpha = prof.glowMaxAlpha * (rem * rem)
            end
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
        local prof = ctrl.profile or fallbackProfile
        if elapsed and elapsed > 0 then
            ctrl.phase = ctrl.phase + elapsed
            if ctrl.loop then
                ctrl.phase = ctrl.phase % prof.duration
            elseif ctrl.phase >= prof.duration then
                ctrl:Stop()
                return
            end
        end
        ApplyFrame()
    end

    function ctrl:ApplyRestingSize()
        local prof = self.profile or fallbackProfile
        local baseSize = (getBaseDiameter() or PB.DEFAULTS.size) + (prof.basePad or 2)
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

    function ctrl:IsLooping()
        return self.active and self.loop
    end

    function ctrl:IsOneShot()
        return self.active and not self.loop
    end

    function ctrl:Start(profile)
        local targetProfile = profile or fallbackProfile
        if self.active and self.loop and self.profile == targetProfile then
            if not pulseLayer:IsShown() then
                pulseLayer:Show()
            end
            if ringGlow and targetProfile.glowMaxAlpha and targetProfile.glowMaxAlpha > 0 and not ringGlow:IsShown() then
                ringGlow:Show()
            end
            return
        end
        self.active = true
        self.loop = true
        self.profile = targetProfile
        self.phase = 0
        ApplyFrame()
        pulseLayer:Show()
        if ringGlow then
            if targetProfile.glowMaxAlpha and targetProfile.glowMaxAlpha > 0 then
                ringGlow:Show()
            else
                ringGlow:SetAlpha(0)
                ringGlow:Hide()
            end
        end
        pulseLayer:SetScript("OnUpdate", OnUpdate)
    end

    function ctrl:PlayOnce(profile)
        local targetProfile = profile or fallbackProfile
        self.active = true
        self.loop = false
        self.profile = targetProfile
        self.phase = 0
        ApplyFrame()
        pulseLayer:Show()
        if ringGlow then
            if targetProfile.glowMaxAlpha and targetProfile.glowMaxAlpha > 0 then
                ringGlow:Show()
            else
                ringGlow:SetAlpha(0)
                ringGlow:Hide()
            end
        end
        pulseLayer:SetScript("OnUpdate", OnUpdate)
    end

    function ctrl:Stop()
        self.active = false
        self.loop = false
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

    -- Dedicated mini pulse halo behind the corner badge (independent of main ring/Low Health pulsing)
    local ccColor = PB.GetBadgeColor(PB.BADGES.CC)
    local badgePulseLayer = CreateFrame("Frame", nil, iconLayer)
    badgePulseLayer:SetFrameLevel(baseLevel + 5)
    badgePulseLayer:EnableMouse(false)
    badgePulseLayer:SetAlpha(0)
    badgePulseLayer:Hide()

    local badgePulse = badgePulseLayer:CreateTexture(nil, "BACKGROUND", nil, -1)
    badgePulse:SetPoint("CENTER", badgePulseLayer, "CENTER", 0, 0)
    SetTextureColorCached(badgePulse, ccColor)
    local badgePulseMask = ApplyCircleMask(badgePulseLayer, badgePulse, true)

    -- Top-Right circular corner badge overlay with auto-contrast glyph (Pet CC'd / Idle in Combat)
    local badgeFrame = CreateFrame("Frame", nil, iconLayer)
    badgeFrame:SetFrameLevel(baseLevel + 6)
    badgeFrame:EnableMouse(false)
    badgeFrame:Hide()

    badgePulseLayer:SetPoint("CENTER", badgeFrame, "CENTER", 0, 0)

    local badgeOutline = badgeFrame:CreateTexture(nil, "BACKGROUND", nil, 0)
    badgeOutline:SetPoint("CENTER", badgeFrame, "CENTER", 0, 0)
    badgeOutline:SetColorTexture(0.04, 0.03, 0.06, 0.95)
    ApplyCircleMask(badgeFrame, badgeOutline)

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
    f.badgePulseLayer = badgePulseLayer
    f.badgePulse = badgePulse
    f.badgePulseMask = badgePulseMask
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
    f._trackedVisible = false
    f._lastRingState = nil
    f._lastBadgeType = nil
    f._pendingAttackingLeave = nil
    local function GetRingDiameter()
        return f._diameter or PB.DEFAULTS.size
    end
    local function GetBadgeDiameter()
        return (f._badgeSize and f._badgeSize > 0) and f._badgeSize or 14
    end
    f._pulseCtrl = CreatePulseController(GetRingDiameter, pulseLayer, pulse, pulseMask, ringGlow, PULSE_PROFILE_URGENT)
    f._lowHealthPulseCtrl = CreatePulseController(GetRingDiameter, lowHealthPulseLayer, lowHealthPulse, lowHealthPulseMask, lowHealthRingGlow, PULSE_PROFILE_URGENT)
    f._badgePulseCtrl = CreatePulseController(GetBadgeDiameter, badgePulseLayer, badgePulse, badgePulseMask, nil, PULSE_PROFILE_BADGE)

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
        self.badgePulseLayer:SetSize(badgeSize, badgeSize)
        self.badgeOutline:SetSize(badgeSize + outlinePad, badgeSize + outlinePad)
        self.badgeDot:SetSize(badgeSize, badgeSize)
        self.badgeIcon:SetSize(badgeSize, badgeSize)
        self._badgePulseCtrl:Refresh()

        if self._currentBadgeType and self._currentBadgeType ~= PB.BADGES.NONE then
            self:ApplyBadge(self._currentBadgeType)
        end
    end

    function f:ApplyBadge(badgeType)
        self._currentBadgeType = badgeType or PB.BADGES.NONE
        local color = badgeType and PB.GetBadgeColor(badgeType)
        if not color then
            self._badgePulseCtrl:Stop()
            self.badgeIcon:Hide()
            self.badgeFrame:Hide()
            return
        end

        self.badgeDot:SetColorTexture(color.r, color.g, color.b, 1.0)
        if self._badgePulseCtrl:IsOneShot() then
            SetTextureColorCached(self.badgePulse, color)
        end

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

    function f:TriggerRingTransitionPulse(color)
        if not color or self._isPulsing then
            return
        end
        SetTextureColorCached(self.pulse, color)
        self._pulseCtrl:PlayOnce(PULSE_PROFILE_TRANSITION)
    end

    function f:TriggerBadgeTransitionPulse(color)
        if not color then
            return
        end
        SetTextureColorCached(self.badgePulse, color)
        self._badgePulseCtrl:PlayOnce(PULSE_PROFILE_BADGE)
    end

    function f:ResetTransitionTracking()
        self._trackedVisible = false
        self._lastRingState = nil
        self._lastBadgeType = nil
        self._pendingAttackingLeave = nil
    end

    function f:UpdateTransitionPulses(stateKey, color, shouldPulse, isMounted, badgeType, allowTransitionPulse, useDebounce)
        local normalizedBadge = badgeType or PB.BADGES.NONE

        if not self._trackedVisible then
            self._trackedVisible = true
            self._lastRingState = stateKey
            self._lastBadgeType = normalizedBadge
            self._pendingAttackingLeave = nil
            return
        end

        if isMounted or not allowTransitionPulse then
            self._pendingAttackingLeave = nil
            self._lastRingState = stateKey
            self._lastBadgeType = normalizedBadge
            if self._pulseCtrl:IsOneShot() then
                self._pulseCtrl:Stop()
            end
            self._badgePulseCtrl:Stop()
            return
        end

        -- Independent corner badge mini-halo on badge appearance (or IDLE <-> CC switch)
        if normalizedBadge ~= self._lastBadgeType then
            self._lastBadgeType = normalizedBadge
            if normalizedBadge ~= PB.BADGES.NONE then
                local badgeColor = PB.GetBadgeColor(normalizedBadge)
                if badgeColor then
                    self:TriggerBadgeTransitionPulse(badgeColor)
                end
            else
                self._badgePulseCtrl:Stop()
            end
        end

        -- Main ring transition pulse with optional debounce when leaving Attacking
        local prevState = self._lastRingState
        local now = GetTime and GetTime() or 0

        if stateKey == prevState then
            -- Returning to Attacking within the debounce window cancels both leave and re-enter pulses
            self._pendingAttackingLeave = nil
            return
        end

        if shouldPulse then
            -- Entering a continuous urgent pulse state (Low Health / combat Passive) takes over immediately
            self._pendingAttackingLeave = nil
            self._lastRingState = stateKey
            return
        end

        if useDebounce and prevState == PB.STATES.ATTACKING then
            local debounce = PB.ATTACKING_LEAVE_DEBOUNCE_SECONDS or 0.25
            local pending = self._pendingAttackingLeave
            if not pending then
                self._pendingAttackingLeave = {
                    state = stateKey,
                    fireAt = now + debounce,
                }
                return
            end
            if pending.state == stateKey then
                if now < pending.fireAt then
                    return
                end
                self._pendingAttackingLeave = nil
                self._lastRingState = stateKey
                self:TriggerRingTransitionPulse(color)
                return
            end
            -- Player explicitly switched to a different stance (e.g., Defensive/Passive) during debounce
            self._pendingAttackingLeave = nil
            self._lastRingState = stateKey
            self:TriggerRingTransitionPulse(color)
            return
        end

        self._pendingAttackingLeave = nil
        self._lastRingState = stateKey
        self:TriggerRingTransitionPulse(color)
    end

    function f:ApplyVisualState(color, alpha, shouldPulse, useSecretLowHealth, secretOverlayAlpha, secretBeaconAlpha)
        SetTextureColorCached(self.ring, color)

        if shouldPulse then
            SetTextureColorCached(self.pulse, color)
            self._isPulsing = true
            self._pulseCtrl:Start(PULSE_PROFILE_URGENT)
        else
            if self._isPulsing then
                self._isPulsing = false
                self._pulseCtrl:Stop()
            elseif self._pulseCtrl:IsOneShot() then
                SetTextureColorCached(self.pulse, color)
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
                self._lowHealthPulseCtrl:Start(PULSE_PROFILE_URGENT)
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
        self._badgePulseCtrl:Stop()
        self:StopLowHealthOverlay()
    end

    f:ApplySize(PB.DEFAULTS.size)
    return f
end

local function SetDisplayMode(mode)
    displayMode = mode
    PB.beaconMode = mode
end

local function ApplyContainerStrata(strata)
    if not beaconContainer or appliedStrata == strata then
        return
    end
    appliedStrata = strata
    beaconContainer:SetFrameStrata(strata)
end

local function ClearAnchorCache()
    anchoredMode = nil
    anchoredPlate = nil
    anchoredOffsetX = nil
    anchoredOffsetY = nil
    anchoredFallbackX = nil
    anchoredFallbackY = nil
end

local function EnsureWorldBeacon()
    if not beaconContainer then
        beaconContainer = CreateFrame("Frame", nil, UIParent)
        beaconContainer:SetFrameStrata("BACKGROUND")
        beaconContainer:SetFrameLevel(10)
        beaconContainer:SetSize(PB.DEFAULTS.size, PB.DEFAULTS.size)
        beaconContainer:SetClampedToScreen(true)
        beaconContainer:SetClampRectInsets(-4, 4, 4, -4)
        beaconContainer:EnableMouse(false)
        beaconContainer:SetAlpha(1.0)
        beaconContainer:Hide()
        appliedStrata = "BACKGROUND"
    end
    if not worldBeacon then
        worldBeacon = PB.CreateBeaconWidget(beaconContainer, nil, 10)
        worldBeacon:ClearAllPoints()
        worldBeacon:SetPoint("CENTER", beaconContainer, "CENTER", 0, 0)
        worldBeacon:Hide()
    end
    return worldBeacon
end

local function ShouldShowFallbackMover()
    return PB.isSupportedClass
        and PB.db ~= nil
        and PB.db.enabled == true
        and PB.db.fallbackEnabled == true
        and PB.db.fallbackLocked == false
end

local function ApplyStaticAnchor(forceLayout)
    if not beaconContainer or not PB.db then
        return
    end
    local db = PB.db
    local moverActive = ShouldShowFallbackMover() and fallbackMover ~= nil and fallbackMover:IsShown()

    if moverActive then
        ApplyContainerStrata("HIGH")
        if forceLayout or anchoredMode ~= "STATIC_MOVER" then
            beaconContainer:ClearAllPoints()
            beaconContainer:SetPoint("CENTER", fallbackMover, "CENTER", 0, 0)
            anchoredMode = "STATIC_MOVER"
            anchoredPlate = nil
            anchoredOffsetX = nil
            anchoredOffsetY = nil
            anchoredFallbackX = db.fallbackX
            anchoredFallbackY = db.fallbackY
        end
    else
        ApplyContainerStrata("MEDIUM")
        if forceLayout or anchoredMode ~= "STATIC"
            or anchoredFallbackX ~= db.fallbackX
            or anchoredFallbackY ~= db.fallbackY then
            beaconContainer:ClearAllPoints()
            beaconContainer:SetPoint("CENTER", UIParent, "CENTER", db.fallbackX, db.fallbackY)
            anchoredMode = "STATIC"
            anchoredPlate = nil
            anchoredOffsetX = nil
            anchoredOffsetY = nil
            anchoredFallbackX = db.fallbackX
            anchoredFallbackY = db.fallbackY
        end
    end
end

local function IsLivePlateVisible(plate)
    if not plate or not IsFrameAccessible(plate) then
        return false
    end
    if not plate:IsShown() then
        return false
    end
    if plate.IsVisible and not plate:IsVisible() then
        return false
    end
    return true
end

local function ApplyWorldAnchor(plate, forceLayout)
    if not beaconContainer or not PB.db or not plate then
        return
    end
    local db = PB.db
    ApplyContainerStrata("BACKGROUND")
    if forceLayout or anchoredMode ~= "WORLD"
        or anchoredPlate ~= plate
        or anchoredOffsetX ~= db.offsetX
        or anchoredOffsetY ~= db.offsetY then
        beaconContainer:ClearAllPoints()
        beaconContainer:SetPoint("BOTTOM", plate, "TOP", db.offsetX, db.offsetY)
        anchoredMode = "WORLD"
        anchoredPlate = plate
        anchoredOffsetX = db.offsetX
        anchoredOffsetY = db.offsetY
        anchoredFallbackX = nil
        anchoredFallbackY = nil
    end
end

local function ApplyHoldAnchor()
    if not beaconContainer or not hasLastWorldPos then
        return false
    end
    if not (PB.IsSafeValue(lastWorldX) and PB.IsSafeValue(lastWorldY)
        and type(lastWorldX) == "number" and type(lastWorldY) == "number") then
        hasLastWorldPos = false
        lastWorldX = nil
        lastWorldY = nil
        return false
    end
    ApplyContainerStrata("BACKGROUND")
    if anchoredMode ~= "HOLD" then
        beaconContainer:ClearAllPoints()
        local ok = pcall(beaconContainer.SetPoint, beaconContainer, "CENTER", UIParent, "BOTTOMLEFT", lastWorldX, lastWorldY)
        if not ok then
            hasLastWorldPos = false
            lastWorldX = nil
            lastWorldY = nil
            ClearAnchorCache()
            return false
        end
        anchoredMode = "HOLD"
        anchoredPlate = nil
        anchoredOffsetX = nil
        anchoredOffsetY = nil
        anchoredFallbackX = nil
        anchoredFallbackY = nil
    end
    return true
end

function PB.CaptureWorldBeaconPosition()
    if displayMode ~= "WORLD" or not beaconContainer or not beaconContainer:IsShown() then
        return
    end
    local ok, cx, cy = pcall(beaconContainer.GetCenter, beaconContainer)
    if ok and PB.IsSafeValue(cx) and PB.IsSafeValue(cy)
        and type(cx) == "number" and type(cy) == "number" then
        lastWorldX = cx
        lastWorldY = cy
        hasLastWorldPos = true
        return
    end

    -- Fallback: derive screen center from plate geometry if safe on this client build
    if anchoredPlate and IsFrameAccessible(anchoredPlate) and anchoredPlate.GetCenter then
        local okP, px, py = pcall(anchoredPlate.GetCenter, anchoredPlate)
        local okH, ph = pcall(anchoredPlate.GetHeight, anchoredPlate)
        if okP and okH and PB.IsSafeValue(px) and PB.IsSafeValue(py) and PB.IsSafeValue(ph)
            and type(px) == "number" and type(py) == "number" and type(ph) == "number" then
            local db = PB.db or PB.DEFAULTS
            local halfBeacon = (db.size or PB.DEFAULTS.size) * 0.5
            lastWorldX = px + (db.offsetX or 0)
            lastWorldY = py + (ph * 0.5) + (db.offsetY or 0) + halfBeacon
            hasLastWorldPos = true
        end
    end
end

function PB.ClearWorldPositionHistory()
    lastWorldX = nil
    lastWorldY = nil
    hasLastWorldPos = false
    holdStartTime = nil
end

function PB.ResetBeaconTransitionTracking()
    if worldBeacon then
        worldBeacon:ResetTransitionTracking()
    end
end

local function ApplyMoverBorder(frame, r, g, b, a)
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

    return { top, bottom, left, right }
end

local function EnsureFallbackMover()
    if fallbackMover then
        return fallbackMover
    end

    local mover = CreateFrame("Frame", nil, UIParent)
    mover:SetFrameStrata("HIGH")
    mover:SetFrameLevel(5)
    mover:SetSize(48, 48)
    mover:SetMovable(true)
    mover:SetClampedToScreen(true)
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    mover:Hide()

    local bg = mover:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(mover)
    bg:SetColorTexture(0.08, 0.06, 0.14, 0.42)
    mover.bg = bg

    mover.borders = ApplyMoverBorder(mover, 0.68, 0.36, 0.98, 0.92)

    local label = mover:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("TOP", mover, "BOTTOM", 0, -4)
    label:SetText("|cffd8c8ffPetBeacon|r")

    local hint = mover:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOP", label, "BOTTOM", 0, -1)
    hint:SetText("|cffb5b5c4Drag • Right-Click to Lock|r")

    moverPreviewBeacon = PB.CreateBeaconWidget(mover, nil, 10)
    moverPreviewBeacon:ClearAllPoints()
    moverPreviewBeacon:SetPoint("CENTER", mover, "CENTER", 0, 0)
    moverPreviewBeacon:Hide()

    mover:SetScript("OnDragStart", function(self)
        isDraggingMover = true
        self:StartMoving()
    end)

    mover:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        isDraggingMover = false
        local ok1, cx, cy = pcall(self.GetCenter, self)
        local ok2, ux, uy = pcall(UIParent.GetCenter, UIParent)
        if ok1 and ok2
            and PB.IsSafeValue(cx) and PB.IsSafeValue(cy)
            and PB.IsSafeValue(ux) and PB.IsSafeValue(uy)
            and type(cx) == "number" and type(cy) == "number"
            and type(ux) == "number" and type(uy) == "number" then
            local offsetX = math.floor((cx - ux) + 0.5)
            local offsetY = math.floor((cy - uy) + 0.5)
            PB.SetFallbackPosition(offsetX, offsetY)
        end
    end)

    mover:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" and not isDraggingMover then
            PB.SetFallbackLocked(true)
        end
    end)

    mover:SetScript("OnEnter", function(self)
        for i = 1, #self.borders do
            self.borders[i]:SetColorTexture(0.84, 0.58, 1.0, 1.0)
        end
        if GameTooltip then
            local x = (PB.db and PB.db.fallbackX) or PB.DEFAULTS.fallbackX
            local y = (PB.db and PB.db.fallbackY) or PB.DEFAULTS.fallbackY
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("PetBeacon — Static Fallback", 1, 1, 1)
            GameTooltip:AddLine("Left-drag to position where the beacon appears when your pet's nameplate is unavailable.", 0.85, 0.85, 0.90, true)
            GameTooltip:AddLine("Right-click (or run /pb lock) to lock and make click-through.", 0.72, 0.88, 1.0, true)
            GameTooltip:AddLine(string.format("Offset: X %d, Y %d", x, y), 0.72, 0.72, 0.78)
            GameTooltip:Show()
        end
    end)

    mover:SetScript("OnLeave", function(self)
        for i = 1, #self.borders do
            self.borders[i]:SetColorTexture(0.68, 0.36, 0.98, 0.92)
        end
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    fallbackMover = mover
    return mover
end

function PB.SyncFallbackMover()
    if not ShouldShowFallbackMover() then
        if fallbackMover then
            if isDraggingMover then
                fallbackMover:StopMovingOrSizing()
                isDraggingMover = false
            end
            if moverPreviewBeacon then
                moverPreviewBeacon:StopPulse()
                moverPreviewBeacon:ApplyBadge(PB.BADGES.NONE)
                moverPreviewBeacon:Hide()
            end
            fallbackMover:Hide()
        end
        if displayMode == "STATIC" and beaconContainer and beaconContainer:IsShown() then
            ApplyStaticAnchor(true)
        end
        return
    end

    local db = PB.db
    local mover = EnsureFallbackMover()
    local boxSize = math.max(44, (db.size or PB.DEFAULTS.size) + 14)
    mover:SetSize(boxSize, boxSize)

    if not isDraggingMover then
        mover:ClearAllPoints()
        mover:SetPoint("CENTER", UIParent, "CENTER", db.fallbackX, db.fallbackY)
    end
    mover:Show()

    local liveStaticShowing = (displayMode == "STATIC" and beaconContainer ~= nil and beaconContainer:IsShown())
    if liveStaticShowing then
        if moverPreviewBeacon then
            moverPreviewBeacon:StopPulse()
            moverPreviewBeacon:ApplyBadge(PB.BADGES.NONE)
            moverPreviewBeacon:Hide()
        end
        ApplyStaticAnchor(true)
    elseif moverPreviewBeacon then
        if moverPreviewBeacon._appliedSize ~= db.size then
            moverPreviewBeacon:ApplySize(db.size)
            moverPreviewBeacon._appliedSize = db.size
        end
        local texturePath, texCoords = PB.GetBeaconIconInfo(true)
        moverPreviewBeacon:ApplyIcon(texturePath, texCoords)
        local color = PB.GetRingColor(PB.STATES.NORMAL)
        local alpha = (db.opacity or PB.DEFAULTS.opacity) / 100
        moverPreviewBeacon:ApplyVisualState(color, alpha, false, false, nil, nil)
        moverPreviewBeacon:ApplyBadge(PB.BADGES.NONE)
        moverPreviewBeacon:Show()
    end
end

local function StopTransition(alpha)
    transitionPhase = nil
    transitionTarget = nil
    transitionAlpha = alpha or 1.0
    if beaconContainer then
        beaconContainer:SetScript("OnUpdate", nil)
        beaconContainer:SetAlpha(transitionAlpha)
    end
end

local OnTransitionUpdate

local function StartFadeIn(fromAlpha)
    if not beaconContainer then
        return
    end
    transitionPhase = "FADE_IN"
    transitionTarget = nil
    if fromAlpha ~= nil then
        transitionAlpha = fromAlpha
    end
    beaconContainer:SetAlpha(transitionAlpha)
    beaconContainer:SetScript("OnUpdate", OnTransitionUpdate)
end

local function StartFadeOutTo(targetMode)
    if not beaconContainer then
        return
    end
    if transitionPhase == "FADE_OUT" and transitionTarget == targetMode then
        return
    end
    transitionPhase = "FADE_OUT"
    transitionTarget = targetMode
    beaconContainer:SetScript("OnUpdate", OnTransitionUpdate)
end

OnTransitionUpdate = function(_, elapsed)
    if not elapsed or elapsed <= 0 or not beaconContainer then
        return
    end

    if transitionPhase == "FADE_OUT" then
        local dur = PB.FALLBACK_FADE_OUT_SECONDS or 0.16
        transitionAlpha = transitionAlpha - (elapsed / dur)
        if transitionAlpha <= 0 then
            transitionAlpha = 0
            beaconContainer:SetAlpha(0)
            local target = transitionTarget
            transitionPhase = nil
            transitionTarget = nil

            if not (PB.isSupportedClass and PB.db and PB.db.enabled and PB.HasActivePet()) then
                PB.HideBeacon()
                return
            end

            if target == "STATIC" then
                local livePlate = PB.FindPetNamePlate()
                PB.petPlate = livePlate
                if IsLivePlateVisible(livePlate) then
                    if PB.db.hidePetNameplate then
                        PB.SuppressPetNamePlate(livePlate)
                    else
                        PB.RestorePetNamePlate()
                    end
                    holdStartTime = nil
                    SetDisplayMode("WORLD")
                    ApplyWorldAnchor(livePlate, true)
                    PB.CaptureWorldBeaconPosition()
                    PB.SyncFallbackMover()
                    StartFadeIn(0)
                    return
                end

                if not PB.db.fallbackEnabled then
                    PB.HideBeacon()
                    return
                end

                PB.RestorePetNamePlate()
                PB.ClearWorldPositionHistory()
                SetDisplayMode("STATIC")
                ApplyStaticAnchor(true)
                PB.SyncFallbackMover()
                StartFadeIn(0)
            elseif target == "WORLD" then
                local livePlate = PB.FindPetNamePlate()
                PB.petPlate = livePlate
                if IsLivePlateVisible(livePlate) then
                    if PB.db.hidePetNameplate then
                        PB.SuppressPetNamePlate(livePlate)
                    else
                        PB.RestorePetNamePlate()
                    end
                    holdStartTime = nil
                    SetDisplayMode("WORLD")
                    ApplyWorldAnchor(livePlate, true)
                    PB.CaptureWorldBeaconPosition()
                    PB.SyncFallbackMover()
                    StartFadeIn(0)
                elseif PB.db.fallbackEnabled then
                    PB.RestorePetNamePlate()
                    SetDisplayMode("STATIC")
                    ApplyStaticAnchor(true)
                    PB.SyncFallbackMover()
                    StartFadeIn(0)
                else
                    PB.HideBeacon()
                end
            else
                StopTransition(1.0)
            end
        else
            beaconContainer:SetAlpha(transitionAlpha)
        end
    elseif transitionPhase == "FADE_IN" then
        local dur = PB.FALLBACK_FADE_IN_SECONDS or 0.18
        transitionAlpha = transitionAlpha + (elapsed / dur)
        if transitionAlpha >= 1 then
            StopTransition(1.0)
        else
            beaconContainer:SetAlpha(transitionAlpha)
        end
    else
        beaconContainer:SetScript("OnUpdate", nil)
    end
end

local function UpdateBeaconVisuals(beacon, db, forceLayout)
    if forceLayout or beacon._appliedSize ~= db.size then
        beacon:ApplySize(db.size)
        beacon._appliedSize = db.size
        if beaconContainer then
            beaconContainer:SetSize(db.size, db.size)
        end
    end

    local texturePath, texCoords = PB.GetBeaconIconInfo(false)
    beacon:ApplyIcon(texturePath, texCoords)

    local stateKey, color, alpha, shouldPulse, _, useSecretLowHealth, secretOverlayAlpha, secretBeaconAlpha, isMounted, isPassive = PB.EvaluatePetState()
    beacon:ApplyVisualState(color, alpha, shouldPulse, useSecretLowHealth, secretOverlayAlpha, secretBeaconAlpha)

    local badgeType = PB.EvaluatePetBadge(isPassive)
    beacon:ApplyBadge(badgeType)

    local allowTransitionPulse = (db.pulseOnStateChange ~= false)
    local debounceAttackingLeave = PB.IsPetOrPlayerInCombat()
    beacon:UpdateTransitionPulses(stateKey, color, shouldPulse, isMounted, badgeType, allowTransitionPulse, debounceAttackingLeave)
end

function PB.HideBeacon()
    PB.RestorePetNamePlate()
    StopTransition(1.0)
    PB.ClearWorldPositionHistory()
    ClearAnchorCache()
    SetDisplayMode("HIDDEN")
    if worldBeacon then
        worldBeacon:ResetTransitionTracking()
        worldBeacon:StopPulse()
        worldBeacon:ApplyBadge(PB.BADGES.NONE)
        worldBeacon:Hide()
    end
    if beaconContainer then
        beaconContainer:Hide()
    end
    PB.SyncFallbackMover()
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

function PB.GetBeaconDebugSummary()
    local shown = beaconContainer and beaconContainer:IsShown() or false
    local childShown = worldBeacon and worldBeacon:IsShown() or false
    local cAlpha = beaconContainer and beaconContainer:GetAlpha() or -1
    local strata = beaconContainer and beaconContainer:GetFrameStrata() or "none"
    local hasPet = PB.HasActivePet()
    local plate = PB.petPlate ~= nil
    local fb = PB.db and PB.db.fallbackEnabled
    local locked = PB.db and PB.db.fallbackLocked
    local fx = PB.db and PB.db.fallbackX or 0
    local fy = PB.db and PB.db.fallbackY or 0
    return string.format(
        "mode=%s anchor=%s phase=%s shown=%s/%s alpha=%.2f strata=%s pet=%s plate=%s forbidden=%s lastPos=%s fb=%s locked=%s pos=(%d,%d)",
        tostring(displayMode),
        tostring(anchoredMode),
        tostring(transitionPhase),
        tostring(shown),
        tostring(childShown),
        tonumber(cAlpha) or -1,
        tostring(strata),
        tostring(hasPet),
        tostring(plate),
        tostring(PB.petPlateForbidden),
        tostring(hasLastWorldPos),
        tostring(fb),
        tostring(locked),
        fx,
        fy
    )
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

    local db = PB.db
    local plate = PB.FindPetNamePlate()
    PB.petPlate = plate
    local hasLivePlate = IsLivePlateVisible(plate)

    if hasLivePlate then
        if db.hidePetNameplate then
            PB.SuppressPetNamePlate(plate)
        else
            PB.RestorePetNamePlate()
        end

        local beacon = EnsureWorldBeacon()
        UpdateBeaconVisuals(beacon, db, forceLayout)

        if displayMode == "STATIC" and transitionAlpha > 0.05 then
            if not beaconContainer:IsShown() then
                beaconContainer:Show()
            end
            if not beacon:IsShown() then
                beacon:Show()
            end
            StartFadeOutTo("WORLD")
            return
        end

        local wasNotWorld = (displayMode ~= "WORLD")
        if transitionPhase == "FADE_OUT" then
            StartFadeIn(transitionAlpha)
        elseif displayMode == "HIDDEN" or displayMode == "STATIC" then
            StopTransition(1.0)
        elseif not transitionPhase and transitionAlpha ~= 1.0 then
            StopTransition(1.0)
        end

        holdStartTime = nil
        SetDisplayMode("WORLD")
        ApplyWorldAnchor(plate, forceLayout)

        if not beaconContainer:IsShown() then
            beaconContainer:Show()
        end
        if not beacon:IsShown() then
            beacon:Show()
        end

        PB.CaptureWorldBeaconPosition()

        if wasNotWorld or (fallbackMover and fallbackMover:IsShown()) then
            PB.SyncFallbackMover()
        end
        return
    end

    -- No accessible pet nameplate currently visible
    PB.RestorePetNamePlate()

    if not db.fallbackEnabled then
        PB.HideBeacon()
        return
    end

    local beacon = EnsureWorldBeacon()
    UpdateBeaconVisuals(beacon, db, forceLayout)

    if displayMode == "WORLD" and not PB.petPlateForbidden then
        -- Hold open-world state briefly before switching to static fallback
        SetDisplayMode("HOLD")
        holdStartTime = GetTime and GetTime() or 0
        if hasLastWorldPos and ApplyHoldAnchor() then
            if transitionPhase == "FADE_OUT" then
                StartFadeIn(transitionAlpha)
            elseif not transitionPhase and transitionAlpha ~= 1.0 then
                StopTransition(1.0)
            end
            if not beaconContainer:IsShown() then
                beaconContainer:Show()
            end
            if not beacon:IsShown() then
                beacon:Show()
            end
        else
            -- Client restricted nameplate screen coordinates; pause cleanly during the hold
            StopTransition(1.0)
            ClearAnchorCache()
            beaconContainer:Hide()
            beacon:Hide()
        end
        return
    end

    if displayMode == "HOLD" then
        local now = GetTime and GetTime() or 0
        local holdExpired = PB.petPlateForbidden
            or ((now - (holdStartTime or now)) >= (PB.FALLBACK_HOLD_SECONDS or 0.3))

        if holdExpired then
            if beaconContainer:IsShown() and hasLastWorldPos then
                StartFadeOutTo("STATIC")
            else
                PB.ClearWorldPositionHistory()
                SetDisplayMode("STATIC")
                ApplyStaticAnchor(true)
                beaconContainer:Show()
                beacon:Show()
                StartFadeIn(0)
                PB.SyncFallbackMover()
            end
            return
        end

        if hasLastWorldPos and ApplyHoldAnchor() then
            if not transitionPhase and transitionAlpha ~= 1.0 then
                StopTransition(1.0)
            end
            if not beaconContainer:IsShown() then
                beaconContainer:Show()
            end
            if not beacon:IsShown() then
                beacon:Show()
            end
        end
        return
    end

    if displayMode == "STATIC" then
        if transitionPhase == "FADE_OUT" and transitionTarget == "WORLD" then
            StartFadeIn(transitionAlpha)
        elseif not transitionPhase and transitionAlpha ~= 1.0 then
            StopTransition(1.0)
        end
        ApplyStaticAnchor(forceLayout)
        if not beaconContainer:IsShown() then
            beaconContainer:Show()
        end
        if not beacon:IsShown() then
            beacon:Show()
        end
        if fallbackMover and fallbackMover:IsShown() then
            PB.SyncFallbackMover()
        end
        return
    end

    -- Entering static fallback directly (from HIDDEN or forbidden plate)
    PB.ClearWorldPositionHistory()
    SetDisplayMode("STATIC")
    ApplyStaticAnchor(true)
    if not beaconContainer:IsShown() then
        beaconContainer:Show()
    end
    if not beacon:IsShown() then
        beacon:Show()
    end
    StartFadeIn(0)
    PB.SyncFallbackMover()
end
