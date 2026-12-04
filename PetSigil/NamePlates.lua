-- PetSigil: Multi-plate suppression, NamePlateDriverFrame hooks, and owned pet/guardian plate discovery
local _, PS = ...

-- Weak external tracking for nameplate suppression (never writes fields onto Blizzard/addon frames)
local protectedBeaconFrames = setmetatable({}, { __mode = "k" })
local suppressedPlates = setmetatable({}, { __mode = "k" }) -- plate -> "primary" | "secondary" | true
local suppressedChildren = setmetatable({}, { __mode = "k" }) -- child -> ownerPlate
local savedAlphas = setmetatable({}, { __mode = "k" }) -- frame -> number
local hookedPlates = setmetatable({}, { __mode = "k" })
local hookedChildren = setmetatable({}, { __mode = "k" })
local driverHooksInstalled = false
local alphaGuard = false
local MAX_OWNERSHIP_CACHE_ENTRIES = 200
local guidOwnershipCache = {} -- guid -> true | false
local guidOwnershipCount = 0
local cachedPlayerName = nil
local cachedOwnerTitles = nil
local cachedTotemTitle = nil
local lastOwnerAPIState = "untested"

function PS.ClearOwnershipCache()
    guidOwnershipCache = {}
    guidOwnershipCount = 0
end

function PS.GetOwnershipAPIStatus()
    if not UnitIsOwnerOrControllerOfUnit then
        return "nil"
    end
    return lastOwnerAPIState
end

local function EnsureOwnerTitleTable()
    local playerName = UnitName and UnitName("player") or nil
    if not PS.IsSafeValue(playerName) or type(playerName) ~= "string" or playerName == "" then
        return nil, nil
    end
    if cachedPlayerName == playerName and cachedOwnerTitles then
        return cachedOwnerTitles, cachedTotemTitle
    end

    local titles = {}
    local templates = {
        UNITNAME_TITLE_PET,
        UNITNAME_TITLE_GUARDIAN,
        UNITNAME_TITLE_MINION,
        UNITNAME_TITLE_CREATION,
    }
    for i = 1, #templates do
        local fmt = templates[i]
        if type(fmt) == "string" and fmt ~= "" then
            local ok, formatted = pcall(string.format, fmt, playerName)
            if ok and formatted and formatted ~= "" then
                titles[formatted] = true
            end
        end
    end

    local totemTitle = nil
    if type(UNITNAME_TITLE_TOTEM) == "string" and UNITNAME_TITLE_TOTEM ~= "" then
        local ok, formatted = pcall(string.format, UNITNAME_TITLE_TOTEM, playerName)
        if ok and formatted and formatted ~= "" then
            totemTitle = formatted
        end
    end

    cachedPlayerName = playerName
    cachedOwnerTitles = titles
    cachedTotemTitle = totemTitle
    return titles, totemTitle
end

local function GetTooltipOwnership(unit)
    if not (C_TooltipInfo and C_TooltipInfo.GetUnit) then
        return nil
    end
    local titles, totemTitle = EnsureOwnerTitleTable()
    if not titles then
        return nil
    end
    local ok, data = pcall(C_TooltipInfo.GetUnit, unit)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then
        return nil
    end
    local maxLine = math.min(3, #data.lines)
    local sawSafeLine = false
    for i = 2, maxLine do
        local line = data.lines[i]
        local text = line and line.leftText
        if PS.IsSafeValue(text) and type(text) == "string" and text ~= "" then
            sawSafeLine = true
            if totemTitle and text == totemTitle then
                return "TOTEM"
            end
            if titles[text] then
                return "OWNED"
            end
        end
    end
    if sawSafeLine then
        return "OTHER"
    end
    return nil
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

local function SetCachedGUIDOwnership(guid, isOwned)
    if not guid then
        return
    end
    if guidOwnershipCache[guid] == nil then
        if guidOwnershipCount >= MAX_OWNERSHIP_CACHE_ENTRIES then
            guidOwnershipCache = {}
            guidOwnershipCount = 0
        end
        guidOwnershipCount = guidOwnershipCount + 1
    end
    guidOwnershipCache[guid] = isOwned
end

function PS.RegisterProtectedFrame(frame)
    if frame then
        protectedBeaconFrames[frame] = true
    end
end

function PS.IsFrameAccessible(frame)
    if not frame then
        return false
    end
    if frame.IsForbidden and frame:IsForbidden() then
        return false
    end
    return true
end

function PS.IsLivePlateVisible(plate)
    if not plate or not PS.IsFrameAccessible(plate) then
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

local function SetAlphaGuarded(frame, alpha)
    if not PS.IsFrameAccessible(frame) or not frame.SetAlpha then
        return
    end
    alphaGuard = true
    pcall(frame.SetAlpha, frame, alpha)
    alphaGuard = false
end

local function ClampAlpha(value)
    if not PS.IsSafeValue(value) or type(value) ~= "number" then
        return nil
    end
    if value < 0 then
        return 0
    elseif value > 1 then
        return 1
    end
    return value
end

local function RecordSavedAlpha(frame)
    if savedAlphas[frame] ~= nil or not PS.IsFrameAccessible(frame) or not frame.GetAlpha then
        return
    end
    local ok, curAlpha = pcall(frame.GetAlpha, frame)
    if ok then
        local a = ClampAlpha(curAlpha)
        if a ~= nil then
            savedAlphas[frame] = a
        end
    end
end

local function ShouldRestoreChildAlpha(child, oldPlate)
    if not PS.IsFrameAccessible(child) then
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
        hooksecurefunc(child, "SetAlpha", function(self, alpha)
            if alphaGuard then
                return
            end
            local ownerPlate = suppressedChildren[self]
            if ownerPlate and suppressedPlates[ownerPlate]
                and self.GetParent and self:GetParent() == ownerPlate then
                local a = ClampAlpha(alpha)
                if a ~= nil then
                    savedAlphas[self] = a
                end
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
            if ownerPlate and suppressedPlates[ownerPlate]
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
                local restoreAlpha = savedAlphas[self]
                savedAlphas[self] = nil
                if newParent == UIParent or (newParent and newParent.IsShown and newParent:IsShown()) then
                    SetAlphaGuarded(self, (restoreAlpha ~= nil) and restoreAlpha or 1)
                end
            end
        end)
    end
end

local function SuppressChildFrame(child, ownerPlate)
    if not PS.IsFrameAccessible(child) or protectedBeaconFrames[child] then
        return
    end
    if suppressedChildren[child] == nil then
        RecordSavedAlpha(child)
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
        hooksecurefunc(plate, "SetAlpha", function(self, alpha)
            if alphaGuard then
                return
            end
            if suppressedPlates[self] then
                local a = ClampAlpha(alpha)
                if a ~= nil then
                    savedAlphas[self] = a
                end
                SetAlphaGuarded(self, 0)
            end
        end)
    end

    if plate.HookScript then
        pcall(plate.HookScript, plate, "OnHide", function(self)
            if suppressedPlates[self] then
                PS.RestoreNamePlate(self)
            end
        end)
    end
end

function PS.RestoreNamePlate(plate)
    if not plate then
        return
    end
    if not suppressedPlates[plate] then
        return
    end
    suppressedPlates[plate] = nil
    local plateAlpha = savedAlphas[plate]
    savedAlphas[plate] = nil

    local childrenToRestore = {}
    for child, ownerPlate in pairs(suppressedChildren) do
        if ownerPlate == plate then
            childrenToRestore[#childrenToRestore + 1] = child
            suppressedChildren[child] = nil
        end
    end

    if PS.IsFrameAccessible(plate) then
        SetAlphaGuarded(plate, (plateAlpha and plateAlpha > 0) and plateAlpha or 1)
    end

    for i = 1, #childrenToRestore do
        local child = childrenToRestore[i]
        local childAlpha = savedAlphas[child]
        savedAlphas[child] = nil
        if ShouldRestoreChildAlpha(child, plate) then
            SetAlphaGuarded(child, (childAlpha ~= nil) and childAlpha or 1)
        end
    end
end

function PS.RestoreNamePlatesByTag(tag)
    local platesToRestore = {}
    for plate, plateTag in pairs(suppressedPlates) do
        if plateTag == tag then
            platesToRestore[#platesToRestore + 1] = plate
        end
    end
    for i = 1, #platesToRestore do
        PS.RestoreNamePlate(platesToRestore[i])
    end
end

function PS.RestoreStaleNamePlatesByTag(tag, keepPlatesSet)
    local platesToRestore = {}
    for plate, plateTag in pairs(suppressedPlates) do
        if plateTag == tag and (not keepPlatesSet or not keepPlatesSet[plate]) then
            platesToRestore[#platesToRestore + 1] = plate
        end
    end
    for i = 1, #platesToRestore do
        PS.RestoreNamePlate(platesToRestore[i])
    end
end

function PS.HasSuppressedPlatesWithTag(tag)
    for _, plateTag in pairs(suppressedPlates) do
        if plateTag == tag then
            return true
        end
    end
    return false
end

function PS.RestoreAllNamePlates()
    local platesToRestore = {}
    for plate in pairs(suppressedPlates) do
        platesToRestore[#platesToRestore + 1] = plate
    end
    for i = 1, #platesToRestore do
        PS.RestoreNamePlate(platesToRestore[i])
    end
end

local function SuppressChildren(plate, ...)
    for i = 1, select("#", ...) do
        local child = select(i, ...)
        SuppressChildFrame(child, plate)
    end
end

function PS.SuppressNamePlate(plate, tag)
    if not PS.IsFrameAccessible(plate) then
        return
    end

    if not suppressedPlates[plate] then
        RecordSavedAlpha(plate)
    end
    suppressedPlates[plate] = tag or true
    HookSuppressedPlate(plate)
    SetAlphaGuarded(plate, 0)

    if plate.UnitFrame and PS.IsFrameAccessible(plate.UnitFrame)
        and plate.UnitFrame.GetParent and plate.UnitFrame:GetParent() == plate then
        SuppressChildFrame(plate.UnitFrame, plate)
    end

    if plate.GetChildren then
        SuppressChildren(plate, plate:GetChildren())
    end
end

function PS.RestorePetNamePlate()
    PS.RestoreNamePlatesByTag("primary")
end

function PS.SuppressPetNamePlate(plate)
    if not PS.IsFrameAccessible(plate) then
        PS.RestorePetNamePlate()
        return
    end

    -- Restore any previous primary plate if Blizzard swapped to a different frame
    local stalePrimary = {}
    for p, plateTag in pairs(suppressedPlates) do
        if plateTag == "primary" and p ~= plate then
            stalePrimary[#stalePrimary + 1] = p
        end
    end
    for i = 1, #stalePrimary do
        PS.RestoreNamePlate(stalePrimary[i])
    end

    PS.SuppressNamePlate(plate, "primary")
end

function PS.FindPetNamePlate()
    PS.petPlateForbidden = false

    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then
        return nil
    end

    local plate = C_NamePlate.GetNamePlateForUnit("pet")
    if plate then
        if plate.IsForbidden and plate:IsForbidden() then
            PS.petPlateForbidden = true
            return nil
        end
        local plateUnit = PS.GetUnitForPlate(plate)
        if plateUnit then
            PS.petPlateUnit = plateUnit
        end
        return plate
    end

    -- Check forbidden plates only to report instance restrictions in the Options status note
    local ok, rawPlate = pcall(C_NamePlate.GetNamePlateForUnit, "pet", true)
    if ok and rawPlate and rawPlate.IsForbidden and rawPlate:IsForbidden() then
        PS.petPlateForbidden = true
    end

    return nil
end

function PS.IsPrimaryPetNamePlateUnit(unit, unitPlate)
    if not PS.IsSafeValue(unit) or type(unit) ~= "string" or unit == "" then
        return false
    end

    local ok, isPet = pcall(UnitIsUnit, unit, "pet")
    if ok and PS.IsSafeValue(isPet) then
        return isPet == true
    end

    if C_NamePlate and C_NamePlate.GetNamePlateForUnit then
        local plate = unitPlate
        if not plate then
            local okPlate, resolvedPlate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
            if okPlate then
                plate = resolvedPlate
            end
        end
        if plate then
            local okPet, petPlate = pcall(C_NamePlate.GetNamePlateForUnit, "pet")
            if okPet and petPlate and rawequal(plate, petPlate) then
                return true
            end
        end

        local okRawUnit, rawPlate = pcall(C_NamePlate.GetNamePlateForUnit, unit, true)
        local okRawPet, rawPetPlate = pcall(C_NamePlate.GetNamePlateForUnit, "pet", true)
        if okRawUnit and okRawPet and rawPlate and rawPetPlate and rawequal(rawPlate, rawPetPlate) then
            return true
        end
    end

    return false
end

function PS.GetUnitForPlate(plate)
    if not PS.IsFrameAccessible(plate) then
        return nil
    end
    local token = plate.namePlateUnitToken
    if PS.IsSafeValue(token) and type(token) == "string" and token ~= "" then
        return token
    end
    if plate.UnitFrame and PS.IsFrameAccessible(plate.UnitFrame) then
        local unit = plate.UnitFrame.unit
        if PS.IsSafeValue(unit) and type(unit) == "string" and unit ~= "" then
            return unit
        end
    end
    return nil
end

function PS.IsOwnedSecondaryPetUnit(unit, unitPlate)
    if not PS.IsSafeValue(unit) or type(unit) ~= "string" or unit == "" then
        return false
    end

    local okExists, exists = pcall(UnitExists, unit)
    if not okExists or not PS.IsSafeValue(exists) or not exists then
        return false
    end

    local okDead, dead = pcall(UnitIsDeadOrGhost, unit)
    if okDead and PS.IsSafeValue(dead) and dead then
        return false
    end

    local okHP, hp = pcall(UnitHealth, unit)
    if okHP and PS.IsSafeValue(hp) and type(hp) == "number" and hp <= 0 then
        return false
    end

    local okSelf, isSelf = pcall(UnitIsUnit, unit, "player")
    if okSelf and PS.IsSafeValue(isSelf) and isSelf then
        return false
    end

    if PS.IsPrimaryPetNamePlateUnit(unit, unitPlate) then
        return false
    end

    if UnitIsPlayer then
        local okPlayer, isPlayer = pcall(UnitIsPlayer, unit)
        if okPlayer and PS.IsSafeValue(isPlayer) and isPlayer then
            return false
        end
    end

    -- Exclude hostile units
    if UnitCanAttack then
        local okAtk, canAttack = pcall(UnitCanAttack, "player", unit)
        if okAtk and PS.IsSafeValue(canAttack) and canAttack then
            return false
        end
    end

    -- Exclude non-combat vanity companions & battle pets
    if UnitIsBattlePetCompanion then
        local okComp, isComp = pcall(UnitIsBattlePetCompanion, unit)
        if okComp and PS.IsSafeValue(isComp) and isComp then
            return false
        end
    end
    if UnitIsWildBattlePet then
        local okWild, isWild = pcall(UnitIsWildBattlePet, unit)
        if okWild and PS.IsSafeValue(isWild) and isWild then
            return false
        end
    end
    if UnitIsBattlePet then
        local okBP, isBP = pcall(UnitIsBattlePet, unit)
        if okBP and PS.IsSafeValue(isBP) and isBP then
            return false
        end
    end

    -- Exclude other players' pets and battle pets
    if UnitIsOtherPlayersPet then
        local okOther, isOther = pcall(UnitIsOtherPlayersPet, unit)
        if okOther and PS.IsSafeValue(isOther) and isOther then
            return false
        end
    end
    if UnitIsOtherPlayersBattlePet then
        local okOtherBP, isOtherBP = pcall(UnitIsOtherPlayersBattlePet, unit)
        if okOtherBP and PS.IsSafeValue(isOtherBP) and isOtherBP then
            return false
        end
    end

    local guid = GetSafeUnitGUID(unit)
    if guid then
        local cached = guidOwnershipCache[guid]
        if cached ~= nil then
            return cached
        end
    end

    -- Primary ownership check (covers Animal Companion, Hawk, Dire Beast, Pack Leader, Wild Imps, Dreadstalkers, etc.)
    if UnitIsOwnerOrControllerOfUnit then
        local okOwned, owned = pcall(UnitIsOwnerOrControllerOfUnit, "player", unit)
        if okOwned and PS.IsSafeValue(owned) then
            lastOwnerAPIState = "ok"
            if owned ~= true then
                SetCachedGUIDOwnership(guid, false)
                return false
            end
            if GetTooltipOwnership(unit) == "TOTEM" then
                SetCachedGUIDOwnership(guid, false)
                return false
            end
            SetCachedGUIDOwnership(guid, true)
            return true
        end
        lastOwnerAPIState = okOwned and "secret" or "err"
    else
        lastOwnerAPIState = "nil"
    end

    -- Strict fail-closed fallback when UnitIsOwnerOrControllerOfUnit is unavailable or secret:
    -- only accept units whose GUID was previously verified or whose tooltip explicitly names this player
    local tip = GetTooltipOwnership(unit)
    if tip == "OWNED" then
        SetCachedGUIDOwnership(guid, true)
        return true
    end
    if tip == "TOTEM" or tip == "OTHER" then
        SetCachedGUIDOwnership(guid, false)
        return false
    end

    return false
end

function PS.GetLiveOwnedSecondaryPlates()
    local live = {}
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then
        return live
    end

    local ok, plates = pcall(C_NamePlate.GetNamePlates, false)
    if not ok or type(plates) ~= "table" then
        ok, plates = pcall(C_NamePlate.GetNamePlates)
        if not ok or type(plates) ~= "table" then
            return live
        end
    end

    for i = 1, #plates do
        local plate = plates[i]
        if plate ~= PS.petPlate and PS.IsLivePlateVisible(plate) then
            local unit = PS.GetUnitForPlate(plate)
            if unit and PS.IsOwnedSecondaryPetUnit(unit, plate) then
                live[unit] = plate
            end
        end
    end

    return live
end

function PS.InstallNamePlateDriverHooks()
    if driverHooksInstalled or not (NamePlateDriverFrame and hooksecurefunc) then
        return
    end
    driverHooksInstalled = true

    if NamePlateDriverFrame.OnNamePlateAdded then
        hooksecurefunc(NamePlateDriverFrame, "OnNamePlateAdded", function(_, unit)
            if not PS.isSupportedClass or not PS.db or not PS.IsSafeValue(unit) or type(unit) ~= "string" then
                return
            end

            local addedPlate = nil
            if C_NamePlate and C_NamePlate.GetNamePlateForUnit then
                addedPlate = C_NamePlate.GetNamePlateForUnit(unit)
            end

            local wasSuppressed = (addedPlate ~= nil and suppressedPlates[addedPlate] ~= nil)
            if not PS.db.enabled and not wasSuppressed then
                return
            end

            local isOwnPet = PS.IsPrimaryPetNamePlateUnit(unit, addedPlate)
            local wantSecondary = (PS.ShouldSuppressSecondaryPlates and PS.ShouldSuppressSecondaryPlates()) or false
            local isOwnSecondary = (not isOwnPet) and (wantSecondary or wasSuppressed)
                and PS.IsOwnedSecondaryPetUnit(unit, addedPlate)

            -- If Blizzard recycled a previously suppressed plate for an unrelated unit, restore immediately
            if wasSuppressed and not isOwnPet and not isOwnSecondary then
                PS.RestoreNamePlate(addedPlate)
            end

            if isOwnPet and PS.db.enabled and PS.db.hidePetNameplate and PS.HasActivePet() then
                PS.petPlateUnit = unit
                local plate = PS.FindPetNamePlate()
                if plate then
                    PS.SuppressPetNamePlate(plate)
                end
            elseif isOwnSecondary and wantSecondary then
                if addedPlate and PS.IsFrameAccessible(addedPlate) then
                    PS.SuppressNamePlate(addedPlate, "secondary")
                end
            end
        end)
    end

    if NamePlateDriverFrame.OnNamePlateRemoved then
        hooksecurefunc(NamePlateDriverFrame, "OnNamePlateRemoved", function(_, unit)
            if not PS.IsSafeValue(unit) then
                return
            end
            if unit == PS.petPlateUnit then
                PS.RestorePetNamePlate()
                return
            end
            if PS.GetTrackedSecondaryPlate then
                local secPlate = PS.GetTrackedSecondaryPlate(unit)
                if secPlate then
                    PS.RestoreNamePlate(secPlate)
                    return
                end
            end
            if C_NamePlate and C_NamePlate.GetNamePlateForUnit then
                local livePetPlate = C_NamePlate.GetNamePlateForUnit("pet")
                local stalePrimary = {}
                for plate, plateTag in pairs(suppressedPlates) do
                    if plateTag == "primary" and plate ~= livePetPlate then
                        stalePrimary[#stalePrimary + 1] = plate
                    end
                end
                for i = 1, #stalePrimary do
                    PS.RestoreNamePlate(stalePrimary[i])
                end
            end
        end)
    end
end
