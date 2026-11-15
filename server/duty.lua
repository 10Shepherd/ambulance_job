RegisterNetEvent("ambulance_job:toggleDuty", function()
    local src = source
    local state = Player(src).state

    -- not while carrying someone, using a stretcher or doing CPR
    if state.ambulanceCarry or state.movingStretcher or state.onStretcher or state.performingCpr then
        return Bridge.notify(src, {
            type = "error",
            description = locale("cant_do_this")
        })
    end

    local wasOnDuty = Bridge.isOnDuty(src)

    -- setDuty checks the ACE group
    if not Bridge.setDuty(src, not wasOnDuty) then
        return Bridge.notify(src, {
            type = "error",
            description = locale("no_perms_duty")
        })
    end

    Bridge.notify(src, {
        type = "success",
        description = (not wasOnDuty) and locale("now_on_duty") or locale("now_off_duty")
    })
end)
