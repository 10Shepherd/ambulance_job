-- taken from ND_Core under GPL-3.0 License: https://github.com/ND-Framework/ND_Core/blob/main/client/peds.lua
local data_config = require('data.config')
local alreadyEliminated = false

-- The damage types GTA reports for a vehicle collision. See
-- data/config.lua -> ignoreVehicleCrashInjuries for why these are skipped.
local crashDamageWeapons = {
    [`WEAPON_RAMMED_BY_CAR`] = true,
    [`WEAPON_RUN_OVER_BY_CAR`] = true,
    [`WEAPON_HELI_CRASH`] = true,
}

--- Is this damage a crash that riven-impact-dynamics has already accounted for?
--- Only true while the player is actually inside a vehicle: the same hashes fire when
--- a car hits someone on foot, and that still has to injure them here.
---@param weapon number? the damage type hash from getLastDamagingWeapon
local function isHandledByCrashSystem(weapon)
    if not data_config.ignoreVehicleCrashInjuries then
        return false
    end
    if not weapon or not crashDamageWeapons[weapon] then
        return false
    end
    return cache.vehicle and true or false
end

local function PlayerEliminated(deathCause, killerServerId, killerClientId)
    if alreadyEliminated then
        return
    end
    alreadyEliminated = true
    local info = {
        deathCause = deathCause,
        killerServerId = killerServerId,
        killerClientId = killerClientId,
        damagedBones = getBodyDamage() or {},
        timestamp = GetCloudTimeAsInt(),
    }
    TriggerEvent('ambulance_job:playerEliminated', info)
    TriggerServerEvent('ambulance_job:playerEliminated', info)
    Wait(1000)
    alreadyEliminated = false
end

AddEventHandler('gameEventTriggered', function(name, args)
    if name ~= 'CEventNetworkEntityDamage' then
        return
    end

    local victim = args[1]
    if not IsPedAPlayer(victim) or NetworkGetPlayerIndexFromPed(victim) ~= cache.playerId then
        return
    end

    local hit, bone = GetPedLastDamageBone(victim)
    if hit then
        local damageWeapon, weapon = getLastDamagingWeapon(victim)

        -- a crash still kills and still knocks you down (below); it just doesn't
        -- add a second set of fractures and bleeds on top of riven's injuries
        if not isHandledByCrashSystem(weapon) then
            updateBodyDamage(bone, damageWeapon)
        end
    end

    if not IsPedDeadOrDying(victim, true) or GetEntityHealth(victim) > 100 then
        return
    end

    local killerEntity, deathCause = GetPedSourceOfDeath(cache.ped), GetPedCauseOfDeath(cache.ped)
    local killerClientId = NetworkGetPlayerIndexFromPed(killerEntity)
    if killerEntity ~= cache.ped and killerClientId and NetworkIsPlayerActive(killerClientId) then
        return PlayerEliminated(deathCause, GetPlayerServerId(killerClientId), killerClientId)
    end
    PlayerEliminated(deathCause)
end)

local firstSpawn = true
if GetResourceState('spawnmanager'):find('start') then
    exports.spawnmanager:setAutoSpawnCallback(function()
        if not firstSpawn then
            return
        end
        firstSpawn = false
        exports.spawnmanager:spawnPlayer()
        exports.spawnmanager:setAutoSpawn(false)
    end)
end

RegisterNetEvent('ambulance_job:revivePlayer', function()
    if source == '' then
        return
    end
    local oldPed = cache.ped
    local veh = GetVehiclePedIsIn(oldPed, false)
    local seat = cache.seat
    local coords = GetEntityCoords(oldPed)
    local armor = GetPedArmour(oldPed)

    NetworkResurrectLocalPlayer(coords.x, coords.y, coords.z, GetEntityHeading(oldPed), true, true, false)

    local ped = PlayerPedId()
    if oldPed ~= ped then
        DeleteEntity(oldPed)
        ClearAreaOfPeds(coords.x, coords.y, coords.z, 0.2, false)
    end

    SetEntityInvincible(ped, false)
    FreezeEntityPosition(ped, false)
    SetEntityVisible(ped, true)
    SetEveryoneIgnorePlayer(ped, false)
    SetPedCanBeTargetted(ped, true)
    SetEntityCanBeDamaged(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, false)
    SetPedCanRagdollFromPlayerImpact(ped, true)
    ClearPedTasksImmediately(ped)
    SetPedArmour(ped, armor)

    if veh and veh ~= 0 then
        SetPedIntoVehicle(ped, veh, seat)
    end
end)
