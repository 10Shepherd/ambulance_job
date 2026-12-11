return {
    -- seconds between position snapshots sent to clients. This is not how often the
    -- blips move: the client draws them every frame, from the ped itself when it is
    -- streamed in and by interpolating between snapshots otherwise, so raising this
    -- costs freshness for far-away units (pause-menu map only) rather than smoothness.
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
    -- true lets the engine distance-check the blip for us: it is drawn on the minimap only
    -- while the unit is nearby, but stays on the full pause-menu map (and its legend) at
    -- any distance. That keeps the minimap edge clear without losing map-wide awareness.
    -- false would instead pin every distant unit to the edge of the minimap.
    -- Mirrored in the other job's client script -- change both or the blip's range depends
    -- on which resource drew it.
    shortRange = true
}
