local bridge = {}
local peds = lib.load('client.modules.peds')

function bridge.getDeathModule()
    lib.load('client.modules.death')
end

-- groups: array of ACE group strings, checked against the synced ambulanceGroups state bag
function bridge.hasGroup(groups)
    if not groups then
        return false
    end
    local groupState = LocalPlayer.state.ambulanceGroups
    if not groupState then
        return false
    end
    for i = 1, #groups do
        if groupState[groups[i]] then
            return true
        end
    end
    return false
end

-- true only when clocked on, holding the ACE group alone isn't enough
function bridge.isOnDuty()
    return LocalPlayer.state.ambulanceOnDuty == true
end

-- exports.ambulance_job:isOnDuty()
exports('isOnDuty', function()
    return bridge.isOnDuty()
end)

function bridge.notify(data)
    lib.notify(data)
end

function bridge.createAiPed(info)
    return peds.createAiPed(info)
end

function bridge.removeAiPed(id)
    peds.removeAiPed(id)
end

-- no persistent character system to resume state from on rejoin.
function bridge.isDead()
    return false
end

function bridge.sinceDeath()
    return nil
end

return bridge
