local config = lib.load('data.config')
local bridge = {}

function bridge.getPlayer(src)
    return DoesPlayerExist(src)
end

function bridge.notify(src, data)
    TriggerClientEvent('ox_lib:notify', src, data)
end

-- no economy, treatment and hospital respawn are free
function bridge.hasMoney(src, amount)
    return true
end

function bridge.deductMoney(src, amount) end

function bridge.hasJobs(src, groups)
    if not groups then
        return false
    end
    for i = 1, #groups do
        if IsPlayerAceAllowed(src, groups[i]) then
            return true
        end
    end
    return false
end

-- being in a group doesn't make IsPlayerAceAllowed(src, group) true, the group needs an
-- allow rule on its own name. if this fails add to server.cfg:
-- add_ace resource.ambulance_job command.add_ace allow
for i = 1, #config.ambulanceGroups do
    local group = config.ambulanceGroups[i]
    ExecuteCommand(('add_ace %s %s allow'):format(group, group))
end

function bridge.isOnDuty(src)
    return Player(src).state.ambulanceOnDuty == true
end

-- clocking on is refused if the ACE check fails
function bridge.setDuty(src, status)
    if status and not bridge.hasJobs(src, config.ambulanceGroups) then
        return false
    end

    local state = Player(src).state
    state:set('ambulanceOnDuty', status, true)

    -- optional hud resource support
    if GetResourceState('hud') == 'started' then
        pcall(function()
            if status then
                exports.hud:setEmsDuty(src)
            else
                exports.hud:clearDuty(src)
            end
        end)
    end

    if not status then
        -- remove carried gear when going off duty
        TriggerClientEvent('ambulance_job:forceDropGear', src)
    end

    -- for other resources (logs, MDT)
    TriggerEvent('ambulance_job:dutyChanged', src, status == true)

    return true
end

function bridge.getAmbulanceCount()
    local count = 0
    for _, playerId in ipairs(GetPlayers()) do
        if bridge.isOnDuty(tonumber(playerId)) then
            count += 1
        end
    end
    return count
end

local function refreshPlayer(src)
    if not GetPlayerName(src) then
        return
    end

    local groupState = {}
    for i = 1, #config.ambulanceGroups do
        local group = config.ambulanceGroups[i]
        groupState[group] = IsPlayerAceAllowed(src, group) or nil
    end

    local state = Player(src).state
    state:set('ambulanceGroups', groupState, true)

    -- lost the group while on duty
    if bridge.isOnDuty(src) and not bridge.hasJobs(src, config.ambulanceGroups) then
        bridge.setDuty(src, false)
    end
end

AddEventHandler('playerJoining', function()
    local src = source
    SetTimeout(3000, function()
        refreshPlayer(src)
    end)
end)

-- refresh players already online when the resource starts
CreateThread(function()
    for _, playerId in ipairs(GetPlayers()) do
        refreshPlayer(tonumber(playerId))
    end
end)

-- ACE grants can change without a reconnect
CreateThread(function()
    while true do
        Wait(config.permissionRefreshInterval * 1000)
        for _, playerId in ipairs(GetPlayers()) do
            refreshPlayer(tonumber(playerId))
        end
    end
end)

exports('refreshAmbulancePermissions', refreshPlayer)

-- exports.ambulance_job:isOnDuty(src)
exports('isOnDuty', function(src)
    return bridge.isOnDuty(src)
end)

function bridge.revivePlayer(src)
    TriggerClientEvent('ambulance_job:revivePlayer', src)
end

lib.addCommand('revive', {
    help = 'Admin command, revive a player.',
    restricted = config.reviveCommandGroups,
    params = {
        {
            name = 'target',
            type = 'playerId',
            help = "Target player's server id",
        },
    },
}, function(src, args, raw)
    bridge.revivePlayer(args.target)
end)

return bridge
