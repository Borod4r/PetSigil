-- PetSigil: Class gate (Warlock & Hunter), event dispatch, range ticker, and /psi slash commands
local _, PS = ...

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
    local hasWork = PS.HasActivePet() or (PS.HasActiveSecondaryPets and PS.HasActiveSecondaryPets())
    if PS.isSupportedClass and PS.db and PS.db.enabled and hasWork then
        if not pollTicker then
            pollTicker = C_Timer.NewTicker(TICK_INTERVAL, function()
                PS.SyncMountedPetState()
                PS.RefreshBeacon(false)
                if PS.previewEnabled then
                    PS.RefreshPreview()
                end
            end)
        end
    else
        StopTicker()
    end
end

PS.SyncTickerState = SyncTickerState

local function SchedulePetRefresh(forceLayout)
    PS.SyncMountedPetState()
    PS.RefreshBeacon(forceLayout)
    SyncTickerState()
    if PS.previewEnabled then
        PS.RefreshPreview()
    end
end

local function SchedulePrimaryPetRefresh(forceLayout)
    PS.SyncMountedPetState()
    PS.RefreshPrimaryBeacon(forceLayout)
    SyncTickerState()
    if PS.previewEnabled then
        PS.RefreshPreview()
    end
end

local function RegisterSlashCommands()
    SLASH_PETSIGIL1 = "/psi"
    SLASH_PETSIGIL2 = "/petsigil"
    SlashCmdList["PETSIGIL"] = function(msg)
        local cmd = string.lower(string.match(msg or "", "^%s*(%S*)") or "")
        if cmd == "" then
            PS.OpenOptions()
            return
        end

        if not PS.isSupportedClass then
            print(PS.PREFIX .. ": Active on Warlock and Hunter characters only.")
            return
        end

        if cmd == "unlock" then
            local enabledNow = false
            if PS.db and not PS.db.fallbackEnabled then
                PS.SetSetting("fallbackEnabled", true)
                enabledNow = true
            end
            PS.SetFallbackLocked(false)
            if enabledNow then
                print(PS.PREFIX .. ": Static fallback enabled & unlocked. Drag the mover, then Right-Click it or run /psi lock.")
            else
                print(PS.PREFIX .. ": Static fallback position unlocked. Drag the mover, then Right-Click it or run /psi lock.")
            end
        elseif cmd == "lock" then
            PS.SetFallbackLocked(true)
            print(PS.PREFIX .. ": Static fallback position locked.")
        elseif cmd == "resetpos" then
            PS.ResetFallbackPosition()
            print(PS.PREFIX .. ": Static fallback position reset to default.")
        elseif cmd == "status" then
            if PS.GetBeaconDebugSummary then
                print(PS.PREFIX .. ": " .. PS.GetBeaconDebugSummary())
            end
        else
            print(PS.PREFIX .. ": Commands — /psi (Options), /psi unlock, /psi lock, /psi resetpos")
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
    RegisterOptionalEvent("UNIT_PORTRAIT_UPDATE")
    RegisterOptionalEvent("UNIT_MODEL_CHANGED")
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
        PS.playerClass = PS.GetPlayerClass()
        PS.isSupportedClass = PS.IsSupportedClass()
        RegisterSlashCommands()

        -- Stay completely dormant on unsupported classes
        if not PS.isSupportedClass then
            eventFrame:UnregisterAllEvents()
            return
        end

        PS.InitDB()
        PS.DetectEllesmereUI()
        PS.InstallNamePlateDriverHooks()
        PS.InitOptions()
        PS.SyncFallbackMover()
        RegisterPetEvents()
        SchedulePetRefresh(true)
        C_Timer.After(0.10, function()
            SchedulePetRefresh(true)
            PS.SyncFallbackMover()
        end)
        return
    end

    if not PS.isSupportedClass then
        return
    end

    if event == "UNIT_PET" then
        if PS.IsSafeValue(arg1) and arg1 == "player" then
            PS.petPlateUnit = nil
            PS.petIdleSince = nil
            SchedulePetRefresh(true)
            C_Timer.After(0.05, function()
                SchedulePetRefresh(true)
            end)
        end
    elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" or event == "UNIT_FLAGS"
        or event == "UNIT_AURA" or event == "UNIT_TARGET" then
        if PS.IsSafeValue(arg1) then
            if arg1 == "pet" then
                SchedulePrimaryPetRefresh(false)
            elseif PS.IsTrackedSecondaryUnit and PS.IsTrackedSecondaryUnit(arg1) then
                PS.RefreshSecondaryUnit(arg1)
            end
        end
    elseif event == "UNIT_PORTRAIT_UPDATE" or event == "UNIT_MODEL_CHANGED" then
        if PS.IsSafeValue(arg1) and PS.IsTrackedSecondaryUnit and PS.IsTrackedSecondaryUnit(arg1) then
            PS.RefreshSecondaryPortrait(arg1)
        end
    elseif event == "PET_BAR_UPDATE" or event == "PET_UI_UPDATE"
        or event == "PET_ATTACK_START" or event == "PET_ATTACK_STOP" then
        SchedulePrimaryPetRefresh(false)
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        if PS.IsSafeValue(arg1) and arg1 then
            if PS.IsPrimaryPetNamePlateUnit(arg1) then
                PS.petPlateUnit = arg1
                SchedulePrimaryPetRefresh(true)
                -- Catch addon child frames (e.g. EllesmereUINameplates FriendlyFrame / overlay)
                -- attached by handlers that run after PetSigil on the same event
                C_Timer.After(0, function()
                    PS.RefreshPrimaryBeacon(false)
                end)
                if PS.RefreshStatusNote then
                    PS.RefreshStatusNote()
                end
            elseif PS.db and PS.db.enabled
                and ((PS.db.extraPetsMode or PS.DEFAULTS.extraPetsMode) ~= PS.EXTRA_PETS_IGNORE)
                and PS.IsOwnedSecondaryPetUnit and PS.IsOwnedSecondaryPetUnit(arg1) then
                if PS.OnSecondaryNamePlateAdded then
                    PS.OnSecondaryNamePlateAdded(arg1)
                end
                SyncTickerState()
                -- Catch addon child frames attached after PetSigil on the same event
                C_Timer.After(0, function()
                    if PS.RefreshSecondaryBeacons then
                        PS.RefreshSecondaryBeacons(false)
                    end
                    SyncTickerState()
                end)
            end
        end
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        if PS.IsSafeValue(arg1) and arg1 then
            local isTracked = (arg1 == PS.petPlateUnit) or PS.IsPrimaryPetNamePlateUnit(arg1)
            if isTracked then
                PS.CaptureWorldBeaconPosition()
                if arg1 == PS.petPlateUnit then
                    PS.petPlateUnit = nil
                end
                PS.RestorePetNamePlate()
                SchedulePrimaryPetRefresh(false)
            elseif PS.OnSecondaryNamePlateRemoved then
                PS.OnSecondaryNamePlateRemoved(arg1)
                SyncTickerState()
            end
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        local hasPrimaryHide = PS.db and PS.db.hidePetNameplate and PS.HasActivePet()
        local hasSecondary = PS.HasActiveSecondaryPets and PS.HasActiveSecondaryPets()
        if PS.db and PS.db.enabled and (hasPrimaryHide or hasSecondary) then
            local function RefreshTargetChange()
                if hasPrimaryHide and hasSecondary then
                    PS.RefreshBeacon(false)
                elseif hasPrimaryHide then
                    PS.RefreshPrimaryBeacon(false)
                elseif PS.RefreshSecondaryBeacons then
                    PS.RefreshSecondaryBeacons(false)
                end
            end
            RefreshTargetChange()
            -- EllesmereUINameplates runs a C_Timer.After(0) name-only overlay pass on target change
            C_Timer.After(0, RefreshTargetChange)
        end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_MOUNT_DISPLAY_CHANGED" then
        local isEnteringWorld = (event == "PLAYER_ENTERING_WORLD")
        PS.petPlateUnit = nil
        PS.petIdleSince = nil
        if isEnteringWorld then
            PS.ClearWorldPositionHistory()
            if PS.ResetBeaconTransitionTracking then
                PS.ResetBeaconTransitionTracking()
            end
            if PS.ClearSecondaryBeacons then
                PS.ClearSecondaryBeacons()
            end
            if PS.ClearOwnershipCache then
                PS.ClearOwnershipCache()
            end
            SchedulePetRefresh(true)
        else
            SchedulePrimaryPetRefresh(true)
        end
        C_Timer.After(0.10, function()
            if isEnteringWorld then
                SchedulePetRefresh(true)
            else
                SchedulePrimaryPetRefresh(true)
            end
            PS.SyncFallbackMover()
            if PS.RefreshStatusNote then
                PS.RefreshStatusNote()
            end
        end)
        if not isEnteringWorld then
            C_Timer.After((PS.DISMOUNT_SETTLE_SECONDS or 0.25) + 0.05, function()
                SchedulePrimaryPetRefresh(false)
            end)
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        SchedulePetRefresh(false)
    elseif event == "PLAYER_REGEN_ENABLED" then
        PS.petIdleSince = nil
        SchedulePetRefresh(false)
    elseif event == "CVAR_UPDATE" then
        if type(arg1) == "string" and string.find(string.lower(arg1), "nameplate", 1, true) then
            SchedulePetRefresh(true)
            if PS.RefreshStatusNote then
                PS.RefreshStatusNote()
            end
        end
    end
end)
