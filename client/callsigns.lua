-- /emscallsign [text], no text clears it
RegisterCommand('emscallsign', function(source, args)
    TriggerServerEvent('ambulance_job:setCallsign', table.concat(args, ' '))
end, false)

TriggerEvent('chat:addSuggestion', '/emscallsign', 'Set your callsign shown on the on-duty EMS blip', {
    { name = 'text', help = 'e.g. Medic-1 (leave blank to clear)' },
})
