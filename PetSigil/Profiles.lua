-- PetSigil: Account-wide profile storage, v1 & PetBeaconDB migration, and setting/color mutators
local _, PS = ...

PS.DEFAULT_PROFILE_NAME = "Default"
PS.MAX_PROFILE_NAME_LENGTH = 32
PS.SCHEMA_VERSION = 2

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
        return PS.CopyColor(fallback)
    end
    return {
        r = PS.ClampChannel(entry.r, fallback.r),
        g = PS.ClampChannel(entry.g, fallback.g),
        b = PS.ClampChannel(entry.b, fallback.b),
    }
end

local function SanitizeRingColors(savedMap, treatLegacyWarlockDefaultAsAuto)
    if type(savedMap) ~= "table" then
        savedMap = {}
    end

    local clean = {}
    for key, def in pairs(PS.RING_COLORS) do
        if key == PS.STATES.NORMAL then
            local entry = savedMap[key]
            if type(entry) == "table" then
                local sanitized = SanitizeColorEntry(entry, def)
                if treatLegacyWarlockDefaultAsAuto and ColorsNearlyEqual(sanitized, PS.WARLOCK_DEFAULT_NORMAL_COLOR) then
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
    for key, def in pairs(PS.BADGE_COLORS) do
        clean[key] = SanitizeColorEntry(savedMap[key], def)
    end

    return clean
end

local function NormalizeIconStyle(style)
    if style == PS.ICON_STYLE_STATIC then
        return PS.ICON_STYLE_STATIC
    end
    if style == PS.ICON_STYLE_PET or style == PS.ICON_STYLE_DEMON then
        return PS.ICON_STYLE_PET
    end
    return PS.DEFAULTS.iconStyle
end

local function NormalizeExtraPetsMode(mode)
    if mode == PS.EXTRA_PETS_BEACON or mode == PS.EXTRA_PETS_HIDE or mode == PS.EXTRA_PETS_IGNORE then
        return mode
    end
    return PS.DEFAULTS.extraPetsMode
end

local function ClampFallbackCoord(value, fallback)
    local n = tonumber(value)
    if not n then
        return fallback
    end
    n = math.floor(n + 0.5)
    local limit = PS.FALLBACK_POS_LIMIT or 4000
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
        profile.enabled = PS.DEFAULTS.enabled
    end
    if type(src.hidePetNameplate) == "boolean" then
        profile.hidePetNameplate = src.hidePetNameplate
    else
        profile.hidePetNameplate = PS.DEFAULTS.hidePetNameplate
    end
    if type(src.showCCBadge) == "boolean" then
        profile.showCCBadge = src.showCCBadge
    else
        profile.showCCBadge = PS.DEFAULTS.showCCBadge
    end
    if type(src.showIdleBadge) == "boolean" then
        profile.showIdleBadge = src.showIdleBadge
    else
        profile.showIdleBadge = PS.DEFAULTS.showIdleBadge
    end
    if type(src.pulseOnStateChange) == "boolean" then
        profile.pulseOnStateChange = src.pulseOnStateChange
    else
        profile.pulseOnStateChange = PS.DEFAULTS.pulseOnStateChange
    end
    if type(src.fallbackEnabled) == "boolean" then
        profile.fallbackEnabled = src.fallbackEnabled
    else
        profile.fallbackEnabled = PS.DEFAULTS.fallbackEnabled
    end
    if type(src.fallbackLocked) == "boolean" then
        profile.fallbackLocked = src.fallbackLocked
    else
        profile.fallbackLocked = PS.DEFAULTS.fallbackLocked
    end
    profile.fallbackX = ClampFallbackCoord(src.fallbackX, PS.DEFAULTS.fallbackX)
    profile.fallbackY = ClampFallbackCoord(src.fallbackY, PS.DEFAULTS.fallbackY)

    profile.iconStyle = NormalizeIconStyle(src.iconStyle)
    profile.extraPetsMode = NormalizeExtraPetsMode(src.extraPetsMode)
    profile.size = PS.ClampStep(src.size, PS.LIMITS.size, PS.DEFAULTS.size)
    profile.offsetY = PS.ClampStep(src.offsetY, PS.LIMITS.offsetY, PS.DEFAULTS.offsetY)
    profile.offsetX = PS.ClampStep(src.offsetX, PS.LIMITS.offsetX, PS.DEFAULTS.offsetX)
    profile.opacity = PS.ClampStep(src.opacity, PS.LIMITS.opacity, PS.DEFAULTS.opacity)
    profile.lowHealthThreshold = PS.ClampStep(src.lowHealthThreshold, PS.LIMITS.lowHealthThreshold, PS.DEFAULTS.lowHealthThreshold)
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
    if type(PetSigilDB) ~= "table" or type(PetSigilDB.profiles) ~= "table" then
        return false
    end
    local lowerCandidate = string.lower(candidate)
    for existingName in pairs(PetSigilDB.profiles) do
        if type(existingName) == "string" and string.lower(existingName) == lowerCandidate then
            return true
        end
    end
    return false
end

-- BEGIN temporary one-time PetBeaconDB migration (safe to remove in a future release,
-- along with PetBeaconDB from ## SavedVariables in PetSigil.toc)
local function DeepCopyTable(src, seen)
    if type(src) ~= "table" then
        return src
    end
    seen = seen or {}
    if seen[src] then
        return seen[src]
    end
    local copy = {}
    seen[src] = copy
    for k, v in pairs(src) do
        copy[DeepCopyTable(k, seen)] = DeepCopyTable(v, seen)
    end
    return copy
end

local function MigrateFromPetBeaconDB(targetRoot)
    if targetRoot.migratedFromPetBeacon
        or type(targetRoot.profiles) == "table"
        or HasLegacyFlatKeys(targetRoot) then
        return false
    end
    if type(PetBeaconDB) ~= "table" or next(PetBeaconDB) == nil then
        return false
    end

    if type(PetBeaconDB.profiles) == "table" then
        targetRoot.profiles = DeepCopyTable(PetBeaconDB.profiles)
        if type(PetBeaconDB.charProfiles) == "table" then
            targetRoot.charProfiles = DeepCopyTable(PetBeaconDB.charProfiles)
        end
        if type(PetBeaconDB.charState) == "table" then
            targetRoot.charState = DeepCopyTable(PetBeaconDB.charState)
        end
        targetRoot.schemaVersion = PetBeaconDB.schemaVersion
        targetRoot.migratedFromPetBeacon = true
        return true
    end

    if HasLegacyFlatKeys(PetBeaconDB) then
        for i = 1, #LEGACY_SETTING_KEYS do
            local key = LEGACY_SETTING_KEYS[i]
            if PetBeaconDB[key] ~= nil then
                targetRoot[key] = DeepCopyTable(PetBeaconDB[key])
            end
        end
        targetRoot.migratedFromPetBeacon = true
        return true
    end

    return false
end
-- END temporary one-time PetBeaconDB migration

local function NotifyProfileChanged(forceLayout)
    if PS.RefreshBeacon then
        PS.RefreshBeacon(forceLayout)
    end
    if PS.SyncFallbackMover then
        PS.SyncFallbackMover()
    end
    if PS.SyncTickerState then
        PS.SyncTickerState()
    end
    if PS.RefreshOptionsUI then
        PS.RefreshOptionsUI()
    end
end

function PS.IsNormalColorCustom()
    return PS.db ~= nil
        and type(PS.db.ringColors) == "table"
        and type(PS.db.ringColors[PS.STATES.NORMAL]) == "table"
end

function PS.GetRingColor(stateKey)
    local saved = PS.db and PS.db.ringColors and PS.db.ringColors[stateKey]
    if saved then
        return saved
    end
    if stateKey == PS.STATES.NORMAL then
        return PS.GetClassNormalColor()
    end
    return PS.RING_COLORS[stateKey] or PS.GetClassNormalColor()
end

function PS.GetBadgeColor(badgeKey)
    local saved = PS.db and PS.db.badgeColors and PS.db.badgeColors[badgeKey]
    if saved then
        return saved
    end
    return PS.BADGE_COLORS[badgeKey]
end

function PS.InitDB()
    if type(PetSigilDB) ~= "table" then
        PetSigilDB = {}
    end

    local root = PetSigilDB
    MigrateFromPetBeaconDB(root)

    local charKey = GetCharacterKey()
    PS.characterKey = charKey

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
            [PS.DEFAULT_PROFILE_NAME] = migratedDefault,
        }
    else
        local cleanProfiles = {}
        for name, data in pairs(root.profiles) do
            local trimmed = TrimProfileName(name)
            if trimmed ~= "" and type(data) == "table" then
                cleanProfiles[trimmed] = SanitizeProfile(data, false)
            end
        end
        if not cleanProfiles[PS.DEFAULT_PROFILE_NAME] then
            cleanProfiles[PS.DEFAULT_PROFILE_NAME] = SanitizeProfile(nil, false)
        end
        root.profiles = cleanProfiles
    end

    if type(root.charProfiles) ~= "table" then
        root.charProfiles = {}
    end
    if type(root.charState) ~= "table" then
        root.charState = {}
    end
    root.schemaVersion = PS.SCHEMA_VERSION

    local assignedName = root.charProfiles[charKey]
    if type(assignedName) ~= "string" or not root.profiles[assignedName] then
        assignedName = PS.DEFAULT_PROFILE_NAME
        root.charProfiles[charKey] = assignedName
    end

    local savedChar = root.charState[charKey]
    if type(savedChar) == "table" then
        if type(savedChar.lastUnmountedStance) == "string" and PS.STANCES[savedChar.lastUnmountedStance] then
            PS.lastUnmountedStance = savedChar.lastUnmountedStance
            PS.lastUnmountedPassive = (savedChar.lastUnmountedStance == PS.STANCES.PASSIVE)
        elseif type(savedChar.lastUnmountedPassive) == "boolean" then
            local migratedStance = savedChar.lastUnmountedPassive and PS.STANCES.PASSIVE or PS.STANCES.ASSIST
            PS.lastUnmountedStance = migratedStance
            PS.lastUnmountedPassive = savedChar.lastUnmountedPassive
            savedChar.lastUnmountedStance = migratedStance
        else
            PS.lastUnmountedStance = nil
            PS.lastUnmountedPassive = nil
        end
    else
        PS.lastUnmountedStance = nil
        PS.lastUnmountedPassive = nil
    end

    PS.activeProfileName = assignedName
    PS.db = root.profiles[assignedName]
    return PS.db
end

function PS.SetLastUnmountedStance(stance)
    local val = (type(stance) == "string" and PS.STANCES[stance]) or PS.STANCES.ASSIST
    local isPassive = (val == PS.STANCES.PASSIVE)
    local changed = (PS.lastUnmountedStance ~= val)
    PS.lastUnmountedStance = val
    PS.lastUnmountedPassive = isPassive

    if not changed or type(PetSigilDB) ~= "table" then
        return
    end
    if type(PetSigilDB.charState) ~= "table" then
        PetSigilDB.charState = {}
    end
    local charKey = PS.characterKey or GetCharacterKey()
    if type(PetSigilDB.charState[charKey]) ~= "table" then
        PetSigilDB.charState[charKey] = {}
    end
    PetSigilDB.charState[charKey].lastUnmountedStance = val
    PetSigilDB.charState[charKey].lastUnmountedPassive = isPassive
end

function PS.SetLastUnmountedPassive(isPassive)
    PS.SetLastUnmountedStance((isPassive == true) and PS.STANCES.PASSIVE or PS.STANCES.ASSIST)
end

function PS.GetActiveProfileName()
    if not PS.db then
        PS.InitDB()
    end
    return PS.activeProfileName or PS.DEFAULT_PROFILE_NAME
end

function PS.GetProfileNames()
    if not PS.db then
        PS.InitDB()
    end

    local names = {}
    local hasDefault = false
    for name in pairs(PetSigilDB.profiles) do
        if name == PS.DEFAULT_PROFILE_NAME then
            hasDefault = true
        else
            names[#names + 1] = name
        end
    end
    table.sort(names, function(a, b)
        return string.lower(a) < string.lower(b)
    end)

    if hasDefault then
        table.insert(names, 1, PS.DEFAULT_PROFILE_NAME)
    end
    return names
end

function PS.SelectProfile(name)
    if not PS.db then
        PS.InitDB()
    end
    if type(name) ~= "string" or not PetSigilDB.profiles[name] then
        return false, "Profile not found."
    end
    if PS.activeProfileName == name then
        return true
    end

    local charKey = PS.characterKey or GetCharacterKey()
    PetSigilDB.charProfiles[charKey] = name
    PS.activeProfileName = name
    PS.db = PetSigilDB.profiles[name]

    NotifyProfileChanged(true)
    return true
end

local function BuildCopyNameCandidate(base, suffix)
    local maxBase = PS.MAX_PROFILE_NAME_LENGTH - #suffix
    if maxBase < 1 then
        return string.sub(suffix, 1, PS.MAX_PROFILE_NAME_LENGTH)
    end
    local clipped = base
    if #clipped > maxBase then
        clipped = TrimProfileName(string.sub(clipped, 1, maxBase))
    end
    if clipped == "" then
        clipped = string.sub("Profile", 1, maxBase)
    end
    return clipped .. suffix
end

function PS.GetSuggestedCopyProfileName(sourceName)
    if not PS.db then
        PS.InitDB()
    end

    local raw = (type(sourceName) == "string" and sourceName ~= "")
        and sourceName
        or PS.GetActiveProfileName()
        or PS.DEFAULT_PROFILE_NAME
    local base = TrimProfileName(raw)
    if base == "" then
        base = PS.DEFAULT_PROFILE_NAME
    end

    -- Avoid stacking "Copy Copy" when copying an existing copy
    local stripped = string.gsub(base, "%s+[Cc][Oo][Pp][Yy]%s*%d*$", "")
    stripped = TrimProfileName(stripped)
    if stripped ~= "" then
        base = stripped
    end

    local first = BuildCopyNameCandidate(base, " Copy")
    if not ProfileNameExistsInsensitive(first) then
        return first
    end

    for n = 2, 999 do
        local candidate = BuildCopyNameCandidate(base, " Copy " .. n)
        if not ProfileNameExistsInsensitive(candidate) then
            return candidate
        end
    end

    return first
end

function PS.CreateProfile(rawName, copyCurrent)
    if not PS.db then
        PS.InitDB()
    end

    local name = TrimProfileName(rawName)
    if name == "" then
        return false, "Profile name cannot be empty."
    end
    if #name > PS.MAX_PROFILE_NAME_LENGTH then
        return false, "Profile name must be " .. PS.MAX_PROFILE_NAME_LENGTH .. " characters or fewer."
    end
    if ProfileNameExistsInsensitive(name) then
        return false, "A profile named '" .. name .. "' already exists."
    end

    local source = copyCurrent and PS.db or nil
    PetSigilDB.profiles[name] = SanitizeProfile(source, false)

    local charKey = PS.characterKey or GetCharacterKey()
    PetSigilDB.charProfiles[charKey] = name
    PS.activeProfileName = name
    PS.db = PetSigilDB.profiles[name]

    NotifyProfileChanged(true)
    return true
end

function PS.DeleteProfile(name)
    if not PS.db then
        PS.InitDB()
    end

    local targetName = name or PS.activeProfileName
    if type(targetName) ~= "string" or not PetSigilDB.profiles[targetName] then
        return false, "Profile not found."
    end
    if targetName == PS.DEFAULT_PROFILE_NAME then
        return false, "The Default profile cannot be deleted."
    end

    PetSigilDB.profiles[targetName] = nil
    if not PetSigilDB.profiles[PS.DEFAULT_PROFILE_NAME] then
        PetSigilDB.profiles[PS.DEFAULT_PROFILE_NAME] = SanitizeProfile(nil, false)
    end

    for charKey, assigned in pairs(PetSigilDB.charProfiles) do
        if assigned == targetName then
            PetSigilDB.charProfiles[charKey] = PS.DEFAULT_PROFILE_NAME
        end
    end

    if PS.activeProfileName == targetName then
        local charKey = PS.characterKey or GetCharacterKey()
        PetSigilDB.charProfiles[charKey] = PS.DEFAULT_PROFILE_NAME
        PS.activeProfileName = PS.DEFAULT_PROFILE_NAME
        PS.db = PetSigilDB.profiles[PS.DEFAULT_PROFILE_NAME]
    end

    NotifyProfileChanged(true)
    return true
end

function PS.ClearNormalColorOverride()
    if not PS.db or type(PS.db.ringColors) ~= "table" then
        return
    end
    if PS.db.ringColors[PS.STATES.NORMAL] == nil then
        return
    end
    PS.db.ringColors[PS.STATES.NORMAL] = nil
    if PS.RefreshBeacon then
        PS.RefreshBeacon(false)
    end
    if PS.SyncFallbackMover then
        PS.SyncFallbackMover()
    end
    if PS.RefreshColorSwatches then
        PS.RefreshColorSwatches()
    end
    if PS.RefreshPreview then
        PS.RefreshPreview()
    end
end

function PS.ResetColors()
    if not PS.db then
        PS.InitDB()
    end
    PS.db.ringColors = SanitizeRingColors(nil, false)
    PS.db.badgeColors = SanitizeBadgeColors(nil)
    if PS.RefreshBeacon then
        PS.RefreshBeacon(false)
    end
    if PS.SyncFallbackMover then
        PS.SyncFallbackMover()
    end
    if PS.RefreshColorSwatches then
        PS.RefreshColorSwatches()
    end
    if PS.RefreshPreview then
        PS.RefreshPreview()
    end
end

function PS.SetColor(group, key, r, g, b)
    if not PS.db then
        PS.InitDB()
    end

    local defaultsMap = (group == "ring") and PS.RING_COLORS or PS.BADGE_COLORS
    local def = defaultsMap and defaultsMap[key]
    if not def then
        return
    end
    if group == "ring" and key == PS.STATES.NORMAL then
        def = PS.GetClassNormalColor()
    end

    local targetMap = (group == "ring") and PS.db.ringColors or PS.db.badgeColors
    local nr = PS.ClampChannel(r, def.r)
    local ng = PS.ClampChannel(g, def.g)
    local nb = PS.ClampChannel(b, def.b)
    local cur = targetMap[key]
    if cur and cur.r == nr and cur.g == ng and cur.b == nb then
        return
    end
    if cur == nil and group == "ring" and key == PS.STATES.NORMAL
        and ColorsNearlyEqual({ r = nr, g = ng, b = nb }, def) then
        return
    end

    targetMap[key] = { r = nr, g = ng, b = nb }

    if PS.RefreshBeacon then
        PS.RefreshBeacon(false)
    end
    if PS.SyncFallbackMover then
        PS.SyncFallbackMover()
    end
    if PS.RefreshColorSwatches then
        PS.RefreshColorSwatches()
    end
    if PS.RefreshPreview then
        PS.RefreshPreview()
    end
end

function PS.ResetDefaults()
    if not PS.db then
        PS.InitDB()
    end

    local fresh = SanitizeProfile(nil, false)
    for k, v in pairs(fresh) do
        PS.db[k] = v
    end

    NotifyProfileChanged(true)
end

function PS.SetFallbackPosition(x, y)
    if not PS.db then
        PS.InitDB()
    end
    local nx = ClampFallbackCoord(x, PS.DEFAULTS.fallbackX)
    local ny = ClampFallbackCoord(y, PS.DEFAULTS.fallbackY)
    if PS.db.fallbackX == nx and PS.db.fallbackY == ny then
        if PS.SyncFallbackMover then
            PS.SyncFallbackMover()
        end
        return
    end
    PS.db.fallbackX = nx
    PS.db.fallbackY = ny

    if PS.RefreshBeacon then
        PS.RefreshBeacon(true)
    end
    if PS.SyncFallbackMover then
        PS.SyncFallbackMover()
    end
end

function PS.SetFallbackLocked(locked)
    if not PS.db then
        PS.InitDB()
    end
    local val = not not locked
    if PS.db.fallbackLocked == val then
        if PS.SyncFallbackMover then
            PS.SyncFallbackMover()
        end
        return
    end
    PS.db.fallbackLocked = val

    if PS.RefreshBeacon then
        PS.RefreshBeacon(true)
    end
    if PS.SyncFallbackMover then
        PS.SyncFallbackMover()
    end
    if PS.RefreshOptionsUI then
        PS.RefreshOptionsUI()
    end
end

function PS.ResetFallbackPosition()
    if not PS.db then
        PS.InitDB()
    end
    PS.db.fallbackX = PS.DEFAULTS.fallbackX
    PS.db.fallbackY = PS.DEFAULTS.fallbackY

    if PS.RefreshBeacon then
        PS.RefreshBeacon(true)
    end
    if PS.SyncFallbackMover then
        PS.SyncFallbackMover()
    end
    if PS.RefreshOptionsUI then
        PS.RefreshOptionsUI()
    end
end

function PS.SetSetting(key, value)
    if not PS.db then
        PS.InitDB()
    end
    if PS.LIMITS[key] then
        value = PS.ClampStep(value, PS.LIMITS[key], PS.DEFAULTS[key])
    elseif key == "iconStyle" then
        value = NormalizeIconStyle(value)
    elseif key == "extraPetsMode" then
        value = NormalizeExtraPetsMode(value)
    elseif key == "fallbackX" or key == "fallbackY" then
        value = ClampFallbackCoord(value, PS.DEFAULTS[key])
    elseif key == "enabled" or key == "hidePetNameplate" or key == "showCCBadge"
        or key == "showIdleBadge" or key == "pulseOnStateChange"
        or key == "fallbackEnabled" or key == "fallbackLocked" then
        value = not not value
    end

    if PS.db[key] == value then
        return
    end
    PS.db[key] = value

    if PS.RefreshBeacon then
        PS.RefreshBeacon(true)
    end
    if PS.SyncFallbackMover then
        PS.SyncFallbackMover()
    end
    if PS.SyncTickerState then
        PS.SyncTickerState()
    end
    if PS.RefreshStatusNote then
        PS.RefreshStatusNote()
    end
    if PS.RefreshPreview then
        PS.RefreshPreview()
    end
end
