-- PetBeacon: SavedVariables, defaults, demon icon detection, status evaluation, and nameplate CVar checks
local addonName, PB = ...

PB.ADDON_NAME = addonName
PB.PREFIX = "|cffb266ffPetBeacon|r"

PB.ICON_STYLE_DEMON = "demon"
PB.ICON_STYLE_STATIC = "static"

PB.DEFAULTS = {
    enabled = true,
    hidePetNameplate = true,
    showCCBadge = true,
    showIdleBadge = true,
    iconStyle = PB.ICON_STYLE_DEMON,
    size = 34,
    offsetY = 12,
    offsetX = 0,
    opacity = 95,
    lowHealthThreshold = 35,
}

PB.LIMITS = {
    size = { min = 16, max = 64, step = 1 },
    offsetY = { min = -50, max = 100, step = 1 },
    offsetX = { min = -50, max = 50, step = 1 },
    opacity = { min = 20, max = 100, step = 5 },
    lowHealthThreshold = { min = 0, max = 90, step = 5 },
}

PB.STATES = {
    LOW_HEALTH = "LOW_HEALTH",
    ATTACKING = "ATTACKING",
    PASSIVE = "PASSIVE",
    NORMAL = "NORMAL",
}

PB.BADGES = {
    NONE = "NONE",
    CC = "CC",
    IDLE = "IDLE",
}

PB.RING_COLORS = {
    LOW_HEALTH = { r = 1.00, g = 0.62, b = 0.08 },
    ATTACKING = { r = 1.00, g = 0.20, b = 0.20 },
    PASSIVE = { r = 0.62, g = 0.65, b = 0.70 },
    NORMAL = { r = 0.68, g = 0.36, b = 0.98 },
}

PB.BADGE_COLORS = {
    CC = { r = 0.22, g = 0.85, b = 1.00 },
    IDLE = { r = 1.00, g = 0.84, b = 0.16 },
}

local BADGE_TEXTURE_PREFIX = "Interface\\AddOns\\" .. addonName .. "\\Textures\\"

PB.BADGE_ICONS = {
    CC = BADGE_TEXTURE_PREFIX .. "BadgeCC.tga",
    IDLE = BADGE_TEXTURE_PREFIX .. "BadgeIdle.tga",
}

PB.BADGE_ICON_MIN_SIZE = 12

local BADGE_INK_DARK = { r = 0.04, g = 0.03, b = 0.06 }
local BADGE_INK_LIGHT = { r = 1.00, g = 1.00, b = 1.00 }

PB.OUT_OF_RANGE_ALPHA = 0.55
PB.IDLE_GRACE_SECONDS = 2.0

-- Mutable runtime state shared across modules
PB.db = nil
PB.isWarlock = false
PB.petPlate = nil
PB.petPlateUnit = nil
PB.petPlateForbidden = false
PB.petIdleSince = nil
PB.previewEnabled = false
PB.settingsCategory = nil
PB.ellesmereUIInstalled = false
PB.ellesmereNameplatesLoaded = false

local CIRCLE_MASK_PATH = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local CLASS_CREST_TEXTURE = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"
local ICON_CROP_DEFAULT = { 0.08, 0.92, 0.08, 0.92 }
local ICON_CROP_WARLOCK_CREST = { 0.755, 0.975, 0.265, 0.485 }

PB.CIRCLE_MASK_PATH = CIRCLE_MASK_PATH

local DEMON_ICONS = {
    imp = { spellID = 688, fallback = "Interface\\Icons\\Spell_Shadow_SummonImp" },
    voidwalker = { spellID = 697, fallback = "Interface\\Icons\\Spell_Shadow_SummonVoidWalker" },
    succubus = { spellID = 712, fallback = "Interface\\Icons\\Spell_Shadow_SummonSuccubus" },
    incubus = { spellID = 713, fallback = "Interface\\Icons\\Spell_Shadow_SummonSuccubus" },
    felhunter = { spellID = 691, fallback = "Interface\\Icons\\Spell_Shadow_SummonFelHunter" },
    felguard = { spellID = 30146, fallback = "Interface\\Icons\\Spell_Shadow_SummonFelGuard" },
    infernal = { spellID = 1122, fallback = "Interface\\Icons\\Spell_Shadow_SummonInfernal" },
    doomguard = { spellID = 18540, fallback = "Interface\\Icons\\Spell_Shadow_AuraOfDarkness" },
    enslaved = { spellID = 1098, fallback = "Interface\\Icons\\Spell_Shadow_EnslaveDemon" },
}

local FAMILY_TO_DEMON = {
    ["imp"] = "imp",
    ["voidwalker"] = "voidwalker",
    ["succubus"] = "succubus",
    ["incubus"] = "incubus",
    ["felhunter"] = "felhunter",
    ["felguard"] = "felguard",
    ["infernal"] = "infernal",
    ["doomguard"] = "doomguard",
}

-- Locale-independent signature pet spells (base spell IDs resolved to localized names on init)
local PET_SIGNATURE_SPELLS = {
    imp = { 3110, 6307, 2947, 4511 },             -- Firebolt, Blood Pact, Fire Shield, Phase Shift
    voidwalker = { 3716, 7812, 17767, 17735 },    -- Torment, Sacrifice, Consume Shadows, Suffering
    succubus = { 7814, 6360, 6358, 7870 },        -- Lash of Pain, Soothing Kiss, Seduction, Lesser Invisibility
    felhunter = { 19505, 19480, 19244, 19478 },   -- Devour Magic, Paranoia, Spell Lock, Tainted Blood
    felguard = { 30213, 33698, 30151, 32850 },    -- Cleave, Anguish, Intercept, Demonic Frenzy
    infernal = { 19483, 20153 },                  -- Immolation
    doomguard = { 24375, 20812, 4629, 17201 },    -- War Stomp, Cripple, Rain of Fire, Dispel Magic
}

-- Combat-safe friendly Warlock range check spells (ordered closest to ~28 yd first)
local COMBAT_RANGE_SPELLS = {
    5697,  -- Unending Breath (30 yd)
    132,   -- Detect Lesser Invisibility (30 yd)
    2970,  -- Detect Invisibility (30 yd)
    11743, -- Detect Greater Invisibility (30 yd)
    755,   -- Health Funnel (20-45 yd)
}

local PHASE_SHIFT_SPELL_ID = 4511

-- Fallback loss-of-control spell IDs when HARMFUL|CROWD_CONTROL filter is unavailable
local FALLBACK_CC_SPELL_IDS = {
    [118] = true,   -- Polymorph
    [339] = true,   -- Entangling Roots
    [408] = true,   -- Kidney Shot
    [710] = true,   -- Banish
    [853] = true,   -- Hammer of Justice
    [1513] = true,  -- Scare Beast
    [1776] = true,  -- Gouge
    [1833] = true,  -- Cheap Shot
    [2094] = true,  -- Blind
    [2637] = true,  -- Hibernate
    [3355] = true,  -- Freezing Trap
    [5211] = true,  -- Bash
    [5246] = true,  -- Intimidating Shout
    [5484] = true,  -- Howl of Terror
    [5782] = true,  -- Fear
    [6358] = true,  -- Seduction
    [6770] = true,  -- Sap
    [6789] = true,  -- Death Coil
    [8122] = true,  -- Psychic Scream
    [9005] = true,  -- Pounce
    [18647] = true, -- Banish (Rank 2)
    [19503] = true, -- Scatter Shot
    [20066] = true, -- Repentance
    [33786] = true, -- Cyclone
}

local petAbilityNameToDemon = {}
local petAbilityIDToDemon = {}
local signatureSpellsBuilt = false
local cachedPhaseShiftName = nil

local cachedLowHealthThreshold = nil
local cachedLowHealthBaseAlpha = nil
local cachedOverlayCurve = nil
local cachedBeaconAlphaCurve = nil

local function IsSafeValue(val)
    if issecretvalue and issecretvalue(val) then
        return false
    end
    if canaccessvalue and not canaccessvalue(val) then
        return false
    end
    return true
end

PB.IsSafeValue = IsSafeValue

local function EnsureSecretLowHealthCurves(threshold, baseAlpha)
    if not (UnitHealthPercent and C_CurveUtil and C_CurveUtil.CreateCurve
        and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step) then
        return nil, nil
    end

    if cachedOverlayCurve and cachedBeaconAlphaCurve
        and cachedLowHealthThreshold == threshold
        and cachedLowHealthBaseAlpha == baseAlpha then
        return cachedOverlayCurve, cachedBeaconAlphaCurve
    end

    local frac = threshold / 100
    local ok, overlayCurve, alphaCurve = pcall(function()
        local oc = C_CurveUtil.CreateCurve()
        oc:SetType(Enum.LuaCurveType.Step)
        oc:AddPoint(0.0, 1.0)
        oc:AddPoint(frac, 0.0)

        local ac = C_CurveUtil.CreateCurve()
        ac:SetType(Enum.LuaCurveType.Step)
        ac:AddPoint(0.0, 1.0)
        ac:AddPoint(frac, baseAlpha)
        return oc, ac
    end)

    if not ok or not overlayCurve or not alphaCurve then
        return nil, nil
    end

    cachedLowHealthThreshold = threshold
    cachedLowHealthBaseAlpha = baseAlpha
    cachedOverlayCurve = overlayCurve
    cachedBeaconAlphaCurve = alphaCurve
    return overlayCurve, alphaCurve
end

local function GetSpellTextureSafe(spellID, fallbackPath)
    local tex
    if C_Spell and C_Spell.GetSpellTexture then
        tex = C_Spell.GetSpellTexture(spellID)
    elseif GetSpellTexture then
        tex = GetSpellTexture(spellID)
    end
    return tex or fallbackPath
end

local function GetSpellNameSafe(spellID)
    if C_Spell and C_Spell.GetSpellName then
        return C_Spell.GetSpellName(spellID)
    elseif GetSpellInfo then
        return (GetSpellInfo(spellID))
    end
    return nil
end

local function IsSpellKnownSafe(spellID)
    if IsPlayerSpell and IsPlayerSpell(spellID) then
        return true
    end
    if IsSpellKnown and IsSpellKnown(spellID) then
        return true
    end
    return false
end

local function BuildSignatureSpellLookup()
    if signatureSpellsBuilt then
        return
    end
    signatureSpellsBuilt = true

    for demonKey, spellIDs in pairs(PET_SIGNATURE_SPELLS) do
        for i = 1, #spellIDs do
            local spellID = spellIDs[i]
            petAbilityIDToDemon[spellID] = demonKey
            local spellName = GetSpellNameSafe(spellID)
            if spellName and spellName ~= "" then
                petAbilityNameToDemon[spellName] = demonKey
            end
        end
    end
end

local function ClampStep(value, limits, fallback)
    local n = tonumber(value)
    if not n then
        return fallback
    end
    if limits.step and limits.step > 0 then
        n = math.floor((n / limits.step) + 0.5) * limits.step
    end
    if n < limits.min then
        n = limits.min
    elseif n > limits.max then
        n = limits.max
    end
    return n
end

local function ClampChannel(value, fallback)
    local n = tonumber(value)
    if not n then
        return fallback
    end
    if n < 0 then
        return 0
    elseif n > 1 then
        return 1
    end
    return n
end

local function CopyColor(src)
    return { r = src.r, g = src.g, b = src.b }
end

local function SanitizeColorMap(savedMap, defaultsMap)
    if type(savedMap) ~= "table" then
        savedMap = {}
    end
    local clean = {}
    for key, def in pairs(defaultsMap) do
        local entry = savedMap[key]
        if type(entry) == "table" then
            clean[key] = {
                r = ClampChannel(entry.r, def.r),
                g = ClampChannel(entry.g, def.g),
                b = ClampChannel(entry.b, def.b),
            }
        else
            clean[key] = CopyColor(def)
        end
    end
    return clean
end

function PB.FormatColorHex(color)
    local c = color or PB.RING_COLORS.NORMAL
    local r = math.floor(ClampChannel(c.r, 1) * 255 + 0.5)
    local g = math.floor(ClampChannel(c.g, 1) * 255 + 0.5)
    local b = math.floor(ClampChannel(c.b, 1) * 255 + 0.5)
    return string.format("|cff%02x%02x%02x", r, g, b)
end

function PB.FormatColorCode(color)
    local c = color or PB.RING_COLORS.NORMAL
    local r = math.floor(ClampChannel(c.r, 1) * 255 + 0.5)
    local g = math.floor(ClampChannel(c.g, 1) * 255 + 0.5)
    local b = math.floor(ClampChannel(c.b, 1) * 255 + 0.5)
    return string.format("#%02X%02X%02X", r, g, b)
end

function PB.GetRingColor(stateKey)
    local saved = PB.db and PB.db.ringColors and PB.db.ringColors[stateKey]
    if saved then
        return saved
    end
    return PB.RING_COLORS[stateKey] or PB.RING_COLORS.NORMAL
end

function PB.GetBadgeColor(badgeKey)
    local saved = PB.db and PB.db.badgeColors and PB.db.badgeColors[badgeKey]
    if saved then
        return saved
    end
    return PB.BADGE_COLORS[badgeKey]
end

function PB.GetBadgeIconPath(badgeKey)
    return PB.BADGE_ICONS[badgeKey]
end

local function LinearizeSRGB(channel)
    local c = ClampChannel(channel, 0)
    if c <= 0.04045 then
        return c / 12.92
    end
    return ((c + 0.055) / 1.055) ^ 2.4
end

function PB.GetBadgeIconColor(fillColor)
    if not fillColor then
        return BADGE_INK_DARK
    end
    local luminance = (0.2126 * LinearizeSRGB(fillColor.r))
        + (0.7152 * LinearizeSRGB(fillColor.g))
        + (0.0722 * LinearizeSRGB(fillColor.b))
    if luminance > 0.25 then
        return BADGE_INK_DARK
    end
    return BADGE_INK_LIGHT
end

function PB.IsPlayerWarlock()
    local _, classFile = UnitClass("player")
    return classFile == "WARLOCK"
end

function PB.InitDB()
    if type(PetBeaconDB) ~= "table" then
        PetBeaconDB = {}
    end

    local db = PetBeaconDB
    if type(db.enabled) ~= "boolean" then
        db.enabled = PB.DEFAULTS.enabled
    end
    if type(db.hidePetNameplate) ~= "boolean" then
        db.hidePetNameplate = PB.DEFAULTS.hidePetNameplate
    end
    if type(db.showCCBadge) ~= "boolean" then
        db.showCCBadge = PB.DEFAULTS.showCCBadge
    end
    if type(db.showIdleBadge) ~= "boolean" then
        db.showIdleBadge = PB.DEFAULTS.showIdleBadge
    end
    if db.iconStyle ~= PB.ICON_STYLE_DEMON and db.iconStyle ~= PB.ICON_STYLE_STATIC then
        db.iconStyle = PB.DEFAULTS.iconStyle
    end
    db.size = ClampStep(db.size, PB.LIMITS.size, PB.DEFAULTS.size)
    db.offsetY = ClampStep(db.offsetY, PB.LIMITS.offsetY, PB.DEFAULTS.offsetY)
    db.offsetX = ClampStep(db.offsetX, PB.LIMITS.offsetX, PB.DEFAULTS.offsetX)
    db.opacity = ClampStep(db.opacity, PB.LIMITS.opacity, PB.DEFAULTS.opacity)
    db.lowHealthThreshold = ClampStep(db.lowHealthThreshold, PB.LIMITS.lowHealthThreshold, PB.DEFAULTS.lowHealthThreshold)
    db.ringColors = SanitizeColorMap(db.ringColors, PB.RING_COLORS)
    db.badgeColors = SanitizeColorMap(db.badgeColors, PB.BADGE_COLORS)

    PB.db = db
    return db
end

function PB.ResetColors()
    if not PB.db then
        PB.InitDB()
    end
    PB.db.ringColors = SanitizeColorMap(nil, PB.RING_COLORS)
    PB.db.badgeColors = SanitizeColorMap(nil, PB.BADGE_COLORS)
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

    local targetMap = (group == "ring") and PB.db.ringColors or PB.db.badgeColors
    local nr = ClampChannel(r, def.r)
    local ng = ClampChannel(g, def.g)
    local nb = ClampChannel(b, def.b)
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
    for k, v in pairs(PB.DEFAULTS) do
        PB.db[k] = v
    end
    PB.db.ringColors = SanitizeColorMap(nil, PB.RING_COLORS)
    PB.db.badgeColors = SanitizeColorMap(nil, PB.BADGE_COLORS)
    if PB.RefreshBeacon then
        PB.RefreshBeacon(true)
    end
    if PB.SyncTickerState then
        PB.SyncTickerState()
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
        value = ClampStep(value, PB.LIMITS[key], PB.DEFAULTS[key])
    elseif key == "iconStyle" then
        if value ~= PB.ICON_STYLE_DEMON and value ~= PB.ICON_STYLE_STATIC then
            value = PB.DEFAULTS.iconStyle
        end
    elseif key == "enabled" or key == "hidePetNameplate" or key == "showCCBadge" or key == "showIdleBadge" then
        value = not not value
    end

    if PB.db[key] == value then
        return
    end
    PB.db[key] = value

    if PB.RefreshBeacon then
        PB.RefreshBeacon(true)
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

function PB.HasActivePet()
    local exists = UnitExists("pet")
    if not IsSafeValue(exists) or not exists then
        return false
    end
    local dead = UnitIsDeadOrGhost("pet")
    if IsSafeValue(dead) and dead then
        return false
    end
    local hp = UnitHealth("pet")
    if IsSafeValue(hp) and type(hp) == "number" and hp <= 0 then
        return false
    end
    return true
end

function PB.DetectActiveDemonKey()
    local exists = UnitExists("pet")
    if not IsSafeValue(exists) or not exists then
        return "imp"
    end

    local family = UnitCreatureFamily("pet")
    if IsSafeValue(family) and type(family) == "string" and family ~= "" then
        local mapped = FAMILY_TO_DEMON[string.lower(family)]
        if mapped then
            return mapped
        end
    end

    BuildSignatureSpellLookup()

    local numSlots = NUM_PET_ACTION_SLOTS or 10
    for i = 1, numSlots do
        local name, _, isToken, _, _, _, spellID = GetPetActionInfo(i)
        if IsSafeValue(spellID) and spellID and petAbilityIDToDemon[spellID] then
            return petAbilityIDToDemon[spellID]
        end
        if IsSafeValue(name) and IsSafeValue(isToken) and name and not isToken and petAbilityNameToDemon[name] then
            return petAbilityNameToDemon[name]
        end
    end

    return "enslaved"
end

function PB.GetBeaconIconInfo(forPreview)
    local style = PB.db and PB.db.iconStyle or PB.ICON_STYLE_DEMON
    if style == PB.ICON_STYLE_STATIC then
        local coords = (CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS["WARLOCK"])
        if coords then
            local padX = (coords[2] - coords[1]) * 0.06
            local padY = (coords[4] - coords[3]) * 0.06
            return CLASS_CREST_TEXTURE, {
                coords[1] + padX,
                coords[2] - padX,
                coords[3] + padY,
                coords[4] - padY,
            }
        end
        return CLASS_CREST_TEXTURE, ICON_CROP_WARLOCK_CREST
    end

    local exists = UnitExists("pet")
    local hasPet = IsSafeValue(exists) and exists
    local demonKey = (forPreview and not hasPet) and "imp" or PB.DetectActiveDemonKey()
    local info = DEMON_ICONS[demonKey] or DEMON_ICONS.enslaved
    return GetSpellTextureSafe(info.spellID, info.fallback), ICON_CROP_DEFAULT
end

function PB.IsPetPassive()
    local exists = UnitExists("pet")
    if not IsSafeValue(exists) or not exists then
        return false
    end
    local numSlots = NUM_PET_ACTION_SLOTS or 10
    for i = 1, numSlots do
        local name, _, isToken, isActive = GetPetActionInfo(i)
        if IsSafeValue(isToken) and IsSafeValue(name) and isToken and name == "PET_MODE_PASSIVE" then
            if IsSafeValue(isActive) then
                return isActive == true or isActive == 1
            end
            return false
        end
    end
    return false
end

function PB.GetPetLowHealthState()
    local threshold = PB.db and PB.db.lowHealthThreshold or PB.DEFAULTS.lowHealthThreshold
    if threshold <= 0 then
        return false, false
    end
    local exists = UnitExists("pet")
    if not IsSafeValue(exists) or not exists then
        return false, false
    end

    local maxHP = UnitHealthMax("pet")
    local hp = UnitHealth("pet")
    if not IsSafeValue(maxHP) or not IsSafeValue(hp) then
        return false, true
    end

    if type(maxHP) ~= "number" or maxHP <= 0 or type(hp) ~= "number" or hp <= 0 then
        return false, false
    end
    return ((hp / maxHP) * 100) < threshold, false
end

function PB.IsPetLowHealth()
    local isLow = PB.GetPetLowHealthState()
    return isLow
end

function PB.EvaluateSecretLowHealthAlphas(baseAlpha)
    local threshold = PB.db and PB.db.lowHealthThreshold or PB.DEFAULTS.lowHealthThreshold
    if threshold <= 0 then
        return false, nil, nil
    end

    local overlayCurve, alphaCurve = EnsureSecretLowHealthCurves(threshold, baseAlpha)
    if not overlayCurve or not alphaCurve then
        return false, nil, nil
    end

    local ok1, overlayAlpha = pcall(UnitHealthPercent, "pet", false, overlayCurve)
    if not ok1 or (IsSafeValue(overlayAlpha) and overlayAlpha == nil) then
        return false, nil, nil
    end

    local ok2, beaconAlpha = pcall(UnitHealthPercent, "pet", false, alphaCurve)
    if not ok2 or (IsSafeValue(beaconAlpha) and beaconAlpha == nil) then
        return false, nil, nil
    end

    return true, overlayAlpha, beaconAlpha
end

local function IsSpellInRangeOfPet(spellID)
    if C_Spell and C_Spell.IsSpellInRange then
        local ok, inRange = pcall(C_Spell.IsSpellInRange, spellID, "pet")
        if ok and IsSafeValue(inRange) and inRange ~= nil then
            return inRange == true
        end
    end
    if IsSpellInRange then
        local spellName = GetSpellNameSafe(spellID)
        if spellName then
            local ok, inRange = pcall(IsSpellInRange, spellName, "pet")
            if ok and IsSafeValue(inRange) and inRange ~= nil then
                return inRange == 1 or inRange == true
            end
        end
    end
    return nil
end

function PB.IsPetOutOfRange()
    if not PB.HasActivePet() then
        return false
    end

    -- Out of combat: use ~28 yd follow interaction check
    if not InCombatLockdown() and CheckInteractDistance then
        local ok, inRange = pcall(CheckInteractDistance, "pet", 4)
        if ok and IsSafeValue(inRange) and inRange ~= nil then
            return not inRange
        end
    end

    -- In combat (or if CheckInteractDistance returned nil): use known friendly Warlock spell range
    for i = 1, #COMBAT_RANGE_SPELLS do
        local spellID = COMBAT_RANGE_SPELLS[i]
        if IsSpellKnownSafe(spellID) then
            local inRange = IsSpellInRangeOfPet(spellID)
            if inRange ~= nil then
                return not inRange
            end
        end
    end

    -- Final fallback for low-level Warlocks without friendly buff spells yet
    if UnitInRange then
        local ok, inRange, checkedRange = pcall(UnitInRange, "pet")
        if ok and IsSafeValue(checkedRange) and IsSafeValue(inRange) and checkedRange then
            return not inRange
        end
    end

    return false
end

function PB.IsPlayerInCombat()
    if InCombatLockdown and InCombatLockdown() then
        return true
    end
    if UnitAffectingCombat then
        local ok, combat = pcall(UnitAffectingCombat, "player")
        if ok and IsSafeValue(combat) and combat then
            return true
        end
    end
    return false
end

function PB.IsPetOrPlayerInCombat()
    if PB.IsPlayerInCombat() then
        return true
    end
    if UnitAffectingCombat then
        local ok, combat = pcall(UnitAffectingCombat, "pet")
        if ok and IsSafeValue(combat) and combat then
            return true
        end
    end
    return false
end

local function IsPetTargetHostile()
    local hasTarget = UnitExists("pettarget")
    if not IsSafeValue(hasTarget) or not hasTarget then
        return false
    end

    local targetDead = UnitIsDeadOrGhost("pettarget")
    if IsSafeValue(targetDead) and targetDead then
        return false
    end

    if UnitCanAttack then
        local ok, canAttack = pcall(UnitCanAttack, "pet", "pettarget")
        if ok and IsSafeValue(canAttack) then
            return canAttack == true
        end
    end

    if UnitIsEnemy then
        local ok, isEnemy = pcall(UnitIsEnemy, "player", "pettarget")
        if ok and IsSafeValue(isEnemy) then
            return isEnemy == true
        end
    end

    -- Fallback if hostility flags are secret during combat
    return PB.IsPetOrPlayerInCombat()
end

function PB.IsPetAttacking()
    if not PB.HasActivePet() then
        return false
    end

    if IsPetTargetHostile() then
        return true
    end

    if IsPetAttackActive then
        local ok, attackActive = pcall(IsPetAttackActive)
        if ok and IsSafeValue(attackActive) and attackActive then
            return true
        end
    end

    local numSlots = NUM_PET_ACTION_SLOTS or 10
    for i = 1, numSlots do
        local name, _, isToken, isActive = GetPetActionInfo(i)
        if IsSafeValue(isToken) and IsSafeValue(name) and isToken and name == "PET_ACTION_ATTACK" then
            if IsSafeValue(isActive) and (isActive == true or isActive == 1) then
                return true
            end
            break
        end
    end

    if PB.IsPetOrPlayerInCombat() then
        if UnitCastingInfo then
            local ok, spellName = pcall(UnitCastingInfo, "pet")
            if ok and IsSafeValue(spellName) and spellName ~= nil then
                return true
            end
        end
        if UnitChannelInfo then
            local ok, spellName = pcall(UnitChannelInfo, "pet")
            if ok and IsSafeValue(spellName) and spellName ~= nil then
                return true
            end
        end
    end

    return false
end

function PB.EvaluatePetState()
    local normalOpacity = ((PB.db and PB.db.opacity) or PB.DEFAULTS.opacity) / 100
    local isOutOfRange = PB.IsPetOutOfRange()

    -- 1. Low Health (Highest priority: pulsing + forced 100% opacity, never dimmed by OoR)
    local isLowHealth, isHealthSecret = PB.GetPetLowHealthState()
    if isLowHealth then
        return PB.STATES.LOW_HEALTH, PB.GetRingColor(PB.STATES.LOW_HEALTH), 1.0, true, isOutOfRange, false, nil, nil
    end

    -- Evaluate base state: 2. Attacking > 3. Passive > 4. Normal / Assist
    local baseState = PB.STATES.NORMAL
    local basePulse = false
    local baseAlpha = isOutOfRange and PB.OUT_OF_RANGE_ALPHA or normalOpacity

    if PB.IsPetAttacking() then
        baseState = PB.STATES.ATTACKING
    elseif PB.IsPetPassive() then
        baseState = PB.STATES.PASSIVE
        if PB.IsPetOrPlayerInCombat() and not PB.IsPetPhaseShifted() then
            basePulse = true
            baseAlpha = 1.0
        end
    end

    local baseColor = PB.GetRingColor(baseState)

    if isHealthSecret then
        local useCurve, overlayAlpha, beaconAlpha = PB.EvaluateSecretLowHealthAlphas(baseAlpha)
        if useCurve then
            return baseState, baseColor, baseAlpha, basePulse, isOutOfRange, true, overlayAlpha, beaconAlpha
        end
    end

    return baseState, baseColor, baseAlpha, basePulse, isOutOfRange, false, nil, nil
end

function PB.IsPetPhaseShifted()
    local exists = UnitExists("pet")
    if not IsSafeValue(exists) or not exists then
        return false
    end

    if C_UnitAuras and C_UnitAuras.GetUnitAuraBySpellID then
        local ok, aura = pcall(C_UnitAuras.GetUnitAuraBySpellID, "pet", PHASE_SHIFT_SPELL_ID)
        if ok and aura ~= nil then
            return true
        end
    end

    if not cachedPhaseShiftName then
        cachedPhaseShiftName = GetSpellNameSafe(PHASE_SHIFT_SPELL_ID)
    end

    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "pet", i, "HELPFUL")
            if not ok or not aura then
                break
            end
            if IsSafeValue(aura.spellId) and aura.spellId == PHASE_SHIFT_SPELL_ID then
                return true
            end
            if cachedPhaseShiftName and IsSafeValue(aura.name) and aura.name == cachedPhaseShiftName then
                return true
            end
        end
    elseif UnitBuff then
        for i = 1, 40 do
            local ok, name, _, _, _, _, _, _, _, _, spellID = pcall(UnitBuff, "pet", i)
            if not ok or not name then
                break
            end
            if IsSafeValue(spellID) and spellID == PHASE_SHIFT_SPELL_ID then
                return true
            end
            if cachedPhaseShiftName and IsSafeValue(name) and name == cachedPhaseShiftName then
                return true
            end
        end
    end

    return false
end

function PB.IsPetCrowdControlled()
    local exists = UnitExists("pet")
    if not IsSafeValue(exists) or not exists then
        return false
    end

    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local okCC, ccAura = pcall(C_UnitAuras.GetAuraDataByIndex, "pet", 1, "HARMFUL|CROWD_CONTROL")
        if okCC and ccAura then
            return true
        end

        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "pet", i, "HARMFUL")
            if not ok or not aura then
                break
            end
            if IsSafeValue(aura.spellId) and aura.spellId and FALLBACK_CC_SPELL_IDS[aura.spellId] then
                return true
            end
        end
    elseif UnitDebuff then
        for i = 1, 40 do
            local ok, name, _, _, _, _, _, _, _, _, spellID = pcall(UnitDebuff, "pet", i)
            if not ok or not name then
                break
            end
            if IsSafeValue(spellID) and spellID and FALLBACK_CC_SPELL_IDS[spellID] then
                return true
            end
        end
    end

    return false
end

local function IsPetEngagedInCombat()
    local observedSafeSignal = false

    local hasTarget = UnitExists("pettarget")
    if IsSafeValue(hasTarget) then
        observedSafeSignal = true
        if hasTarget then
            local targetDead = UnitIsDeadOrGhost("pettarget")
            if not (IsSafeValue(targetDead) and targetDead) then
                return true, true
            end
        end
    end

    if IsPetAttackActive then
        local ok, attackActive = pcall(IsPetAttackActive)
        if ok and IsSafeValue(attackActive) then
            observedSafeSignal = true
            if attackActive then
                return true, true
            end
        end
    end

    local numSlots = NUM_PET_ACTION_SLOTS or 10
    for i = 1, numSlots do
        local name, _, isToken, isActive = GetPetActionInfo(i)
        if IsSafeValue(isToken) and IsSafeValue(name) and isToken and name == "PET_ACTION_ATTACK" then
            if IsSafeValue(isActive) then
                observedSafeSignal = true
                if isActive == true or isActive == 1 then
                    return true, true
                end
            end
            break
        end
    end

    if UnitCastingInfo then
        local ok, spellName = pcall(UnitCastingInfo, "pet")
        if ok and IsSafeValue(spellName) and spellName ~= nil then
            return true, true
        end
    end
    if UnitChannelInfo then
        local ok, spellName = pcall(UnitChannelInfo, "pet")
        if ok and IsSafeValue(spellName) and spellName ~= nil then
            return true, true
        end
    end

    return false, observedSafeSignal
end

function PB.IsPetIdleInCombat(isPassive, isCC)
    if isPassive or isCC or not PB.HasActivePet() then
        PB.petIdleSince = nil
        return false
    end

    if not PB.IsPlayerInCombat() then
        PB.petIdleSince = nil
        return false
    end

    if PB.IsPetPhaseShifted() then
        PB.petIdleSince = nil
        return false
    end

    local engaged, canDetermine = IsPetEngagedInCombat()
    if engaged or not canDetermine then
        PB.petIdleSince = nil
        return false
    end

    local now = GetTime and GetTime() or 0
    if not PB.petIdleSince then
        PB.petIdleSince = now
        return false
    end

    return (now - PB.petIdleSince) >= PB.IDLE_GRACE_SECONDS
end

function PB.EvaluatePetBadge(isPassive)
    if not PB.HasActivePet() then
        PB.petIdleSince = nil
        return PB.BADGES.NONE
    end

    local db = PB.db or PB.DEFAULTS
    if not db.showCCBadge and not db.showIdleBadge then
        PB.petIdleSince = nil
        return PB.BADGES.NONE
    end

    if PB.IsPetCrowdControlled() then
        PB.petIdleSince = nil
        if db.showCCBadge then
            return PB.BADGES.CC
        end
        return PB.BADGES.NONE
    end

    if db.showIdleBadge and PB.IsPetIdleInCombat(isPassive, false) then
        return PB.BADGES.IDLE
    end

    return PB.BADGES.NONE
end

local function GetOptionalCVarBool(cvarName)
    if C_CVar and C_CVar.GetCVar then
        local val = C_CVar.GetCVar(cvarName)
        if val ~= nil then
            return val == "1"
        end
        return nil
    end
    if GetCVar then
        local val = GetCVar(cvarName)
        if val ~= nil then
            return val == "1"
        end
    end
    return nil
end

local function IsAddOnLoadedSafe(name)
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        return C_AddOns.IsAddOnLoaded(name) == true
    end
    if IsAddOnLoaded then
        local loaded = IsAddOnLoaded(name)
        return loaded == true or loaded == 1
    end
    return false
end

local function DoesAddOnExistSafe(name)
    if C_AddOns and C_AddOns.DoesAddOnExist then
        return C_AddOns.DoesAddOnExist(name) == true
    end
    if C_AddOns and C_AddOns.GetAddOnInfo then
        return C_AddOns.GetAddOnInfo(name) ~= nil
    end
    if GetAddOnInfo then
        return GetAddOnInfo(name) ~= nil
    end
    return false
end

function PB.DetectEllesmereUI()
    local npLoaded = IsAddOnLoadedSafe("EllesmereUINameplates")
    local uiLoaded = IsAddOnLoadedSafe("EllesmereUI")
    local uiInstalled = npLoaded or uiLoaded
        or DoesAddOnExistSafe("EllesmereUINameplates")
        or DoesAddOnExistSafe("EllesmereUI")

    PB.ellesmereNameplatesLoaded = npLoaded
    PB.ellesmereUIInstalled = uiInstalled
    return npLoaded, uiInstalled
end

function PB.GetFriendlyNameplateStatus()
    local euiNP = PB.DetectEllesmereUI()
    local friendsOn = GetOptionalCVarBool("nameplateShowFriends")
    if friendsOn == nil then
        friendsOn = GetOptionalCVarBool("nameplateShowFriendlyPlayers")
    end
    if friendsOn == false then
        if euiNP then
            return "DISABLED", "|cffffa834Friendly Nameplates: Disabled|r — Enable Friendly Nameplates (Shift+V) in WoW Options or EllesmereUI (/eui) to display the beacon."
        end
        return "DISABLED", "|cffffa834Friendly Nameplates: Disabled|r — Enable Friendly Nameplates (Shift+V) in WoW Options to display the beacon."
    end

    local petsOn = GetOptionalCVarBool("nameplateShowFriendlyPets")
    local minionsOn = GetOptionalCVarBool("nameplateShowFriendlyMinions")
    if petsOn == false or (petsOn == nil and minionsOn == false) then
        if euiNP then
            return "MINIONS_DISABLED", "|cffffa834Friendly Pet Nameplates: Disabled|r — Enable Show Friendly Pet Nameplates in EllesmereUI (/eui) or WoW Options."
        end
        return "MINIONS_DISABLED", "|cffffa834Friendly Pet Nameplates: Disabled|r — Enable Friendly Minion/Pet Nameplates in WoW Options to display the beacon."
    end

    if PB.petPlateForbidden then
        return "FORBIDDEN", "|cffffa834Instance Restriction:|r Friendly nameplates are restricted by the client in this instance."
    end

    local hidePet = PB.db and PB.db.hidePetNameplate
    if euiNP then
        if hidePet then
            return "ACTIVE", "|cff4dff79Friendly Nameplates: Active|r — EllesmereUI Nameplates detected (own pet plate hidden)."
        end
        return "ACTIVE", "|cff4dff79Friendly Nameplates: Active|r — EllesmereUI Nameplates detected."
    end

    if hidePet then
        return "ACTIVE", "|cff4dff79Friendly Nameplates: Active|r — Own pet nameplate hidden; showing PetBeacon only."
    end
    return "ACTIVE", "|cff4dff79Friendly Nameplates: Active|r — Beacon will appear above your summoned demon."
end
