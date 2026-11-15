local data_death = require("data.death")

local function isNearHospitalPed(coords)
    for i=1, #data_death.hospitalPeds do
        local location = data_death.hospitalPeds?[i]?.coords
        if #(coords-location.xyz) < 5 then
            return true
        end
    end
end

local function getEntityFromNetId(netId)
    local entity = NetworkGetEntityFromNetworkId(netId)
    local time = os.time()
    while not DoesEntityExist(entity) and os.time()-time < 5 do Wait(100) end
    return entity
end

local function allowCheck(src, targetPlayerSrc)
    targetPlayerSrc = tonumber(targetPlayerSrc)
    if not targetPlayerSrc then return end

    local ped = GetPlayerPed(src)
    local coords = GetEntityCoords(ped)
    local targetPed = GetPlayerPed(targetPlayerSrc)
    local targetCoords = GetEntityCoords(targetPed)
    local state = Player(targetPlayerSrc).state
    if src == targetPlayerSrc or #(coords-targetCoords) > 10 or state.isDead ~= "eliminated" then return end

    return true
end

RegisterNetEvent("ambulance_job:sendSignal", function(location, coords)
    local src = source

    if not location or not coords or type(location) ~= "string" or type(coords) ~= "vector3" then
        return
    end

    if GetResourceState("lb-tablet") == "started" then
        exports["lb-tablet"]:AddDispatch({
            priority = "high",
            code = "",
            title = locale("ems_dispatch_call"),
            description = "",
            job = "ambulance",
            time = 300,
            location = {
                label = location,
                coords = { x = coords.x, y = coords.y }
            }
        })

        return
    end

    -- for a dispatch resource to listen to
    TriggerEvent("ambulance_job:distressSignal", src, location, coords)
end)

RegisterNetEvent("ambulance_job:respawnPlayer", function()
    local src = source
    local state = Player(src).state
    local time = os.time()
    if not state?.timeSinceDeath or time-state.timeSinceDeath < data_death.timer then return end

    Bridge.revivePlayer(src)
end)

RegisterNetEvent("ambulance_job:treatSelf", function(pedIndex)
    local src = source
    pedIndex = pedIndex and tonumber(pedIndex)
    if pedIndex and (pedIndex % 1 ~= 0 or pedIndex < 1 or pedIndex > #data_death.hospitalPeds) then return end

    local ped = GetPlayerPed(src)
    local coords = GetEntityCoords(ped)
    local player = Bridge.getPlayer(src)
    if not player or not isNearHospitalPed(coords) then return end

    local hospitalPed = data_death.hospitalPeds[pedIndex or 1]
    local disableCount = hospitalPed.disableHealingOnAmbulanceCount or 3
    local selfHealPrice = hospitalPed.selfHeal or 500

    if not Bridge.isOnDuty(src) and Bridge.getAmbulanceCount() >= disableCount then
        return Bridge.notify(src, {
            title = locale("ems_enough_online", disableCount),
            type = "success"
        })
    end

    local price = selfHealPrice

    if not Bridge.hasMoney(src, price) then
        return Bridge.notify(src, {
            title = locale("ems_not_enough_money"),
            type = "error"
        })
    end

    Bridge.deductMoney(src, price)

    TriggerClientEvent("ambulance_job:respawnHospital", src)
    Wait(1000)

    Bridge.revivePlayer(src)
    Bridge.notify(src, {
        title = locale("ems_healed_success"),
        type = "success"
    })
end)

local playerPedIndex = {}

RegisterNetEvent("ambulance_job:setPedIndex", function(pedIndex)
    local src = source
    playerPedIndex[src] = pedIndex
end)

RegisterNetEvent("ambulance_job:treatPatient", function(targetSrc, stretcherNetId, pedIndex)
    local src = source
    targetSrc = tonumber(targetSrc)
    if not targetSrc or not DoesPlayerExist(targetSrc) then return end
    if not Player(targetSrc).state.isDead then return end

    pedIndex = pedIndex and tonumber(pedIndex)
    if pedIndex and (pedIndex % 1 ~= 0 or pedIndex < 1 or pedIndex > #data_death.hospitalPeds) then return end

    local player = Bridge.getPlayer(src)
    local hospitalPed = data_death.hospitalPeds[pedIndex or 1]
    local disableCount = hospitalPed.disableHealingOnAmbulanceCount or 3
    local otherHealPrice = hospitalPed.otherHeal or 1000

    if not Bridge.isOnDuty(src) and Bridge.getAmbulanceCount() >= disableCount then
        return Bridge.notify(src, {
            title = locale("ems_enough_online", disableCount),
            type = "success"
        })
    end

    local ped = GetPlayerPed(src)
    local coords = GetEntityCoords(ped)

    local targetPed = GetPlayerPed(targetSrc)
    local targetCoords = GetEntityCoords(targetPed)
    local targetPlayer = Bridge.getPlayer(targetSrc)

    if stretcherNetId then
        local entity = getEntityFromNetId(stretcherNetId)
        if not DoesEntityExist(entity) then return end
        local state = Entity(entity).state
        state:set("ambulanceStretcherPlayer", false, true)
    end

    if not player or not targetPlayer or not isNearHospitalPed(coords) or not isNearHospitalPed(targetCoords) then return end
    
    Bridge.notify(src, {
        title = locale("ems_treated_success"),
        type = "success"
    })

    local price = otherHealPrice
    Bridge.deductMoney(targetSrc, price)

    TriggerClientEvent("ambulance_job:respawnHospital", targetSrc)
    Wait(700)

    Bridge.revivePlayer(targetSrc)
    Bridge.notify(targetSrc, {
        title = locale("ems_healed_success"),
        type = "success"
    })
end)

RegisterNetEvent("ambulance_job:startCpr", function(targetPlayerSrc)
    local src = source
    targetPlayerSrc = tonumber(targetPlayerSrc)
    if not targetPlayerSrc or not DoesPlayerExist(targetPlayerSrc) then return end
    if not allowCheck(src, targetPlayerSrc) then return end
    
    local playerState = Player(src).state
    playerState:set("performingCpr", targetPlayerSrc, false)

    local state = Player(targetPlayerSrc).state
    local cprData = state.cprData or {}
    state:set("cprData", {
        ongoing = true,
        started = cprData.started or os.time(),
        stopped = false
    }, true)
    
    local changed = false
    local injuries = state.injuries or {}
    for bone, limb in pairs(injuries) do
        if limb and limb.suffocating and limb.severity and limb.severity > 0 then
            limb.severity -= limb.suffocating
            limb.suffocating = nil
            changed = true
        end
    end

    if changed then
        state:set("injuries", injuries, true)
    end
end)

RegisterNetEvent("ambulance_job:stopCpr", function(targetPlayerSrc)
    local src = source
    targetPlayerSrc = tonumber(targetPlayerSrc)
    if not targetPlayerSrc or not DoesPlayerExist(targetPlayerSrc) then return end
    if not allowCheck(src, targetPlayerSrc) then return end
    
    local playerState = Player(src).state
    playerState:set("performingCpr", nil, false)

    local state = Player(targetPlayerSrc).state
    local cprData = state.cprData or {}
    local time = os.time()
    state:set("cprData", {
        ongoing = false,
        started = cprData.started or time,
        stopped = time
    }, true)
end)

-- stop the CPR of a player who leaves while performing it
AddEventHandler("playerDropped", function()
    local src = source
    playerPedIndex[src] = nil

    local target = Player(src).state.performingCpr
    if not target or not DoesPlayerExist(target) then return end

    local state = Player(target).state
    local cprData = state.cprData
    if not cprData then return end

    local time = os.time()
    state:set("cprData", {
        ongoing = false,
        started = cprData.started or time,
        stopped = time
    }, true)
end)

RegisterNetEvent("ambulance_job:successDefib", function(targetPlayerSrc)
    local src = source
    if not allowCheck(src, targetPlayerSrc) then return end
    TriggerClientEvent("ambulance_job:successDefib", targetPlayerSrc)
end)

-- /adddefib, on duty only
RegisterNetEvent("ambulance_job:pickupDefib", function()
    local src = source
    if not Bridge.isOnDuty(src) then return end

    TriggerClientEvent("ambulance_job:defibPickedUp", src)
end)

RegisterNetEvent("ambulance_job:removePedFromVehicle", function(target)
    local src = source
    if not Bridge.isOnDuty(src) then return end

    target = tonumber(target)
    if not target or not DoesPlayerExist(target) then return end
    if not Player(target).state.isDead then return end

    local ped = GetPlayerPed(src)
    local targetPed = GetPlayerPed(target)
    if not DoesEntityExist(targetPed) then return end

    local coords = GetEntityCoords(ped)
    local targetCoords = GetEntityCoords(targetPed)
    if #(coords-targetCoords) > 10 then return end

    SetEntityCoords(targetPed, coords.x, coords.y, coords.z)
    TriggerClientEvent("ambulance_job:hasExitedVehicle", target)
end)

if Bridge.setDeadMetadata then
    RegisterNetEvent("ambulance_job:playerEliminated", function(info)
        local src = source
        Bridge.setDeadMetadata(src, info)
    end)    
end
