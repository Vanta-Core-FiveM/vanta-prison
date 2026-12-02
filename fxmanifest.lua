fx_version 'cerulean'
game 'gta5'
lua54 'yes'
use_fxv2_oal 'yes'
name 'vanta-prison'
author 'Vanta Core (based on qb-prison by Kakarot)'
description 'Prison for Vanta Core: sentences counted by the server, prison work, the canteen, property kept on entry and gate hacks'
version '3.0.0'
repository 'https://github.com/Vanta-Core-FiveM/vanta-prison'

-- Resources that use qb-prison's events keep working.
provide 'qb-prison'

shared_scripts {
    '@vanta-core/shared/locale.lua',
    'locales/en.lua',
    'locales/*.lua',
    'config.lua',
}

-- No PolyZone, qb-minigames or progressbar: lib/ has the zones, the timer and the skill check.
client_scripts {
    'lib/client.lua',
    'lib/zones.lua',
    'client/main.lua',
    'client/jobs.lua',
    'client/prisonbreak.lua',
}

server_script 'server/main.lua'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/vanta.css',
    'html/prison.css',
    'html/app.js',
}

dependency 'vanta-core'
