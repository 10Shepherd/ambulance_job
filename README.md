# ambulance_job

A standalone ambulance job for FiveM. No framework (ESX/QBCore/etc.) and no
inventory resource needed: who counts as EMS comes straight from FXServer's
own ACE permission groups, and medic actions require being clocked on duty.

## Features

- **Duty system**: clock on/off at a duty ped (`ox_target`) or with
  `/emsduty`. Holding the ACE group only lets you clock on; medic actions
  need you to actually be on duty, and are re-checked server-side. EMS and
  police duty are mutually exclusive: clocking on is refused while
  `police_job` has you on duty as an officer, and vice versa.
- **Injury system**: damage is tracked per body part (bleeding, fractures,
  burns, suffocation) depending on the weapon, with an injured walk and
  bleeding out over time.
- **Death states**: knocked out, knocked down and eliminated, each with its
  own screen. Respawn at the nearest hospital with a keybind once the timer
  runs out.
- **Treatment**: on-duty medics check a patient's injuries and treat them
  (gauze, tourniquet, splint, burn dressing) from the `ox_target` menu. No
  items are needed.
- **CPR and defibrillator**: anyone can perform CPR; a defibrillator has to
  be placed on the ground next to the patient to check vitals or shock them.
- **Stretchers**: take one out of an ambulance, put a patient on it, load it
  into the ambulance and store it again.
- **Medbag**: a carried bag prop for on-duty medics.
- **Carry**: carry another player.
- **Hospitals**: doctor peds that treat you or the patient you bring in.
- **Callsigns and EMS blips**: `/emscallsign M-12` sets a persistent
  callsign; on-duty medics see each other on the map with a blip that
  changes for foot/car/bike/helicopter.

## Requirements

- [ox_lib](https://github.com/overextended/ox_lib)
- [ox_target](https://github.com/overextended/ox_target)
- [oxmysql](https://github.com/overextended/oxmysql) (with
  `mysql_connection_string` set in `server.cfg`)
- OneSync enabled

## Installation

1. Put the folder in your `resources` directory. Keep the name
   `ambulance_job` (exports and the ACE line below use it).
2. Add to `server.cfg`, after the requirements:

   ```cfg
   ensure ambulance_job

   # lets the resource register its own ACE rules on start; add this if
   # medics holding the right group still can't clock on
   add_ace resource.ambulance_job command.add_ace allow
   ```

3. Give your medics one of the groups listed in `data/config.lua`, e.g.:

   ```cfg
   add_principal identifier.discord:123456789012345678 group.saems
   ```

4. Edit the files in `data/` to taste (see below).

The `ambulance_callsigns` table is created automatically on first start.

## Configuration

| File                      | What it controls                                                                 |
| ------------------------- | -------------------------------------------------------------------------------- |
| `data/config.lua`         | EMS ACE groups, duty command name, `/revive` groups, permission refresh interval |
| `data/dutyPeds.lua`       | Model and position of each duty ped                                              |
| `data/death.lua`          | Respawn timer and keybind, respawn points, hospital peds and their prices        |
| `data/vehicles.lua`       | Which vehicles count as ambulances and where the stretcher sits                  |
| `data/stretchers.lua`     | Stretcher models                                                                 |
| `data/weapons.lua`        | Injury type and severity per weapon (add your add-on weapons here)               |
| `data/knockout.lua`       | Weapons that knock out instead of injuring                                       |
| `data/ambulanceBlips.lua` | Blip sprites, colour, update interval, who else receives EMS positions           |
| `locales/`                | All player-facing text                                                           |

Hospital prices are not charged: there is no economy in standalone mode.

## Commands

| Command                                                       | Who                                           | What                                               |
| ------------------------------------------------------------- | --------------------------------------------- | -------------------------------------------------- |
| `/emsduty`                                                    | EMS groups                                    | Toggle duty from anywhere                          |
| `/emscallsign [text]`                                         | EMS groups                                    | Set your callsign; no text clears it               |
| `/adddefib`, `/dropdefib`, `/pickupdefib`, `/removedefib`     | on-duty EMS                                   | Get, set down, pick up and discard a defibrillator |
| `/addmedbag`, `/dropmedbag`, `/pickupmedbag`, `/removemedbag` | on-duty EMS                                   | Same for the medbag                                |
| `/carry`                                                      | everyone                                      | Carry the nearest player                           |
| `/injuries`                                                   | everyone                                      | Check your own injuries                            |
| `/revive [id]`                                                | `reviveCommandGroups` (default `group.admin`) | Revive a player                                    |

## For developers

**Exports**

```lua
-- server
exports.ambulance_job:isOnDuty(src)                     -- boolean
exports.ambulance_job:getCallsign(src)                  -- callsign, or player name if unset
exports.ambulance_job:refreshAmbulancePermissions(src)  -- re-check ACE groups right now

-- client
exports.ambulance_job:isOnDuty()                        -- boolean, for UI only
exports.ambulance_job:revive()                          -- clear the local player's death state and injuries
exports.ambulance_job:getBodyDamage()
exports.ambulance_job:updateBodyDamage(bone, weaponInfo)
exports.ambulance_job:getLastDamagingWeapon(ped)
```

**Server events** (listen with `AddEventHandler`)

| Event                          | Arguments                    |
| ------------------------------ | ---------------------------- |
| `ambulance_job:dutyChanged`    | `src, onDuty`                |
| `ambulance_job:distressSignal` | `src, locationLabel, coords` |

**State bags** on each player: `ambulanceOnDuty`, `isDead` (`"knocked"` or
`"eliminated"`), `knockedout`, `injuries`, `timeSinceDeath`, `cprData`.

**Optional integrations**

- `police_job` (the companion police resource): hands are dropped on death, and on-duty
  police and EMS see each other's blips.
- If a resource named `hud` exports `setEmsDuty(src)` / `clearDuty(src)`,
  they're called on duty changes.
- If `lb-tablet` is running, a downed player's distress signal is sent to it
  as a dispatch.

## Limitations

- No inventory, so there are no treatment items, no medbag contents and no
  looting of downed players.
- No economy, so hospital treatment is free.
- Death and injury state is held in client-replicated state bags, so pair
  this with an anti-cheat if that matters on your server.

## Credits and licence

This is a modified version of
[ND_Ambulance](https://github.com/ND-Framework/ND_Ambulance) by Andyyy
(ND-Framework). See `difference.md` for what changed.

Licensed under the GNU General Public License v3.0 (see `LICENSE.md`).
`client/modules/death.lua` and `client/modules/peds.lua` are taken from
[ND_Core](https://github.com/ND-Framework/ND_Core), which is GPL-3.0. The
original ND_Ambulance repository does not include a licence file of its own.

Credits carried over from the original:

- Tiddy's Factory for the stretchers and defibrillator from their
  [medical prop pack](https://gta5-mods.com/tools/medical-prop-pack).
- The default ambulance vehicles in `data/vehicles.lua` are from the
  [MRSA Pack](https://www.gta5-mods.com/vehicles/medical-response-san-andreas-mrsa-pack/).

## AI use

AI assistance was used.
