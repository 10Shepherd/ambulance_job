fx_version "cerulean"
game "gta5"
lua54 "yes"

name "ambulance_job"
author "10shepherd"
description "Standalone ambulance job"
version "1.0.0"

dependencies {
    "ox_lib",
    "ox_target",
    "oxmysql"
}

files {
    "locales/*.json",
    "stream/*.ytyp",
    "data/**",
    "ui/**",
    "client/modules/**",
    "bridge/framework/**/client.lua"
}

data_file "DLC_ITYP_REQUEST" "stream/*.ytyp"
ui_page "ui/index.html"

shared_scripts {
    "@ox_lib/init.lua",
    "shared/bridge.lua"
}

client_scripts {
    "client/**"
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    "server/*.lua",
    "server/items/*.lua"
}
