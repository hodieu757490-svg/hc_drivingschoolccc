fx_version 'cerulean'
game 'gta5'

name 'hc_drivingschool'
description 'Server-authoritative driving examination, licensing, and renewal for Primus Roleplay'
author 'Primus Roleplay'
version '1.0.0'

lua54 'yes'

shared_scripts {
    '@ox_lib/init.lua',
    '@qbx_core/modules/lib.lua',
    'config/shared.lua',
}

client_script 'client/main.lua'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

ui_page 'web/bootstrap.html'

files {
    'web/bootstrap.html',
    'web/index.html',
    'web/styles.css',
    'web/app.js',
    'web/assets/icons/*.png',
    'web/assets/fonts/*.woff2',
}
