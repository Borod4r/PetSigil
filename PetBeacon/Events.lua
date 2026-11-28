-- PetBeacon: Class gate (Warlock & Hunter), event dispatch, range ticker, and /pb slash commands
local _, PB = ...

local TICK_INTERVAL = 0.15

local eventFrame = CreateFrame("Frame")
local pollTicker = nil

local function StopTicker()
    if pollTicker then
        pollTicker:Cancel()
        pollTicker = nil
    end
end

local function SyncTickerState()
    if PB.isSupportedClass and PB.db and PB.db.enabled and PB.HasActivePet() then
        if not pollTicker then
            pollTicker = C_Timer.NewTicker(TICK_INTERVAL, function()
                PB.SyncMountedPetState()
                PB.RefreshBeacon(false)
                if PB.previewEnabled then
                    PB.RefreshPreview()
                end
            end)
        end
    else
        StopTicker()
    end
end

PB.SyncTickerState = SyncTickerState

local function SchedulePetRefresh(forceLayout)
    PB.SyncMountedPetState()
    PB.RefreshBeacon(forceLayout)
    SyncTickerState()
    if PB.previewEnabled then
        PB.RefreshPreview()
    end
end

local function RegisterSlashCommands()
    SLASH_PETBEACON1 = "/pb"
    SLASH_PETBEACON2 = "/petbeacon"
    SlashCmdList["PETBEACON"] = function(msg)
        local cmd = string.lower(string.match(msg or "", "^%s*(%S*)") or "")
        if cmd == "" then
            PB.OpenOptions()
            return
        end

        if not PB.isSupportedClass then
            print(PB.PREFIX .. ": Active on Warlock and Hunter characters only.")
            return
        end

        if cmd == "unlock" then
            local enabledNow = false
            if PB.db and not PB.db.fallbackEnabled then
                PB.SetSetting("fallbackEnabled", true)
                enabledNow = true
            end
            PB.SetFallbackLocked(false)
            if enabledNow then
                print(PB.PREFIX .. ": Static fallback enabled & unlocked. Drag the mover, then Right-Click it or run /pb lock.")
            else
                print(PB.PREFIX .. ": Static fallback position unlocked. Drag the mover, then Right-Click it or run /pb lock.")
            end
        elseif cmd == "lock" then
            PB.SetFallbackLocked(true)
            print(PB.PREFIX .. ": Static fallback position locked.")
        elseif cmd == "resetpos" then
            PB.ResetFallbackPosition()
            print(PB.PREFIX .. ": Static fallback position reset to default.")
        elseif cmd == "status" then
            if PB.GetBeaconDebugSummary then
                print(PB.PREFIX .. ": " .. PB.GetBeaconDebugSummary())
            end
        else
            print(PB.PREFIX .. ": Commands — /pb (Options), /pb unlock, /pb lock, /pb resetpos")
        end
    end
end

local function RegisterOptionalEvent(eventName)
    pcall(eventFrame.RegisterEvent, eventFrame, eventName)
end

local function RegisterPetEvents()
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("UNIT_PET")
    eventFrame:RegisterEvent("UNIT_HEALTH")
    eventFrame:RegisterEvent("UNIT_MAXHEALTH")
    eventFrame:RegisterEvent("UNIT_FLAGS")
    eventFrame:RegisterEvent("UNIT_AURA")
    eventFrame:RegisterEvent("UNIT_TARGET")
    eventFrame:RegisterEvent("PET_BAR_UPDATE")
    eventFrame:RegisterEvent("PET_UI_UPDATE")
    RegisterOptionalEvent("PET_ATTACK_START")
    RegisterOptionalEvent("PET_ATTACK_STOP")
    eventFrame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
    eventFrame:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
    eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
    eventFrame:RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
    eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    eventFrame:RegisterEvent("CVAR_UPDATE")
end

eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" then
        PB.playerClass = PB.GetPlayerClass()
        PB.isSupportedClass = PB.IsSupportedClass()
        RegisterSlashCommands()

        -- Stay completely dormant on unsupported classes
        if not PB.isSupportedClass then
            eventFrame:UnregisterAllEvents()
            return
        end

        PB.InitDB()
        PB.DetectEllesmereUI()
        PB.InstallNamePlateDriverHooks()
        PB.InitOptions()
        PB.SyncFallbackMover()
        RegisterPetEvents()
        SchedulePetRefresh(true)
        C_Timer.After(0.10, function()
            SchedulePetRefresh(true)
            PB.SyncFallbackMover()
        end)
        return
    end

    if not PB.isSupportedClass then
        return
    end

    if event == "UNIT_PET" then
        if PB.IsSafeValue(arg1) and arg1 == "player" then
            PB.petPlateUnit = nil
            PB.petIdleSince = nil
            SchedulePetRefresh(true)
            C_Timer.After(0.05, function()
                SchedulePetRefresh(true)
            end)
        end
    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" or event == "UNIT_FLAGS"
        or event == "UNIT_AURA" or event == "UNIT_TARGET" then
        if PB.IsSafeValue(arg1) and arg1 == "pet" then
            SchedulePetRefresh(false)
        end
    elseif event == "PET_BAR_UPDATE" or event == "PET_UI_UPDATE"
        or event == "PET_ATTACK_START" or event == "PET_ATTACK_STOP" then
        SchedulePetRefresh(false)
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        if PB.IsSafeValue(arg1) and arg1 then
            local ok, isPet = pcall(UnitIsUnit, arg1, "pet")
            if ok and ((PB.IsSafeValue(isPet) and isPet) or not PB.IsSafeValue(isPet)) then
                if PB.IsSafeValue(isPet) and isPet then
                    PB.petPlateUnit = arg1
                end
                SchedulePetRefresh(true)
                -- Catch addon child frames (e.g. EllesmereUINameplates FriendlyFrame / overlay)
                -- attached by handlers that run after PetBeacon on the same event
                C_Timer.After(0, function()
                    PB.RefreshBeacon(false)
                end)
                if PB.RefreshStatusNote then
                    PB.RefreshStatusNote()
                end
            end
        end
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        if PB.IsSafeValue(arg1) and arg1 then
            local isTracked = (arg1 == PB.petPlateUnit)
            if not isTracked then
                local ok, isPet = pcall(UnitIsUnit, arg1, "pet")
                if ok and ((PB.IsSafeValue(isPet) and isPet) or not PB.IsSafeValue(isPet)) then
                    isTracked = true
                end
            end
            if isTracked then
                PB.CaptureWorldBeaconPosition()
                if arg1 == PB.petPlateUnit then
                    PB.petPlateUnit = nil
                end
                PB.RestorePetNamePlate()
                SchedulePetRefresh(false)
            end
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        if PB.db and PB.db.enabled and PB.db.hidePetNameplate and PB.HasActivePet() then
            PB.RefreshBeacon(false)
            -- EllesmereUINameplates runs a C_Timer.After(0) name-only overlay pass on target change
            C_Timer.After(0, function()
                PB.RefreshBeacon(false)
            end)
        end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
        PB.petPlateUnit = nil
        PB.petIdleSince = nil
        if event == "PLAYER_ENTERING_WORLD" then
            PB.ClearWorldPositionHistory()
            if PB.ResetBeaconTransitionTracking then
                PB.ResetBeaconTransitionTracking()
            end
        end
        SchedulePetRefresh(true)
        C_Timer.After(0.10, function()
            SchedulePetRefresh(true)
            PB.SyncFallbackMover()
            if PB.RefreshStatusNote then
                PB.RefreshStatusNote()
            end
        end)
        if event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
            C_Timer.After((PB.DISMOUNT_SETTLE_SECONDS or 0.25) + 0.05, function()
                SchedulePetRefresh(false)
            end)
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        SchedulePetRefresh(false)
    elseif event == "PLAYER_REGEN_ENABLED" then
        PB.petIdleSince = nil
        SchedulePetRefresh(false)
    elseif event == "CVAR_UPDATE" then
        if type(arg1) == "string" and string.find(string.lower(arg1), "nameplate", 1, true) then
            SchedulePetRefresh(true)
            if PB.RefreshStatusNote then
                PB.RefreshStatusNote()
            end
        end
    end
end)
