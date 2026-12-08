-- PetSigil: Secondary pet & guardian pooled world-space beacons, 2D portraits, and per-unit status alerts
local _, PS = ...

local PORTRAIT_TEX_COORDS = { 0.06, 0.94, 0.06, 0.94 }

local activeEntries = {} -- unitToken -> entry
local entryPool = {}

local function GetExtraPetsMode()
    return (PS.db and PS.db.extraPetsMode) or PS.DEFAULTS.extraPetsMode
end

function PS.ShouldSuppressSecondaryPlates()
    if not (PS.isSupportedClass and PS.db and PS.db.enabled) then
        return false
    end
    local mode = GetExtraPetsMode()
    if mode == PS.EXTRA_PETS_HIDE then
        return true
    end
    if mode == PS.EXTRA_PETS_BEACON then
        return PS.db.hidePetNameplate == true
    end
    return false
end

local function AcquireEntry()
    local count = #entryPool
    if count > 0 then
        local pooled = entryPool[count]
        entryPool[count] = nil
        return pooled
    end

    local container = CreateFrame("Frame", nil, UIParent)
    container:SetFrameStrata("BACKGROUND")
    container:SetFrameLevel(8)
    container:SetSize(PS.SECONDARY_MIN_SIZE, PS.SECONDARY_MIN_SIZE)
    container:SetClampedToScreen(false)
    container:EnableMouse(false)
    container:SetAlpha(1.0)
    container:Hide()
    PS.RegisterProtectedFrame(container)

    local beacon = PS.CreateBeaconWidget(container, nil, 8)
    beacon:ClearAllPoints()
    beacon:SetPoint("CENTER", container, "CENTER", 0, 0)
    beacon:Hide()
    PS.RegisterProtectedFrame(beacon)

    return {
        container = container,
        beacon = beacon,
        unit = nil,
        plate = nil,
        guid = nil,
        appliedSize = nil,
        anchoredPlate = nil,
        anchoredOffsetX = nil,
        anchoredOffsetY = nil,
        portraitKey = nil,
        usingPortrait = false,
    }
end

local function ReleaseEntry(unit)
    local entry = activeEntries[unit]
    if not entry then
        return nil
    end
    activeEntries[unit] = nil

    local oldPlate = entry.plate
    entry.beacon:ResetTransitionTracking()
    entry.beacon:StopPulse()
    entry.beacon:ApplyBadge(PS.BADGES.NONE)
    entry.beacon:Hide()
    entry.container:ClearAllPoints()
    entry.container:Hide()

    entry.unit = nil
    entry.plate = nil
    entry.guid = nil
    entry.anchoredPlate = nil
    entry.anchoredOffsetX = nil
    entry.anchoredOffsetY = nil
    entry.portraitKey = nil
    entry.usingPortrait = false

    entryPool[#entryPool + 1] = entry
    return oldPlate
end

local function ReleaseAllEntries()
    local units = {}
    for unit in pairs(activeEntries) do
        units[#units + 1] = unit
    end
    for i = 1, #units do
        ReleaseEntry(units[i])
    end
end

local function GetSafeUnitGUID(unit)
    if not UnitGUID then
        return nil
    end
    local ok, guid = pcall(UnitGUID, unit)
    if ok and PS.IsSafeValue(guid) and type(guid) == "string" and guid ~= "" then
        return guid
    end
    return nil
end

local function GetPortraitKey(unit, plate, guid)
    local resolvedGUID = guid or GetSafeUnitGUID(unit)
    if resolvedGUID then
        return unit .. ":" .. resolvedGUID
    end
    return unit .. ":" .. tostring(plate)
end

local function SyncSecondaryEntryIdentity(entry, plate, unitGUID, db)
    local plateChanged = (entry.plate ~= plate)
    local guidChanged = (unitGUID ~= nil and entry.guid ~= nil and entry.guid ~= unitGUID)
    if plateChanged or guidChanged then
        if plateChanged and entry.plate then
            PS.RestoreNamePlate(entry.plate)
        end
        if plateChanged and db and db.hidePetNameplate then
            PS.SuppressNamePlate(plate, "secondary")
        end
        entry.beacon:ResetTransitionTracking()
        entry.beacon:StopPulse()
        entry.plate = plate
        entry.guid = unitGUID
        entry.portraitKey = nil
        return true
    end
    if unitGUID ~= nil and entry.guid == nil then
        entry.guid = unitGUID
    end
    return false
end

local function ApplySecondaryIcon(entry, db, forcePortrait)
    if db.iconStyle == PS.ICON_STYLE_STATIC then
        if entry.usingPortrait then
            entry.beacon._lastTexture = nil
            entry.beacon._tcL = nil
            entry.usingPortrait = false
            entry.portraitKey = nil
        end
        local texPath, texCoords = PS.GetStaticIconInfo()
        entry.beacon:ApplyIcon(texPath, texCoords)
        return
    end

    local key = GetPortraitKey(entry.unit, entry.plate, entry.guid)
    if not forcePortrait and entry.usingPortrait and entry.portraitKey == key then
        return
    end

    if SetPortraitTexture then
        local ok = pcall(SetPortraitTexture, entry.beacon.icon, entry.unit)
        if ok then
            entry.beacon._lastTexture = nil
            entry.beacon._tcL = nil
            entry.beacon.icon:SetTexCoord(
                PORTRAIT_TEX_COORDS[1],
                PORTRAIT_TEX_COORDS[2],
                PORTRAIT_TEX_COORDS[3],
                PORTRAIT_TEX_COORDS[4]
            )
            entry.usingPortrait = true
            entry.portraitKey = key
            return
        end
    end

    local texPath, texCoords = PS.GetStaticIconInfo()
    entry.usingPortrait = false
    entry.portraitKey = nil
    entry.beacon:ApplyIcon(texPath, texCoords)
end

local function EvaluateSecondaryUnitState(unit, db)
    local normalOpacity = (((db and db.opacity) or PS.DEFAULTS.opacity) / 100) * PS.SECONDARY_OPACITY_SCALE

    local isLowHealth, isHealthSecret = PS.GetUnitLowHealthState(unit)
    if isLowHealth then
        return PS.STATES.LOW_HEALTH, PS.GetRingColor(PS.STATES.LOW_HEALTH), 1.0, true, false, nil, nil
    end

    local baseState = PS.IsUnitAttacking(unit) and PS.STATES.ATTACKING or PS.STATES.NORMAL
    local baseColor = PS.GetRingColor(baseState)

    if isHealthSecret then
        local useCurve, overlayAlpha, beaconAlpha = PS.EvaluateSecretLowHealthAlphas(normalOpacity, unit)
        if useCurve then
            return baseState, baseColor, normalOpacity, false, true, overlayAlpha, beaconAlpha
        end
    end

    return baseState, baseColor, normalOpacity, false, false, nil, nil
end

local function UpdateSecondaryEntry(entry, db, forceLayout, forcePortrait)
    local targetSize = math.max(
        PS.SECONDARY_MIN_SIZE,
        math.floor((((db.size or PS.DEFAULTS.size) * PS.SECONDARY_SIZE_SCALE) + 0.5))
    )

    if forceLayout or entry.appliedSize ~= targetSize then
        entry.beacon:ApplySize(targetSize)
        entry.container:SetSize(targetSize, targetSize)
        entry.appliedSize = targetSize
    end

    if forceLayout or entry.anchoredPlate ~= entry.plate
        or entry.anchoredOffsetX ~= db.offsetX
        or entry.anchoredOffsetY ~= db.offsetY then
        entry.container:ClearAllPoints()
        entry.container:SetPoint("BOTTOM", entry.plate, "TOP", db.offsetX, db.offsetY)
        entry.anchoredPlate = entry.plate
        entry.anchoredOffsetX = db.offsetX
        entry.anchoredOffsetY = db.offsetY
    end

    ApplySecondaryIcon(entry, db, forcePortrait)

    local stateKey, color, alpha, shouldPulse, useSecretLowHealth, secretOverlayAlpha, secretBeaconAlpha =
        EvaluateSecondaryUnitState(entry.unit, db)
    entry.beacon:ApplyVisualState(color, alpha, shouldPulse, useSecretLowHealth, secretOverlayAlpha, secretBeaconAlpha)

    local badgeType = (db.showCCBadge and PS.IsUnitCrowdControlled(entry.unit)) and PS.BADGES.CC or PS.BADGES.NONE
    entry.beacon:ApplyBadge(badgeType)

    local allowTransitionPulse = (db.pulseOnStateChange ~= false)
    local debounceAttackingLeave = PS.IsPlayerInCombat()
    entry.beacon:UpdateTransitionPulses(
        stateKey,
        color,
        shouldPulse,
        false,
        badgeType,
        allowTransitionPulse,
        debounceAttackingLeave
    )

    if not entry.container:IsShown() then
        entry.container:Show()
    end
    if not entry.beacon:IsShown() then
        entry.beacon:Show()
    end
end

function PS.ClearSecondaryBeacons()
    ReleaseAllEntries()
    PS.RestoreNamePlatesByTag("secondary")
    if PS.SyncSecondaryUnitEvents then
        PS.SyncSecondaryUnitEvents()
    end
end

function PS.RefreshSecondaryBeacons(forceLayout)
    if not PS.isSupportedClass or not PS.db or not PS.db.enabled then
        PS.ClearSecondaryBeacons()
        return
    end

    local mode = GetExtraPetsMode()
    if mode == PS.EXTRA_PETS_IGNORE then
        PS.ClearSecondaryBeacons()
        return
    end

    local db = PS.db
    local livePlates = PS.GetLiveOwnedSecondaryPlates()
    local keepPlates = {}

    if mode == PS.EXTRA_PETS_HIDE then
        ReleaseAllEntries()
        if PS.SyncSecondaryUnitEvents then
            PS.SyncSecondaryUnitEvents()
        end
        for _, plate in pairs(livePlates) do
            keepPlates[plate] = true
            PS.SuppressNamePlate(plate, "secondary")
        end
        PS.RestoreStaleNamePlatesByTag("secondary", keepPlates)
        return
    end

    -- mode == PS.EXTRA_PETS_BEACON
    local staleUnits = {}
    for unit in pairs(activeEntries) do
        if not livePlates[unit] then
            staleUnits[#staleUnits + 1] = unit
        end
    end
    for i = 1, #staleUnits do
        local oldPlate = ReleaseEntry(staleUnits[i])
        if oldPlate then
            PS.RestoreNamePlate(oldPlate)
        end
    end

    for unit, plate in pairs(livePlates) do
        keepPlates[plate] = true
        if db.hidePetNameplate then
            PS.SuppressNamePlate(plate, "secondary")
        else
            PS.RestoreNamePlate(plate)
        end

        local entry = activeEntries[unit]
        local unitGUID = GetSafeUnitGUID(unit)
        local isNew = false
        if not entry then
            entry = AcquireEntry()
            entry.unit = unit
            entry.plate = plate
            entry.guid = unitGUID
            activeEntries[unit] = entry
            isNew = true
        else
            isNew = SyncSecondaryEntryIdentity(entry, plate, unitGUID, db)
        end

        UpdateSecondaryEntry(entry, db, forceLayout or isNew, isNew)

        if isNew and C_Timer and C_Timer.After then
            local spawnedUnit = unit
            C_Timer.After(0.15, function()
                PS.RefreshSecondaryPortrait(spawnedUnit)
            end)
        end
    end

    if db.hidePetNameplate then
        PS.RestoreStaleNamePlatesByTag("secondary", keepPlates)
    else
        PS.RestoreNamePlatesByTag("secondary")
    end
    if PS.SyncSecondaryUnitEvents then
        PS.SyncSecondaryUnitEvents()
    end
end

function PS.RefreshSecondaryUnit(unit)
    if not (PS.isSupportedClass and PS.db and PS.db.enabled) then
        return
    end
    if GetExtraPetsMode() ~= PS.EXTRA_PETS_BEACON then
        return
    end
    local entry = unit and activeEntries[unit]
    if not entry then
        return
    end
    local livePlate = entry.plate
    if C_NamePlate and C_NamePlate.GetNamePlateForUnit then
        local okPlate, currentPlate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
        if okPlate and currentPlate then
            livePlate = currentPlate
        end
    end
    if livePlate == PS.petPlate or not (PS.IsLivePlateVisible(livePlate) and PS.IsOwnedSecondaryPetUnit(unit, livePlate)) then
        local oldPlate = ReleaseEntry(unit)
        if oldPlate then
            PS.RestoreNamePlate(oldPlate)
        end
        if PS.SyncSecondaryUnitEvents then
            PS.SyncSecondaryUnitEvents()
        end
        if PS.SyncTickerState then
            PS.SyncTickerState()
        end
        return
    end
    local unitGUID = GetSafeUnitGUID(unit)
    local swapped = SyncSecondaryEntryIdentity(entry, livePlate, unitGUID, PS.db)
    UpdateSecondaryEntry(entry, PS.db, swapped, swapped)
    if swapped and C_Timer and C_Timer.After then
        local spawnedUnit = unit
        C_Timer.After(0.15, function()
            PS.RefreshSecondaryPortrait(spawnedUnit)
        end)
    end
end

function PS.RefreshSecondaryPortrait(unit)
    if not (PS.isSupportedClass and PS.db and PS.db.enabled) then
        return
    end
    if GetExtraPetsMode() ~= PS.EXTRA_PETS_BEACON then
        return
    end
    local entry = unit and activeEntries[unit]
    if not entry or not PS.IsLivePlateVisible(entry.plate) then
        return
    end
    ApplySecondaryIcon(entry, PS.db, true)
end

function PS.OnSecondaryNamePlateAdded(unit)
    if not (PS.isSupportedClass and PS.db and PS.db.enabled) then
        return
    end
    if GetExtraPetsMode() == PS.EXTRA_PETS_IGNORE then
        return
    end
    if PS.IsOwnedSecondaryPetUnit(unit) then
        PS.RefreshSecondaryBeacons(false)
    end
end

function PS.OnSecondaryNamePlateRemoved(unit)
    local entry = unit and activeEntries[unit]
    if entry then
        local oldPlate = ReleaseEntry(unit)
        if oldPlate then
            PS.RestoreNamePlate(oldPlate)
        end
        if PS.SyncSecondaryUnitEvents then
            PS.SyncSecondaryUnitEvents()
        end
        return
    end
    if PS.db and PS.db.enabled and GetExtraPetsMode() == PS.EXTRA_PETS_HIDE then
        PS.RefreshSecondaryBeacons(false)
    end
end

function PS.IsTrackedSecondaryUnit(unit)
    return unit ~= nil and activeEntries[unit] ~= nil
end

function PS.GetTrackedSecondaryPlate(unit)
    local entry = unit and activeEntries[unit]
    return entry and entry.plate or nil
end

function PS.HasTrackedSecondaryBeacons()
    return next(activeEntries) ~= nil
end

function PS.HasActiveSecondaryPets()
    return next(activeEntries) ~= nil or PS.HasSuppressedPlatesWithTag("secondary")
end

function PS.GetSecondaryDebugCount()
    local count = 0
    for _ in pairs(activeEntries) do
        count = count + 1
    end
    return count
end
