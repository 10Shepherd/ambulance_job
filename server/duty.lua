RegisterNetEvent('ambulance_job:toggleDuty', function()
    local src = source
    local state = Player(src).state

    -- not while carrying someone, using a stretcher or doing CPR
    if state.ambulanceCarry or state.movingStretcher or state.onStretcher or state.performingCpr then
        return Bridge.notify(src, {
            type = 'error',
            description = locale('cant_do_this'),
        })
    end

    local wasOnDuty = Bridge.isOnDuty(src)

    -- One duty at a time. group.management is in policeGroups here and in ambulanceGroups
    -- in police_job, and the two toggles are independent, so without this a player can
    -- clock on to both at once and end up with two of everything that keys off duty: two
    -- map blips, an ambiguous job type for ps-dispatch, a place in both duty counts.
    --
    -- Refused rather than quietly clocking them off the other job: that resource's own
    -- setDuty is what clears its blips, its hud entry and its dutyChanged listeners, and
    -- this one has no business reaching past it. The key is nil when police_job is not
    -- running, which leaves this a no-op.
    if not wasOnDuty and state.onDuty then
        return Bridge.notify(src, {
            type = 'error',
            description = locale('on_police_duty'),
        })
    end

    -- setDuty checks the ACE group
    if not Bridge.setDuty(src, not wasOnDuty) then
        return Bridge.notify(src, {
            type = 'error',
            description = locale('no_perms_duty'),
        })
    end

    Bridge.notify(src, {
        type = 'success',
        description = (not wasOnDuty) and locale('now_on_duty') or locale('now_off_duty'),
    })
end)
