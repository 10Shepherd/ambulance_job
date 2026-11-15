local oldMovement = nil
local bagEntity = nil
local medbagState = "none" -- "none" | "carried" | "dropped"

local function attachBagToPed()
    oldMovement = GetPedMovementClipset(cache.ped)

    AttachEntityToEntity(bagEntity, cache.ped, GetPedBoneIndex(cache.ped, 0xDEAD), 0.38, -0.1, -0.02, -86.87, -85.0, -18.29, true, true, false, true, 2, true)

    lib.requestAnimSet("clipset@move@trash_fast_turn")
    SetPedMovementClipset(cache.ped, "clipset@move@trash_fast_turn", 0.1)
    SetPlayerSprint(cache.playerId, false)
    SetPedMoveRateOverride(cache.ped, 0.95)

    CreateThread(function()
        lib.requestAnimDict("anim@heists@narcotics@trash")

        while medbagState == "carried" and bagEntity and DoesEntityExist(bagEntity) do
            Wait(100)
            local moving = IsPedWalking(cache.ped) or IsPedSprinting(cache.ped) or IsPedRunning(cache.ped)
            if not moving and not IsEntityPlayingAnim(cache.ped, "anim@heists@narcotics@trash", "idle", 3) then
                TaskPlayAnim(cache.ped, "anim@heists@narcotics@trash", "idle", 1.0, 1.0, -1, 49, 0, false, false, false)
            elseif moving and IsEntityPlayingAnim(cache.ped, "anim@heists@narcotics@trash", "idle", 3) then
                StopAnimTask(cache.ped, "anim@heists@narcotics@trash", "idle", 2.0)
            end
        end
        StopAnimTask(cache.ped, "anim@heists@narcotics@trash", "idle", 2.0)
    end)
end

local function createAndAttachBag()
    local coords = GetEntityCoords(cache.ped)
    lib.requestModel(`xm_prop_x17_bag_med_01a`)
    bagEntity = CreateObject(`xm_prop_x17_bag_med_01a`, coords.x, coords.y, coords.z, true, false, false)
    while not DoesEntityExist(bagEntity) do Wait(0) end

    attachBagToPed()
end

local function placeBagOnGround()
    if not bagEntity or not DoesEntityExist(bagEntity) then return end

    DetachEntity(bagEntity)
    local coords = GetEntityCoords(bagEntity)
    local found, ground = GetGroundZFor_3dCoord(coords.x, coords.y, coords.z, false)
    SetEntityCoords(bagEntity, coords.x, coords.y, found and ground or coords.z-0.2)
    SetEntityRotation(bagEntity, 0.0, 0.0, 0.0, 2)
    SetEntityHeading(bagEntity, GetEntityHeading(cache.ped)-110)
    ResetWalk(`clipset@move@trash_fast_turn`, oldMovement)
end

local function deleteBag()
    if bagEntity and DoesEntityExist(bagEntity) then
        DeleteEntity(bagEntity)
    end
    bagEntity = nil
    ResetWalk(`clipset@move@trash_fast_turn`, oldMovement)
end

RegisterNetEvent("ambulance_job:bagPickedUp", function()
    medbagState = "carried"
    createAndAttachBag()
end)

-- /addmedbag: get a medbag (on duty only).
RegisterCommand("addmedbag", function()
    if medbagState ~= "none" then
        return Bridge.notify({ title = locale("medbag_already_have"), type = "error" })
    end
    if not Bridge.isOnDuty() then return end

    TriggerServerEvent("ambulance_job:pickupBag")
end, false)

-- /dropmedbag: set it down on the ground.
RegisterCommand("dropmedbag", function()
    if medbagState ~= "carried" then return end
    medbagState = "dropped"

    lib.requestAnimDict("anim@heists@money_grab@briefcase")
    TaskPlayAnim(cache.ped, "anim@heists@money_grab@briefcase", "put_down_case", 2.0, 8.0, 2000, 32, 0, false, false, false)
    Wait(800)

    placeBagOnGround()
end, false)

-- /pickupmedbag: pick a dropped one back up onto your back.
RegisterCommand("pickupmedbag", function()
    if medbagState ~= "dropped" then return end
    if not bagEntity or not DoesEntityExist(bagEntity) then
        medbagState = "none"
        return
    end

    local coords = GetEntityCoords(cache.ped)
    if #(coords-GetEntityCoords(bagEntity)) > 2.0 then
        return Bridge.notify({ title = locale("medbag_too_far"), type = "error" })
    end

    lib.requestAnimDict("anim@mp_snowball")
    TaskPlayAnim(cache.ped, "anim@mp_snowball", "pickup_snowball", 2.0, 8.0, 1000, 32, 0, false, false, false)
    Wait(500)

    medbagState = "carried"
    attachBagToPed()
end, false)

-- /removemedbag: discard it entirely, whether carried or dropped.
RegisterCommand("removemedbag", function()
    if medbagState == "none" then return end
    medbagState = "none"
    deleteBag()
end, false)

RegisterNetEvent("ambulance_job:forceDropGear", function()
    if medbagState == "none" then return end
    medbagState = "none"
    deleteBag()
end)
