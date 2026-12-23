-- /addmedbag, on duty only
RegisterNetEvent('ambulance_job:pickupBag', function()
    local src = source
    if not Bridge.isOnDuty(src) then
        return
    end

    TriggerClientEvent('ambulance_job:bagPickedUp', src)
end)
