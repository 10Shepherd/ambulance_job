# Differences from the original script

`ambulance_job` is a modified version of
[ND_Ambulance](https://github.com/ND-Framework/ND_Ambulance) by ND-Framework.

This file was written from a file-by-file comparison against:

| Repository   | Commit    | Commit date |
| ------------ | --------- | ----------- |
| ND_Ambulance | `889b9db` | 2026-03-10  |

Last updated: 2026-11-29

## Summary

| Area                   | Original                        | This version                                    |
| ---------------------- | ------------------------------- | ----------------------------------------------- |
| Framework              | ND_Core, QBX or ox_core         | None; standalone only                           |
| Inventory              | ox_inventory items              | None                                            |
| Who is EMS             | Job/group from the framework    | FXServer ACE groups, plus being clocked on duty |
| Defibrillator, medbag  | Inventory items                 | Commands, on duty only                          |
| Stretcher              | Inventory item and `/stretcher` | Taken from and stored in the ambulance          |
| Treatment              | Uses up gauze, splints, etc.    | No items; any on-duty medic                     |
| Hospital bills         | Charged through the framework   | Free                                            |
| Duty, callsigns, blips | Not present                     | Added                                           |

## File-level changes

**Removed files**

- `bridge/framework/esx/`, `nd/`, `ox/`, `qb/`, `qbx/` (client and server; ESX and QBCore were already disabled upstream)
- `data/jobs.lua` (framework job list)
- `data/medbag.lua` (medbag stash contents)
- `_INVENTORY/` (ox_inventory item definitions and images)

**New files**

- `bridge/framework/standalone/client.lua`, `server.lua`
- `client/duty.lua`, `server/duty.lua`, `data/dutyPeds.lua`
- `client/callsigns.lua`, `server/callsigns.lua`
- `client/ambulanceBlips.lua`, `server/ambulanceBlips.lua`,
  `data/ambulanceBlips.lua`
- `data/config.lua`

**Modified files**

`client/carry.lua`, `client/cpr.lua`, `client/defib.lua`, `client/main.lua`,
`client/medbag.lua`, `client/modules/peds.lua`, `client/stretcher.lua`,
`client/treatment.lua`, `server/main.lua`, `server/medbag.lua`,
`server/stretcher.lua`, `server/treatment.lua`, `shared/bridge.lua`,
`data/weapons.lua`, `locales/en.json`, `fxmanifest.lua`

## Removed features

- **Framework support.** `shared/bridge.lua` detected ND_Core, QBX or
  ox_core. It now always loads the new standalone bridge.
- **ox_inventory.** Every item check, item removal and item hand-out is
  gone, along with the item exports (`createStretcher`, `useDefib`,
  `useBag`, `treatment`) and the hook that stopped players carrying two
  defibrillators.
- **Looting downed players.** The "Loot" option opened the downed player's
  inventory.
- **Medbag stash.** The medbag was an inventory stash stocked with
  treatment items. It is now only a carried prop.
- **Dropping the inventory on respawn.**
- **`/stretcher` command.**
- **ND_MDT dispatch.** Replaced by a generic server event (see below).
- **Billing.** There is no economy, so `hasMoney` always passes and nothing
  is deducted.

## Changed behaviour

### Permissions

- The framework job list in `data/jobs.lua` is replaced by ACE groups in
  `data/config.lua` (`ambulanceGroups`).
- The server checks every player's groups on join, on resource start and
  every `permissionRefreshInterval` seconds, and syncs the result to the
  client as an `ambulanceGroups` state bag.
- The resource registers the `add_ace <group> <group> allow` rule for each
  configured group itself on start.
- "Is this player EMS" checks (injury check on a living player, the
  hospital-ped limit when enough medics are online) now mean "on duty"
  rather than "has the job".

### Defibrillator and medbag

- Both were inventory items with use, add and remove hooks. They are now
  handled with `/adddefib`, `/dropdefib`, `/pickupdefib`, `/removedefib`
  and the same four commands for the medbag. Getting one requires being on
  duty, and both are removed when going off duty.

### Stretchers

- A stretcher was an inventory item, put back with `/stretcher`. On-duty
  medics now use "Get stretcher" and "Store stretcher" on the ambulance.
  Storing ignores a stretcher that has a patient on it or is mounted in the
  ambulance.

### Treatment

- Treating a patient no longer needs or uses up an item. It requires being
  on duty and within 10 m of the patient.

### Distress signal

- The lb-tablet dispatch is kept. Otherwise the server event
  `ambulance_job:distressSignal` (src, location, coords) fires for a
  dispatch resource to pick up. On this server `ps-dispatch` listens for it
  and puts the call on the dispatch board. Every one of them goes to police
  as well as EMS: `civdown` for a civilian, `officerdown` or `emsdown` when
  the player who pressed G is on duty.

### Crash injuries

- Crash injuries are **shared** with `riven-impact-dynamics`: riven does the
  trauma effects of a collision (health loss, daze, knockout, ejection,
  concussion) and this resource records the treatable side of the same crash,
  so EMS can splint a fracture and bandage a bleed afterwards.
- The two only clashed over the limp, and both use the same `move_m@injured`
  clipset. riven's ran on a fixed 90-second timer and its
  `ResetPedMovementClipset` cancelled the injury limp here while the player
  was still hurt, so riven's is switched off
  (`Config.Occupant.LimpInjury = 999` in `riven_impact_config.lua`) and the
  limp is driven by the recorded injuries — it lasts until they are treated.
- `ignoreVehicleCrashInjuries` in `data/config.lua` (now `false`) still exists
  as the escape hatch: set it to `true` and the three vehicle damage types
  (`WEAPON_RAMMED_BY_CAR`, `WEAPON_RUN_OVER_BY_CAR`, `WEAPON_HELI_CRASH`) are
  ignored here while the player is inside a vehicle, making riven the only
  crash system. They are only ever ignored while *in* a vehicle: the same
  hashes fire when a car hits someone on foot and riven never touches
  pedestrians, so being run over always injures you here.
- Either way a crash still knocks you down and still kills you — only the limb
  injury bookkeeping is affected.

### Death and revive in standalone mode

- The death module triggered an event nothing listened for, so death was
  only picked up by the slower fallback check and non-lethal knockouts
  never happened. It is now wired to the main handler.
- Reviving only resurrected the ped and left the death screen, death state
  and injuries in place. The full reset now runs as well.

## Added features

- **Duty system.** Duty peds and an `/emsduty` command toggle an
  `ambulanceOnDuty` state bag. The server re-checks the ACE group before
  clocking anyone on, and clocks a medic off automatically if they lose the
  group. Fires `ambulance_job:dutyChanged`.
- **Exports.** `isOnDuty` (server and client), `getCallsign`,
  `refreshAmbulancePermissions`.
- **Callsigns.** `/emscallsign` stores a callsign in an
  `ambulance_callsigns` MySQL table.
- **EMS blips.** On-duty medics see each other on the map. Positions go
  only to on-duty medics and to holders of the state bag keys in
  `shareWithStates` (on-duty police by default).
- **`/revive` command**, with its allowed groups set in `data/config.lua`.
- **Add-on weapons** in `data/weapons.lua`: the riot shotgun and the
  improvised prison weapons from `resources/[weapons]`, plus the base-game
  weapons upstream left out.
- **Optional `hud` integration** for an on-duty counter.

## Fixes and hardening

- **Only heavy single hits were recorded.** `updateBodyDamage` opened with a gate
  on *standing* health, run through a scaling curve, that returned unless the
  player was already below roughly 87% of their maximum. A punch, a single
  pistol round and most melee swings all leave you above that, and health
  regenerates between hits so they never added up to it either, which left a
  car crash as about the only thing that took enough health in one hit to get
  through -- so vehicle injuries were the only ones EMS ever saw. The gate is a
  share of maximum health lost now, `minHealthLossForInjury` in
  `data/config.lua`, and it ships at 0 so every hit from a weapon in
  `data/weapons.lua` is recorded. `getPedHealthPercentage`, which existed only
  to feed that gate, is gone.
- **Damage with no bone threw an error.** `data/bones.lua` maps GTA's "no bone"
  index 0 to `"NONE"`, `data/bone_settings.lua` has no part by that name, and
  `updateBodyDamage` indexed the result without checking it, so the nil index
  threw out of the `gameEventTriggered` handler and took the death detection
  after it down too. Those hits are whole-body -- explosions, fire, drowning,
  exhaustion -- and are recorded on the torso now.
- **Blunt trauma was never recorded.** 22 entries in `data/weapons.lua`
  (`WEAPON_UNARMED`, `WEAPON_NIGHTSTICK`, `WEAPON_KNUCKLE`,
  `WEAPON_FLASHLIGHT`, `WEAPON_STUNROD`, ...) carry a `severity` and an
  `injury` label but none of the four damage types, and `updateBodyDamage`
  only added severity inside its per-type loop. Those weapons therefore added
  nothing: the bone stayed at `severity = 0`, `getInjuredBoneData`'s
  `severity <= 0` filter dropped it, and a player beaten to death showed no
  injuries at all. Severity is now recorded for them too.
- The limp is driven by *treatable* severity rather than the total, so the
  blunt trauma above shows in the injury list without limping a player
  indefinitely — no item in `server/treatment.lua` clears a bruise, so a limp
  from one could never have been treated away.
- `getBodypartDamage` returns `nil` instead of an empty table when a body part
  has no typed damage, so `ox_lib` is not handed a scroll option with nothing
  in it.

Problems present in the original code, fixed here:

- **CPR animation check.** `IsEntityPlayingAnim` was called without the
  ped, so the CPR animation restarted every half second.
- **Bleeding out.** The check compared against a death state that does not
  exist (`"down"`) and subtracted the times the wrong way round, so a
  knocked-down player never bled out.
- **Hospital ped spawn wait.** The timeout subtracted the times the wrong
  way round, so it never timed out.
- **CPR on a player with no injuries** threw an error on the server.
- **Character-unload event.** The CPR cleanup was registered as a network
  event that took the player id as an argument, so any client could cancel
  another player's CPR. It now runs when the performing player disconnects.
- **Stretcher events had no permission check.** Placing a patient on a
  stretcher, and attaching or detaching it from an ambulance, could be
  triggered by anyone. They now require being on duty, and placing a
  patient also checks the medic's own distance.
- **Removing a player from a vehicle** had no permission check and worked
  on players who were not downed.
- **Hospital treatment** accepted any ped index and any target. The index
  is now validated and the target must be downed.

Extra checks added:

- Treatment checks that the target exists.
- EMS positions are no longer broadcast to every client.

## Known limitations compared with the original

- No inventory integration: no treatment items, no medbag contents, no
  looting.
- No billing.
- Standalone only.
