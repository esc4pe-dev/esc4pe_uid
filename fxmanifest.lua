fx_version 'cerulean'
game 'gta5'

name 'esc4pe_uid'
author 'esc4pe'
description 'Script uniqueid'
version '1.0.0'

shared_script 'config.lua'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@es_extended/imports.lua',
    'server/main.lua',
    'server/uniqueid.lua'
}

client_scripts {
    'client/uniqueid.lua'
}

dependencies {
    'oxmysql',
    'es_extended'
}

lua54 'yes'
