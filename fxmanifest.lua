fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'ambulance_job'
author '10shepherd'
description 'Standalone ambulance job'
version '1.0.0'

dependencies {
    'ox_lib',
    'ox_target',
    'oxmysql',
}

files {
    'locales/*.json',
    'stream/*.ytyp',
    'data/**',
    'ui/**',
    'client/modules/**',
    'bridge/framework/**/client.lua',
}

data_file 'DLC_ITYP_REQUEST' 'stream/*.ytyp'
ui_page 'ui/index.html'

shared_scripts {
    '@ox_lib/init.lua',
    'shared/bridge.lua',
}

client_scripts {
    -- NOT "client/**". ** is recursive, so that also loaded client/modules/death.lua and
    -- client/modules/peds.lua as ordinary client scripts -- and both are additionally
    -- lib.load()ed (death.lua from Bridge.getDeathModule at the bottom of client/main.lua,
    -- peds.lua from bridge/framework/standalone/client.lua), which is why they are listed
    -- under files{} above. lib.load does not cache, so each ran twice: two
    -- gameEventTriggered handlers recorded every hit as two injuries at double severity,
    -- two copies of the ambulance_job:revivePlayer handler resurrected the ped twice, and
    -- the per-file alreadyEliminated guard could not stop a double death event because
    -- each copy had its own.
    'client/*.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/*.lua',
    'server/items/*.lua',
}
