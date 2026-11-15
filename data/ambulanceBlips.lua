return {
    -- seconds between blip updates
    interval = 3,

    -- other player state bag keys that can also see EMS blips, e.g. on-duty police
    shareWithStates = { "onDuty" },

    -- blip sprite ids
    sprites = {
        foot = 1,   -- plain circle
        car  = 56,
        bike = 225,
        heli = 64   -- Helicopter (animated rotor)
    },

    color = 8,  -- pink
    scale = 0.8,
    shortRange = true
}
