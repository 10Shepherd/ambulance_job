local function cancelCarry(ped, state)
    state:set('ambulanceCarry', nil, true)
    state:set('handsUp', nil, true)
    ClearPedSecondaryTask(ped)
    DetachEntity(ped, true, false)
    OnesyncEnableRemoteAttachmentSanitization(true)
end

local function isDead(state, ped)
    return state.isDead or state.dead or state.knockedout or IsPedFatallyInjured(ped)
end

local function startCarry(dict, anim, flag, carryingState, carriedState, carryingPed, carriedPed)
    local carry = true
    BlockActions(true, true, true)
    OnesyncEnableRemoteAttachmentSanitization(false)

    CreateThread(function()
        while carry do
            if IsControlJustPressed(0, 73) then
                carry = false
            end
            Wait(0)
        end
    end)
    CreateThread(function()
        local ped = cache.ped
        local playerState = Player(cache.serverId).state
        lib.requestAnimDict(dict)

        while
            carry
            and carryingState.ambulanceCarry
            and carriedState.ambulanceCarry
            and DoesEntityExist(carryingPed)
            and DoesEntityExist(carriedPed)
            and not isDead(carryingState, carryingPed)
        do
            if not IsEntityPlayingAnim(ped, dict, anim, 3) then
                TaskPlayAnim(ped, dict, anim, 8.0, -8.0, -1, flag, 0, false, false, false)
            end
            Wait(500)
        end

        BlockActions(false)
        OnesyncEnableRemoteAttachmentSanitization(true)
        carry = false

        if playerState.ambulanceCarry then
            cancelCarry(cache.ped, playerState)
        end
    end)
end

--- Picks up a nearby player.
---@param targetedPed number? the ped that was actually aimed at, when this came from
--- the ox_target option. Without one the closest player within 3m is used, which is
--- what /carry wants.
function carryNearbyPlayer(targetedPed)
    local playerState = Player(cache.serverId).state
    if playerState.ambulanceCarry == true or playerState.onStretcher or playerState.handsUp or playerState.isCuffed then
        return
    elseif playerState.ambulanceCarry then
        return cancelCarry(cache.ped, playerState)
    end

    local targetPlayer

    if targetedPed and DoesEntityExist(targetedPed) then
        -- The ox_target option used to throw away the entity it was given and re-run
        -- the closest-player search below, so aiming at one of two casualties lying
        -- together could pick up the other one.
        targetPlayer = NetworkGetPlayerIndexFromPed(targetedPed)

        if not targetPlayer or targetPlayer == -1 or GetPlayerPed(targetPlayer) ~= targetedPed then
            return
        end
    else
        local coords = GetEntityCoords(cache.ped)
        targetPlayer = lib.getClosestPlayer(coords, 3.0, false)
    end

    if not targetPlayer then
        return
    end

    local targetSrc = GetPlayerServerId(targetPlayer)
    if targetSrc == -1 then
        return
    end

    local targetPed = GetPlayerPed(targetPlayer)
    local targetState = Player(targetSrc).state
    if
        isDead(playerState, cache.ped)
        or targetState.ambulanceCarry
        or targetState.onStretcher
        or not (targetState.handsUp or targetState.isCuffed or isDead(targetState, targetPed))
    then
        return
    end

    playerState:set('ambulanceCarry', targetSrc, true)
    Wait(500)
    startCarry('missfinale_c2mcs_1', 'fin_c2_mcs_1_camman', 49, playerState, targetState, cache.ped, targetPed)
end

AddStateBagChangeHandler('ambulanceCarry', nil, function(bagName, key, value, _, replicated)
    local ply = GetPlayerFromStateBagName(bagName)
    if ply == 0 or not value or value == true then
        return
    end

    local carriedPlayerSrc = value
    if carriedPlayerSrc ~= cache.serverId then
        return
    end

    local carryingPed = GetPlayerPed(ply)
    if not DoesEntityExist(carryingPed) then
        return
    end

    local pedCoords = GetEntityCoords(cache.ped)
    local carryingCoords = GetEntityCoords(carryingPed)
    if #(pedCoords - carryingCoords) > 3.0 then
        return
    end

    local playerState = Player(carriedPlayerSrc).state
    if playerState.ambulanceCarry then
        return
    end

    playerState:set('ambulanceCarry', true, true)
    startCarry('nm', 'firemans_carry', 33, Player(GetPlayerServerId(ply)).state, playerState, carryingPed, cache.ped)
    AttachEntityToEntity(
        cache.ped,
        carryingPed,
        0,
        0.27,
        0.15,
        0.63,
        0.5,
        0.5,
        180,
        false,
        false,
        false,
        false,
        2,
        false
    )
end)

AddEventHandler('onResourceStop', function(resourceName)
    if cache.resource ~= resourceName then
        return
    end
    cancelCarry(cache.ped, Player(cache.serverId).state)
end)

RegisterCommand('carry', function(source, args, rawCommand)
    carryNearbyPlayer()
end, false)

exports.ox_target:addGlobalPlayer({
    {
        name = 'ambulance_job:carryNearby',
        icon = 'fa-solid fa-hand-holding',
        label = locale('carry'),
        distance = 1.5,
        canInteract = function(entity, distance, coords, name, bone)
            local player = NetworkGetPlayerIndexFromPed(entity)
            local serverId = GetPlayerServerId(player)
            return Player(serverId).state.isDead
        end,
        onSelect = function(data)
            carryNearbyPlayer(data and data.entity)
        end,
    },
})

--- An NPC has no player statebag, and a ped whose player index does not resolve gives
--- GetPlayerServerId(-1). isDead() falls back to IsPedFatallyInjured for those, which
--- is what has always allowed a dead NPC passenger to be pulled out of a vehicle, so
--- an empty table stands in for the statebag rather than indexing Player(-1).
local EMPTY_STATE = {}

local function stateForPed(ped)
    local player = NetworkGetPlayerIndexFromPed(ped)
    local serverId = player and player ~= -1 and GetPlayerServerId(player) or -1
    if serverId == -1 then
        return EMPTY_STATE
    end

    return Player(serverId).state
end

local function findMoreSeats(entity)
    if GetEntityType(entity) ~= 2 then
        return
    end
    local model = GetEntityModel(entity)
    local seats = GetVehicleModelNumberOfSeats(model)
    if not seats or seats <= 4 then
        return
    end

    for seat = 4, seats do
        local ped = GetPedInVehicleSeat(entity, seat)
        if DoesEntityExist(ped) then
            -- Keeps looking rather than returning on the first occupied seat: a live
            -- passenger in seat 4 used to end the search, which hid a casualty in any
            -- seat past it from the "remove from vehicle" option completely.
            if isDead(stateForPed(ped), ped) then
                return seat
            end
        end
    end
end

local function canInteractRemoveFromVeh(entity, seat)
    local ped = GetPedInVehicleSeat(entity, seat)
    if not DoesEntityExist(ped) then
        return
    end

    return isDead(stateForPed(ped), ped)
end

local function onSelectRemoveFromVeh(entity, seat)
    local ped = GetPedInVehicleSeat(entity, seat)
    if not DoesEntityExist(ped) then
        return
    end

    local player = NetworkGetPlayerIndexFromPed(ped)
    local serverId = GetPlayerServerId(player)
    TriggerServerEvent('ambulance_job:removePedFromVehicle', serverId)
end

exports.ox_target:addGlobalVehicle({
    {
        name = 'ambulance_job:vehicleTakeOut-1',
        icon = 'fa-solid fa-right-from-bracket',
        label = locale('take_out_from_vehicle'),
        distance = 1.5,
        bones = { 'seat_dside_f' },
        canInteract = function(entity)
            return canInteractRemoveFromVeh(entity, -1)
        end,
        onSelect = function(data)
            onSelectRemoveFromVeh(data.entity, -1)
        end,
    },
    {
        name = 'ambulance_job:vehicleTakeOut0',
        icon = 'fa-solid fa-right-from-bracket',
        label = locale('take_out_from_vehicle'),
        distance = 1.5,
        bones = { 'seat_pside_f' },
        canInteract = function(entity)
            return canInteractRemoveFromVeh(entity, 0)
        end,
        onSelect = function(data)
            onSelectRemoveFromVeh(data.entity, 0)
        end,
    },
    {
        name = 'ambulance_job:vehicleTakeOut1',
        icon = 'fa-solid fa-right-from-bracket',
        label = locale('take_out_from_vehicle'),
        distance = 1.5,
        bones = { 'seat_dside_r' },
        canInteract = function(entity)
            return canInteractRemoveFromVeh(entity, 1)
        end,
        onSelect = function(data)
            onSelectRemoveFromVeh(data.entity, 1)
        end,
    },
    {
        name = 'ambulance_job:vehicleTakeOut2',
        icon = 'fa-solid fa-right-from-bracket',
        label = locale('take_out_from_vehicle'),
        distance = 1.5,
        bones = { 'seat_pside_r' },
        canInteract = function(entity)
            return canInteractRemoveFromVeh(entity, 2)
        end,
        onSelect = function(data)
            onSelectRemoveFromVeh(data.entity, 2)
        end,
    },
    {
        name = 'ambulance_job:vehicleTakeOutGlobal',
        icon = 'fa-solid fa-right-from-bracket',
        label = locale('take_out_from_vehicle'),
        distance = 1.5,
        canInteract = function(entity)
            return findMoreSeats(entity)
        end,
        onSelect = function(data)
            local seat = findMoreSeats(data.entity)
            onSelectRemoveFromVeh(data.entity, seat)
        end,
    },
})
