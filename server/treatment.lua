Treatment = {}

local injuryTreatment = {
    fracture = { 'splint' },
    burn = { 'burndressing' },
    bleeding = { 'tourniquet', 'gauze' },
}

local function useItem(src, target, item)
    local result, info = Treatment[item](target)
    if result then
        local state = Player(target).state
        state:set('injuries', result, true)
    end
    return result, info, target
end

local function tryTreatment(src, targetPlayerSrc, item)
    if not Treatment[item] then
        return
    end

    local success, info, target = useItem(src, targetPlayerSrc, item)
    if target then
        Bridge.notify(target, info)
    end

    return success
end

RegisterNetEvent('ambulance_job:useOnNearby', function(targetPlayerSrc, injury)
    local src = source
    targetPlayerSrc = tonumber(targetPlayerSrc)
    if not targetPlayerSrc or not DoesPlayerExist(targetPlayerSrc) or not Bridge.isOnDuty(src) then
        return
    end

    local coords = GetEntityCoords(GetPlayerPed(src))
    local targetCoords = GetEntityCoords(GetPlayerPed(targetPlayerSrc))
    if #(coords - targetCoords) > 10 then
        return
    end

    local treatment = injuryTreatment[injury]
    if not treatment then
        return
    end

    for i = 1, #treatment do
        local item = treatment[i]
        if tryTreatment(src, targetPlayerSrc, item) then
            break
        end
    end
end)
