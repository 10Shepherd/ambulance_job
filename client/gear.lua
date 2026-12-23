--[[
  The "[E] Drop ..." prompt, shared by the defibrillator and the medbag.

  Carrying only. Putting a piece of gear down is the one action that has nothing to aim
  at -- you are wearing the thing -- so it gets a key. Picking it back up has a prop on
  the floor to target, so that is an ox_target option on the prop itself, in
  client/defib.lua and client/medbag.lua.

  It lives in its own file because both pieces of gear can be carried at the same time
  and there is one key and one TextUI between them. The item taken out most recently is
  the one in your hands, so that is the one the key puts down, and the prompt names it
  so there is never a guess about which is about to hit the floor.

  Load order is not relied on in either direction. client/*.lua is a glob and expands
  alphabetically, which puts defib.lua before this file and medbag.lua after it, so
  nothing here may be referenced at load time: both callers call GearPrompt from inside
  a command or an event handler, never at file scope.
]]

local items = {} -- id -> { label, icon, drop }
local order = {} -- ids, most recently taken out last
local shown -- text currently on screen, nil when hidden
local running = false

local function hide()
    if not shown then
        return
    end
    lib.hideTextUI()
    shown = nil
end

--- Nothing prompts while you are in a vehicle (you cannot set gear down from a seat,
--- and the key is spoken for in there) or while you are down.
local function blocked()
    if cache.vehicle then
        return true
    end
    local state = LocalPlayer.state
    return state.isDead or state.dead or state.knockedout or false
end

--- The item the key would put down: whatever was taken out most recently.
local function active()
    local id = order[#order]
    return id and items[id]
end

--- Drive the text only. The key is a keybind rather than a per-frame control poll, so
--- this never needs to run at frame rate.
local function run()
    if running then
        return
    end
    running = true

    CreateThread(function()
        while next(items) do
            local item = not blocked() and active() or nil

            if item then
                local text = locale('gear_drop_hint', item.label)
                if text ~= shown then
                    lib.showTextUI(text, { position = 'left-center', icon = item.icon })
                    shown = text
                end
            else
                hide()
            end

            Wait(250)
        end

        hide()
        running = false
    end)
end

--- Put a carried piece of gear on the prompt, or take it off.
---
--- Safe to call twice with the same value.
---@param id string "defib" | "medbag"
---@param def? { label: string, icon?: string, drop: fun() } nil removes the item
function GearPrompt(id, def)
    items[id] = def or nil

    for i = #order, 1, -1 do
        if order[i] == id then
            table.remove(order, i)
        end
    end

    if not def then
        return
    end

    order[#order + 1] = id
    run()
end

--[[
  A keybind rather than IsControlJustReleased(0, 38) in the prompt loop.

  E is busy on this server -- sky_phone answers payphones and reads cell towers off it,
  among others -- and a raw control poll would have dropped the bag every time a medic
  used one of those while carrying it. A keybind still fires alongside anything else
  bound to the same key, so the collision is not gone, but it now shows up in FiveM's
  Key Bindings and a player who hits it can move this one off E. It also means the
  prompt loop does not have to run at frame rate to sample the key reliably.

  The guards are the same ones the prompt uses, so the key only ever does what the text
  on screen says it will.
]]
lib.addKeybind({
    name = 'ambulance_gear',
    description = locale('gear_keybind'),
    defaultKey = 'E',
    onPressed = function()
        if blocked() then
            return
        end

        local item = active()
        if not item then
            return
        end

        -- Hide before acting: the drop plays an animation and Waits, and the prompt
        -- must stop offering the same thing while it does.
        hide()

        if item.drop then
            CreateThread(item.drop)
        end
    end,
})

AddEventHandler('onResourceStop', function(resource)
    if resource ~= cache.resource then
        return
    end
    hide()
end)
