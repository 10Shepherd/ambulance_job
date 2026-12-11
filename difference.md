# Differences from the original script

`ambulance_job` is a modified version of
[ND_Ambulance](https://github.com/ND-Framework/ND_Ambulance) by ND-Framework.

This file was written from a file-by-file comparison against:

| Repository   | Commit    | Commit date |
| ------------ | --------- | ----------- |
| ND_Ambulance | `889b9db` | 2026-03-10  |

Last updated: 2026-12-05

## Summary

| Area                   | Original                        | This version                                    |
| ---------------------- | ------------------------------- | ----------------------------------------------- |
| Framework              | ND_Core, QBX or ox_core         | None; standalone only                           |
| Inventory              | ox_inventory items              | None                                            |
| Who is EMS             | Job/group from the framework    | FXServer ACE groups, plus being clocked on duty |
| Defibrillator, medbag  | Inventory items                 | Ambulance target options + commands, on duty    |
| Stretcher              | Inventory item and `/stretcher` | Taken from and stored in the ambulance          |
| Treatment              | Uses up gauze, splints, etc.    | No items; any on-duty medic                     |
| Hospital bills         | Charged through the framework   | Free                                            |
| Duty, callsigns, blips | Not present                     | Added                                           |

## File-level changes

**Removed files**

- `bridge/framework/esx/`, `nd/`, `ox/`, `qb/`, `qbx/` (client and server; ESX and QBCore were already disabled upstream)
- `data/jobs.lua` (framework job list)
- `data/medbag.lua` (medbag stash contents)
- `locales/sv.json` (English-only server)
- `_INVENTORY/` (ox_inventory item definitions and images)

**New files**

- `bridge/framework/standalone/client.lua`, `server.lua`
- `client/duty.lua`, `server/duty.lua`, `data/dutyPeds.lua`
- `client/callsigns.lua`, `server/callsigns.lua`
- `client/gear.lua`, `data/gear.lua`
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

- **Police and EMS duty are mutually exclusive.** `group.management` is in
  `policeGroups` and in `ambulanceGroups`, and `/policeduty` and `/emsduty`
  were independent toggles, so one player could be an on-duty officer and an
  on-duty medic at once -- which gave them two of everything that keys off
  duty: two map blips, an ambiguous job type for `ps-dispatch`, a place in both
  duty counts. Clocking on is now refused while the other job has you on duty,
  with a message saying so, rather than quietly clocking you off it -- that
  resource's own `setDuty` is what clears its blips, its `hud` entry and its
  `dutyChanged` listeners. The check reads the other resource's player state
  bag key, so it is a no-op when that resource is not running.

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
- **"Get defibrillator" / "Store defibrillator"** and the medbag pair are
  ox_target options on the vehicle, the same shape as the stretcher's. The
  commands are kept: the options are the discoverable route, the commands are
  what gets a medic out of trouble when the rig is on the other side of the map.
  Take and Store are mutually exclusive, so only one of each pair is ever on the
  vehicle; Store is offered for a *carried* unit only, since one lying on the
  ground elsewhere is not the ambulance's to stow (pick it up first, or
  `/removedefib` to bin it where it lies).
- The vehicles are `data/gear.lua`, **not** `data/vehicles.lua`. That file is
  stretcher loading geometry, so its two models mean "has room for a stretcher"
  rather than "is a medical unit" -- reusing it would have left the fly-cars
  unable to produce either piece of gear, which is backwards, since they get
  there first and never carry a stretcher. `data/gear.lua` is one plain model
  list per piece of gear: `ambulance`, `emsnspeedo`, `emsroamer` (nacho_ems
  Roamer) and `bfdsuv` (LSFD Granger). The fire apparatus and `lguard` are not
  in it; add them to one list or both if they should carry gear.
- **`[E]` prompt, for putting it down only.** Carrying either piece shows
  "[E] Drop <name>". Dropping is the one action with nothing to aim at -- you are
  wearing the thing -- so it gets a key. `client/gear.lua` owns the text and the
  key for both, because both can be carried at once and there is one key between
  them: the item taken out most recently is the one the key drops, and the prompt
  names it. It is a `lib.addKeybind` rather than a control poll -- E is busy on
  this server (sky_phone answers payphones on it) so the binding shows up in
  FiveM's Key Bindings and can be moved. Suppressed in a vehicle and while down.
- **Picking one back up is an ox_target option on the prop**, since once it is on
  the floor there is something to aim at. `addModel` matches every `lifepak15`
  (and every `xm_prop_x17_bag_med_01a`, which is a base-game prop already present
  in the world), so `canInteract` checks the targeted entity is *this* medic's
  dropped one. Two things fall out of that for free: another medic's defib is not
  yours to pick up, which is how the commands behaved since `prop` is a
  file-local, and the one on your own back offers nothing while you carry it.
- **Neither file had an `onResourceStop`**, which `client/stretcher.lua` has had
  all along. Restarting the resource while a defib or bag was out left the object
  in the world permanently: the state came back as `"none"`, the medic pulled a
  fresh one, and the orphan stayed where it was with nothing holding a handle to
  it. For the medbag it also stranded the trash-carry walk clipset on the medic
  with no way to clear it. Both clean up now.
- **Every refusal was silent.** `/adddefib` and `/addmedbag` off duty were a bare
  `return` -- no prop, no error, no reason, indistinguishable from the command not
  existing, which is how they came to be reported as broken. Both notify now
  (`must_be_on_duty`), and none of the eight commands was registered as a
  `chat:addSuggestion`, so none of them appeared in the chat autocomplete. All
  eight are now.
- The medbag still gates nothing -- it is a carried prop with a walk clipset and
  no mechanical effect, the stash having gone with the inventory. Treating a
  patient asks only for duty and 10 m. If it should be required, the place to
  gate is `ambulance_job:useOnNearby` in `server/treatment.lua`.

### Locales

- **`locales/sv.json` was deleted**; this server is English only and no `locale`
  convar is set, so ox_lib was defaulting to `en` regardless. The file had also
  drifted: seven keys in it (`pickup_defib`, `pick_up_medbag`, `open_medbag`,
  `medbag_stash_label` and others) were left over from the inventory version and
  matched nothing in `en.json`. `fxmanifest.lua` globs `locales/*.json`, so
  nothing there needed changing. `ox_lib`, `ox_target` and `ox_doorlock` still
  ship their own `sv.json`; those are upstream files kept unmodified and are left
  alone.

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

- **A player on duty in both jobs got two blips.** `group.management` is in
  `policeGroups` and in `ambulanceGroups`, and `/policeduty` and `/emsduty` are
  independent, so one player can be an on-duty officer and an on-duty medic at
  the same time -- which put them in both position snapshots. Every observer
  then drew one blip from each. The two server threads tick independently, so
  the pair disagreed about where the player was and whether they were in a
  vehicle: on foot the blips sat close enough to pass for one, but driving, a
  stale foot blip trailed the car blip by up to `interval` seconds of travel.
  Both snapshots are now drawn together and anyone in both of them is drawn
  once, as an officer, so such a player has a single blue blip.
- **Both resources drew both snapshots.** `police_job` and `ambulance_job` each
  handle the other's blip event so that cross-visibility works whichever of the
  two the observer is on duty with. For an observer on duty in both, both
  resources drew, doubling every officer and medic blip on their map.
  `ambulance_job` now stands down while `police_job` is running and the
  observer is on police duty, which is exactly when `police_job` draws.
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
- **Bleeding did nothing to a player's health.** The damage applied every
  three seconds was `math.floor(bleeding/2)`, which discarded the remainder
  instead of carrying it: almost every single wound in `data/weapons.lua` is
  under 2.0 severity (a pistol round is 1.0, a knife 1.5, a bottle 0.4), so
  one wound floored to exactly 0 damage — no health loss, no notification and
  no bleed out — on every tick, forever. The fraction is now carried between
  ticks, and the rate is `death.bleedDamage` (0.5 HP per 3s per point of
  severity, the rate the original arithmetic intended at 2.0 and above).
- **Bleeding out was gated on the same rounding.** The bleed-out branch also
  required that tick to round up to a whole point of damage, so a knocked-down
  player with a light bleed never reached `eliminated`. The timer
  (`death.bleedOutTime`) is now all that decides it.
- **`client/modules` was loaded twice.** `client_scripts { "client/**" }` is
  recursive, so `modules/death.lua` and `modules/peds.lua` ran as ordinary
  client scripts *and* through the `lib.load` calls they are listed in
  `files{}` for (`lib.load` does not cache). Two `gameEventTriggered` handlers
  recorded every hit as two injuries at double severity, two
  `ambulance_job:revivePlayer` handlers resurrected the ped twice, and
  `death.lua`'s `alreadyEliminated` guard could not stop a double death event
  because each copy had its own. Narrowed to `client/*.lua`.
- **Lowered stretchers were invisible to `GetNearestStretcher`.** It hashed
  `"lower"..model`; every other place in the resource, and the models in
  `stream/`, use `"lowered"..model`.
- **`hasStretcher` precedence.** `not A and not B or C` parses as
  `(not A and not B) or C`, so a missing ambulance or a missing stretcher on
  its own fell through to `AttachEntityToEntity` on a nonexistent entity.
- **Checking vitals** read `timeSinceDeath` without a fallback (the defib
  option beside it has one), so it threw on the subtraction before that key
  had synced.
- **`isNearHospitalPed`** used `?.` to allow for a missing entry and then
  indexed it anyway on the next line.
- **Self-inflicted damage was read back as a fresh wound.** `ApplyDamageToPed`
  raises `CEventNetworkEntityDamage` like any other damage, and
  `client/modules/death.lua` answers that by calling `updateBodyDamage`.
  `HasPedBeenDamagedByWeapon`'s flags and `GetPedLastDamageBone` are both
  sticky — nothing here calls `ClearPedLastWeaponDamage`; the
  `ClearEntityLastDamageEntity` beside it clears a different field — so every
  bleed tick re-matched the weapon behind the original wound and recorded it
  again, compounding `bleeding` every three seconds off a single gunshot. It
  stayed hidden only because the floored damage was 0 and the tick applied
  nothing. Damage this resource applies to its own player is now marked for a
  200 ms window (`applySelfDamage`) and ignored by `updateBodyDamage`, which
  keeps clear of the engine damage state the same handler reads
  `GetPedCauseOfDeath` and `GetPedSourceOfDeath` out of.
- **The suffocation row in the injury menu** was given a treatment arg, but
  `server/treatment.lua` has no entry for `suffocating` — it is cleared by
  performing CPR — so selecting it fired an event the server silently dropped.
  The row is informational now; its description already reads "Treatment: cpr".
- **`placePedOnStretcher` trusted the client's target id**, unlike every
  sibling event in that file. It also has to be a number: the client compares
  the state bag value against `cache.serverId`, so a string would never match
  and the patient would not attach.
- `locales/sv.json` was missing the 16 keys the standalone duty, callsign,
  defibrillator, medbag and stretcher additions introduced, so a Swedish server
  showed raw key names for them. Moot now: the file has been deleted (see
  "Locales" below).

Performance:

- The death loop ran at `Wait(0)`, re-applying flags that persist once set and
  re-checking two timers that tick in whole seconds. Now `Wait(100)`.
- `getLastDamagingWeapon` is left as it is: it calls
  `HasPedBeenDamagedByWeapon` once per entry in `data/weapons.lua` per damage
  type, which is ~750 native calls per damage event, and there is no native
  that inverts the lookup. The weapon hash carried in the
  `CEventNetworkEntityDamage` args would avoid it, but that argument layout is
  not documented and getting it wrong would silently stop all injury
  recording.

Extra checks added:

- Treatment checks that the target exists.
- EMS positions are no longer broadcast to every client.

## Known limitations compared with the original

- No inventory integration: no treatment items, no medbag contents, no
  looting.
- No billing.
- Standalone only.
