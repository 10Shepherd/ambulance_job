local data = lib.load('data.ambulanceBlips')

local function getVehicleCategory(ped)
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 then
        return 'foot'
    end

    -- GetVehicleClass is a CLIENT native and does not exist in the server runtime, so
    -- this used to error and kill the whole blip thread the first time any on-duty
    -- medic got into a vehicle. GetVehicleType (0xA273060E) is the server-side
    -- equivalent: it returns a string rather than a class number, and nil for anything
    -- that is not a vehicle.
    local vehType = GetVehicleType(veh)
    if vehType == 'bike' then
        return 'bike'
    end -- motorcycles and bicycles
    if vehType == 'heli' then
        return 'heli'
    end -- helicopters
    return 'car' -- catch-all for everything else
end

-- on-duty EMS and anyone with a shareWithStates key
local function canReceive(state)
    if state.ambulanceOnDuty then
        return true
    end

    local shared = data.shareWithStates
    if shared then
        for i = 1, #shared do
            if state[shared[i]] then
                return true
            end
        end
    end

    return false
end

CreateThread(function()
    while true do
        Wait(data.interval * 1000)

        local snapshot = {}
        local recipients = {}

        for _, playerId in ipairs(GetPlayers()) do
            local src = tonumber(playerId)
            local state = Player(src).state
            local ped = state.ambulanceOnDuty and GetPlayerPed(src)

            if canReceive(state) then
                recipients[#recipients + 1] = src
            end

            -- ped is 0 while loading in, skip
            if ped and ped ~= 0 then
                snapshot[#snapshot + 1] = {
                    id = src,
                    coords = GetEntityCoords(ped),
                    category = getVehicleCategory(ped),
                    label = Callsigns.get(src),
                }
            end
        end

        -- only send to players allowed to see blips
        for i = 1, #recipients do
            TriggerClientEvent('ambulance_job:emsBlips', recipients[i], snapshot)
        end
    end
end)
