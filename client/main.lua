local data_animations = require('data.animations')
local data_weapons = require('data.weapons')
local data_bone_settings = require('data.bone_settings')
local data_bones = require('data.bones')
local data_knockout = require('data.knockout')
local data_death = require('data.death')
local data_walks = require('data.walks')
local data_config = require('data.config')

local respawnKeybindLetter = ''
local randomDeathAnim = nil
local downAnim = nil
local deathState = nil
local lastSync = nil
local bleedOutTimer = nil
local knockedOut = false
local bleeding = 0
local bodyBonesDamage = lib.table.deepclone(data_bone_settings)
local oldMovement = nil
local lastDeadFound = nil
local selfDamageUntil = 0

--- Damage this resource applies to its own player: bleeding out, and the slow bleed
--- while knocked down. See updateBodyDamage for why it has to be marked.
--- The window is wide enough for the damage event to land (it fires within a frame or
--- two) and narrow enough that a real hit taken in the same instant is rarely lost --
--- 200ms out of the 3s bleed tick. Shorten it if a hit ever goes unrecorded.
local function applySelfDamage(ped, amount)
    selfDamageUntil = GetGameTimer() + 200
    ApplyDamageToPed(ped, amount)
end

function BlockActions(status, ignoreInv, ignoreTarget)
    LocalPlayer.state.blockHandsUp = status

    if not ignoreInv then
        LocalPlayer.state.invBusy = status
    end

    if not ignoreTarget then
        exports.ox_target:disableTargeting(status)
    end

    if GetResourceState('npwd') == 'started' then
        exports.npwd:setPhoneDisabled(status)
    end
end

function Teleport(ped, coords, withVehicle)
    FreezeEntityPosition(ped, true)
    StartPlayerTeleport(cache.playerId, coords.x, coords.y, coords.z, coords.w, withVehicle, true, true)
    while IsPlayerTeleportActive() or not HasCollisionLoadedAroundEntity(ped) do
        Wait(10)
    end
end

function GetTotalDamageType(body, damageType)
    if not body then
        return 0
    end

    local value = 0
    for _, info in pairs(body) do
        if info[damageType] then
            value += info[damageType]
        end
    end
    return value
end

function ResetWalk(checkWalk, previousMovement)
    local ped = cache.ped
    if GetPedMovementClipset(ped) ~= checkWalk then
        return
    end

    SetPedMoveRateOverride(ped, 1.0)

    local movement = data_walks[previousMovement]
    ResetPedMovementClipset(ped, 0)

    if movement then
        return SetPedMovementClipset(ped, movement, true)
    end
end

local function revivePlayer()
    local oldPed = cache.ped
    local seat = cache.seat
    local veh = cache.vehicle
    local coords = GetEntityCoords(oldPed)
    NetworkResurrectLocalPlayer(coords.x, coords.y, coords.z, GetEntityHeading(oldPed), true, true, false)

    local ped = PlayerPedId()
    if oldPed ~= ped then
        SetEntityLocallyInvisible(oldPed)
        DeleteEntity(oldPed)
        ClearAreaOfPeds(coords.x, coords.y, coords.z, 0.2, false)
    end

    if veh and veh ~= 0 then
        SetPedIntoVehicle(ped, veh, seat)
    end

    OnesyncEnableRemoteAttachmentSanitization(true)
    if GetResourceState('police_job') == 'started' then
        exports.police_job:toggleHandsUp(false, 'hu')
    end
end

local function getNearestRespawnPoint()
    local locations = data_death.mourgeRespawn
    local nearestDist = nil
    local nearestCoords = nil
    local pedCoords = GetEntityCoords(cache.ped)

    for i = 1, #locations do
        local loc = locations[i]
        local dist = #(loc.xyz - pedCoords)
        if not nearestCoords or not nearestDist or dist < nearestDist then
            nearestCoords = loc
            nearestDist = dist
        end
    end

    return nearestCoords
end

--- Severity that EMS can actually do something about. For a typed injury this is the
--- same number as info.severity; blunt trauma (see updateBodyDamage) is excluded
--- because no item clears it, so limping on it would limp the player until they died.
local function getTreatableSeverity(info)
    return (info.fracture or 0) + (info.burn or 0) + (info.bleeding or 0) + (info.suffocating or 0)
end

-- injured walking style set depending on body part injury.
local function hurtWalk()
    local movement = GetPedMovementClipset(cache.ped)
    if movement ~= `move_m@injured` then
        oldMovement = movement
    end

    Wait(500)

    for _, info in pairs(bodyBonesDamage) do
        if info.causeLimp and getTreatableSeverity(info) > 1.0 then
            lib.requestAnimSet('move_m@injured')
            SetPedMovementClipset(cache.ped, 'move_m@injured', 1)
            SetPlayerSprint(cache.playerId, false)
            SetPedMoveRateOverride(cache.ped, 0.95)
            return true
        end
    end

    ResetWalk(`move_m@injured`, oldMovement)
end

-- get body damage based on body parts.
local function getInjuredBoneData(bones)
    local data = {}
    for bone, info in pairs(bones) do
        if info.severity <= 0 then
            goto skip
        end

        if not data[bone] then
            data[bone] = info
        else
            local limb = data[bone]
            limb.suffocating = info.suffocating
            limb.fracture = info.fracture
            limb.burn = info.burn
            limb.bleeding = info.bleeding
            limb.severity = info.severity
        end

        ::skip::
    end
    return data
end

-- update the statebag for the body damage.
local function updateInjuryStatus()
    local state = Player(cache.serverId).state
    state:set('injuries', getInjuredBoneData(bodyBonesDamage), true)
end

local function getRandomDeathAnim()
    return data_animations[math.random(1, #data_animations)]
end

local function getPlayerPostal()
    if GetResourceState('ModernHUD') == 'started' then
        return exports['ModernHUD']:getPostal()
    elseif GetResourceState('nearest-postal') == 'started' then
        return exports['nearest-postal']:getPostal()
    end
end

-- handle player death based on death state.
local function setDead(ped, dict, clip, newDeathState)
    if deathState == newDeathState then
        return
    end

    local respawnTimer = nil
    local deadTime = data_death.timer
    local lastCheckTime = GetCloudTimeAsInt()
    deathState = newDeathState

    if newDeathState == 'eliminated' then
        SetEntityHealth(ped, 100)
        SendNUIMessage({ type = 'eliminated', text = locale('ui_eliminated') })
        respawnTimer = data_death.timer

        local state = Player(cache.serverId).state
        state:set('timeSinceDeath', lastCheckTime, true)

        SetTimeout(2000, function()
            if LocalPlayer.state.onStretcher then
                local stretcher = GetNearestStretcher(GetEntityCoords(ped))
                if DoesEntityExist(stretcher) then
                    AttachPlayerToStretcher(stretcher)
                end
            end
        end)
    else
        SendNUIMessage({ type = 'knocked_down', text = locale('ui_knocked_down') })
        SetEntityHealth(ped, GetEntityMaxHealth(ped))
        SetTimeout(500, function()
            bleeding = 1.0
        end)
        SetTimeout(10000, function()
            if deathState ~= 'knocked' then
                return
            end
            SendNUIMessage({ type = 'knocked_down', text = locale('ui_knocked_down_signal') })
            CreateThread(function()
                while deathState == 'knocked' do
                    if IsControlJustPressed(0, 47) then
                        SendNUIMessage({ type = 'send_signal', text = locale('ui_send_signal') })

                        local coords = GetEntityCoords(cache.ped)
                        local zoneName = GetLabelText(GetNameOfZone(coords.x, coords.y, coords.z))
                        local street = GetStreetNameFromHashKey(GetStreetNameAtCoord(coords.x, coords.y, coords.z))
                        local postal = getPlayerPostal()
                        local location = postal and ('%s %s (%s)'):format(street, zoneName, postal)
                            or ('%s %s'):format(street, zoneName)
                        TriggerServerEvent('ambulance_job:sendSignal', location, coords)
                        break
                    end
                    Wait(0)
                end
            end)
        end)
    end

    CreateThread(function()
        while LocalPlayer.state.dead and deathState == newDeathState do
            local ped = cache.ped
            local onStretcher = LocalPlayer.state.onStretcher

            if onStretcher and not IsEntityPlayingAnim(ped, 'anim@gangops@morgue@table@', 'body_search', 3) then
                TaskPlayAnim(
                    ped,
                    'anim@gangops@morgue@table@',
                    'body_search',
                    47.0,
                    47.0,
                    -1,
                    1,
                    0,
                    false,
                    false,
                    false
                )
            elseif not onStretcher and not IsEntityPlayingAnim(ped, dict, clip, 3) then
                TaskPlayAnim(ped, dict, clip, 47.0, 47.0, -1, 1, 0, false, false, false)
            end

            if newDeathState == 'eliminated' then
                SetPedDiesWhenInjured(ped, false)
                SetEntityCanBeDamaged(ped, false)
                SetEntityInvincible(ped, true)
                SetPlayerInvincible(cache.playerId, true)

                local time = GetCloudTimeAsInt()
                if deadTime > 0 and time - lastCheckTime > 0 then
                    lastCheckTime = time
                    deadTime -= 1
                    SendNUIMessage({
                        type = 'update_respawn_timer',
                        text = locale('ui_respawn_timer', deadTime),
                    })
                elseif deadTime == 0 then
                    SendNUIMessage({
                        type = 'update_respawn_available',
                        text = locale('ui_respawn_available', respawnKeybindLetter),
                    })
                end
            else
                local time = GetCloudTimeAsInt()
                if time - lastCheckTime > data_death.damageInterval then
                    lastCheckTime = time

                    if bleeding and bleeding > 0 then
                        applySelfDamage(ped, data_death.damage)
                    end

                    DoScreenFadeOut(500)
                    SetTimeout(200, function()
                        DoScreenFadeIn(500)
                    end)
                end
            end

            SetEveryoneIgnorePlayer(ped, true)
            SetPedCanBeTargetted(ped, false)
            SetBlockingOfNonTemporaryEvents(ped, true)
            SetPedCanRagdollFromPlayerImpact(ped, false)

            -- was Wait(0). Nothing above needs a frame's resolution: the flags persist
            -- once set, the animation is only re-tasked when IsEntityPlayingAnim says it
            -- stopped, and both timers tick in whole seconds.
            Wait(100)
        end
    end)
end

-- set stateags and determine animation that should be playing.
local function setDeathState(newState)
    if knockedOut or deathState == 'eliminated' then
        return
    end

    knockedOut = false
    local ped = PlayerPedId()

    if LocalPlayer.state.dead and deathState == 'knocked' then
        newState = 'eliminated'
    end

    local state = Player(cache.serverId).state
    state:set('isDead', newState, true)
    state:set('injuries', getInjuredBoneData(bodyBonesDamage), true)
    LocalPlayer.state.dead = true

    BlockActions(true)

    downAnim = downAnim or getRandomDeathAnim()
    local anim = downAnim[cache.vehicle and 'vehicle' or newState]
    local dict, clip = anim[1], anim[2]
    lib.requestAnimDict(dict)
    setDead(ped, dict, clip, newState)
end

local function minutesToSeconds(minutes)
    return minutes * 60
end

local function updatePreviousPlayerDeath()
    exports.spawnmanager:setAutoSpawn(false)
    SetPlayerHealthRechargeMultiplier(cache.playerId, 0.0)

    if not Bridge.isDead() then
        return
    end

    local sinceDeath = Bridge.sinceDeath()
    if sinceDeath then
        local time = GetCloudTimeAsInt()
        if time - sinceDeath > minutesToSeconds(data_death.spawnAsDeadTime or 15) then
            return
        end
    end

    revivePlayer()
    setDeathState('knocked')
end

local function setPlayerKnockedOut()
    local state = Player(cache.serverId).state
    state:set('knockedout', true, true)
    SendNUIMessage({ type = 'knocked_out', text = locale('ui_knocked_out') })
    knockedOut = true
    local timeKnocked = GetCloudTimeAsInt()

    CreateThread(function()
        while knockedOut and GetCloudTimeAsInt() - timeKnocked < 30 do
            SetPedToRagdoll(cache.ped, 5000, 5000, 0, true, true, false)
            Wait(500)
        end

        if state.knockedout then
            state:set('knockedout', false, true)
        end

        if not knockedOut then
            return
        end
        SendNUIMessage({ type = 'ambulance_reset' })
        knockedOut = false
    end)
end

local function revive()
    deathState = nil
    lastDeadFound = nil
    bleeding = 0
    bodyBonesDamage = lib.table.deepclone(data_bone_settings)
    SendNUIMessage({ type = 'ambulance_reset' })
    local state = Player(cache.serverId).state
    state:set('isDead', false, true)
    state:set('injuries', false, true)
    state:set('cprData', nil, true)
    LocalPlayer.state.dead = false
    LocalPlayer.state.onStretcher = false

    if knockedOut then
        state:set('knockedout', false, true)
        knockedOut = false
    end

    BlockActions(false)
    ResetWalk(`move_m@injured`, oldMovement)

    OnesyncEnableRemoteAttachmentSanitization(true)
    if GetResourceState('police_job') == 'started' then
        exports.police_job:toggleHandsUp(false, 'hu')
    end
end

exports('revive', revive)

-- death event from client/modules/death.lua.
AddEventHandler('ambulance_job:playerEliminated', function(info)
    Wait(2000)
    revivePlayer()

    -- set player as knocked out if injured with a non lethal weapon.
    if not deathState and lib.table.contains(data_knockout, info.deathCause) then
        return setPlayerKnockedOut()
    end

    -- set player as knocked down dead if injured any other way.
    setDeathState('knocked')
end)

AddEventHandler('onResourceStart', function(resourceName)
    if cache.resource ~= resourceName then
        return
    end
    Wait(1000)
    updatePreviousPlayerDeath()
end)

RegisterNetEvent('ambulance_job:revivePlayer', function()
    if source == '' then
        return
    end
    revive()
end)

RegisterNetEvent('ambulance_job:playerLoaded', function(player)
    Wait(4000)
    updatePreviousPlayerDeath()
    OnesyncEnableRemoteAttachmentSanitization(true)
end)

RegisterNetEvent('ambulance_job:hasExitedVehicle', function()
    Wait(500)
    local state = LocalPlayer.state
    if state.isDead or state.dead or state.knockedout or IsPedFatallyInjured(cache.ped) then
        local prevDeathState = deathState
        deathState = nil
        Wait(500)
        setDeathState(prevDeathState)
    end
end)

lib.onCache('ped', function()
    SetPlayerHealthRechargeMultiplier(cache.playerId, 0.0)
end)

CreateThread(function()
    local notifyInfo = {
        id = 'playerBleeding',
        icon = 'droplet',
        iconColor = '#eb4034',
        duration = 4000,
        position = 'top-center',
    }

    -- Fractional damage carried over between ticks. ApplyDamageToPed only takes whole
    -- numbers, and the damage this tick used to be math.floor(bleeding/2), which threw
    -- the remainder away every time instead of saving it. Almost every single wound in
    -- data/weapons.lua is under 2.0 severity -- a pistol round is 1.0, a knife 1.5, a
    -- bottle 0.4 -- so one wound floored to exactly 0 damage, no notification and no
    -- bleed out, on every tick forever: bleeding had no effect on health at all unless
    -- the player took two or more serious hits. Keeping the remainder means a 1.0 bleed
    -- costs 1 HP every other tick rather than nothing.
    local damageCarry = 0.0

    while true do
        Wait(3000)
        local ped = cache.ped

        if bleeding <= 0 then
            damageCarry = 0.0
        else
            damageCarry += bleeding * (data_death.bleedDamage or 0.5)
            local bleed = math.floor(damageCarry)
            damageCarry -= bleed

            if bleed > 0 and (GetEntityHealth(ped) - 100) > bleed and not deathState then
                applySelfDamage(ped, bleed)
                notifyInfo.title = locale('you_are_bleeding')
                Bridge.notify(notifyInfo)
            elseif bleed > 0 and not deathState then
                bleedOutTimer = GetCloudTimeAsInt()
                setDeathState('knocked')
                notifyInfo.title = locale('you_need_help')
                Bridge.notify(notifyInfo)
            -- no longer gated on bleed > 0: whether this particular tick happened to round
            -- up to a whole point of damage has nothing to do with whether the bleed out
            -- timer has run down.
            elseif
                deathState == 'knocked'
                and bleedOutTimer
                and GetCloudTimeAsInt() - bleedOutTimer > (data_death.bleedOutTime or 120)
            then
                setDeathState('eliminated')
                notifyInfo.title = locale('you_bled_out')
                Bridge.notify(notifyInfo)
            end
        end

        local isPedDead = IsPedFatallyInjured(ped) or IsEntityDead(ped) or IsPlayerDead(cache.playerId)
        if isPedDead and not deathState then
            local time = GetCloudTimeAsInt()

            if not lastDeadFound then
                lastDeadFound = time
            end

            if time - lastDeadFound > 5 then
                setDeathState('knocked')
            end
        end
    end
end)

function getLastDamagingWeapon(ped)
    -- GetPedCauseOfDeath names the weapon outright, so the scan below is a fallback
    -- now. That scan is a HasPedBeenDamagedByWeapon for every entry in data.weapons
    -- times three damage types -- a few hundred natives in one frame, on death -- and
    -- it returns whichever matching entry a pairs() walk reaches first, which is not
    -- necessarily the one that did the damage.
    local cause = GetPedCauseOfDeath(ped)

    -- data.weapons is keyed by the unsigned hash the `WEAPON_x` literals produce, and a
    -- native can hand a hash above 2^31 back as a negative number, so it is normalised
    -- before being used as a key
    if cause and cause < 0 then
        cause = cause + 0x100000000
    end

    local causeInfo = cause and cause ~= 0 and data_weapons[cause]

    if causeInfo then
        ClearEntityLastDamageEntity(ped)
        return causeInfo, cause
    end

    for i = 0, 2 do
        for weapon, info in pairs(data_weapons) do
            if HasPedBeenDamagedByWeapon(ped, weapon, i) then
                ClearEntityLastDamageEntity(ped)
                -- the hash is returned too so callers can tell a vehicle collision
                -- apart from a gunshot (see client/modules/death.lua)
                return info, weapon
            end
        end
    end
end

function getBodyDamage()
    return bodyBonesDamage
end

function updateBodyDamage(bone, damageWeapon)
    local boneName = data_bones[bone]
    if not boneName or not damageWeapon then
        return
    end

    -- our own bleed damage echoing back through CEventNetworkEntityDamage, carrying the
    -- sticky weapon and bone of the wound that caused it. See applySelfDamage.
    if GetGameTimer() < selfDamageUntil then
        return
    end

    -- Light hits used to be thrown away here by a gate on standing health: anything that
    -- left the player above about 87% of max recorded nothing at all, so a punch, a single
    -- pistol round and most melee swings never became injuries, and because health
    -- regenerates between hits they never added up to the gate either. Only a crash took
    -- enough health in one hit to get through, which is why vehicle injuries were the only
    -- ones EMS ever saw. The gate is a share of max health lost now and
    -- data/config.lua leaves it at 0, so every hit from a weapon in data/weapons.lua is
    -- recorded.
    local minLoss = data_config.minHealthLossForInjury or 0
    if minLoss > 0 then
        local ped = cache.ped
        local maxHealth = GetEntityMaxHealth(ped)
        local lost = maxHealth > 0 and ((maxHealth - GetEntityHealth(ped)) / maxHealth) * 100 or 0

        if lost < minLoss then
            return
        end
    end

    -- data/bones.lua maps GTA's "no bone" index 0 to "NONE" and data/bone_settings.lua
    -- has no part by that name, so this used to index a nil table and throw. The error
    -- came out of the gameEventTriggered handler in client/modules/death.lua, which
    -- aborted it along with the death detection that runs after it. Damage GTA reports
    -- without a bone is whole-body anyway -- explosions, fire, drowning, exhaustion --
    -- so record it on the torso instead of losing it. Replace the fallback with a
    -- `return` if those should go unrecorded.
    local boneInfo = bodyBonesDamage[boneName] or bodyBonesDamage.UPPER_BODY
    if not boneInfo then
        return
    end

    local updateDamageOn = { 'fracture', 'burn', 'bleeding', 'suffocating' }
    local typedDamage = false

    for i = 1, #updateDamageOn do
        local item = updateDamageOn[i]
        if damageWeapon[item] then
            typedDamage = true
            if not boneInfo[item] then
                boneInfo[item] = 0
            end
            boneInfo[item] += damageWeapon.severity
            boneInfo.severity += damageWeapon.severity
        end
    end

    -- Blunt trauma. 22 entries in data/weapons.lua -- fists, nightstick, knuckles,
    -- flashlight, stun rod and the rest -- carry a severity and an injury label but
    -- none of the four damage types above, so this loop added nothing whatsoever: the
    -- bone stayed at severity 0, getInjuredBoneData's `severity <= 0` filter dropped
    -- it, and someone beaten to death showed up with no injuries at all. Record the
    -- severity so the injury exists and EMS can see it. Nothing in the item list
    -- treats a bruise, so it stays informational and deliberately does not drive the
    -- limp -- see getTreatableSeverity above.
    if not typedDamage then
        boneInfo.severity += damageWeapon.severity
    end

    if not boneInfo.injury then
        boneInfo.injury = {}
    end

    if not lib.table.contains(boneInfo.injury, damageWeapon.injury) then
        boneInfo.injury[#boneInfo.injury + 1] = damageWeapon.injury
    end

    bleeding = GetTotalDamageType(bodyBonesDamage, 'bleeding')
    hurtWalk()
    updateInjuryStatus()
end

exports('getLastDamagingWeapon', getLastDamagingWeapon)

exports('getBodyDamage', getBodyDamage)

exports('updateBodyDamage', updateBodyDamage)

local respawnKeybind = lib.addKeybind({
    name = 'respawn',
    description = locale('respawn_when_dead'),
    defaultKey = data_death.keybind,
    onPressed = function(self)
        if not LocalPlayer.state.dead or deathState ~= 'eliminated' then
            return
        end

        local state = Player(cache.serverId).state
        if not state or GetCloudTimeAsInt() - (state.timeSinceDeath or 0) < data_death.timer then
            return
        end

        deathState = nil
        DoScreenFadeOut(500)
        Wait(500)

        TriggerServerEvent('ambulance_job:respawnPlayer')
        BlockActions(false)
        Wait(200)

        local coords = getNearestRespawnPoint()
        Teleport(cache.ped, coords, false)

        DoScreenFadeIn(500)
    end,
})

respawnKeybindLetter = GetControlInstructionalButton(0, respawnKeybind.hash, 1):sub(3)

RegisterNetEvent('ambulance_job:successDefib', function()
    if source == '' then
        return
    end
    deathState = nil
    setDeathState('knocked')
end)

AddStateBagChangeHandler('injuries', nil, function(bagName, key, value, reserved, replicated)
    local ply = GetPlayerFromStateBagName(bagName)
    if ply == 0 or replicated then
        return
    end

    local src = GetPlayerServerId(ply)
    if src ~= cache.serverId or not value then
        return
    end

    for bone, limb in pairs(bodyBonesDamage) do
        local updatedLimb = value[bone]
        if updatedLimb then
            limb.suffocating = updatedLimb.suffocating
            limb.fracture = updatedLimb.fracture
            limb.burn = updatedLimb.burn
            limb.bleeding = updatedLimb.bleeding
            limb.severity = updatedLimb.severity
        end
    end

    bleeding = GetTotalDamageType(bodyBonesDamage, 'bleeding')
    hurtWalk()
end)

if Bridge.getDeathModule then
    Bridge.getDeathModule() -- for frameworks that don't have compatible death system.
end
