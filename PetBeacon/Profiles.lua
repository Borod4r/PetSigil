-- PetBeacon: Account-wide profile storage, v1 migration, and setting/color mutators
local _, PB = ...

PB.DEFAULT_PROFILE_NAME = "Default"
PB.MAX_PROFILE_NAME_LENGTH = 32
PB.SCHEMA_VERSION = 2

local LEGACY_SETTING_KEYS = {
    "enabled",
    "hidePetNameplate",
    "showCCBadge",
    "showIdleBadge",
    "iconStyle",
    "size",
    "offsetY",
    "offsetX",
    "opacity",
    "lowHealthThreshold",
    "ringColors",
    "badgeColors",
}

local function GetCharacterKey()
    local name, realm
    if UnitFullName then
        name, realm = UnitFullName("player")
    end
    if not name or name == "" then
        name = UnitName and UnitName("player") or "Unknown"
    end
    if not realm or realm == "" then
        realm = (GetRealmName and GetRealmName())
            or (GetNormalizedRealmName and GetNormalizedRealmName())
            or "Unknown"
    end
    return name .. " - " .. realm
end

local function ColorsNearlyEqual(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then
        return false
    end
    local eps = 0.005
    return math.abs((tonumber(a.r) or -1) - b.r) <= eps
        and math.abs((tonumber(a.g) or -1) - b.g) <= eps
        and math.abs((tonumber(a.b) or -1) - b.b) <= eps
end

local function SanitizeColorEntry(entry, fallback)
    if type(entry) ~= "table" then
        return PB.CopyColor(fallback)
    end
    return {
        r = PB.ClampChannel(entry.r, fallback.r),
        g = PB.ClampChannel(entry.g, fallback.g),
        b = PB.ClampChannel(entry.b, fallback.b),
    }
end

local function SanitizeRingColors(savedMap, treatLegacyWarlockDefaultAsAuto)
    if type(savedMap) ~= "table" then
        savedMap = {}
    end

    local clean = {}
    for key, def in pairs(PB.RING_COLORS) do
        if key == PB.STATES.NORMAL then
            local entry = savedMap[key]
            if type(entry) == "table" then
                local sanitized = SanitizeColorEntry(entry, def)
                if treatLegacyWarlockDefaultAsAuto and ColorsNearlyEqual(sanitized, PB.WARLOCK_DEFAULT_NORMAL_COLOR) then
                    clean[key] = nil
                else
                    clean[key] = sanitized
                end
            else
                clean[key] = nil
            end
        else
            clean[key] = SanitizeColorEntry(savedMap[key], def)
        end
    end

    return clean
end

local function SanitizeBadgeColors(savedMap)
    if type(savedMap) ~= "table" then
        savedMap = {}
    end

    local clean = {}
    for key, def in pairs(PB.BADGE_COLORS) do
        clean[key] = SanitizeColorEntry(savedMap[key], def)
    end

    return clean
end

local function NormalizeIconStyle(style)
    if style == PB.ICON_STYLE_STATIC then
        return PB.ICON_STYLE_STATIC
    end
    if style == PB.ICON_STYLE_PET or style == PB.ICON_STYLE_DEMON then
        return PB.ICON_STYLE_PET
    end
    return PB.DEFAULTS.iconStyle
end

local function ClampFallbackCoord(value, fallback)
    local n = tonumber(value)
    if not n then
        return fallback
    end
    n = math.floor(n + 0.5)
    local limit = PB.FALLBACK_POS_LIMIT or 4000
    if n < -limit then
        n = -limit
    elseif n > limit then
        n = limit
    end
    return n
end

local function SanitizeProfile(raw, treatLegacyWarlockDefaultAsAuto)
    local src = (type(raw) == "table") and raw or {}
    local profile = {}

    if type(src.enabled) == "boolean" then
        profile.enabled = src.enabled
    else
        profile.enabled = PB.DEFAULTS.enabled
    end
    if type(src.hidePetNameplate) == "boolean" then
        profile.hidePetNameplate = src.hidePetNameplate
    else
        profile.hidePetNameplate = PB.DEFAULTS.hidePetNameplate
    end
    if type(src.showCCBadge) == "boolean" then
        profile.showCCBadge = src.showCCBadge
    else
        profile.showCCBadge = PB.DEFAULTS.showCCBadge
    end
    if type(src.showIdleBadge) == "boolean" then
        profile.showIdleBadge = src.showIdleBadge
    else
        profile.showIdleBadge = PB.DEFAULTS.showIdleBadge
    end
    if type(src.pulseOnStateChange) == "boolean" then
        profile.pulseOnStateChange = src.pulseOnStateChange
    else
        profile.pulseOnStateChange = PB.DEFAULTS.pulseOnStateChange
    end
    if type(src.fallbackEnabled) == "boolean" then
        profile.fallbackEnabled = src.fallbackEnabled
    else
        profile.fallbackEnabled = PB.DEFAULTS.fallbackEnabled
    end
    if type(src.fallbackLocked) == "boolean" then
        profile.fallbackLocked = src.fallbackLocked
    else
        profile.fallbackLocked = PB.DEFAULTS.fallbackLocked
    end
    profile.fallbackX = ClampFallbackCoord(src.fallbackX, PB.DEFAULTS.fallbackX)
    profile.fallbackY = ClampFallbackCoord(src.fallbackY, PB.DEFAULTS.fallbackY)

    profile.iconStyle = NormalizeIconStyle(src.iconStyle)
    profile.size = PB.ClampStep(src.size, PB.LIMITS.size, PB.DEFAULTS.size)
    profile.offsetY = PB.ClampStep(src.offsetY, PB.LIMITS.offsetY, PB.DEFAULTS.offsetY)
    profile.offsetX = PB.ClampStep(src.offsetX, PB.LIMITS.offsetX, PB.DEFAULTS.offsetX)
    profile.opacity = PB.ClampStep(src.opacity, PB.LIMITS.opacity, PB.DEFAULTS.opacity)
    profile.lowHealthThreshold = PB.ClampStep(src.lowHealthThreshold, PB.LIMITS.lowHealthThreshold, PB.DEFAULTS.lowHealthThreshold)
    profile.ringColors = SanitizeRingColors(src.ringColors, treatLegacyWarlockDefaultAsAuto)
    profile.badgeColors = SanitizeBadgeColors(src.badgeColors)

    return profile
end

local function HasLegacyFlatKeys(db)
    for i = 1, #LEGACY_SETTING_KEYS do
        if db[LEGACY_SETTING_KEYS[i]] ~= nil then
            return true
        end
    end
    return false
end

local function TrimProfileName(name)
    if type(name) ~= "string" then
        return ""
    end
    local trimmed = string.gsub(name, "^%s+", "")
    trimmed = string.gsub(trimmed, "%s+$", "")
    return trimmed
end

local function ProfileNameExistsInsensitive(candidate)
    if type(PetBeaconDB) ~= "table" or type(PetBeaconDB.profiles) ~= "table" then
        return false
    end
    local lowerCandidate = string.lower(candidate)
    for existingName in pairs(PetBeaconDB.profiles) do
        if type(existingName) == "string" and string.lower(existingName) == lowerCandidate then
            return true
        end
    end
    return false
end

local function NotifyProfileChanged(forceLayout)
    if PB.RefreshBeacon then
        PB.RefreshBeacon(forceLayout)
    end
    if PB.SyncFallbackMover then
        PB.SyncFallbackMover()
    end
    if PB.SyncTickerState then
        PB.SyncTickerState()
    end
    if PB.RefreshOptionsUI then
        PB.RefreshOptionsUI()
    end
end

function PB.IsNormalColorCustom()
    return PB.db ~= nil
        and type(PB.db.ringColors) == "table"
        and type(PB.db.ringColors[PB.STATES.NORMAL]) == "table"
end

function PB.GetRingColor(stateKey)
    local saved = PB.db and PB.db.ringColors and PB.db.ringColors[stateKey]
    if saved then
        return saved
    end
    if stateKey == PB.STATES.NORMAL then
        return PB.GetClassNormalColor()
    end
    return PB.RING_COLORS[stateKey] or PB.GetClassNormalColor()
end

function PB.GetBadgeColor(badgeKey)
    local saved = PB.db and PB.db.badgeColors and PB.db.badgeColors[badgeKey]
    if saved then
        return saved
    end
    return PB.BADGE_COLORS[badgeKey]
end

function PB.InitDB()
    if type(PetBeaconDB) ~= "table" then
        PetBeaconDB = {}
    end

    local root = PetBeaconDB
    local charKey = GetCharacterKey()
    PB.characterKey = charKey

    -- Seamless v1 flat SavedVariables -> v2 profiles migration
    if type(root.profiles) ~= "table" then
        local migratedDefault
        if HasLegacyFlatKeys(root) then
            migratedDefault = SanitizeProfile(root, true)
            for i = 1, #LEGACY_SETTING_KEYS do
                root[LEGACY_SETTING_KEYS[i]] = nil
            end
        else
            migratedDefault = SanitizeProfile(nil, false)
        end

        root.profiles = {
            [PB.DEFAULT_PROFILE_NAME] = migratedDefault,
        }
    else
        local cleanProfiles = {}
        for name, data in pairs(root.profiles) do
            local trimmed = TrimProfileName(name)
            if trimmed ~= "" and type(data) == "table" then
                cleanProfiles[trimmed] = SanitizeProfile(data, false)
            end
        end
        if not cleanProfiles[PB.DEFAULT_PROFILE_NAME] then
            cleanProfiles[PB.DEFAULT_PROFILE_NAME] = SanitizeProfile(nil, false)
        end
        root.profiles = cleanProfiles
    end

    if type(root.charProfiles) ~= "table" then
        root.charProfiles = {}
    end
    if type(root.charState) ~= "table" then
        root.charState = {}
    end
    root.schemaVersion = PB.SCHEMA_VERSION

    local assignedName = root.charProfiles[charKey]
    if type(assignedName) ~= "string" or not root.profiles[assignedName] then
        assignedName = PB.DEFAULT_PROFILE_NAME
        root.charProfiles[charKey] = assignedName
    end

    local savedChar = root.charState[charKey]
    if type(savedChar) == "table" then
        if type(savedChar.lastUnmountedStance) == "string" and PB.STANCES[savedChar.lastUnmountedStance] then
            PB.lastUnmountedStance = savedChar.lastUnmountedStance
            PB.lastUnmountedPassive = (savedChar.lastUnmountedStance == PB.STANCES.PASSIVE)
        elseif type(savedChar.lastUnmountedPassive) == "boolean" then
            local migratedStance = savedChar.lastUnmountedPassive and PB.STANCES.PASSIVE or PB.STANCES.ASSIST
            PB.lastUnmountedStance = migratedStance
            PB.lastUnmountedPassive = savedChar.lastUnmountedPassive
            savedChar.lastUnmountedStance = migratedStance
        else
            PB.lastUnmountedStance = nil
            PB.lastUnmountedPassive = nil
        end
    else
        PB.lastUnmountedStance = nil
        PB.lastUnmountedPassive = nil
    end

    PB.activeProfileName = assignedName
    PB.db = root.profiles[assignedName]
    return PB.db
end

function PB.SetLastUnmountedStance(stance)
    local val = (type(stance) == "string" and PB.STANCES[stance]) or PB.STANCES.ASSIST
    local isPassive = (val == PB.STANCES.PASSIVE)
    local changed = (PB.lastUnmountedStance ~= val)
    PB.lastUnmountedStance = val
    PB.lastUnmountedPassive = isPassive

    if not changed or type(PetBeaconDB) ~= "table" then
        return
    end
    if type(PetBeaconDB.charState) ~= "table" then
        PetBeaconDB.charState = {}
    end
    local charKey = PB.characterKey or GetCharacterKey()
    if type(PetBeaconDB.charState[charKey]) ~= "table" then
        PetBeaconDB.charState[charKey] = {}
    end
    PetBeaconDB.charState[charKey].lastUnmountedStance = val
    PetBeaconDB.charState[charKey].lastUnmountedPassive = isPassive
end

function PB.SetLastUnmountedPassive(isPassive)
    PB.SetLastUnmountedStance((isPassive == true) and PB.STANCES.PASSIVE or PB.STANCES.ASSIST)
end

function PB.GetActiveProfileName()
    if not PB.db then
        PB.InitDB()
    end
    return PB.activeProfileName or PB.DEFAULT_PROFILE_NAME
end

function PB.GetProfileNames()
    if not PB.db then
        PB.InitDB()
    end

    local names = {}
    local hasDefault = false
    for name in pairs(PetBeaconDB.profiles) do
        if name == PB.DEFAULT_PROFILE_NAME then
            hasDefault = true
        else
            names[#names + 1] = name
        end
    end
    table.sort(names, function(a, b)
        return string.lower(a) < string.lower(b)
    end)

    if hasDefault then
        table.insert(names, 1, PB.DEFAULT_PROFILE_NAME)
    end
    return names
end

function PB.SelectProfile(name)
    if not PB.db then
        PB.InitDB()
    end
    if type(name) ~= "string" or not PetBeaconDB.profiles[name] then
        return false, "Profile not found."
    end
    if PB.activeProfileName == name then
        return true
    end

    local charKey = PB.characterKey or GetCharacterKey()
    PetBeaconDB.charProfiles[charKey] = name
    PB.activeProfileName = name
    PB.db = PetBeaconDB.profiles[name]

    NotifyProfileChanged(true)
    return true
end

function PB.CreateProfile(rawName, copyCurrent)
    if not PB.db then
        PB.InitDB()
    end

    local name = TrimProfileName(rawName)
    if name == "" then
        return false, "Profile name cannot be empty."
    end
    if #name > PB.MAX_PROFILE_NAME_LENGTH then
        return false, "Profile name must be " .. PB.MAX_PROFILE_NAME_LENGTH .. " characters or fewer."
    end
    if ProfileNameExistsInsensitive(name) then
        return false, "A profile named '" .. name .. "' already exists."
    end

    local source = copyCurrent and PB.db or nil
    PetBeaconDB.profiles[name] = SanitizeProfile(source, false)

    local charKey = PB.characterKey or GetCharacterKey()
    PetBeaconDB.charProfiles[charKey] = name
    PB.activeProfileName = name
    PB.db = PetBeaconDB.profiles[name]

    NotifyProfileChanged(true)
    return true
end

function PB.DeleteProfile(name)
    if not PB.db then
        PB.InitDB()
    end

    local targetName = name or PB.activeProfileName
    if type(targetName) ~= "string" or not PetBeaconDB.profiles[targetName] then
        return false, "Profile not found."
    end
    if targetName == PB.DEFAULT_PROFILE_NAME then
        return false, "The Default profile cannot be deleted."
    end

    PetBeaconDB.profiles[targetName] = nil
    if not PetBeaconDB.profiles[PB.DEFAULT_PROFILE_NAME] then
        PetBeaconDB.profiles[PB.DEFAULT_PROFILE_NAME] = SanitizeProfile(nil, false)
    end

    for charKey, assigned in pairs(PetBeaconDB.charProfiles) do
        if assigned == targetName then
            PetBeaconDB.charProfiles[charKey] = PB.DEFAULT_PROFILE_NAME
        end
    end

    if PB.activeProfileName == targetName then
        local charKey = PB.characterKey or GetCharacterKey()
        PetBeaconDB.charProfiles[charKey] = PB.DEFAULT_PROFILE_NAME
        PB.activeProfileName = PB.DEFAULT_PROFILE_NAME
        PB.db = PetBeaconDB.profiles[PB.DEFAULT_PROFILE_NAME]
    end

    NotifyProfileChanged(true)
    return true
end

function PB.ClearNormalColorOverride()
    if not PB.db or type(PB.db.ringColors) ~= "table" then
        return
    end
    if PB.db.ringColors[PB.STATES.NORMAL] == nil then
        return
    end
    PB.db.ringColors[PB.STATES.NORMAL] = nil
    if PB.RefreshBeacon then
        PB.RefreshBeacon(false)
    end
    if PB.RefreshColorSwatches then
        PB.RefreshColorSwatches()
    end
    if PB.RefreshPreview then
        PB.RefreshPreview()
    end
end

function PB.ResetColors()
    if not PB.db then
        PB.InitDB()
    end
    PB.db.ringColors = SanitizeRingColors(nil, false)
    PB.db.badgeColors = SanitizeBadgeColors(nil)
    if PB.RefreshBeacon then
        PB.RefreshBeacon(false)
    end
    if PB.RefreshColorSwatches then
        PB.RefreshColorSwatches()
    end
    if PB.RefreshPreview then
        PB.RefreshPreview()
    end
end

function PB.SetColor(group, key, r, g, b)
    if not PB.db then
        PB.InitDB()
    end

    local defaultsMap = (group == "ring") and PB.RING_COLORS or PB.BADGE_COLORS
    local def = defaultsMap and defaultsMap[key]
    if not def then
        return
    end
    if group == "ring" and key == PB.STATES.NORMAL then
        def = PB.GetClassNormalColor()
    end

    local targetMap = (group == "ring") and PB.db.ringColors or PB.db.badgeColors
    local nr = PB.ClampChannel(r, def.r)
    local ng = PB.ClampChannel(g, def.g)
    local nb = PB.ClampChannel(b, def.b)
    local cur = targetMap[key]
    if cur and cur.r == nr and cur.g == ng and cur.b == nb then
        return
    end

    targetMap[key] = { r = nr, g = ng, b = nb }

    if PB.RefreshBeacon then
        PB.RefreshBeacon(false)
    end
    if PB.RefreshColorSwatches then
        PB.RefreshColorSwatches()
    end
    if PB.RefreshPreview then
        PB.RefreshPreview()
    end
end

function PB.ResetDefaults()
    if not PB.db then
        PB.InitDB()
    end

    local fresh = SanitizeProfile(nil, false)
    for k, v in pairs(fresh) do
        PB.db[k] = v
    end

    NotifyProfileChanged(true)
end

function PB.SetFallbackPosition(x, y)
    if not PB.db then
        PB.InitDB()
    end
    local nx = ClampFallbackCoord(x, PB.DEFAULTS.fallbackX)
    local ny = ClampFallbackCoord(y, PB.DEFAULTS.fallbackY)
    if PB.db.fallbackX == nx and PB.db.fallbackY == ny then
        if PB.SyncFallbackMover then
            PB.SyncFallbackMover()
        end
        return
    end
    PB.db.fallbackX = nx
    PB.db.fallbackY = ny

    if PB.RefreshBeacon then
        PB.RefreshBeacon(true)
    end
    if PB.SyncFallbackMover then
        PB.SyncFallbackMover()
    end
end

function PB.SetFallbackLocked(locked)
    if not PB.db then
        PB.InitDB()
    end
    local val = not not locked
    if PB.db.fallbackLocked == val then
        if PB.SyncFallbackMover then
            PB.SyncFallbackMover()
        end
        return
    end
    PB.db.fallbackLocked = val

    if PB.RefreshBeacon then
        PB.RefreshBeacon(true)
    end
    if PB.SyncFallbackMover then
        PB.SyncFallbackMover()
    end
    if PB.RefreshOptionsUI then
        PB.RefreshOptionsUI()
    end
end

function PB.ResetFallbackPosition()
    if not PB.db then
        PB.InitDB()
    end
    PB.db.fallbackX = PB.DEFAULTS.fallbackX
    PB.db.fallbackY = PB.DEFAULTS.fallbackY

    if PB.RefreshBeacon then
        PB.RefreshBeacon(true)
    end
    if PB.SyncFallbackMover then
        PB.SyncFallbackMover()
    end
    if PB.RefreshOptionsUI then
        PB.RefreshOptionsUI()
    end
end

function PB.SetSetting(key, value)
    if not PB.db then
        PB.InitDB()
    end
    if PB.LIMITS[key] then
        value = PB.ClampStep(value, PB.LIMITS[key], PB.DEFAULTS[key])
    elseif key == "iconStyle" then
        value = NormalizeIconStyle(value)
    elseif key == "fallbackX" or key == "fallbackY" then
        value = ClampFallbackCoord(value, PB.DEFAULTS[key])
    elseif key == "enabled" or key == "hidePetNameplate" or key == "showCCBadge"
        or key == "showIdleBadge" or key == "pulseOnStateChange"
        or key == "fallbackEnabled" or key == "fallbackLocked" then
        value = not not value
    end

    if PB.db[key] == value then
        return
    end
    PB.db[key] = value

    if PB.RefreshBeacon then
        PB.RefreshBeacon(true)
    end
    if PB.SyncFallbackMover then
        PB.SyncFallbackMover()
    end
    if PB.SyncTickerState then
        PB.SyncTickerState()
    end
    if PB.RefreshStatusNote then
        PB.RefreshStatusNote()
    end
    if PB.RefreshPreview then
        PB.RefreshPreview()
    end
end
