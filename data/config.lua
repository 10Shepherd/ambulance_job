return {
    -- ACE groups that count as EMS
    ambulanceGroups = {
        'group.saems',
        'group.saemsc',
        'group.saemshc',
        'group.management',
    },

    -- command to toggle duty from anywhere
    dutyCommand = 'emsduty',

    -- ACE groups allowed to use /revive
    reviveCommandGroups = { 'group.admin' },

    -- seconds between ACE group re-checks
    permissionRefreshInterval = 30,

    -- Crash injuries are SHARED with riven-impact-dynamics. riven does the trauma
    -- effects of a collision (health loss, daze, knockout, ejection, concussion) and
    -- this resource records the treatable side of it -- which limb is fractured or
    -- bleeding -- so EMS has something to splint and bandage.
    -- The two only ever clashed over the limp, and both use the same move_m@injured
    -- clipset: riven's ran on a fixed 90s timer and its ResetPedMovementClipset then
    -- cancelled the limp here while the player was still injured. riven's limp is
    -- switched off instead (Config.Occupant.LimpInjury in riven_impact_config.lua),
    -- so the limp is driven by the injuries below and lasts until they are treated.
    -- true = ignore crash damage here completely; riven becomes the only crash
    -- system and nothing about a crash is diagnosable or treatable.
    ignoreVehicleCrashInjuries = false,

    -- How much of their maximum health a player has to have lost before a hit counts as
    -- an injury, as a percentage. 0 records every hit from a weapon listed in
    -- data/weapons.lua, which is what fists, a single pistol round and most melee swings
    -- need: the gate this replaced read standing health through a scaling curve and
    -- ignored anything that left the player above about 87% health, so a punch or one
    -- bullet registered nothing and only a car crash took enough health in one hit to get
    -- through. Raise it to let light scratches go unrecorded again -- 13 is roughly where
    -- the old gate sat.
    minHealthLossForInjury = 0,
}
