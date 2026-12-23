-- Vehicles a stretcher can be loaded into.
--   interact = where the medic has to stand (offset from the vehicle, within 1.0m)
--   position = where the stretcher is attached (x, y, z, heading)
--   doors    = doors that must be open first (optional)
--
-- emsroamer (resources/[emercars]/[FIRE]/nacho_ems) is deliberately not here: it is a Roamer
-- fly-car with no room for a stretcher. Add it the same way as the entries below if you want it
-- to carry one anyway.
return {
    [`ambulance`] = {
        interact = vec3(0.0, -3.0, 0.0), -- position for target.
        position = vec4(0.0, -2.0, -0.4, 90.0), -- position for stretcher.
        doors = { 2, 3 }, -- doors that need to be open.
    },
    -- Speedo box ambulance, loads through the rear cargo doors like the vanilla ambulance but on a
    -- shorter body, so both offsets sit further forward.
    [`emsnspeedo`] = {
        interact = vec3(0.0, -2.6, 0.0),
        position = vec4(0.0, -1.7, -0.3, 90.0),
        doors = { 2, 3 },
    },
}
