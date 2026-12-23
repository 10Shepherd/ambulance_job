local gearVehicles = require('data.gear')
local ox_target = exports.ox_target

local prop = nil
local defibState = 'none' -- "none" | "carried" | "dropped"

--[[
  Three natives, in this order, because DeleteEntity on its own did nothing.

  The unit was created networked but not as a mission entity, and the game will not
  delete a networked object that no script has claimed. Storing it was therefore a
  silent no-op, and `prop` was nil'd straight afterwards, so nothing was left holding a
  handle to the thing still attached to the medic -- which is why taking another one out
  and storing that did not clear the first either. Creation now passes
  netMissionEntity = true as well; the claim here covers a unit whose ownership has
  since migrated, and a dropped one someone else may have had hold of.

  Detached before the delete: deleting an entity still attached to a bone is what leaves
  the visible orphan when the delete does fail for any other reason.
]]
local function deleteDefibProp()
    if prop and DoesEntityExist(prop) then
        SetEntityAsMissionEntity(prop, true, true)
        DetachEntity(prop, true, false)
        DeleteEntity(prop)
    end
    prop = nil
end

local function attachDefibProp()
    local coords = GetEntityCoords(cache.ped)
    lib.requestModel(`lifepak15`)
    local obj = CreateObject(`lifepak15`, coords.x, coords.y, coords.z, true, true, false)

    -- Bounded. CreateObject either hands back a valid handle or a 0 that is never going
    -- to exist, and this used to spin at frame rate forever on the 0 -- taking the
    -- thread that called it with it, so the medic could neither pick the prop up nor
    -- put it away again.
    local giveUpAt = GetGameTimer() + 2000
    while not DoesEntityExist(obj) and GetGameTimer() < giveUpAt do
        Wait(0)
    end
    if not DoesEntityExist(obj) then
        return
    end

    -- Built in a local and only then moved into `prop`, with whatever was there deleted
    -- first. requestModel and the existence loop both yield, so two pickups that overlap
    -- -- the ambulance option and /adddefib, or either pressed twice before the server
    -- answers -- both reach this point; assigning straight into `prop` orphaned the
    -- first unit on the medic's back with no handle left to delete it by.
    deleteDefibProp()
    prop = obj

    AttachEntityToEntity(
        prop,
        cache.ped,
        GetPedBoneIndex(cache.ped, 0x49D9),
        0.4,
        -0.02,
        -0.0,
        45.0,
        -85.0,
        -18.29,
        true,
        true,
        false,
        true,
        2,
        true
    )
end

local function placePropOnGround()
    if not prop or not DoesEntityExist(prop) then
        return
    end

    DetachEntity(prop)
    local coords = GetEntityCoords(prop)
    local found, ground = GetGroundZFor_3dCoord(coords.x, coords.y, coords.z, false)
    SetEntityCoords(prop, coords.x, coords.y, found and ground or coords.z - 0.2)
    SetEntityRotation(prop, 0.0, 0.0, 0.0, 2)
    SetEntityHeading(prop, GetEntityHeading(cache.ped) - 110)
end

--[[
  Taking it out, putting it down, picking it up and putting it away, each in one place
  so the chat command, the "[E]" prompt and the ambulance both run the same code.

  The prompt is client/gear.lua. Called from in here at runtime only -- never at file
  scope -- because client/*.lua loads alphabetically and neither file may depend on
  which of the two the glob reached first.
]]
local dropDefib, pickupDefib

--- Carried only. Once it is on the floor it has a prop to aim at, so picking it back
--- up is the ox_target option on that prop at the bottom of this file.
local function syncPrompt()
    if defibState ~= 'carried' then
        return GearPrompt('defib', nil)
    end

    GearPrompt('defib', {
        label = locale('defib_label'),
        icon = 'heart-circle-bolt',
        drop = function()
            dropDefib()
        end,
    })
end

RegisterNetEvent('ambulance_job:defibPickedUp', function()
    defibState = 'carried'
    attachDefibProp()
    syncPrompt()
end)

--- On duty, and not already holding one.
local function takeDefib()
    if defibState ~= 'none' then
        return Bridge.notify({ title = locale('defib_already_have'), type = 'error' })
    end
    -- Say why. This used to be a bare `return`, so an off-duty medic typing
    -- /adddefib got no prop, no error and no reason -- indistinguishable from the
    -- command not existing, which is how it got reported as broken.
    if not Bridge.isOnDuty() then
        return Bridge.notify({ title = locale('must_be_on_duty'), type = 'error' })
    end

    TriggerServerEvent('ambulance_job:pickupDefib')
end

dropDefib = function()
    if defibState ~= 'carried' then
        return
    end
    defibState = 'dropped'
    -- Before the animation, not after: the prompt has to stop offering "drop" the
    -- moment E is pressed, or a second press during the 800 ms would run this again.
    syncPrompt()

    lib.requestAnimDict('anim@heists@money_grab@briefcase')
    TaskPlayAnim(
        cache.ped,
        'anim@heists@money_grab@briefcase',
        'put_down_case',
        2.0,
        8.0,
        2000,
        32,
        0,
        false,
        false,
        false
    )
    Wait(800)

    placePropOnGround()
end

pickupDefib = function()
    if defibState ~= 'dropped' then
        return
    end
    if not prop or not DoesEntityExist(prop) then
        defibState = 'none'
        return syncPrompt()
    end

    local coords = GetEntityCoords(cache.ped)
    if #(coords - GetEntityCoords(prop)) > 2.0 then
        return Bridge.notify({ title = locale('defib_too_far'), type = 'error' })
    end

    defibState = 'carried'
    syncPrompt()

    lib.requestAnimDict('anim@mp_snowball')
    TaskPlayAnim(cache.ped, 'anim@mp_snowball', 'pickup_snowball', 2.0, 8.0, 1000, 32, 0, false, false, false)
    Wait(500)

    AttachEntityToEntity(
        prop,
        cache.ped,
        GetPedBoneIndex(cache.ped, 0x49D9),
        0.4,
        -0.02,
        -0.0,
        45.0,
        -85.0,
        -18.29,
        true,
        true,
        false,
        true,
        2,
        true
    )
end

local function storeDefib()
    if defibState == 'none' then
        return
    end
    defibState = 'none'
    deleteDefibProp()
    syncPrompt()
end

RegisterCommand('adddefib', takeDefib, false)
RegisterCommand('dropdefib', dropDefib, false)
RegisterCommand('pickupdefib', pickupDefib, false)
RegisterCommand('removedefib', storeDefib, false)

local function cprValid(time, cprData, timeSinceDeath)
    if not cprData or not cprData.started then
        return
    end

    if cprData.ongoing or not cprData.stopped then
        return
    end

    if time - cprData.stopped > 30 or timeSinceDeath - cprData.started > 30 then
        return
    end

    return true
end

exports.ox_target:addGlobalPlayer({
    {
        name = 'ambulance_job:checkVital',
        icon = 'fa-solid fa-heart-pulse',
        label = locale('vital_signs'),
        distance = 1.5,
        canInteract = function(entity, distance, coords, name, bone)
            local localPlayerState = LocalPlayer.state
            if localPlayerState.isDead or localPlayerState.dead or localPlayerState.knockedout then
                return false
            end

            local groundProp =
                GetClosestObjectOfType(coords.x, coords.y, coords.z, 5.0, `lifepak15`, false, false, false)
            if not groundProp or not DoesEntityExist(groundProp) then
                return
            end

            local player = NetworkGetPlayerIndexFromPed(entity)
            local serverId = GetPlayerServerId(player)
            local state = Player(serverId).state
            return state.isDead or state.knockedout
        end,
        onSelect = function(data)
            local player = NetworkGetPlayerIndexFromPed(data.entity)
            local serverId = GetPlayerServerId(player)
            local state = Player(serverId).state
            local deathState = state.isDead
            if state.knockedout then
                Bridge.notify({
                    title = locale('vital_signs'),
                    description = locale('patient_knockedout'),
                    type = 'inform',
                    icon = 'heart-pulse',
                    duration = 8000,
                })
            elseif deathState == 'knocked' then
                Bridge.notify({
                    title = locale('vital_signs'),
                    description = locale('patient_knocked'),
                    type = 'inform',
                    icon = 'heart-pulse',
                    duration = 8000,
                })
            elseif deathState == 'eliminated' then
                local timeSinceDeath = state.timeSinceDeath or 0
                if GetCloudTimeAsInt() - timeSinceDeath < 30 then
                    Bridge.notify({
                        title = locale('vital_signs'),
                        description = locale('patient_no_pulse'),
                        type = 'inform',
                        icon = 'heart-pulse',
                        duration = 8000,
                    })
                else
                    Bridge.notify({
                        title = locale('vital_signs'),
                        description = locale('patient_dead'),
                        type = 'inform',
                        icon = 'heart-pulse',
                        duration = 8000,
                    })
                end
            end
        end,
    },
    {
        name = 'ambulance_job:startDefib',
        icon = 'fa-solid fa-heart-circle-bolt',
        label = locale('use_defib'),
        distance = 1.5,
        canInteract = function(entity, distance, coords, name, bone)
            local localPlayerState = LocalPlayer.state
            if localPlayerState.isDead or localPlayerState.dead or localPlayerState.knockedout then
                return false
            end

            local groundProp =
                GetClosestObjectOfType(coords.x, coords.y, coords.z, 5.0, `lifepak15`, false, false, false)
            if not groundProp or not DoesEntityExist(groundProp) then
                return
            end

            local player = NetworkGetPlayerIndexFromPed(entity)
            local serverId = GetPlayerServerId(player)
            return Player(serverId).state.isDead == 'eliminated'
        end,
        onSelect = function(data)
            local player = NetworkGetPlayerIndexFromPed(data.entity)
            local serverId = GetPlayerServerId(player)
            local state = Player(serverId).state
            local timeSinceDeath = state.timeSinceDeath or 0

            if
                not lib.progressBar({
                    duration = 3000,
                    label = 'Ready?',
                    useWhileDead = false,
                    canCancel = true,
                    disable = { car = true },
                })
            then
                return
            end

            if not lib.skillCheck('medium') then
                return Bridge.notify({
                    title = locale('defib_unsuccessful'),
                    description = locale('defib_failed'),
                    type = 'error',
                    icon = 'heart-circle-bolt',
                    duration = 6000,
                })
            end

            if
                not lib.progressBar({
                    duration = 3000,
                    label = 'Delivering shock...',
                    useWhileDead = false,
                    disable = { car = true },
                })
            then
                return
            end

            local time = GetCloudTimeAsInt()
            local cprData = state.cprData
            local diedAgo = time - timeSinceDeath > 30
            local performedCpr = cprValid(time, cprData, timeSinceDeath)

            if not performedCpr and diedAgo then
                return Bridge.notify({
                    title = locale('defib_unsuccessful'),
                    description = locale('defib_dead'),
                    type = 'error',
                    icon = 'heart-circle-bolt',
                    duration = 6000,
                })
            end

            if math.random(1, 10) == 1 then
                return Bridge.notify({
                    id = 'ambulance_job:cprValid',
                    title = locale('defib_unsuccessful'),
                    description = locale('defib_ineffective'),
                    type = 'error',
                    icon = 'heart-circle-bolt',
                    duration = 6000,
                })
            end

            Bridge.notify({
                title = locale('defib_successful'),
                type = 'success',
                icon = 'heart-circle-bolt',
                duration = 6000,
            })

            TriggerServerEvent('ambulance_job:successDefib', serverId)
        end,
    },
})

RegisterNetEvent('ambulance_job:forceDropGear', function()
    if defibState == 'none' then
        return
    end
    defibState = 'none'
    deleteDefibProp()
    syncPrompt()
end)

--[[
  None of the four were in the chat autocomplete, so the only way to find them was to
  read this file. They are kept alongside the ambulance options below -- the options
  are the discoverable route, the commands are what gets a medic out of trouble when
  their rig is on the other side of the map.
]]
TriggerEvent('chat:addSuggestion', '/adddefib', 'Take a defibrillator out (EMS, on duty).')
TriggerEvent('chat:addSuggestion', '/dropdefib', 'Set the defibrillator down next to a patient.')
TriggerEvent('chat:addSuggestion', '/pickupdefib', 'Pick the defibrillator back up (within 2m).')
TriggerEvent('chat:addSuggestion', '/removedefib', 'Put the defibrillator away.')

ox_target:addModel(gearVehicles.defib, {
    {
        name = 'ambulance_job:getDefib',
        icon = 'fa-solid fa-heart-circle-bolt',
        label = locale('amb_get_defib'),
        distance = 3.0,
        canInteract = function()
            local state = LocalPlayer.state
            if state.isDead or state.dead or state.knockedout then
                return false
            end
            -- Hidden rather than refused when there is already one out, so the two
            -- options are never both on the vehicle at once.
            return defibState == 'none' and Bridge.isOnDuty()
        end,
        onSelect = takeDefib,
    },
    {
        name = 'ambulance_job:storeDefib',
        icon = 'fa-solid fa-heart-circle-bolt',
        label = locale('amb_store_defib'),
        distance = 3.0,
        canInteract = function()
            local state = LocalPlayer.state
            if state.isDead or state.dead or state.knockedout then
                return false
            end
            -- Carried only. One that is lying on the ground somewhere else is not
            -- yours to stow from here: pick it up first, or /removedefib to bin it
            -- wherever it is.
            return defibState == 'carried' and Bridge.isOnDuty()
        end,
        onSelect = storeDefib,
    },
})

--[[
  client/stretcher.lua has had one of these all along and these two files never did, so
  restarting the resource while a defib was out left the object in the world forever:
  defibState came back as "none", the medic pulled a fresh one, and the orphan stayed
  where it was with nothing left holding a handle to it.
]]
AddEventHandler('onResourceStop', function(resource)
    if resource ~= cache.resource then
        return
    end
    deleteDefibProp()
end)

--[[
  Picking it back up, by targeting the unit on the floor.

  addModel matches every lifepak15 in the world, so canInteract checks the entity is
  *this* medic's dropped one. Two things fall out of that for free: another medic's
  defib is not yours to pick up (which is how the commands behaved -- `prop` is a
  file-local), and the one on your own back while you are carrying it offers nothing.
]]
ox_target:addModel(`lifepak15`, {
    {
        name = 'ambulance_job:pickupDefib',
        icon = 'fa-solid fa-heart-circle-bolt',
        label = locale('pickup_defib'),
        distance = 2.0,
        canInteract = function(entity)
            local state = LocalPlayer.state
            if state.isDead or state.dead or state.knockedout then
                return false
            end
            return defibState == 'dropped' and entity == prop
        end,
        onSelect = pickupDefib,
    },
})
