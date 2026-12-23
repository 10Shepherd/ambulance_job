local stretcherModels = require('data.stretchers')

AddEventHandler('onResourceStop', function(resourceName)
    if cache.resource ~= resourceName then
        return
    end

    local props = GetAllObjects()
    for i = 1, #props do
        local prop = props[i]
        local model = GetEntityModel(prop)
        for i = 1, #stretcherModels do
            local stretcher = stretcherModels[i]
            if GetHashKey(stretcher) == model or GetHashKey('lowered' .. stretcher) == model then
                DeleteEntity(prop)
            end
        end
    end
end)

local function isModelStretcher(model, regular)
    for i = 1, #stretcherModels do
        local hash = GetHashKey(regular and stretcherModels[i] or 'lowered' .. stretcherModels[i])
        if hash == model then
            return i
        end
    end
end

local function getEntityFromNetId(netId)
    local entity = NetworkGetEntityFromNetworkId(netId)
    if entity == 0 or not DoesEntityExist(entity) then
        return
    end
    return entity
end

local function getEntityCoordOffset(entity, offsetX, offsetY, offsetZ)
    local heading = GetEntityHeading(entity)
    local x = offsetX * math.cos(math.rad(heading)) - offsetY * math.sin(math.rad(heading))
    local y = offsetX * math.sin(math.rad(heading)) + offsetY * math.cos(math.rad(heading))
    local z = offsetZ
    local entityCoords = GetEntityCoords(entity)
    return vector3(entityCoords.x + x, entityCoords.y + y, entityCoords.z + z), heading
end

lib.callback.register('ambulance_job:changeStretcher', function(source, netId, lower)
    local entity = getEntityFromNetId(netId)
    if not entity then
        return
    end

    -- Every other handler in this file checks duty and distance; this one checked
    -- neither, so any client could raise or lower any stretcher on the map -- which
    -- deletes the prop and creates a replacement, patient and all.
    if not Bridge.isOnDuty(source) then
        return
    end

    local ped = GetPlayerPed(source)
    if #(GetEntityCoords(ped) - GetEntityCoords(entity)) > 10 then
        return
    end

    local model = GetEntityModel(entity)
    local stretcher = isModelStretcher(model, lower)
    if not stretcher then
        return
    end

    local attachedPlayer = Entity(entity).state.ambulanceStretcherPlayer
    local hash = GetHashKey(lower and 'lowered' .. stretcherModels[stretcher] or stretcherModels[stretcher])
    local coords = GetEntityCoords(entity)
    local heading = GetEntityHeading(entity)
    local prop = CreateObject(hash, coords.x, coords.y, coords.z, true, true, false)
    SetEntityHeading(prop, heading)
    DeleteEntity(entity)

    -- Wait(50) against GetGameTimer, not Wait(0) against os.time(): this ran on the
    -- SERVER tick, so it spun as fast as the server ticks for up to five seconds for
    -- every player waiting on it, and os.time()'s one-second resolution made the
    -- timeout anything between four and five seconds. CreateObject has normally
    -- produced the entity by the first check.
    local giveUpAt = GetGameTimer() + 5000
    while not DoesEntityExist(prop) and GetGameTimer() < giveUpAt do
        Wait(50)
    end

    if attachedPlayer then
        local state = Entity(prop).state
        state:set('ambulanceStretcherPlayer', attachedPlayer, true)
    end

    return NetworkGetNetworkIdFromEntity(prop)
end)

RegisterNetEvent('ambulance_job:placePedOnStretcher', function(targetPlayer, stretcherNetId)
    local src = source
    if not Bridge.isOnDuty(src) then
        return
    end

    targetPlayer = tonumber(targetPlayer)
    if not targetPlayer or not DoesPlayerExist(targetPlayer) then
        return
    end

    local entity = getEntityFromNetId(stretcherNetId)
    if not entity then
        return
    end

    local stretcherCoords = GetEntityCoords(entity)
    local ped = GetPlayerPed(src)
    local pedCoords = GetEntityCoords(ped)
    local targetPed = GetPlayerPed(targetPlayer)
    local targetCoords = GetEntityCoords(targetPed)

    if #(pedCoords - stretcherCoords) > 10 or #(targetCoords - stretcherCoords) > 10 then
        return
    end
    local state = Entity(entity).state
    state:set('ambulanceStretcherPlayer', targetPlayer, true)
end)

RegisterNetEvent('ambulance_job:removePlayerFromStretcher', function(stretcherNetId)
    local src = source
    local entity = getEntityFromNetId(stretcherNetId)
    if not entity then
        return
    end

    local stretcherCoords = GetEntityCoords(entity)
    local ped = GetPlayerPed(src)
    local pedCoords = GetEntityCoords(ped)

    if #(pedCoords - stretcherCoords) > 5 then
        return
    end
    local state = Entity(entity).state
    state:set('ambulanceStretcherPlayer', false, true)
end)

RegisterNetEvent('ambulance_job:attachStretcher', function(ambulanceNetId)
    local src = source
    if not Bridge.isOnDuty(src) then
        return
    end

    local ambulance = getEntityFromNetId(ambulanceNetId)
    if not ambulance then
        return
    end

    local ped = GetPlayerPed(src)
    local pedCoords = GetEntityCoords(ped)
    local ambulanceCoords = GetEntityCoords(ambulance)
    if #(pedCoords - ambulanceCoords) > 20 then
        return
    end

    local ambulanceState = Entity(ambulance).state
    local playerState = Player(src).state
    local stretcherNetId = playerState.movingStretcher
    if not stretcherNetId or ambulanceState.hasStretcher then
        return
    end

    local entity = getEntityFromNetId(stretcherNetId)
    if not entity then
        return
    end

    local model = GetEntityModel(entity)
    local stretcher = isModelStretcher(model, true)
    if not stretcher then
        return
    end

    local attachedPlayer = Entity(entity).state.ambulanceStretcherPlayer
    local hash = GetHashKey('lowered' .. stretcherModels[stretcher])
    local coords = GetEntityCoords(entity)
    local heading = GetEntityHeading(entity)
    local prop = CreateObject(hash, coords.x, coords.y, coords.z - 5.0, true, true, false)
    SetEntityHeading(prop, heading)
    DeleteEntity(entity)
    playerState:set('movingStretcher', nil, true)

    -- Wait(50) against GetGameTimer, not Wait(0) against os.time(): this ran on the
    -- SERVER tick, so it spun as fast as the server ticks for up to five seconds for
    -- every player waiting on it, and os.time()'s one-second resolution made the
    -- timeout anything between four and five seconds. CreateObject has normally
    -- produced the entity by the first check.
    local giveUpAt = GetGameTimer() + 5000
    while not DoesEntityExist(prop) and GetGameTimer() < giveUpAt do
        Wait(50)
    end

    if attachedPlayer then
        local state = Entity(prop).state
        state:set('ambulanceStretcherPlayer', attachedPlayer, true)
        Wait(10)
    end

    ambulanceState:set('hasStretcher', NetworkGetNetworkIdFromEntity(prop), true)
end)

RegisterNetEvent('ambulance_job:detachStretcher', function(ambulanceNetId)
    local src = source
    if not Bridge.isOnDuty(src) then
        return
    end

    local ambulance = getEntityFromNetId(ambulanceNetId)
    if not ambulance then
        return
    end

    local ped = GetPlayerPed(src)
    local pedCoords = GetEntityCoords(ped)
    local ambulanceCoords = GetEntityCoords(ambulance)
    if #(pedCoords - ambulanceCoords) > 10 then
        return
    end

    local playerState = Player(src).state
    if playerState.movingStretcher then
        return
    end

    local ambulanceState = Entity(ambulance).state
    local stretcherNetId = ambulanceState.hasStretcher
    if not stretcherNetId then
        return
    end

    local entity = getEntityFromNetId(stretcherNetId)
    if not entity then
        return
    end

    local model = GetEntityModel(entity)
    local stretcher = isModelStretcher(model, false)
    if not stretcher then
        return
    end

    local attachedPlayer = Entity(entity).state.ambulanceStretcherPlayer
    local hash = GetHashKey(stretcherModels[stretcher])
    local coords = GetEntityCoords(entity)
    local heading = GetEntityHeading(entity)
    local prop = CreateObject(hash, coords.x, coords.y, coords.z - 5.0, true, true, false)
    SetEntityHeading(prop, heading)
    DeleteEntity(entity)
    ambulanceState:set('hasStretcher', nil, true)

    -- Wait(50) against GetGameTimer, not Wait(0) against os.time(): this ran on the
    -- SERVER tick, so it spun as fast as the server ticks for up to five seconds for
    -- every player waiting on it, and os.time()'s one-second resolution made the
    -- timeout anything between four and five seconds. CreateObject has normally
    -- produced the entity by the first check.
    local giveUpAt = GetGameTimer() + 5000
    while not DoesEntityExist(prop) and GetGameTimer() < giveUpAt do
        Wait(50)
    end

    playerState:set('movingStretcher', NetworkGetNetworkIdFromEntity(prop), true)

    if attachedPlayer then
        local state = Entity(prop).state
        state:set('ambulanceStretcherPlayer', attachedPlayer, true)
    end
end)

-- get/store a spare stretcher from the ambulance (ox_target options in client/stretcher.lua)
RegisterNetEvent('ambulance_job:getStretcher', function(ambulanceNetId)
    local src = source
    if not Bridge.isOnDuty(src) then
        return
    end

    local ambulance = getEntityFromNetId(ambulanceNetId)
    if not ambulance then
        return
    end

    local ped = GetPlayerPed(src)
    local pedCoords = GetEntityCoords(ped)
    local ambulanceCoords = GetEntityCoords(ambulance)
    if #(pedCoords - ambulanceCoords) > 5 then
        return
    end

    -- GetVehiclePedIsIn takes (ped, lastVehicle); the second argument was missing, so
    -- it was being read as whatever happened to be on the stack
    local vehicle = GetVehiclePedIsIn(ped, false)
    if vehicle ~= 0 then
        return Bridge.notify(src, {
            title = locale('amb_cannot_deploy_in_vehicle'),
            type = 'error',
        })
    end

    local coords, heading = getEntityCoordOffset(ped, 0.0, 1.5, -1.0)
    local prop = CreateObject(`fernocot`, coords.x, coords.y, coords.z, true, true, false)
    SetEntityHeading(prop, heading + 90)
end)

RegisterNetEvent('ambulance_job:storeStretcher', function(ambulanceNetId)
    local src = source
    if not Bridge.isOnDuty(src) then
        return
    end

    local ambulance = getEntityFromNetId(ambulanceNetId)
    if not ambulance then
        return
    end

    local ped = GetPlayerPed(src)
    local pedCoords = GetEntityCoords(ped)
    local ambulanceCoords = GetEntityCoords(ambulance)
    if #(pedCoords - ambulanceCoords) > 5 then
        return
    end

    local ambulanceState = Entity(ambulance).state
    local mountedNetId = ambulanceState.hasStretcher
    local objects = GetAllObjects()

    for i = 1, #objects do
        local object = objects[i]
        local model = GetEntityModel(object)
        if
            (isModelStretcher(model, false) or isModelStretcher(model, true))
            and not Entity(object).state.ambulanceStretcherPlayer
            and NetworkGetNetworkIdFromEntity(object) ~= mountedNetId
            and #(ambulanceCoords - GetEntityCoords(object)) < 5
        then
            DeleteEntity(object)
            return
        end
    end
end)
