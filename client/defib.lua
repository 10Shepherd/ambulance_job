local prop = nil
local defibState = "none" -- "none" | "carried" | "dropped"

local function attachDefibProp()
    local coords = GetEntityCoords(cache.ped)
    lib.requestModel(`lifepak15`)
    prop = CreateObject(`lifepak15`, coords.x, coords.y, coords.z, true, false, false)
    while not DoesEntityExist(prop) do Wait(0) end

    AttachEntityToEntity(prop, cache.ped, GetPedBoneIndex(cache.ped, 0x49D9), 0.4, -0.02, -0.0, 45.0, -85.0, -18.29, true, true, false, true, 2, true)
end

local function placePropOnGround()
    if not prop or not DoesEntityExist(prop) then return end

    DetachEntity(prop)
    local coords = GetEntityCoords(prop)
    local found, ground = GetGroundZFor_3dCoord(coords.x, coords.y, coords.z, false)
    SetEntityCoords(prop, coords.x, coords.y, found and ground or coords.z-0.2)
    SetEntityRotation(prop, 0.0, 0.0, 0.0, 2)
    SetEntityHeading(prop, GetEntityHeading(cache.ped)-110)
end

local function deleteDefibProp()
    if prop and DoesEntityExist(prop) then
        DeleteEntity(prop)
    end
    prop = nil
end

RegisterNetEvent("ambulance_job:defibPickedUp", function()
    defibState = "carried"
    attachDefibProp()
end)

-- /adddefib: get a defibrillator (on duty only).
RegisterCommand("adddefib", function()
    if defibState ~= "none" then
        return Bridge.notify({ title = locale("defib_already_have"), type = "error" })
    end
    if not Bridge.isOnDuty() then return end

    TriggerServerEvent("ambulance_job:pickupDefib")
end, false)

-- /dropdefib: put it on the ground, needed to use it on a patient.
RegisterCommand("dropdefib", function()
    if defibState ~= "carried" then return end
    defibState = "dropped"

    lib.requestAnimDict("anim@heists@money_grab@briefcase")
    TaskPlayAnim(cache.ped, "anim@heists@money_grab@briefcase", "put_down_case", 2.0, 8.0, 2000, 32, 0, false, false, false)
    Wait(800)

    placePropOnGround()
end, false)

-- /pickupdefib: pick a dropped one back up onto your back.
RegisterCommand("pickupdefib", function()
    if defibState ~= "dropped" then return end
    if not prop or not DoesEntityExist(prop) then
        defibState = "none"
        return
    end

    local coords = GetEntityCoords(cache.ped)
    if #(coords-GetEntityCoords(prop)) > 2.0 then
        return Bridge.notify({ title = locale("defib_too_far"), type = "error" })
    end

    lib.requestAnimDict("anim@mp_snowball")
    TaskPlayAnim(cache.ped, "anim@mp_snowball", "pickup_snowball", 2.0, 8.0, 1000, 32, 0, false, false, false)
    Wait(500)

    AttachEntityToEntity(prop, cache.ped, GetPedBoneIndex(cache.ped, 0x49D9), 0.4, -0.02, -0.0, 45.0, -85.0, -18.29, true, true, false, true, 2, true)
    defibState = "carried"
end, false)

-- /removedefib: discard it entirely, whether carried or dropped.
RegisterCommand("removedefib", function()
    if defibState == "none" then return end
    defibState = "none"
    deleteDefibProp()
end, false)

local function cprValid(time, cprData, timeSinceDeath)
    if not cprData or not cprData.started then return end

    if cprData.ongoing or not cprData.stopped then return end

    if time-cprData.stopped > 30 or timeSinceDeath-cprData.started > 30 then return end

    return true
end

exports.ox_target:addGlobalPlayer({
    {
        name = "ambulance_job:checkVital",
        icon = "fa-solid fa-heart-pulse",
        label = locale("vital_signs"),
        distance = 1.5,
        canInteract = function(entity, distance, coords, name, bone)
            local localPlayerState = LocalPlayer.state
            if localPlayerState.isDead or localPlayerState.dead or localPlayerState.knockedout then return false end

            local groundProp = GetClosestObjectOfType(coords.x, coords.y, coords.z, 5.0, `lifepak15`, false, false, false)
            if not groundProp or not DoesEntityExist(groundProp) then return end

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
                    title = locale("vital_signs"),
                    description = locale("patient_knockedout"),
                    type = "inform",
                    icon = "heart-pulse",
                    duration = 8000
                })
            elseif deathState == "knocked" then
                Bridge.notify({
                    title = locale("vital_signs"),
                    description = locale("patient_knocked"),
                    type = "inform",
                    icon = "heart-pulse",
                    duration = 8000
                })
            elseif deathState == "eliminated" then
                local timeSinceDeath = state.timeSinceDeath
                if GetCloudTimeAsInt()-timeSinceDeath < 30 then
                    Bridge.notify({
                        title = locale("vital_signs"),
                        description = locale("patient_no_pulse"),
                        type = "inform",
                        icon = "heart-pulse",
                        duration = 8000
                    })
                else
                    Bridge.notify({
                        title = locale("vital_signs"),
                        description = locale("patient_dead"),
                        type = "inform",
                        icon = "heart-pulse",
                        duration = 8000
                    })
                end
            end
        end
    },
    {
        name = "ambulance_job:startDefib",
        icon = "fa-solid fa-heart-circle-bolt",
        label = locale("use_defib"),
        distance = 1.5,
        canInteract = function(entity, distance, coords, name, bone)
            local localPlayerState = LocalPlayer.state
            if localPlayerState.isDead or localPlayerState.dead or localPlayerState.knockedout then return false end

            local groundProp = GetClosestObjectOfType(coords.x, coords.y, coords.z, 5.0, `lifepak15`, false, false, false)
            if not groundProp or not DoesEntityExist(groundProp) then return end

            local player = NetworkGetPlayerIndexFromPed(entity)
            local serverId = GetPlayerServerId(player)
            return Player(serverId).state.isDead == "eliminated"
        end,
        onSelect = function(data)
            local player = NetworkGetPlayerIndexFromPed(data.entity)
            local serverId = GetPlayerServerId(player)
            local state = Player(serverId).state
            local timeSinceDeath = state.timeSinceDeath or 0

            if not lib.progressBar({
                duration = 3000,
                label = "Ready?",
                useWhileDead = false,
                canCancel = true,
                disable = { car = true }
            }) then return end

            if not lib.skillCheck("medium") then
                return Bridge.notify({
                    title = locale("defib_unsuccessful"),
                    description = locale("defib_failed"),
                    type = "error",
                    icon = "heart-circle-bolt",
                    duration = 6000
                })
            end

            if not lib.progressBar({
                duration = 3000,
                label = "Delivering shock...",
                useWhileDead = false,
                disable = { car = true }
            }) then return end

            local time = GetCloudTimeAsInt()
            local cprData = state.cprData
            local diedAgo = time-timeSinceDeath > 30
            local performedCpr = cprValid(time, cprData, timeSinceDeath)

            if not performedCpr and diedAgo then
                return Bridge.notify({
                    title = locale("defib_unsuccessful"),
                    description = locale("defib_dead"),
                    type = "error",
                    icon = "heart-circle-bolt",
                    duration = 6000
                })
            end

            if math.random(1, 10) == 1 then
                return Bridge.notify({
                    id = "ambulance_job:cprValid",
                    title = locale("defib_unsuccessful"),
                    description = locale("defib_ineffective"),
                    type = "error",
                    icon = "heart-circle-bolt",
                    duration = 6000
                })
            end

            Bridge.notify({
                title = locale("defib_successful"),
                type = "success",
                icon = "heart-circle-bolt",
                duration = 6000
            })

            TriggerServerEvent("ambulance_job:successDefib", serverId)
        end
    }
})

RegisterNetEvent("ambulance_job:forceDropGear", function()
    if defibState == "none" then return end
    defibState = "none"
    deleteDefibProp()
end)
