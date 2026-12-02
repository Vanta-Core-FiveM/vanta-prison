-- Tests for vanta-prison's server, run with stock Lua 5.4 against fake natives and a fake Vanta Core.
-- Usage (from the repo root): lua tools/test_server.lua
local failures, passes = 0, 0
local realPrint = print
local function check(name, cond, detail)
    if cond then passes = passes + 1 else
        failures = failures + 1
        realPrint('FAIL ' .. name .. (detail ~= nil and (': ' .. tostring(detail)) or ''))
    end
end
print = function() end

local function loadFile(path)
    local f = assert(io.open(path, 'rb'))
    local src = f:read('a'):gsub('`([^`\n]*)`', "joaat('%1')"):gsub('([%w_%.%[%]\'"]+)%s*([%+%-%*/])=%s*', '%1 = %1 %2 ')
    f:close()
    assert(load(src, '@' .. path, 't', _G))()
end

-- ── natives ──
local V = {}
V.__index = V
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__len = function(v) return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
function joaat(s) local h = 0 for i = 1, #s do h = (h * 31 + s:lower():byte(i)) % 4294967296 end return h end
local now = 100000
function GetGameTimer() return now end
function CreateThread() end
function Wait() end
local timers = {}
function SetTimeout(ms, fn) timers[#timers + 1] = { at = now + ms, fn = fn } end
local function runTimers()
    local due = {}
    for i = #timers, 1, -1 do if timers[i].at <= now then due[#due + 1] = table.remove(timers, i) end end
    for i = #due, 1, -1 do due[i].fn() end
end
function GetConvar(_, d) return d end
local rolls = {}
math.random = function(a, b)
    local r = table.remove(rolls, 1)
    if r then return r end
    return a or 0.0 -- ranges: the minimum (a 1 in 1..100 roll always succeeds unless told otherwise)
end

local pos = {}       -- [src] = vector3
local teleported = {}
function GetPlayerPed(id) id = tonumber(id) return pos[id] and (1000 + id) or 0 end
function GetEntityCoords(ped) return pos[ped - 1000] end
function SetEntityCoords(ped, x, y, z) teleported[ped - 1000] = vector3(x, y, z) end
function SetEntityHeading() end

local sent, events = {}, {}
function TriggerClientEvent(name, target, ...) sent[#sent + 1] = { name = name, target = target, args = { ... } } end
function TriggerEvent(name, ...) events[#events + 1] = { name = name, args = { ... } } end
local net, handlers = {}, {}
function RegisterNetEvent(name, fn) net[name] = fn end
function AddEventHandler(name, fn) handlers[name] = fn end
local resources = { ['vanta-inventory'] = 'started', ['qb-doorlock'] = 'started' }
function GetResourceState(name) return resources[name] or 'missing' end

-- ── fake core and inventory ──
local players, callbacks, notes, aces, usable = {}, {}, {}, {}, {}
local shops, opened = {}, {}
local maxPerInv = {} -- [src] = how many AddItem calls may still succeed (nil: unlimited)
local inventory = {
    ClearInventory = function(_, src) players[src].PlayerData.items = {} end,
    HasItem = function(_, src, name, amount)
        local n = 0
        for _, it in pairs(players[src].PlayerData.items) do if it.name == name then n = n + it.amount end end
        return n >= (amount or 1)
    end,
    AddItem = function(_, src, name, amount, _, info)
        if maxPerInv[src] then
            if maxPerInv[src] <= 0 then return false end
            maxPerInv[src] = maxPerInv[src] - 1
        end
        local items = players[src].PlayerData.items
        items[#items + 1] = { name = name, amount = amount, info = info }
        return true
    end,
    CreateShop = function(_, data) shops[data.name] = data end,
    OpenShop = function(_, src, name) opened[#opened + 1] = { src = src, name = name } end,
}
local dutyPolice = 0
local Core = {
    Functions = {}, Commands = {},
    Shared = { Items = setmetatable({}, { __index = function(_, k) return { name = k } end }) },
}
function Core.Functions.GetPlayer(id) return players[tonumber(id)] end
function Core.Functions.GetPlayers() local l = {} for id in pairs(players) do l[#l + 1] = id end table.sort(l) return l end
function Core.Functions.Notify(id, text, kind) notes[#notes + 1] = { id = id, text = text, kind = kind } end
function Core.Functions.CreateCallback(name, fn) callbacks[name] = fn end
function Core.Functions.CreateUseableItem(name, fn) usable[name] = fn end
function Core.Functions.GetDutyCount() return dutyPolice end
function Core.Functions.HasPermission(id, perm)
    for _, p in ipairs(type(perm) == 'table' and perm or { perm }) do if aces[id] and aces[id][p] then return true end end
    return false
end
exports = setmetatable({}, {
    __call = function(_, name, fn) _G['export_' .. name] = fn end,
    __index = function(_, name)
        if name == 'vanta-core' then return { GetCoreObject = function() return Core end } end
        if name == 'vanta-inventory' then return inventory end
    end,
})

local function join(id, at, job, items)
    local p = { PlayerData = { citizenid = 'C' .. id, metadata = { injail = 0, jailitems = {} }, items = items or {},
        job = job or { name = 'mechanic', type = 'none', onduty = true }, money = { cash = 0 } }, Functions = {} }
    function p.Functions.SetMetaData(k, v) p.PlayerData.metadata[k] = v end
    function p.Functions.SetJob(name) p.PlayerData.job = { name = name, type = 'none', onduty = false } end
    function p.Functions.AddMoney(kind, n) p.PlayerData.money[kind] = p.PlayerData.money[kind] + n return true end
    players[id] = p
    pos[id] = at
    return p
end

local function from(src, name, ...) _G.source = src net[name](...) _G.source = nil end
local function cb(name, src, ...) local r callbacks[name](src, function(v) r = v end, ...) return r end
local function sentTo(id, name) for i = #sent, 1, -1 do if sent[i].name == name and sent[i].target == id then return sent[i] end end end
local function count(list, name) local n = 0 for _, e in ipairs(list) do if e.name == name then n = n + 1 end end return n end
local function hasNote(id, text) for _, n in ipairs(notes) do if n.id == id and n.text == text then return true end end return false end
local function itemCount(src, name) local n = 0 for _, it in pairs(players[src].PlayerData.items) do if it.name == name then n = n + it.amount end end return n end

loadFile('../vanta-core/shared/locale.lua')
loadFile('locales/en.lua')
loadFile('config.lua')
loadFile('server/main.lua')
local P = Prison
local L = Config.Locations
local function at(c, dx) return vector3(c.x + (dx or 0), c.y, c.z) end
local cell = at(L.middle)

-- A prisoner-to-be with a pistol and money on them; police; an admin; a bystander
local A = join(1, vector3(400, 0, 0), nil, { { name = 'weapon_pistol', amount = 1, info = { serie = 'X1' }, slot = 1 }, { name = 'lockpick', amount = 3, slot = 2 } })
local Cop = join(2, vector3(401, 0, 0), { name = 'police', type = 'leo', onduty = true })
local OffCop = join(3, vector3(402, 0, 0), { name = 'police', type = 'leo', onduty = false })
join(4, vector3(403, 0, 0))
aces[4] = { admin = true }
local B = join(5, vector3(404, 0, 0))

-- ── Jail(): who may, and what it does ──
check('a civilian officer can\'t jail anyone', not P.Jail(1, 10, 5) and A.PlayerData.metadata.injail == 0)
check('nor can police off duty', not P.Jail(1, 10, 3))
check('a sentence must be at least a minute', not P.Jail(1, 0, 2) and not P.Jail(1, 'lots', 2))
check('nobody offline can be jailed', not P.Jail(99, 10, 2))
check('police on duty can jail', P.Jail(1, 10, 2) and A.PlayerData.metadata.injail == 10)
check('the export is there', _G.export_Jail == P.Jail and _G.export_Release == P.Release and _G.export_GetTime == P.GetTime)
check('GetTime', P.GetTime(1) == 10 and P.GetTime(5) == 0 and P.GetTime(99) == 0)
local stored = A.PlayerData.metadata.jailitems
check('property is stored on the character', #stored == 2 and stored[1].name == 'weapon_pistol' and stored[1].info.serie == 'X1' and stored[2].amount == 3)
check('and taken in the same tick (qb waited 2 s, so items dropped meanwhile were kept twice)', #A.PlayerData.items == 0)
check('canteen money', A.PlayerData.money.cash == Config.JailCash)
check('the job is lost', A.PlayerData.job.name == 'unemployed')
check('a criminal record is set', A.PlayerData.metadata.criminalrecord.hasRecord == true)
local enter = sentTo(1, 'vanta-prison:client:Enter')
check('the client is sent to a cell with a work spot', enter and enter.args[1].time == 10 and enter.args[1].job == 'electrician' and enter.args[1].spawn ~= nil)
check('admins can jail', P.Jail(5, 5, 4) and B.PlayerData.metadata.injail == 5)
check('server code can jail without an officer, capped at the maximum', P.Release(5) and P.Jail(5, 99999) and B.PlayerData.metadata.injail == Config.MaxJailTime)
P.Release(5)
local cash = A.PlayerData.money.cash
P.Jail(1, 10, 2)
check('jailing someone already inside doesn\'t pay the canteen money again', A.PlayerData.money.cash == cash)

-- ── the old holes: a client setting its own time or getting its items back ──
from(1, 'prison:server:SetJailStatus', 0)
check('a prisoner can\'t free themselves with SetJailStatus(0)', A.PlayerData.metadata.injail == 10)
from(5, 'prison:server:SetJailStatus', 5000)
check('nor can a client jail itself with any number', B.PlayerData.metadata.injail == 0)
from(1, 'prison:server:GiveJailItems')
from(1, 'prison:server:GiveJailItems')
check('GiveJailItems from a client hands nothing back (qb returned the items while still inside)', #A.PlayerData.items == 0 and #A.PlayerData.metadata.jailitems == 2)
from(1, 'prison:server:ResetJailItems')
check('ResetJailItems from a client does nothing', #A.PlayerData.metadata.jailitems == 2)
from(1, 'prison:server:CheckChance')
check('CheckChance from a client gives no phone', itemCount(1, 'phone') == 0)
local before = #sent
from(5, 'prison:server:SecurityLockdown')
from(5, 'prison:server:SetGateHit', 1)
from(5, 'prison:server:JailAlarm')
check('clients can\'t set off lockdowns, gates or the alarm', #sent == before)

-- ── time is counted on the server, only while inside ──
P.Tick()
check('no time is served before arriving inside', A.PlayerData.metadata.injail == 10)
pos[1] = cell
P.CheckEscapes()
P.Tick()
check('a minute off once inside', A.PlayerData.metadata.injail == 9 and sentTo(1, 'vanta-prison:client:Time').args[1] == 9)

-- ── prison work ──
local s1 = enter.args[1]
local spot = L.jobs.electrician[s1.location].coords
check('work at the wrong spot is refused', cb('vanta-prison:server:WorkStart', 1, s1.location + 1) == nil)
check('work from across the prison is refused', cb('vanta-prison:server:WorkStart', 1, s1.location) == nil)
pos[1] = at(spot)
now = now + 5000
local d = cb('vanta-prison:server:WorkStart', 1, s1.location)
check('the server picks the work time', d == Config.Work.Duration[1])
now = now + 1000
from(1, 'vanta-prison:server:WorkFinish')
check('finishing early takes no time off', A.PlayerData.metadata.injail == 9)
now = now + 5000
d = cb('vanta-prison:server:WorkStart', 1, s1.location)
now = now + d
pos[1] = at(spot, 10)
from(1, 'vanta-prison:server:WorkFinish')
check('walking off before the end takes no time off', A.PlayerData.metadata.injail == 9)
pos[1] = at(spot)
now = now + 5000
d = cb('vanta-prison:server:WorkStart', 1, s1.location)
now = now + d
rolls = { 99 } -- the time-cut roll fails; the phone roll (1) succeeds
from(1, 'vanta-prison:server:WorkFinish')
check('a failed roll takes no time off', A.PlayerData.metadata.injail == 9)
check('a phone found while working (server roll)', itemCount(1, 'phone') == 1)
local w = sentTo(1, 'vanta-prison:client:Work')
check('a new work spot, not the same one', w and w.args[2] ~= s1.location)
local loc = w.args[2]
pos[1] = at(L.jobs.electrician[loc].coords)
now = now + 5000
d = cb('vanta-prison:server:WorkStart', 1, loc)
now = now + d
from(1, 'vanta-prison:server:WorkFinish')
check('a good roll takes time off', A.PlayerData.metadata.injail == 9 - Config.Work.TimeCut[1])
check('only one phone per sentence', itemCount(1, 'phone') == 1)
from(1, 'vanta-prison:server:WorkFinish')
check('a finish without a start does nothing', A.PlayerData.metadata.injail == 8)

-- ── canteen ──
check('the canteen shop is set up with server prices', P.SetupCanteen() and shops['prison-canteen'].items[1].price == Config.Canteen.items[1].price)
check('prisoners must be at the counter', not P.OpenCanteen(1))
pos[1] = at(Config.Canteen.coords)
check('prisoners at the counter can shop', P.OpenCanteen(1) and opened[#opened].src == 1)
pos[5] = at(Config.Canteen.coords)
check('people who aren\'t prisoners can\'t', not P.OpenCanteen(5))

-- ── relog: time and property are kept ──
A.PlayerData.items = { { name = 'sandwich', amount = 2, slot = 1 } } -- bought at the canteen
_G.source = 1 handlers['playerDropped']() _G.source = nil
now = now + 10000
from(1, 'vanta-prison:server:Sync')
check('after a relog the server puts them back inside', sentTo(1, 'vanta-prison:client:Enter').args[1].time == 8)
check('anything carried is added to the stored property', #A.PlayerData.metadata.jailitems == 3 and #A.PlayerData.items == 0)
check('no extra canteen money for relogging', A.PlayerData.money.cash == cash)

-- ── never arriving, and escaping ──
pos[1] = vector3(3000, 0, 0)
now = now + 1000
P.CheckEscapes()
check('not counted as an escape before they were ever inside', A.PlayerData.metadata.injail == 8)
now = now + Config.ArrivalGrace * 1000 + 1000
P.CheckEscapes()
check('after the grace period the server puts them inside itself', teleported[1] ~= nil and A.PlayerData.metadata.injail == 8)
pos[1] = cell
P.CheckEscapes()
pos[1] = vector3(cell.x + Config.EscapeDistance + 10, cell.y, cell.z)
events = {}
P.CheckEscapes()
check('leaving the prison is an escape', A.PlayerData.metadata.injail == 0 and sentTo(1, 'vanta-prison:client:Escaped'))
check('escapees lose the stored property', #A.PlayerData.metadata.jailitems == 0)
check('the alarm sounds for everyone', (function() for _, e in ipairs(sent) do if e.name == 'prison:client:JailAlarm' and e.target == -1 and e.args[1] == true then return true end end end)())
check('police on duty are alerted', sentTo(2, 'prison:client:PrisonBreakAlert') ~= nil and sentTo(3, 'prison:client:PrisonBreakAlert') == nil)
check('and the police resource gets the alert', count(events, Config.PoliceAlertEvent) == 1)
check('the alarm is active for joiners', cb('prison:server:IsAlarmActive', 5) == true)
now = now + Config.AlarmMinutes * 60000
runTimers()
check('and stops after a while', cb('prison:server:IsAlarmActive', 5) == false)

-- ── serving the time and checking out ──
A.PlayerData.items = { { name = 'weapon_pistol', amount = 1, info = { serie = 'X1' }, slot = 1 } }
pos[1] = cell
P.Jail(1, 1, 2)
P.CheckEscapes()
pos[1] = at(L.freedom)
now = now + 5000
from(1, 'vanta-prison:server:CheckOut')
check('the front desk won\'t let you out with time left', A.PlayerData.metadata.injail == 1 and hasNote(1, Lang:t('info.timeleft', { JAILTIME = 1 })))
pos[1] = cell
P.Tick()
check('the last minute served', A.PlayerData.metadata.injail == 0 and hasNote(1, Lang:t('success.timesup')))
pos[1] = vector3(3000, 0, 0)
P.CheckEscapes()
check('once served, walking away is no escape', #A.PlayerData.metadata.jailitems == 1)
now = now + 5000
from(1, 'vanta-prison:server:CheckOut')
check('checking out needs you at the desk', #A.PlayerData.metadata.jailitems == 1)
pos[1] = at(L.freedom)
now = now + 5000
from(1, 'vanta-prison:server:CheckOut')
check('checking out returns the property', itemCount(1, 'weapon_pistol') == 1 and #A.PlayerData.metadata.jailitems == 0 and sentTo(1, 'vanta-prison:client:Released'))
now = now + 5000
from(1, 'vanta-prison:server:CheckOut')
check('checking out twice doesn\'t hand it out twice', itemCount(1, 'weapon_pistol') == 1)

-- ── property that doesn't fit waits at the desk ──
A.PlayerData.items = { { name = 'a', amount = 1 }, { name = 'b', amount = 1 } }
P.Jail(1, 3, 2)
maxPerInv[1] = 1
check('Release clears the sentence', P.Release(1) and A.PlayerData.metadata.injail == 0)
check('what didn\'t fit stays stored', #A.PlayerData.metadata.jailitems == 1 and itemCount(1, 'a') == 1)
maxPerInv[1] = nil
now = now + 5000
from(1, 'vanta-prison:server:CheckOut')
check('and is collected at the desk later', itemCount(1, 'b') == 1 and #A.PlayerData.metadata.jailitems == 0)
check('Release on someone who isn\'t in prison does nothing', not P.Release(1) and not P.Release(99))

-- ── gate hacks ──
local gate = Config.Gates[1].coords
pos[5] = vector3(gate.x, gate.y, gate.z)
check('no hack without a gatecrack', P.HackStart(5) == nil)
B.PlayerData.items = { { name = 'electronickit', amount = 1 }, { name = 'gatecrack', amount = 1 } }
pos[5] = vector3(gate.x + 10, gate.y, gate.z)
check('no hack away from a gate', P.HackStart(5) == nil)
pos[2] = vector3(gate.x, gate.y, gate.z)
Cop.PlayerData.items = B.PlayerData.items
check('police don\'t hack gates', P.HackStart(2) == nil)
Config.Hack.MinPolice = 5
pos[5] = vector3(gate.x, gate.y, gate.z)
check('not enough police on duty', P.HackStart(5) == nil and hasNote(5, Lang:t('error.not_enough_police')))
Config.Hack.MinPolice = 0
usable.electronickit(5)
local hack = sentTo(5, 'vanta-prison:client:Hack')
check('using the kit at a gate starts a server-timed hack', hack and hack.args[1] == 1 and hack.args[2] == Config.Hack.Duration[1])
from(5, 'vanta-prison:server:HackDone', true)
check('finishing early opens nothing', count(events, 'qb-doorlock:server:updateState') == 0)
now = now + Config.Hack.Cooldown * 1000
from(5, 'vanta-prison:server:Hack')
now = now + Config.Hack.Duration[1]
events = {}
from(5, 'vanta-prison:server:HackDone', true)
check('a finished hack opens the gate\'s door', count(events, 'qb-doorlock:server:updateState') == 1 and events[2].args[1] == Config.Gates[1].gatekey)
check('everyone sees the gate breached', (function() for _, e in ipairs(sent) do if e.name == 'prison:client:SetGateHit' and e.args[1] == 1 and e.args[2] == true then return true end end end)())
now = now + Config.Hack.Cooldown * 1000
check('an open gate can\'t be hacked again', P.HackStart(5) == nil)
pos[5] = vector3(Config.Gates[2].coords.x, Config.Gates[2].coords.y, Config.Gates[2].coords.z)
P.HackStart(5)
now = now + Config.Hack.Duration[1]
from(5, 'vanta-prison:server:HackDone', false)
check('a failed hack locks the prison down', sentTo(-1, 'prison:client:SetLockDown') and sentTo(-1, 'prison:client:SetLockDown').args[1] == true)
now = now + Config.Hack.Cooldown * 1000
pos[5] = vector3(Config.Gates[3].coords.x, Config.Gates[3].coords.y, Config.Gates[3].coords.z)
check('no hacking during a lockdown', P.HackStart(5) == nil)
local status = cb('vanta-prison:server:Status', 5)
check('joiners get the lockdown and gates', status.lockdown == true and status.gates[1] == true)
now = now + Config.Hack.ResetMinutes * 60000
runTimers()
status = cb('vanta-prison:server:Status', 5)
check('the lockdown lifts and gates reset after a while', status.lockdown == false and next(status.gates) == nil)

-- ── every text key exists ──
for _, file in ipairs({ 'server/main.lua', 'client/main.lua', 'client/jobs.lua', 'client/prisonbreak.lua', 'lib/client.lua' }) do
    local f = assert(io.open(file, 'rb'))
    local src = f:read('a')
    f:close()
    for key in src:gmatch("Lang:t%('([%w_%.]+)'") do
        check('English has ' .. key, Lang:t(key) ~= key)
    end
end

-- ── the client files, the other locales and the manifest compile ──
local files = { 'client/main.lua', 'client/jobs.lua', 'client/prisonbreak.lua', 'lib/client.lua', 'lib/zones.lua', 'fxmanifest.lua' }
for _, l in ipairs({ 'ar', 'cs', 'da', 'de', 'es', 'fi', 'fr', 'nl', 'pt-br', 'pt', 'sv', 'tr' }) do files[#files + 1] = 'locales/' .. l .. '.lua' end
for _, file in ipairs(files) do
    local f = assert(io.open(file, 'rb'))
    local src = f:read('a'):gsub('`([^`\n]*)`', "joaat('%1')"):gsub('([%w_%.%[%]\'"]+)%s*([%+%-%*/])=%s*', '%1 = %1 %2 ')
    f:close()
    local fn, err = load(src, '@' .. file, 't', {})
    check(file .. ' compiles', fn ~= nil, err)
end

realPrint(('%d passed, %d failed'):format(passes, failures))
os.exit(failures == 0 and 0 or 1)
