Config = {}

-- vanta-target interactions (the default). `setr UseTarget false` in server.cfg switches to [E] prompts.
Config.UseTarget = GetConvar('UseTarget', 'true') ~= 'false' and GetResourceState('vanta-target') ~= 'missing'

-- ── Sentences ──────────────────────────────────────────────────────────────
Config.MaxJailTime = 600          -- longest sentence (minutes) Jail() accepts
Config.JailCash = 80              -- cash handed over on the way in, for the canteen
Config.LoseJob = true             -- a sentence costs your job (sets 'unemployed')
Config.SetCriminalRecord = true   -- marks metadata.criminalrecord like qb-policejob did
-- Who may jail people through exports['vanta-prison']:Jail(target, minutes, officerSrc) when an officer is
-- given: these jobs on duty (and any job of type 'leo'), or admins. Server scripts may pass no officer.
Config.JailJobs = { police = true }

-- ── Escapes ────────────────────────────────────────────────────────────────
Config.EscapeDistance = 200.0     -- metres from Locations.middle that count as out of the prison
Config.ArrivalGrace = 60          -- seconds after being put inside before the escape check starts
Config.EscapeClearsSentence = true -- qb behaviour: an escapee is free (but wanted); false keeps the time
Config.ForfeitItemsOnEscape = true -- escapees lose the property taken on entry
Config.AlarmMinutes = 5           -- how long the prison alarm sounds after a break-out or failed hack
Config.PoliceAlertEvent = 'vanta-policejob:server:Alert' -- TriggerEvent(name, src, message, coords) on the server

-- ── Prison work ────────────────────────────────────────────────────────────
Config.Jobs = {
    ['electrician'] = 'Electrician'
}
Config.Work = {
    Duration = { 5000, 10000 },   -- ms, picked by the server
    Distance = 3.0,               -- how close to the work spot you must stay
    Cooldown = 2000,              -- ms between jobs
    TimeCutChance = 50,           -- % chance a finished job takes time off
    TimeCut = { 1, 2 },           -- minutes taken off
    PhoneChance = 1,              -- % chance of finding a phone (once per sentence)
    PhoneItem = 'phone',
}

-- ── Canteen (a vanta-inventory shop; prices are checked by the inventory's server) ──
Config.Canteen = {
    coords = vector4(1777.59, 2560.52, 45.67, 187.83),
    ped = 's_m_m_armoured_01',
    label = 'Canteen',
    items = {
        { name = 'sandwich', price = 4, amount = 1000 },
        { name = 'water_bottle', price = 2, amount = 1000 },
        { name = 'coffee', price = 3, amount = 1000 },
        { name = 'twerks_candy', price = 2, amount = 1000 },
    },
}

-- ── Prison break (use an electronickit at a gate while carrying a gatecrack) ──
Config.Hack = {
    Distance = 2.0,               -- how close to the gate
    Duration = { 5000, 10000 },   -- ms connecting the device, picked by the server
    Difficulty = 'hard',          -- skill check: easy, medium, hard
    MinPolice = 0,                -- police on duty needed
    Cooldown = 30,                -- seconds between attempts per player
    AlertChance = 50,             -- % chance police are alerted when a gate is opened
    ResetMinutes = 15,            -- gates relock and a lockdown lifts after this long
}

-- Doors in qb-doorlock / vanta-doorlock unlocked when a gate is hacked (gatekey = the door id)
Config.Gates = {
    [1] = { gatekey = 13, coords = vector3(1845.99, 2604.7, 45.58) },
    [2] = { gatekey = 14, coords = vector3(1819.47, 2604.67, 45.56) },
    [3] = { gatekey = 15, coords = vector3(1804.74, 2616.311, 45.61) },
}

Config.Uniforms = {
    ['male'] = {
        outfitData = {
            ['t-shirt'] = { item = 15, texture = 0 },
            ['torso2'] = { item = 345, texture = 0 },
            ['arms'] = { item = 19, texture = 0 },
            ['pants'] = { item = 3, texture = 7 },
            ['shoes'] = { item = 1, texture = 0 },
        }
    },
    ['female'] = {
        outfitData = {
            ['t-shirt'] = { item = 14, texture = 0 },
            ['torso2'] = { item = 370, texture = 0 },
            ['arms'] = { item = 0, texture = 0 },
            ['pants'] = { item = 0, texture = 12 },
            ['shoes'] = { item = 1, texture = 0 },
        }
    },
}

Config.Locations = {
    freedom = vector4(1740.88, 2476.57, 44.85, 299.49), -- front desk: check time / check out
    outside = vector4(1848.13, 2586.05, 44.67, 269.5),  -- where you're let out
    yard = vector4(1765.67, 2565.91, 44.56, 1.5),
    middle = vector4(1693.33, 2569.51, 44.55, 123.5),   -- centre for the escape distance
    spawns = {
        { coords = vector4(1661.046, 2524.681, 45.564, 260.545) },
        { coords = vector4(1650.812, 2540.582, 45.564, 230.436) },
        { coords = vector4(1654.959, 2545.535, 45.564, 230.436) },
        { coords = vector4(1697.106, 2525.558, 45.564, 187.208) },
        { coords = vector4(1673.084, 2519.823, 45.564, 229.542) },
        { coords = vector4(1666.029, 2511.367, 45.564, 233.888) },
        { coords = vector4(1691.229, 2509.635, 45.564, 52.432) },
        { coords = vector4(1770.59, 2536.064, 45.564, 258.113) },
        { coords = vector4(1792.45, 2584.37, 45.56, 276.24) },
        { coords = vector4(1768.33, 2566.08, 45.56, 176.83) },
        { coords = vector4(1696.09, 2469.4, 45.56, 1.4) }
    },
    jobs = {
        electrician = {
            { coords = vector4(1761.46, 2540.41, 45.56, 272.249) },
            { coords = vector4(1718.54, 2527.802, 45.56, 272.249) },
            { coords = vector4(1700.199, 2474.811, 45.56, 272.249) },
            { coords = vector4(1664.827, 2501.58, 45.56, 272.249) },
            { coords = vector4(1621.622, 2509.302, 45.56, 272.249) },
            { coords = vector4(1627.936, 2538.393, 45.56, 272.249) },
            { coords = vector4(1625.1, 2575.988, 45.56, 272.249) }
        }
    }
}
