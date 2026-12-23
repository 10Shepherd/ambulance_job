local gearVehicles = require('data.gear')
local ox_target = exports.ox_target

local oldMovement = nil
local bagEntity = nil
local medbagState = 'none' -- "none" | "carried" | "dropped"

local function attachBagToPed()
    oldMovement = GetPedMovementClipset(cache.ped)

    AttachEntityToEntity(
        bagEntity,
        cache.ped,
        GetPedBoneIndex(cache.ped, 0xDEAD),
        0.38,
        -0.1,
        -0.02,
        -86.87,
        -85.0,
        -18.29,
        true,
        true,
        false,
        true,
        2,
        true
    )

    lib.requestAnimSet('clipset@move@trash_fast_turn')
    SetPedMovementClipset(cache.ped, 'clipset@move@trash_fast_turn', 0.1)
    SetPlayerSprint(cache.playerId, false)
    SetPedMoveRateOverride(cache.ped, 0.95)

    CreateThread(function()
        lib.requestAnimDict('anim@heists@narcotics@trash')

        while medbagState == 'carried' and bagEntity and DoesEntityExist(bagEntity) do
            Wait(100)
            local moving = IsPedWalking(cache.ped) or IsPedSprinting(cache.ped) or IsPedRunning(cache.ped)
            if not moving and not IsEntityPlayingAnim(cache.ped, 'anim@heists@narcotics@trash', 'idle', 3) then
                TaskPlayAnim(cache.ped, 'anim@heists@narcotics@trash', 'idle', 1.0, 1.0, -1, 49, 0, false, false, false)
            elseif moving and IsEntityPlayingAnim(cache.ped, 'anim@heists@narcotics@trash', 'idle', 3) then
                StopAnimTask(cache.ped, 'anim@heists@narcotics@trash', 'idle', 2.0)
            end
        end
        StopAnimTask(cache.ped, 'anim@heists@narcotics@trash', 'idle', 2.0)
    end)
end

--[[
  Same three natives in the same order as client/defib.lua, for the same reason: the bag
  was created networked but unclaimed, DeleteEntity on it did nothing, and putting it
  away left it on the medic's back with no handle left to remove it by. See the note
  there. ResetWalk stays part of this -- storing the bag has to give the walk back.
]]
local function deleteBag()
    if bagEntity and DoesEntityExist(bagEntity) then
        SetEntityAsMissionEntity(bagEntity, true, true)
        DetachEntity(bagEntity, true, false)
        DeleteEntity(bagEntity)
    end
    bagEntity = nil
    ResetWalk(`clipset@move@trash_fast_turn`, oldMovement)
end

local function createAndAttachBag()
    local coords = GetEntityCoords(cache.ped)
    lib.requestModel(`xm_prop_x17_bag_med_01a`)
    local obj = CreateObject(`xm_prop_x17_bag_med_01a`, coords.x, coords.y, coords.z, true, true, false)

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

    -- Into a local first, then `bagEntity`, dropping anything already there: the yields
    -- above let two overlapping pickups both get here. attachBagToPed reads bagEntity,
    -- so the assignment has to come before it, and it re-applies the clipset deleteBag
    -- just reset.
    deleteBag()
    bagEntity = obj

    attachBagToPed()
end

local function placeBagOnGround()
    if not bagEntity or not DoesEntityExist(bagEntity) then
        return
    end

    DetachEntity(bagEntity)
    local coords = GetEntityCoords(bagEntity)
    local found, ground = GetGroundZFor_3dCoord(coords.x, coords.y, coords.z, false)
    SetEntityCoords(bagEntity, coords.x, coords.y, found and ground or coords.z - 0.2)
    SetEntityRotation(bagEntity, 0.0, 0.0, 0.0, 2)
    SetEntityHeading(bagEntity, GetEntityHeading(cache.ped) - 110)
    ResetWalk(`clipset@move@trash_fast_turn`, oldMovement)
end

--[[
  Same shape as client/defib.lua: one function per action, shared by the chat command,
  the "[E]" prompt and the ambulance. See the note there about load order -- GearPrompt
  is only ever called at runtime, never at file scope.
]]
local dropMedbag, pickupMedbag

--- Carried only, as with the defib: see the note there.
local function syncPrompt()
    if medbagState ~= 'carried' then
        return GearPrompt('medbag', nil)
    end

    GearPrompt('medbag', {
        label = locale('medbag_label'),
        icon = 'briefcase-medical',
        drop = function()
            dropMedbag()
        end,
    })
end

RegisterNetEvent('ambulance_job:bagPickedUp', function()
    medbagState = 'carried'
    createAndAttachBag()
    syncPrompt()
end)

--- On duty, and not already carrying one.
local function takeMedbag()
    if medbagState ~= 'none' then
        return Bridge.notify({ title = locale('medbag_already_have'), type = 'error' })
    end
    -- Say why, as /adddefib does: a bare `return` here looked exactly like the
    -- command not existing.
    if not Bridge.isOnDuty() then
        return Bridge.notify({ title = locale('must_be_on_duty'), type = 'error' })
    end

    TriggerServerEvent('ambulance_job:pickupBag')
end

dropMedbag = function()
    if medbagState ~= 'carried' then
        return
    end
    medbagState = 'dropped'
    -- Before the animation: see client/defib.lua. It also ends the carry thread in
    -- attachBagToPed, which loops on medbagState == "carried".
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

    placeBagOnGround()
end

pickupMedbag = function()
    if medbagState ~= 'dropped' then
        return
    end
    if not bagEntity or not DoesEntityExist(bagEntity) then
        medbagState = 'none'
        return syncPrompt()
    end

    local coords = GetEntityCoords(cache.ped)
    if #(coords - GetEntityCoords(bagEntity)) > 2.0 then
        return Bridge.notify({ title = locale('medbag_too_far'), type = 'error' })
    end

    lib.requestAnimDict('anim@mp_snowball')
    TaskPlayAnim(cache.ped, 'anim@mp_snowball', 'pickup_snowball', 2.0, 8.0, 1000, 32, 0, false, false, false)
    Wait(500)

    medbagState = 'carried'
    syncPrompt()
    attachBagToPed()
end

local function storeMedbag()
    if medbagState == 'none' then
        return
    end
    medbagState = 'none'
    deleteBag()
    syncPrompt()
end

RegisterCommand('addmedbag', takeMedbag, false)
RegisterCommand('dropmedbag', dropMedbag, false)
RegisterCommand('pickupmedbag', pickupMedbag, false)
RegisterCommand('removemedbag', storeMedbag, false)

RegisterNetEvent('ambulance_job:forceDropGear', function()
    if medbagState == 'none' then
        return
    end
    medbagState = 'none'
    deleteBag()
    syncPrompt()
end)

-- Kept alongside the ambulance options below. See the note in client/defib.lua.
TriggerEvent('chat:addSuggestion', '/addmedbag', 'Take a medbag out (EMS, on duty).')
TriggerEvent('chat:addSuggestion', '/dropmedbag', 'Set the medbag down.')
TriggerEvent('chat:addSuggestion', '/pickupmedbag', 'Pick the medbag back up (within 2m).')
TriggerEvent('chat:addSuggestion', '/removemedbag', 'Put the medbag away.')

ox_target:addModel(gearVehicles.medbag, {
    {
        name = 'ambulance_job:getMedbag',
        icon = 'fa-solid fa-briefcase-medical',
        label = locale('amb_get_medbag'),
        distance = 3.0,
        canInteract = function()
            local state = LocalPlayer.state
            if state.isDead or state.dead or state.knockedout then
                return false
            end
            return medbagState == 'none' and Bridge.isOnDuty()
        end,
        onSelect = takeMedbag,
    },
    {
        name = 'ambulance_job:storeMedbag',
        icon = 'fa-solid fa-briefcase-medical',
        label = locale('amb_store_medbag'),
        distance = 3.0,
        canInteract = function()
            local state = LocalPlayer.state
            if state.isDead or state.dead or state.knockedout then
                return false
            end
            -- Carried only, as with the defib.
            return medbagState == 'carried' and Bridge.isOnDuty()
        end,
        onSelect = storeMedbag,
    },
})

-- See the note on the same handler in client/defib.lua: without this, restarting the
-- resource orphaned the bag. deleteBag also puts the walk clipset back, which matters
-- more here -- a restart mid-carry used to leave the medic doing the trash-carry walk
-- with nothing in their hands and no way to clear it.
AddEventHandler('onResourceStop', function(resource)
    if resource ~= cache.resource then
        return
    end
    deleteBag()
end)

-- Picking it back up, by targeting the bag on the floor. See the note on the same
-- option in client/defib.lua -- the entity check matters more here, because
-- xm_prop_x17_bag_med_01a is a base-game prop that exists in the world already.
ox_target:addModel(`xm_prop_x17_bag_med_01a`, {
    {
        name = 'ambulance_job:pickupMedbag',
        icon = 'fa-solid fa-briefcase-medical',
        label = locale('pickup_medbag'),
        distance = 2.0,
        canInteract = function(entity)
            local state = LocalPlayer.state
            if state.isDead or state.dead or state.knockedout then
                return false
            end
            return medbagState == 'dropped' and entity == bagEntity
        end,
        onSelect = pickupMedbag,
    },
})
