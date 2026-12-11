--[[
  Vehicles an on-duty medic can take the defibrillator and the medbag out of, and put
  them back into. One list per piece of gear, each a plain array of model hashes ready
  to hand straight to ox_target:addModel.

  Deliberately NOT data/vehicles.lua. That file is stretcher loading geometry -- every
  entry is an interact offset, a stretcher position and the doors that have to be open
  first -- so its two models mean "has room for a stretcher", not "is a medical unit".
  Reusing it would have left the fly-cars unable to produce either piece of gear, which
  is backwards: they are the units that get there first and never carry a stretcher at
  all.

  Spawn codes, matched by hash against the vehicle model, the same convention as
  data/vehicles.lua and data/stretchers.lua.
]]
local boxAmbulances = {
    `ambulance`,   -- vanilla
    `emsnspeedo`,  -- Speedo box ambulance
}

local flyCars = {
    `emsroamer`,   -- nacho_ems Roamer. Explicitly excluded from data/vehicles.lua: no
                   -- stretcher room. A defib and a bag are the whole point of the unit.
    `bfdsuv`,      -- LSFD Granger (bfdsuv-fivem)
}

local function join(...)
    local out = {}
    for _, list in ipairs({...}) do
        for i = 1, #list do
            out[#out+1] = list[i]
        end
    end
    return out
end

--[[
  Both pieces of gear currently come out of the same four vehicles. They are separate
  lists so they can diverge without touching any client code -- if the fire apparatus
  (mmladder, firetruk) or the lifeguard truck (lguard) should carry a bag but no defib,
  add them to one list only.
]]
return {
    defib = join(boxAmbulances, flyCars),
    medbag = join(boxAmbulances, flyCars),
}
