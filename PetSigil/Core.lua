-- PetSigil: Constants, class configuration, pet icon detection, status evaluation, and nameplate CVar checks
local addonName, PS = ...

PS.ADDON_NAME = addonName
PS.PREFIX = "|cffb266ffPetSigil|r"

PS.ICON_STYLE_PET = "pet"
PS.ICON_STYLE_DEMON = "demon" -- Legacy saved value alias migrated to PS.ICON_STYLE_PET
PS.ICON_STYLE_STATIC = "static"

PS.EXTRA_PETS_BEACON = "beacon"
PS.EXTRA_PETS_HIDE = "hide"
PS.EXTRA_PETS_IGNORE = "ignore"

PS.SECONDARY_SIZE_SCALE = 0.70
PS.SECONDARY_MIN_SIZE = 16
PS.SECONDARY_OPACITY_SCALE = 0.85

PS.DEFAULTS = {
    enabled = true,
    hidePetNameplate = true,
    showCCBadge = true,
    showIdleBadge = true,
    pulseOnStateChange = true,
    fallbackEnabled = true,
    fallbackLocked = true,
    fallbackX = 0,
    fallbackY = -140,
    iconStyle = PS.ICON_STYLE_PET,
    extraPetsMode = PS.EXTRA_PETS_BEACON,
    size = 34,
    offsetY = 12,
    offsetX = 0,
    opacity = 95,
    lowHealthThreshold = 35,
}

PS.FALLBACK_POS_LIMIT = 4000
PS.FALLBACK_HOLD_SECONDS = 0.3
PS.FALLBACK_FADE_OUT_SECONDS = 0.16
PS.FALLBACK_FADE_IN_SECONDS = 0.18

PS.LIMITS = {
    size = { min = 16, max = 64, step = 1 },
    offsetY = { min = -50, max = 100, step = 1 },
    offsetX = { min = -50, max = 50, step = 1 },
    opacity = { min = 20, max = 100, step = 5 },
    lowHealthThreshold = { min = 0, max = 90, step = 5 },
}

PS.STATES = {
    LOW_HEALTH = "LOW_HEALTH",
    ATTACKING = "ATTACKING",
    PASSIVE = "PASSIVE",
    DEFENSIVE = "DEFENSIVE",
    NORMAL = "NORMAL",
}

PS.STANCES = {
    ASSIST = "ASSIST",
    DEFENSIVE = "DEFENSIVE",
    PASSIVE = "PASSIVE",
}

PS.BADGES = {
    NONE = "NONE",
    CC = "CC",
    IDLE = "IDLE",
}

PS.WARLOCK_DEFAULT_NORMAL_COLOR = { r = 0.68, g = 0.36, b = 0.98 }
PS.HUNTER_DEFAULT_NORMAL_COLOR = { r = 0.67, g = 0.83, b = 0.45 }

PS.RING_COLORS = {
    LOW_HEALTH = { r = 1.00, g = 0.62, b = 0.08 },
    ATTACKING = { r = 1.00, g = 0.20, b = 0.20 },
    PASSIVE = { r = 0.62, g = 0.65, b = 0.70 },
    DEFENSIVE = { r = 0.18, g = 0.53, b = 1.00 },
    NORMAL = PS.WARLOCK_DEFAULT_NORMAL_COLOR,
}

PS.BADGE_COLORS = {
    CC = { r = 0.22, g = 0.85, b = 1.00 },
    IDLE = { r = 1.00, g = 0.84, b = 0.16 },
}

local BADGE_TEXTURE_PREFIX = "Interface\\AddOns\\" .. addonName .. "\\Textures\\"

PS.BADGE_ICONS = {
    CC = BADGE_TEXTURE_PREFIX .. "BadgeCC.tga",
    IDLE = BADGE_TEXTURE_PREFIX .. "BadgeIdle.tga",
}

PS.BADGE_ICON_MIN_SIZE = 12

local BADGE_INK_DARK = { r = 0.04, g = 0.03, b = 0.06 }
local BADGE_INK_LIGHT = { r = 1.00, g = 1.00, b = 1.00 }

PS.OUT_OF_RANGE_ALPHA = 0.55
PS.MOUNTED_ALPHA = 0.45
PS.IDLE_GRACE_SECONDS = 2.0
PS.DISMOUNT_SETTLE_SECONDS = 0.25
PS.ATTACKING_LEAVE_DEBOUNCE_SECONDS = 0.25

PS.SUPPORTED_CLASSES = {
    WARLOCK = true,
    HUNTER = true,
}

-- Mutable runtime state shared across modules
PS.db = nil
PS.activeProfileName = nil
PS.characterKey = nil
PS.playerClass = nil
PS.isSupportedClass = false
PS.petPlate = nil
PS.petPlateUnit = nil
PS.petPlateForbidden = false
PS.beaconMode = "HIDDEN"
PS.petIdleSince = nil
PS.wasMounted = false
PS.lastUnmountedStance = nil
PS.lastUnmountedPassive = nil
PS.dismountSettleUntil = nil
PS.previewEnabled = false
PS.settingsCategory = nil
PS.ellesmereUIInstalled = false
PS.ellesmereNameplatesLoaded = false

local CIRCLE_MASK_PATH = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local CLASS_CREST_TEXTURE = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"
local ICON_CROP_DEFAULT = { 0.08, 0.92, 0.08, 0.92 }
local HUNTER_FALLBACK_ICON = { spellID = 883, fallback = "Interface\\Icons\\Ability_Hunter_BeastCall" }

PS.CIRCLE_MASK_PATH = CIRCLE_MASK_PATH

local CLASS_CONFIG = {
    WARLOCK = {
        className = "Warlock",
        petNoun = "demon",
        activePetLabel = "Active Demon",
        normalColor = PS.WARLOCK_DEFAULT_NORMAL_COLOR,
        staticIconFallbackCoords = { 0.755, 0.975, 0.265, 0.485 },
        -- Combat-safe friendly Warlock range check spells (ordered closest to ~28 yd first)
        combatRangeSpells = {
            5697,  -- Unending Breath (30 yd)
            132,   -- Detect Lesser Invisibility (30 yd)
            2970,  -- Detect Invisibility (30 yd)
            11743, -- Detect Greater Invisibility (30 yd)
            755,   -- Health Funnel (20-45 yd)
        },
        supportsPhaseShift = true,
    },
    HUNTER = {
        className = "Hunter",
        petNoun = "pet",
        activePetLabel = "Active Pet",
        normalColor = PS.HUNTER_DEFAULT_NORMAL_COLOR,
        staticIconFallbackCoords = { 0.015, 0.235, 0.265, 0.485 },
        -- Combat-safe friendly Hunter pet range check spells (falls back to UnitInRange)
        combatRangeSpells = {
            136,   -- Mend Pet
        },
        supportsPhaseShift = false,
    },
}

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

local PHASE_SHIFT_SPELL_ID = 4511

-- Base loss-of-control / root spell IDs for WoW Forever when HARMFUL|CROWD_CONTROL is unavailable.
-- Localized spell names are resolved lazily from these base IDs so higher ranks and
-- alternate variant/proc spell IDs sharing the same name are matched automatically.
local FALLBACK_CC_SPELL_IDS = {
    -- Mage
    118,   -- Polymorph (covers all ranks and variants sharing the base name)
    28271, -- Polymorph: Turtle
    28272, -- Polymorph: Pig
    122,   -- Frost Nova
    12355, -- Impact
    12494, -- Frostbite
    -- Druid
    339,   -- Entangling Roots (covers all ranks and Nature's Grasp)
    2637,  -- Hibernate
    5211,  -- Bash
    9005,  -- Pounce
    19675, -- Feral Charge Effect
    33786, -- Cyclone
    -- Rogue
    408,   -- Kidney Shot
    1776,  -- Gouge
    1833,  -- Cheap Shot
    2094,  -- Blind
    6770,  -- Sap
    -- Warlock
    710,   -- Banish
    18647, -- Banish (Rank 2)
    5484,  -- Howl of Terror
    5782,  -- Fear
    6358,  -- Seduction
    6789,  -- Death Coil
    22703, -- Inferno Effect
    -- Paladin
    853,   -- Hammer of Justice
    2878,  -- Turn Undead
    10326, -- Turn Evil
    20066, -- Repentance
    -- Hunter
    1513,  -- Scare Beast
    3355,  -- Freezing Trap Effect
    19185, -- Entrapment
    19306, -- Counterattack
    19503, -- Scatter Shot
    24394, -- Intimidation (stun debuff)
    -- Priest
    8122,  -- Psychic Scream
    9484,  -- Shackle Undead
    15269, -- Blackout
    -- Warrior
    5246,  -- Intimidating Shout
    5530,  -- Mace Stun Effect
    7922,  -- Charge Stun
    12798, -- Revenge Stun
    12809, -- Concussion Blow
    20253, -- Intercept Stun
    -- Racial
    20549, -- War Stomp
}

local NON_OFFENSIVE_PET_SPELL_IDS = {
    2947,   -- Fire Shield
    4511,   -- Phase Shift
    6307,   -- Blood Pact
    7812,   -- Sacrifice
    7870,   -- Lesser Invisibility
    17767,  -- Consume Shadows
    19478,  -- Tainted Blood
    19480,  -- Paranoia
    89808,  -- Singe Magic
    115276, -- Sear Magic
    119905, -- Cauterize Master
    1742,   -- Cower
    23099,  -- Dash
    23145,  -- Dive
    24450,  -- Prowl
    26064,  -- Shell Shield
    53271,  -- Master's Call
    53480,  -- Roar of Sacrifice
    90355,  -- Ancient Hysteria
    90361,  -- Spirit Mend
    126393, -- Eternal Guardian
    159931, -- Gift of Chi-Ji
    159953, -- Eternal Guardian (alt)
    264667, -- Primal Rage
    264735, -- Survival of the Fittest
}

local petAbilityNameToDemon = {}
local petAbilityIDToDemon = {}
local signatureSpellsBuilt = false
local signatureSpellsRetryCount = 0
local signatureSpellsNextRetry = 0
local nonOffensivePetSpellIDs = {}
local nonOffensivePetSpellNames = {}
local nonOffensiveSpellsBuilt = false
local fallbackCCSpellIDs = {}
local fallbackCCSpellNames = {}
local fallbackCCSpellsBuilt = false
local fallbackCCSpellsRetryCount = 0
local fallbackCCSpellsNextRetry = 0
local fallbackCCSpellsLastResolved = 0
local cachedPhaseShiftName = nil
local cachedDemonGUID = nil
local cachedDemonKey = nil
local lastEvalTime = nil
local lastEvalBarAttackActive = false
local lastEvalBarAttackSafe = false

function PS.ClearDemonKeyCache()
    cachedDemonGUID = nil
    cachedDemonKey = nil
    lastEvalTime = nil
end

local cachedLowHealthThreshold = nil
local cachedOverlayCurve = nil
local cachedBeaconAlphaCurves = {}

local function IsSafeValue(val)
    if issecretvalue and issecretvalue(val) then
        return false
    end
    if canaccessvalue and not canaccessvalue(val) then
        return false
    end
    return true
end

PS.IsSafeValue = IsSafeValue

local function EnsureSecretLowHealthCurves(threshold, baseAlpha)
    if not (UnitHealthPercent and C_CurveUtil and C_CurveUtil.CreateCurve
        and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step) then
        return nil, nil
    end

    local alphaKey = math.floor(((tonumber(baseAlpha) or 1.0) * 1000) + 0.5)
    if cachedLowHealthThreshold ~= threshold then
        cachedLowHealthThreshold = threshold
        cachedOverlayCurve = nil
        cachedBeaconAlphaCurves = {}
    end

    local frac = threshold / 100
    if not cachedOverlayCurve then
        local okOverlay, oc = pcall(function()
            local c = C_CurveUtil.CreateCurve()
            c:SetType(Enum.LuaCurveType.Step)
            c:AddPoint(0.0, 1.0)
            c:AddPoint(frac, 0.0)
            return c
        end)
        if not okOverlay or not oc then
            return nil, nil
        end
        cachedOverlayCurve = oc
    end

    local alphaCurve = cachedBeaconAlphaCurves[alphaKey]
    if not alphaCurve then
        local okAlpha, ac = pcall(function()
            local c = C_CurveUtil.CreateCurve()
            c:SetType(Enum.LuaCurveType.Step)
            c:AddPoint(0.0, 1.0)
            c:AddPoint(frac, baseAlpha)
            return c
        end)
        if not okAlpha or not ac then
            return nil, nil
        end
        cachedBeaconAlphaCurves[alphaKey] = ac
        alphaCurve = ac
    end

    return cachedOverlayCurve, alphaCurve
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

    local now = GetTime and GetTime() or 0
    if signatureSpellsRetryCount > 0 and now < signatureSpellsNextRetry then
        return
    end

    local total = 0
    local resolved = 0
    for demonKey, spellIDs in pairs(PET_SIGNATURE_SPELLS) do
        for i = 1, #spellIDs do
            total = total + 1
            local spellID = spellIDs[i]
            petAbilityIDToDemon[spellID] = demonKey
            local spellName = GetSpellNameSafe(spellID)
            if spellName and spellName ~= "" then
                petAbilityNameToDemon[spellName] = demonKey
                resolved = resolved + 1
            end
        end
    end

    if resolved >= total or (resolved > 0 and signatureSpellsRetryCount >= 1) then
        signatureSpellsBuilt = true
    else
        signatureSpellsRetryCount = signatureSpellsRetryCount + 1
        signatureSpellsNextRetry = now + 2.0
        if signatureSpellsRetryCount >= 5 then
            signatureSpellsBuilt = true
        end
    end
end

local function BuildNonOffensivePetSpellLookup()
    if nonOffensiveSpellsBuilt then
        return
    end
    nonOffensiveSpellsBuilt = true

    for i = 1, #NON_OFFENSIVE_PET_SPELL_IDS do
        local spellID = NON_OFFENSIVE_PET_SPELL_IDS[i]
        nonOffensivePetSpellIDs[spellID] = true
        local spellName = GetSpellNameSafe(spellID)
        if spellName and spellName ~= "" then
            nonOffensivePetSpellNames[spellName] = true
        end
    end
end

local function IsNonOffensivePetSpell(spellName, spellID)
    BuildNonOffensivePetSpellLookup()
    if IsSafeValue(spellID) and spellID and nonOffensivePetSpellIDs[spellID] then
        return true
    end
    if IsSafeValue(spellName) and nonOffensivePetSpellNames[spellName] then
        return true
    end
    return false
end

local function BuildFallbackCCSpellLookup()
    if fallbackCCSpellsBuilt then
        return
    end

    local now = GetTime and GetTime() or 0
    if fallbackCCSpellsRetryCount > 0 and now < fallbackCCSpellsNextRetry then
        return
    end

    local total = #FALLBACK_CC_SPELL_IDS
    local resolved = 0
    for i = 1, total do
        local spellID = FALLBACK_CC_SPELL_IDS[i]
        fallbackCCSpellIDs[spellID] = true
        local spellName = GetSpellNameSafe(spellID)
        if IsSafeValue(spellName) and type(spellName) == "string" and spellName ~= "" then
            fallbackCCSpellNames[spellName] = true
            resolved = resolved + 1
        end
    end

    if resolved >= total or (resolved > 0 and fallbackCCSpellsRetryCount >= 1 and resolved == fallbackCCSpellsLastResolved) then
        fallbackCCSpellsBuilt = true
    else
        fallbackCCSpellsLastResolved = resolved
        fallbackCCSpellsRetryCount = fallbackCCSpellsRetryCount + 1
        fallbackCCSpellsNextRetry = now + 2.0
        if fallbackCCSpellsRetryCount >= 5 then
            fallbackCCSpellsBuilt = true
        end
    end
end

local function IsFallbackCCSpell(spellName, spellID)
    BuildFallbackCCSpellLookup()
    if IsSafeValue(spellID) and spellID and fallbackCCSpellIDs[spellID] then
        return true
    end
    if IsSafeValue(spellName) and type(spellName) == "string" and fallbackCCSpellNames[spellName] then
        return true
    end
    return false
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

PS.ClampStep = ClampStep
PS.ClampChannel = ClampChannel
PS.CopyColor = CopyColor

function PS.FormatColorHex(color)
    local c = color or PS.GetClassNormalColor()
    local r = math.floor(ClampChannel(c.r, 1) * 255 + 0.5)
    local g = math.floor(ClampChannel(c.g, 1) * 255 + 0.5)
    local b = math.floor(ClampChannel(c.b, 1) * 255 + 0.5)
    return string.format("|cff%02x%02x%02x", r, g, b)
end

function PS.FormatColorCode(color)
    local c = color or PS.GetClassNormalColor()
    local r = math.floor(ClampChannel(c.r, 1) * 255 + 0.5)
    local g = math.floor(ClampChannel(c.g, 1) * 255 + 0.5)
    local b = math.floor(ClampChannel(c.b, 1) * 255 + 0.5)
    return string.format("#%02X%02X%02X", r, g, b)
end

function PS.GetBadgeIconPath(badgeKey)
    return PS.BADGE_ICONS[badgeKey]
end

local function LinearizeSRGB(channel)
    local c = ClampChannel(channel, 0)
    if c <= 0.04045 then
        return c / 12.92
    end
    return ((c + 0.055) / 1.055) ^ 2.4
end

function PS.GetBadgeIconColor(fillColor)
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

function PS.GetPlayerClass()
    local _, classFile = UnitClass("player")
    return classFile
end

function PS.IsSupportedClass(classFile)
    local cls = classFile or PS.playerClass or PS.GetPlayerClass()
    return cls ~= nil and PS.SUPPORTED_CLASSES[cls] == true
end

function PS.GetClassConfig(classFile)
    local cls = classFile or PS.playerClass or PS.GetPlayerClass()
    return CLASS_CONFIG[cls] or CLASS_CONFIG.WARLOCK
end

function PS.GetClassNormalColor(classFile)
    local cfg = PS.GetClassConfig(classFile)
    return cfg.normalColor or PS.WARLOCK_DEFAULT_NORMAL_COLOR
end

function PS.HasActivePet()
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

function PS.DetectActiveDemonKey()
    local exists = UnitExists("pet")
    if not IsSafeValue(exists) or not exists then
        cachedDemonGUID = nil
        cachedDemonKey = nil
        return "imp"
    end

    local petGUID = nil
    if UnitGUID then
        local okGUID, guid = pcall(UnitGUID, "pet")
        if okGUID and IsSafeValue(guid) and type(guid) == "string" and guid ~= "" then
            petGUID = guid
            if petGUID == cachedDemonGUID and cachedDemonKey ~= nil then
                return cachedDemonKey
            end
        end
    end

    local result = nil
    local family = UnitCreatureFamily("pet")
    if IsSafeValue(family) and type(family) == "string" and family ~= "" then
        result = FAMILY_TO_DEMON[string.lower(family)]
    end

    if not result then
        BuildSignatureSpellLookup()

        local numSlots = NUM_PET_ACTION_SLOTS or 10
        for i = 1, numSlots do
            local name, _, isToken, _, _, _, spellID = GetPetActionInfo(i)
            if IsSafeValue(spellID) and spellID and petAbilityIDToDemon[spellID] then
                result = petAbilityIDToDemon[spellID]
                break
            end
            if IsSafeValue(name) and IsSafeValue(isToken) and name and not isToken and petAbilityNameToDemon[name] then
                result = petAbilityNameToDemon[name]
                break
            end
        end
    end

    if not result then
        result = "enslaved"
    end
    if petGUID then
        cachedDemonGUID = petGUID
        cachedDemonKey = result
    end
    return result
end

function PS.GetStaticIconInfo(classFile)
    local cls = classFile or PS.playerClass or PS.GetPlayerClass() or "WARLOCK"
    local cfg = PS.GetClassConfig(cls)
    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]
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
    return CLASS_CREST_TEXTURE, cfg.staticIconFallbackCoords
end

function PS.GetBeaconIconInfo(forPreview)
    local style = PS.db and PS.db.iconStyle or PS.ICON_STYLE_PET
    local classFile = PS.playerClass or PS.GetPlayerClass() or "WARLOCK"

    if style == PS.ICON_STYLE_STATIC then
        return PS.GetStaticIconInfo(classFile)
    end

    local exists = UnitExists("pet")
    local hasPet = IsSafeValue(exists) and exists

    if classFile == "HUNTER" then
        if hasPet and GetPetIcon then
            local ok, petIcon = pcall(GetPetIcon)
            if ok and IsSafeValue(petIcon) and petIcon and petIcon ~= "" then
                return petIcon, ICON_CROP_DEFAULT
            end
        end
        return GetSpellTextureSafe(HUNTER_FALLBACK_ICON.spellID, HUNTER_FALLBACK_ICON.fallback), ICON_CROP_DEFAULT
    end

    local demonKey = (forPreview and not hasPet) and "imp" or PS.DetectActiveDemonKey()
    local info = DEMON_ICONS[demonKey] or DEMON_ICONS.enslaved
    return GetSpellTextureSafe(info.spellID, info.fallback), ICON_CROP_DEFAULT
end

local function ReadPetActionBarSnapshot()
    local exists = UnitExists("pet")
    if not IsSafeValue(exists) or not exists then
        return nil, false, false, false
    end
    local numSlots = NUM_PET_ACTION_SLOTS or 10
    local foundSafeStanceToken = false
    local hadSecretStance = false
    local matchedStance = nil
    local attackActive = false
    local attackSafe = false
    for i = 1, numSlots do
        local name, _, isToken, isActive = GetPetActionInfo(i)
        if IsSafeValue(isToken) and IsSafeValue(name) and isToken then
            if name == "PET_ACTION_ATTACK" then
                if IsSafeValue(isActive) then
                    attackSafe = true
                    if isActive == true or isActive == 1 then
                        attackActive = true
                    end
                end
            elseif matchedStance == nil then
                if name == "PET_MODE_PASSIVE" then
                    if IsSafeValue(isActive) then
                        foundSafeStanceToken = true
                        if isActive == true or isActive == 1 then
                            matchedStance = PS.STANCES.PASSIVE
                        end
                    else
                        hadSecretStance = true
                    end
                elseif name == "PET_MODE_DEFENSIVE" or name == "PET_MODE_DEFENSIVEASSIST" then
                    if IsSafeValue(isActive) then
                        foundSafeStanceToken = true
                        if isActive == true or isActive == 1 then
                            matchedStance = PS.STANCES.DEFENSIVE
                        end
                    else
                        hadSecretStance = true
                    end
                elseif name == "PET_MODE_ASSIST" or name == "PET_MODE_AGGRESSIVE" then
                    if IsSafeValue(isActive) then
                        foundSafeStanceToken = true
                        if isActive == true or isActive == 1 then
                            matchedStance = PS.STANCES.ASSIST
                        end
                    else
                        hadSecretStance = true
                    end
                end
            end
        end
    end
    if matchedStance ~= nil then
        return matchedStance, true, attackActive, attackSafe
    end
    if foundSafeStanceToken and not hadSecretStance then
        return PS.STANCES.ASSIST, true, attackActive, attackSafe
    end
    return nil, false, attackActive, attackSafe
end

function PS.IsPetPassive()
    local stance = ReadPetActionBarSnapshot()
    return stance == PS.STANCES.PASSIVE
end

function PS.IsPetDefensive()
    local stance = ReadPetActionBarSnapshot()
    return stance == PS.STANCES.DEFENSIVE
end

function PS.IsPlayerMounted()
    if IsMounted then
        local ok, mounted = pcall(IsMounted)
        if ok and IsSafeValue(mounted) and mounted then
            return true
        end
    end
    if UnitOnTaxi then
        local ok, onTaxi = pcall(UnitOnTaxi, "player")
        if ok and IsSafeValue(onTaxi) and onTaxi then
            return true
        end
    end
    return false
end

function PS.SyncMountedPetState(preLiveStance, preFoundToken)
    local isMounted = PS.IsPlayerMounted()
    local now = GetTime and GetTime() or 0
    local remembered = PS.lastUnmountedStance or PS.STANCES.ASSIST

    if isMounted then
        PS.wasMounted = true
        PS.dismountSettleUntil = nil
        return true, remembered
    end

    if PS.wasMounted then
        PS.wasMounted = false
        if PS.lastUnmountedStance ~= nil then
            PS.dismountSettleUntil = now + PS.DISMOUNT_SETTLE_SECONDS
        else
            PS.dismountSettleUntil = nil
        end
    end

    if not PS.HasActivePet() then
        return false, remembered
    end

    local liveStance, foundToken
    if preFoundToken ~= nil then
        liveStance, foundToken = preLiveStance, preFoundToken
    else
        liveStance, foundToken = ReadPetActionBarSnapshot()
    end

    -- Hold remembered pre-mount stance briefly after dismounting until the pet bar restores
    if PS.dismountSettleUntil then
        if foundToken and liveStance == PS.lastUnmountedStance then
            PS.dismountSettleUntil = nil
        elseif now < PS.dismountSettleUntil then
            return false, remembered
        else
            PS.dismountSettleUntil = nil
        end
    end

    if foundToken and liveStance then
        if PS.SetLastUnmountedStance then
            PS.SetLastUnmountedStance(liveStance)
        else
            PS.lastUnmountedStance = liveStance
            PS.lastUnmountedPassive = (liveStance == PS.STANCES.PASSIVE)
        end
        return false, liveStance
    end

    if PS.lastUnmountedStance ~= nil then
        return false, PS.lastUnmountedStance
    end
    return false, liveStance or PS.STANCES.ASSIST
end

function PS.GetEffectivePetStance()
    local _, stance = PS.SyncMountedPetState()
    return stance
end

function PS.GetEffectivePetPassive()
    local _, stance = PS.SyncMountedPetState()
    return stance == PS.STANCES.PASSIVE
end

function PS.GetUnitLowHealthState(unit)
    local targetUnit = unit or "pet"
    local threshold = PS.db and PS.db.lowHealthThreshold or PS.DEFAULTS.lowHealthThreshold
    if threshold <= 0 then
        return false, false
    end
    local okExists, exists = pcall(UnitExists, targetUnit)
    if not okExists or not IsSafeValue(exists) or not exists then
        return false, false
    end

    local okMax, maxHP = pcall(UnitHealthMax, targetUnit)
    local okHP, hp = pcall(UnitHealth, targetUnit)
    if not okMax or not okHP then
        return false, false
    end
    if not IsSafeValue(maxHP) or not IsSafeValue(hp) then
        return false, true
    end

    if type(maxHP) ~= "number" or maxHP <= 0 or type(hp) ~= "number" or hp <= 0 then
        return false, false
    end
    return ((hp / maxHP) * 100) < threshold, false
end

function PS.GetPetLowHealthState()
    return PS.GetUnitLowHealthState("pet")
end

function PS.IsPetLowHealth()
    local isLow = PS.GetPetLowHealthState()
    return isLow
end

function PS.EvaluateSecretLowHealthAlphas(baseAlpha, unit)
    local targetUnit = unit or "pet"
    local threshold = PS.db and PS.db.lowHealthThreshold or PS.DEFAULTS.lowHealthThreshold
    if threshold <= 0 then
        return false, nil, nil
    end

    local overlayCurve, alphaCurve = EnsureSecretLowHealthCurves(threshold, baseAlpha)
    if not overlayCurve or not alphaCurve then
        return false, nil, nil
    end

    local ok1, overlayAlpha = pcall(UnitHealthPercent, targetUnit, false, overlayCurve)
    if not ok1 or (IsSafeValue(overlayAlpha) and overlayAlpha == nil) then
        return false, nil, nil
    end

    local ok2, beaconAlpha = pcall(UnitHealthPercent, targetUnit, false, alphaCurve)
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

function PS.IsPetOutOfRange()
    if not PS.HasActivePet() then
        return false
    end

    -- Out of combat: use ~28 yd follow interaction check
    if not InCombatLockdown() and CheckInteractDistance then
        local ok, inRange = pcall(CheckInteractDistance, "pet", 4)
        if ok and IsSafeValue(inRange) and inRange ~= nil then
            return not inRange
        end
    end

    -- In combat (or if CheckInteractDistance returned nil): use known friendly class spell range
    local rangeSpells = PS.GetClassConfig().combatRangeSpells
    if rangeSpells then
        for i = 1, #rangeSpells do
            local spellID = rangeSpells[i]
            if IsSpellKnownSafe(spellID) then
                local inRange = IsSpellInRangeOfPet(spellID)
                if inRange ~= nil then
                    return not inRange
                end
            end
        end
    end

    -- Final fallback when no friendly pet spell is known yet
    if UnitInRange then
        local ok, inRange, checkedRange = pcall(UnitInRange, "pet")
        if ok and IsSafeValue(checkedRange) and IsSafeValue(inRange) and checkedRange then
            return not inRange
        end
    end

    return false
end

function PS.IsPlayerInCombat()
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

function PS.IsPetOrPlayerInCombat()
    if PS.IsPlayerInCombat() then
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

local function GetUnitTargetHostility(unit)
    local targetToken = (unit == "pet") and "pettarget" or (unit .. "target")
    local okExists, hasTarget = pcall(UnitExists, targetToken)
    if not okExists or not IsSafeValue(hasTarget) then
        return "UNKNOWN", false
    end
    if not hasTarget then
        return "NONE", true
    end

    local okDead, targetDead = pcall(UnitIsDeadOrGhost, targetToken)
    if okDead and IsSafeValue(targetDead) and targetDead then
        return "NONE", true
    end

    if UnitCanAttack then
        local okAtk, canAttack = pcall(UnitCanAttack, unit, targetToken)
        if okAtk and IsSafeValue(canAttack) then
            return (canAttack == true) and "HOSTILE" or "FRIENDLY", true
        end
    end

    if UnitIsEnemy then
        local okEnemy, isEnemy = pcall(UnitIsEnemy, "player", targetToken)
        if okEnemy and IsSafeValue(isEnemy) then
            return (isEnemy == true) and "HOSTILE" or "FRIENDLY", true
        end
    end

    return "UNKNOWN_TARGET", false
end

local function IsUnitCastingOffensiveSpell(unit)
    if UnitCastingInfo then
        local ok, spellName, _, _, _, _, _, _, _, spellID = pcall(UnitCastingInfo, unit)
        if ok and IsSafeValue(spellName) and spellName ~= nil and not IsNonOffensivePetSpell(spellName, spellID) then
            return true
        end
    end
    if UnitChannelInfo then
        local ok, spellName, _, _, _, _, _, _, spellID = pcall(UnitChannelInfo, unit)
        if ok and IsSafeValue(spellName) and spellName ~= nil and not IsNonOffensivePetSpell(spellName, spellID) then
            return true
        end
    end
    return false
end

function PS.IsPetAttacking(preBarAttackActive, preBarAttackSafe)
    if not PS.HasActivePet() then
        return false
    end

    local targetHostility = GetUnitTargetHostility("pet")
    if targetHostility == "HOSTILE" then
        return true
    end
    if targetHostility == "UNKNOWN_TARGET" and PS.IsPetOrPlayerInCombat() then
        return true
    end

    if IsPetAttackActive then
        local ok, attackActive = pcall(IsPetAttackActive)
        if ok and IsSafeValue(attackActive) and attackActive then
            return true
        end
    end

    if preBarAttackSafe ~= nil then
        if preBarAttackActive then
            return true
        end
    else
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
    end

    if targetHostility ~= "FRIENDLY" and PS.IsPetOrPlayerInCombat() then
        if IsUnitCastingOffensiveSpell("pet") then
            return true
        end
    end

    return false
end

function PS.IsUnitAttacking(unit)
    if not IsSafeValue(unit) or type(unit) ~= "string" or unit == "" then
        return false
    end

    local okExists, exists = pcall(UnitExists, unit)
    if not okExists or not IsSafeValue(exists) or not exists then
        return false
    end

    local unitInCombat = false
    if UnitAffectingCombat then
        local okC, unitCombat = pcall(UnitAffectingCombat, unit)
        if okC and IsSafeValue(unitCombat) and unitCombat then
            unitInCombat = true
        end
    end

    local targetHostility = GetUnitTargetHostility(unit)
    if targetHostility == "HOSTILE" then
        return true
    end
    if targetHostility == "UNKNOWN_TARGET" and unitInCombat then
        return true
    end

    if targetHostility ~= "FRIENDLY" and (unitInCombat or PS.IsPlayerInCombat()) then
        if IsUnitCastingOffensiveSpell(unit) then
            return true
        end
    end

    return false
end

function PS.EvaluatePetState()
    local normalOpacity = ((PS.db and PS.db.opacity) or PS.DEFAULTS.opacity) / 100
    local liveStance, foundToken, barAttackActive, barAttackSafe = ReadPetActionBarSnapshot()
    lastEvalTime = GetTime and GetTime() or nil
    lastEvalBarAttackActive = barAttackActive
    lastEvalBarAttackSafe = barAttackSafe

    local isMounted, stance = PS.SyncMountedPetState(liveStance, foundToken)
    local isPassive = (stance == PS.STANCES.PASSIVE)
    local isDefensive = (stance == PS.STANCES.DEFENSIVE)
    local isOutOfRange = PS.IsPetOutOfRange()

    -- 1. Low Health (Highest priority: pulsing + forced 100% opacity, never dimmed by OoR or Mounted)
    local isLowHealth, isHealthSecret = PS.GetPetLowHealthState()
    if isLowHealth then
        return PS.STATES.LOW_HEALTH, PS.GetRingColor(PS.STATES.LOW_HEALTH), 1.0, true, isOutOfRange, false, nil, nil, isMounted, isPassive
    end

    -- Evaluate base state: 2. Attacking > 3. Passive > 4. Defensive > 5. Normal / Assist
    local baseState = PS.STATES.NORMAL
    local basePulse = false
    local baseAlpha = normalOpacity
    if isMounted then
        baseAlpha = math.min(normalOpacity, PS.MOUNTED_ALPHA)
    elseif isOutOfRange then
        baseAlpha = math.min(normalOpacity, PS.OUT_OF_RANGE_ALPHA)
    end

    if PS.IsPetAttacking(barAttackActive, barAttackSafe) then
        baseState = PS.STATES.ATTACKING
    elseif isPassive then
        baseState = PS.STATES.PASSIVE
        if not isMounted and PS.IsPetOrPlayerInCombat() and not PS.IsPetPhaseShifted() then
            basePulse = true
            baseAlpha = 1.0
        end
    elseif isDefensive then
        baseState = PS.STATES.DEFENSIVE
    end

    local baseColor = PS.GetRingColor(baseState)

    if isHealthSecret then
        local useCurve, overlayAlpha, beaconAlpha = PS.EvaluateSecretLowHealthAlphas(baseAlpha)
        if useCurve then
            return baseState, baseColor, baseAlpha, basePulse, isOutOfRange, true, overlayAlpha, beaconAlpha, isMounted, isPassive
        end
    end

    return baseState, baseColor, baseAlpha, basePulse, isOutOfRange, false, nil, nil, isMounted, isPassive
end

function PS.IsPetPhaseShifted()
    if not PS.GetClassConfig().supportsPhaseShift then
        return false
    end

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

function PS.IsUnitCrowdControlled(unit)
    local targetUnit = unit or "pet"
    local okExists, exists = pcall(UnitExists, targetUnit)
    if not okExists or not IsSafeValue(exists) or not exists then
        return false
    end

    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        local okCC, ccAura = pcall(C_UnitAuras.GetAuraDataByIndex, targetUnit, 1, "HARMFUL|CROWD_CONTROL")
        if okCC and ccAura then
            return true
        end

        for i = 1, 40 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, targetUnit, i, "HARMFUL")
            if not ok or not aura then
                break
            end
            if IsFallbackCCSpell(aura.name, aura.spellId) then
                return true
            end
        end
    elseif UnitDebuff then
        for i = 1, 40 do
            local ok, name, _, _, _, _, _, _, _, _, spellID = pcall(UnitDebuff, targetUnit, i)
            if not ok or (IsSafeValue(name) and not name) then
                break
            end
            if IsFallbackCCSpell(name, spellID) then
                return true
            end
        end
    end

    return false
end

function PS.IsPetCrowdControlled()
    return PS.IsUnitCrowdControlled("pet")
end

local function IsPetEngagedInCombat()
    local observedSafeSignal = false

    local targetHostility, targetSafe = GetUnitTargetHostility("pet")
    if targetSafe then
        observedSafeSignal = true
        if targetHostility == "HOSTILE" then
            return true, true
        end
    elseif targetHostility == "UNKNOWN_TARGET" then
        return true, false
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

    local now = GetTime and GetTime() or nil
    if now ~= nil and lastEvalTime == now then
        if lastEvalBarAttackSafe then
            observedSafeSignal = true
            if lastEvalBarAttackActive then
                return true, true
            end
        end
    else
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
    end

    if targetHostility ~= "FRIENDLY" and IsUnitCastingOffensiveSpell("pet") then
        return true, true
    end

    return false, observedSafeSignal
end

function PS.IsPetIdleInCombat(isPassive, isCC)
    if isPassive or isCC or PS.IsPlayerMounted() or not PS.HasActivePet() then
        PS.petIdleSince = nil
        return false
    end

    if not PS.IsPlayerInCombat() then
        PS.petIdleSince = nil
        return false
    end

    if PS.IsPetPhaseShifted() then
        PS.petIdleSince = nil
        return false
    end

    local engaged, canDetermine = IsPetEngagedInCombat()
    if engaged or not canDetermine then
        PS.petIdleSince = nil
        return false
    end

    local now = GetTime and GetTime() or 0
    if not PS.petIdleSince then
        PS.petIdleSince = now
        return false
    end

    return (now - PS.petIdleSince) >= PS.IDLE_GRACE_SECONDS
end

function PS.EvaluatePetBadge(isPassive)
    if not PS.HasActivePet() then
        PS.petIdleSince = nil
        return PS.BADGES.NONE
    end

    local db = PS.db or PS.DEFAULTS
    if not db.showCCBadge and not db.showIdleBadge then
        PS.petIdleSince = nil
        return PS.BADGES.NONE
    end

    if PS.IsPetCrowdControlled() then
        PS.petIdleSince = nil
        if db.showCCBadge then
            return PS.BADGES.CC
        end
        return PS.BADGES.NONE
    end

    if db.showIdleBadge and PS.IsPetIdleInCombat(isPassive, false) then
        return PS.BADGES.IDLE
    end

    return PS.BADGES.NONE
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

function PS.DetectEllesmereUI()
    local npLoaded = IsAddOnLoadedSafe("EllesmereUINameplates")
    local uiLoaded = IsAddOnLoadedSafe("EllesmereUI")
    local uiInstalled = npLoaded or uiLoaded
        or DoesAddOnExistSafe("EllesmereUINameplates")
        or DoesAddOnExistSafe("EllesmereUI")

    PS.ellesmereNameplatesLoaded = npLoaded
    PS.ellesmereUIInstalled = uiInstalled
    return npLoaded, uiInstalled
end

function PS.GetFriendlyNameplateStatus()
    local euiNP = PS.DetectEllesmereUI()
    local fallbackOn = (PS.db == nil) or (PS.db.fallbackEnabled ~= false)
    local friendsOn = GetOptionalCVarBool("nameplateShowFriends")
    if friendsOn == nil then
        friendsOn = GetOptionalCVarBool("nameplateShowFriendlyPlayers")
    end
    if friendsOn == false then
        if fallbackOn then
            if euiNP then
                return "DISABLED", "|cffffa834Friendly Nameplates: Disabled|r — Using static fallback. Enable (Shift+V) in WoW Options or EllesmereUI (/eui) for 3D tracking."
            end
            return "DISABLED", "|cffffa834Friendly Nameplates: Disabled|r — Using static fallback. Enable Friendly Nameplates (Shift+V) in WoW Options for 3D tracking."
        end
        if euiNP then
            return "DISABLED", "|cffffa834Friendly Nameplates: Disabled|r — Enable Friendly Nameplates (Shift+V) in WoW Options or EllesmereUI (/eui) to display the beacon."
        end
        return "DISABLED", "|cffffa834Friendly Nameplates: Disabled|r — Enable Friendly Nameplates (Shift+V) in WoW Options to display the beacon."
    end

    local petsOn = GetOptionalCVarBool("nameplateShowFriendlyPets")
    local minionsOn = GetOptionalCVarBool("nameplateShowFriendlyMinions")
    if petsOn == false or (petsOn == nil and minionsOn == false) then
        if fallbackOn then
            if euiNP then
                return "MINIONS_DISABLED", "|cffffa834Friendly Pet Nameplates: Disabled|r — Using static fallback. Enable Friendly Pet Nameplates in EllesmereUI (/eui) or WoW Options for 3D tracking."
            end
            return "MINIONS_DISABLED", "|cffffa834Friendly Pet Nameplates: Disabled|r — Using static fallback. Enable Friendly Minion/Pet Nameplates in WoW Options for 3D tracking."
        end
        if euiNP then
            return "MINIONS_DISABLED", "|cffffa834Friendly Pet Nameplates: Disabled|r — Enable Show Friendly Pet Nameplates in EllesmereUI (/eui) or WoW Options."
        end
        return "MINIONS_DISABLED", "|cffffa834Friendly Pet Nameplates: Disabled|r — Enable Friendly Minion/Pet Nameplates in WoW Options to display the beacon."
    end

    if PS.petPlateForbidden then
        if fallbackOn then
            return "FORBIDDEN", "|cff4dff79Instance Fallback Active:|r Friendly nameplates are restricted in this instance; displaying beacon at static position."
        end
        return "FORBIDDEN", "|cffffa834Instance Restriction:|r Friendly nameplates are restricted by the client in this instance."
    end

    local extraMode = (PS.db and PS.db.extraPetsMode) or PS.DEFAULTS.extraPetsMode
    if extraMode == PS.EXTRA_PETS_BEACON then
        local guardiansOn = GetOptionalCVarBool("nameplateShowFriendlyGuardians")
        local guardiansOff = (guardiansOn == false)
        local minionsOff = (minionsOn == false)
        if guardiansOff or minionsOff then
            local missingLabel
            if guardiansOff and minionsOff then
                missingLabel = "Friendly Guardian & Minion Nameplates"
            elseif guardiansOff then
                missingLabel = "Friendly Guardian Nameplates"
            else
                missingLabel = "Friendly Minion Nameplates"
            end
            if euiNP then
                return "GUARDIANS_DISABLED", "|cff4dff79Primary Pet: Active|r — |cffffa834" .. missingLabel .. ": Disabled|r. Enable in EllesmereUI (/eui) or WoW Options for secondary pet beacons."
            end
            return "GUARDIANS_DISABLED", "|cff4dff79Primary Pet: Active|r — |cffffa834" .. missingLabel .. ": Disabled|r. Enable in WoW Options for secondary pet beacons."
        end
    end

    local hidePet = PS.db and PS.db.hidePetNameplate
    if euiNP then
        if hidePet then
            return "ACTIVE", "|cff4dff79Friendly Nameplates: Active|r — EllesmereUI Nameplates detected (own pet plate hidden)."
        end
        return "ACTIVE", "|cff4dff79Friendly Nameplates: Active|r — EllesmereUI Nameplates detected."
    end

    if hidePet then
        return "ACTIVE", "|cff4dff79Friendly Nameplates: Active|r — Own pet nameplate hidden; showing PetSigil only."
    end
    local petNoun = PS.GetClassConfig().petNoun or "pet"
    return "ACTIVE", "|cff4dff79Friendly Nameplates: Active|r — Beacon will appear above your active " .. petNoun .. "."
end
