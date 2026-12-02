-- vanta-prison server. It owns every sentence: the time left (metadata 'injail', counted down here once a
-- minute while the prisoner is inside), the property taken on the way in (metadata 'jailitems'), prison
-- work, the canteen, escapes and gate hacks. Clients only ask; nothing they send sets or ends a sentence.

Core = exports['vanta-core']:GetCoreObject()

local P = {}
Prison = P -- for the tests

local sessions = {}   -- [src] = { job, location, arrivedAt, seenInside, spawn }: prisoners we've put inside
local pending = {}    -- [src] = { kind = 'work'|'hack', startedAt, duration, location|gate }
local lastAt = {}     -- [src] = { [kind] = ms } for cooldowns
local escaped = {}    -- [src] = true: not put back in automatically until they load in again
local phoneFound = {} -- [citizenid] = true: one phone per sentence
local gatesHit = {}   -- [gate] = true
local lockdown = false
local alarmUntil = 0
local resetToken = 0

local function now() return GetGameTimer() end
local function getPlayer(src) return Core.Functions.GetPlayer(src) end

local function notify(src, key, kind, subs, length)
    Core.Functions.Notify(src, Lang:t(key, subs), kind or 'primary', length)
end

local function inventory()
    if GetResourceState('vanta-inventory') ~= 'started' then return nil end
    return exports['vanta-inventory']
end

--- Minutes left on a player's sentence (never negative).
function P.TimeOf(Player)
    return math.max(0, math.floor(tonumber(Player.PlayerData.metadata.injail) or 0))
end

local function pedCoords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

local function distanceTo(src, c, flat)
    local p = pedCoords(src)
    if not p then return math.huge end
    local dx, dy, dz = p.x - c.x, p.y - c.y, flat and 0 or (p.z - c.z)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

--- True (and does nothing) if `kind` was used less than `ms` ago; otherwise records this use.
local function tooSoon(src, kind, ms)
    lastAt[src] = lastAt[src] or {}
    local t = lastAt[src][kind]
    if t and now() - t < ms then return true end
    lastAt[src][kind] = now()
    return false
end

local function isPolice(Player)
    local job = Player.PlayerData.job or {}
    return Config.JailJobs[job.name] == true or job.type == 'leo'
end

-- ── Property ───────────────────────────────────────────────────────────────

local function copyItems(items)
    local list = {}
    for _, item in pairs(items or {}) do
        if type(item) == 'table' and type(item.name) == 'string' and (tonumber(item.amount) or 0) > 0 then
            list[#list + 1] = { name = item.name, amount = math.floor(tonumber(item.amount)), info = item.info or {} }
        end
    end
    return list
end

--- Takes everything the player carries and keeps it on the character (metadata 'jailitems', saved with the
--- character). It's stored and cleared in the same server tick, so nothing can be dropped in between.
function P.TakeItems(src, Player)
    local inv = inventory()
    if not inv then return false end
    local carried = copyItems(Player.PlayerData.items)
    if #carried == 0 then return false end
    local stored = copyItems(Player.PlayerData.metadata.jailitems)
    for _, item in ipairs(carried) do stored[#stored + 1] = item end
    Player.Functions.SetMetaData('jailitems', stored)
    inv:ClearInventory(src)
    notify(src, 'info.seized_property')
    return true
end

--- Gives the stored property back. The list is emptied before anything is handed out, so asking twice can't
--- double it; whatever doesn't fit stays stored for another visit to the front desk.
function P.ReturnItems(src, Player)
    local stored = copyItems(Player.PlayerData.metadata.jailitems)
    if #stored == 0 then return true end
    local inv = inventory()
    if not inv then return false end
    Player.Functions.SetMetaData('jailitems', {})
    local left = {}
    for _, item in ipairs(stored) do
        if not inv:AddItem(src, item.name, item.amount, false, item.info, 'vanta-prison:returned') then
            left[#left + 1] = item
        end
    end
    if #left > 0 then
        Player.Functions.SetMetaData('jailitems', left)
        notify(src, 'info.property_left', 'error')
        return false
    end
    notify(src, 'info.received_property', 'success')
    return true
end

-- ── Work ───────────────────────────────────────────────────────────────────

local function jobNames()
    local list = {}
    for name in pairs(Config.Locations.jobs) do
        if Config.Jobs[name] then list[#list + 1] = name end
    end
    table.sort(list)
    return list
end

--- Gives a prisoner a work spot (a different one from `except`).
local function assignWork(s, except)
    if not s.job then
        local names = jobNames()
        s.job = names[math.random(1, #names)]
    end
    local spots = Config.Locations.jobs[s.job]
    local pick = math.random(1, #spots)
    if #spots > 1 and pick == except then pick = pick % #spots + 1 end
    s.location = pick
end

local function workSpot(s)
    return s.job and s.location and Config.Locations.jobs[s.job][s.location].coords
end

-- ── Getting in and out ─────────────────────────────────────────────────────

local function teleport(src, c)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end
    SetEntityCoords(ped, c.x, c.y, c.z - 0.9, false, false, false, false)
    SetEntityHeading(ped, c.w or 0.0)
end

--- Starts (or picks up again after a relog) the stay of a player with time to serve: takes what they carry,
--- gives them work and sends them to a cell. The escape check starts once they've been seen inside.
function P.Arrive(src, Player, fresh)
    local s = sessions[src] or {}
    sessions[src] = s
    escaped[src] = nil
    if not s.job then assignWork(s) end
    local spawns = Config.Locations.spawns
    s.spawn = spawns[math.random(1, #spawns)].coords
    s.arrivedAt, s.seenInside = now(), false
    P.TakeItems(src, Player)
    TriggerClientEvent('vanta-prison:client:Enter', src, {
        time = P.TimeOf(Player), job = s.job, location = s.location, spawn = s.spawn, fresh = fresh == true,
    })
end

local function mayJail(officer)
    if not officer or officer == 0 then return true end -- server code with no officer
    local Officer = getPlayer(officer)
    if not Officer then return false end
    if Core.Functions.HasPermission(officer, { 'god', 'admin' }) then return true end
    return isPolice(Officer) and Officer.PlayerData.job.onduty == true
end

--- Sends a player to prison for `minutes`. officerSrc (optional) must be police on duty or an admin.
function P.Jail(target, minutes, officerSrc)
    target = tonumber(target)
    minutes = math.floor(tonumber(minutes) or 0)
    local Player = target and getPlayer(target)
    if not Player or minutes < 1 or not mayJail(tonumber(officerSrc)) then return false end
    minutes = math.min(minutes, Config.MaxJailTime)
    local already = P.TimeOf(Player) > 0
    Player.Functions.SetMetaData('injail', minutes)
    if Config.LoseJob and Player.PlayerData.job and Player.PlayerData.job.name ~= 'unemployed' then
        Player.Functions.SetJob('unemployed')
        notify(target, 'info.lost_job', 'error')
    end
    if Config.SetCriminalRecord then
        Player.Functions.SetMetaData('criminalrecord', { hasRecord = true, date = os.date('*t') })
    end
    if not already then
        phoneFound[Player.PlayerData.citizenid] = nil
        if Config.JailCash > 0 then Player.Functions.AddMoney('cash', Config.JailCash, 'vanta-prison:canteen-money') end
    end
    P.Arrive(target, Player, true)
    notify(target, 'error.injail', 'error', { Time = minutes })
    return true
end

--- Lets a player out: clears the sentence, gives their property back and walks them out the front.
function P.Release(target)
    target = tonumber(target)
    local Player = target and getPlayer(target)
    if not Player then return false end
    if P.TimeOf(Player) <= 0 and not sessions[target] and #copyItems(Player.PlayerData.metadata.jailitems) == 0 then
        return false -- not in prison: nothing to do (and no teleport to the front gate)
    end
    Player.Functions.SetMetaData('injail', 0)
    sessions[target], pending[target], escaped[target] = nil, nil, nil
    P.ReturnItems(target, Player)
    TriggerClientEvent('vanta-prison:client:Released', target, Config.Locations.outside)
    notify(target, 'success.free_', 'success')
    return true
end

--- Minutes left for an online player (0 if free or offline).
function P.GetTime(target)
    local Player = getPlayer(tonumber(target))
    return Player and P.TimeOf(Player) or 0
end

--- The front desk: check your time, or check out once it's served (also to collect property left behind).
function P.CheckOut(src)
    local Player = getPlayer(src)
    if not Player or tooSoon(src, 'desk', 2000) then return false end
    if distanceTo(src, Config.Locations.freedom) > 4.0 then return false end
    local time = P.TimeOf(Player)
    if time > 0 then
        notify(src, 'info.timeleft', 'primary', { JAILTIME = time })
        return false
    end
    if not sessions[src] and #copyItems(Player.PlayerData.metadata.jailitems) == 0 then return false end
    return P.Release(src)
end

-- ── Alarm and police ───────────────────────────────────────────────────────

function P.AlertPolice(src)
    local c = Config.Locations.middle
    for _, id in ipairs(Core.Functions.GetPlayers()) do
        local Officer = getPlayer(id)
        if Officer and isPolice(Officer) and Officer.PlayerData.job.onduty then
            TriggerClientEvent('prison:client:PrisonBreakAlert', id)
        end
    end
    TriggerEvent(Config.PoliceAlertEvent, src, Lang:t('info.police_alert_description'), vector3(c.x, c.y, c.z))
end

function P.Alarm(src)
    alarmUntil = now() + Config.AlarmMinutes * 60000
    TriggerClientEvent('prison:client:JailAlarm', -1, true)
    SetTimeout(Config.AlarmMinutes * 60000, function()
        if now() >= alarmUntil - 1000 then TriggerClientEvent('prison:client:JailAlarm', -1, false) end
    end)
    P.AlertPolice(src)
end

function P.AlarmActive() return now() < alarmUntil end

-- ── Escapes and time ───────────────────────────────────────────────────────

function P.Escape(src, Player)
    sessions[src], pending[src] = nil, nil
    escaped[src] = true
    if Config.EscapeClearsSentence then Player.Functions.SetMetaData('injail', 0) end
    if Config.ForfeitItemsOnEscape then Player.Functions.SetMetaData('jailitems', {}) end
    notify(src, 'error.escaped', 'error')
    TriggerClientEvent('vanta-prison:client:Escaped', src)
    P.Alarm(src)
end

--- Runs every couple of seconds: where is each prisoner? Inside counts as seen; outside after being seen is
--- an escape; never seen inside after the grace period (spawned elsewhere, teleport blocked) puts them back.
function P.CheckEscapes()
    for src, s in pairs(sessions) do
        local Player = getPlayer(src)
        if not Player then
            sessions[src] = nil
        elseif P.TimeOf(Player) > 0 then -- once the time is served, walking out is fine
            if distanceTo(src, Config.Locations.middle, true) <= Config.EscapeDistance then
                s.seenInside = true
            elseif s.seenInside then
                P.Escape(src, Player)
            elseif now() - s.arrivedAt > Config.ArrivalGrace * 1000 then
                P.Arrive(src, Player)
                teleport(src, s.spawn)
            end
        end
    end
end

--- Runs once a minute: a minute off for everyone who is inside. Jailed players we haven't put inside yet
--- (loaded in without asking) are put in now.
function P.Tick()
    for _, src in ipairs(Core.Functions.GetPlayers()) do
        local Player = getPlayer(src)
        local s = sessions[src]
        if Player and P.TimeOf(Player) > 0 then
            if not s then
                if not escaped[src] then P.Arrive(src, Player) end
            elseif s.seenInside then
                local time = P.TimeOf(Player) - 1
                Player.Functions.SetMetaData('injail', time)
                TriggerClientEvent('vanta-prison:client:Time', src, time)
                if time == 0 then notify(src, 'success.timesup', 'success', nil, 10000) end
            end
        end
    end
end

CreateThread(function()
    while true do
        Wait(2000)
        P.CheckEscapes()
    end
end)

CreateThread(function()
    while true do
        Wait(60000)
        P.Tick()
    end
end)

-- ── Prison work ────────────────────────────────────────────────────────────

--- Starts a job at the prisoner's current spot. Returns the time it takes (ms), or nil.
function P.WorkStart(src, location)
    local Player, s = getPlayer(src), sessions[src]
    if not Player or not s or pending[src] or P.TimeOf(Player) <= 0 then return nil end
    if tonumber(location) ~= s.location then return nil end
    if distanceTo(src, workSpot(s)) > Config.Work.Distance then return nil end
    if tooSoon(src, 'work', Config.Work.Cooldown) then return nil end
    local duration = math.random(Config.Work.Duration[1], Config.Work.Duration[2])
    pending[src] = { kind = 'work', startedAt = now(), duration = duration, location = s.location }
    return duration
end

--- Finishes it: only after the time has passed and still at the spot. The server rolls the time cut.
function P.WorkFinish(src)
    local p = pending[src]
    if not p or p.kind ~= 'work' then return false end
    pending[src] = nil
    if now() - p.startedAt < p.duration - 300 then return false end -- too soon: the client skipped the wait
    local Player, s = getPlayer(src), sessions[src]
    if not Player or not s or s.location ~= p.location then return false end
    if distanceTo(src, workSpot(s)) > Config.Work.Distance then return false end

    local time = P.TimeOf(Player)
    if time > 0 and math.random(1, 100) <= Config.Work.TimeCutChance then
        time = math.max(0, time - math.random(Config.Work.TimeCut[1], Config.Work.TimeCut[2]))
        Player.Functions.SetMetaData('injail', time)
        notify(src, 'success.time_cut', 'success')
        if time == 0 then notify(src, 'success.timesup', 'success', nil, 10000) end
    end

    local cid = Player.PlayerData.citizenid
    local inv = inventory()
    if inv and not phoneFound[cid] and math.random(1, 100) <= Config.Work.PhoneChance then
        if inv:AddItem(src, Config.Work.PhoneItem, 1, false, false, 'vanta-prison:found') then
            phoneFound[cid] = true
            TriggerClientEvent('vanta-inventory:client:ItemBox', src, Core.Shared.Items[Config.Work.PhoneItem], 'add')
            notify(src, 'success.found_phone', 'success')
        end
    end

    assignWork(s, p.location)
    TriggerClientEvent('vanta-prison:client:Work', src, s.job, s.location)
    TriggerClientEvent('vanta-prison:client:Time', src, time)
    return true
end

Core.Functions.CreateCallback('vanta-prison:server:WorkStart', function(source, cb, location)
    cb(P.WorkStart(source, location))
end)

RegisterNetEvent('vanta-prison:server:WorkFinish', function() P.WorkFinish(source) end)

RegisterNetEvent('vanta-prison:server:Cancel', function()
    pending[source] = nil
end)

-- ── Gate hacks (electronickit + gatecrack) ─────────────────────────────────

local function nearestGate(src)
    for i, gate in pairs(Config.Gates) do
        if distanceTo(src, gate.coords) <= Config.Hack.Distance then return i end
    end
end

local function openDoor(src, doorId)
    TriggerEvent('vanta-prison:server:GateOpened', doorId, src) -- for custom door scripts
    if GetResourceState('vanta-doorlock') == 'started' or GetResourceState('qb-doorlock') == 'started' then
        -- qb-doorlock's update, sent from the server: (door, locked, src, usedLockpick, unlockAnyway,
        -- enableSounds, enableAnimation, sentSource)
        TriggerEvent('qb-doorlock:server:updateState', doorId, false, false, false, true, true, false, src)
    end
end

local function scheduleReset()
    resetToken = resetToken + 1
    local token = resetToken
    SetTimeout(Config.Hack.ResetMinutes * 60000, function()
        if token ~= resetToken then return end
        for gate in pairs(gatesHit) do TriggerClientEvent('prison:client:SetGateHit', -1, gate, false) end
        gatesHit = {}
        if lockdown then
            lockdown = false
            TriggerClientEvent('prison:client:SetLockDown', -1, false)
        end
    end)
end

--- Starts hacking the gate the player stands at. Returns the time it takes (ms), or nil.
function P.HackStart(src)
    local Player = getPlayer(src)
    if not Player or pending[src] or isPolice(Player) then return nil end
    local gate = nearestGate(src)
    if not gate then return nil end
    if lockdown then notify(src, 'error.security_activated', 'error') return nil end
    if gatesHit[gate] then notify(src, 'error.door_open', 'error') return nil end
    local inv = inventory()
    if not inv or not inv:HasItem(src, 'gatecrack', 1) or not inv:HasItem(src, 'electronickit', 1) then
        notify(src, 'error.item_missing', 'error')
        return nil
    end
    if Core.Functions.GetDutyCount('police') < Config.Hack.MinPolice then
        notify(src, 'error.not_enough_police', 'error')
        return nil
    end
    if tooSoon(src, 'hack', Config.Hack.Cooldown * 1000) then return nil end
    local duration = math.random(Config.Hack.Duration[1], Config.Hack.Duration[2])
    pending[src] = { kind = 'hack', gate = gate, startedAt = now(), duration = duration }
    TriggerClientEvent('vanta-prison:client:Hack', src, gate, duration, Config.Hack.Difficulty)
    return duration
end

--- Finishes a hack after its time, still at the gate. A failed skill check locks the prison down.
function P.HackFinish(src, success)
    local p = pending[src]
    if not p or p.kind ~= 'hack' then return false end
    pending[src] = nil
    if now() - p.startedAt < p.duration - 300 then return false end
    if distanceTo(src, Config.Gates[p.gate].coords) > Config.Hack.Distance + 1.0 then return false end
    if lockdown or gatesHit[p.gate] then return false end
    if success == true then
        gatesHit[p.gate] = true
        TriggerClientEvent('prison:client:SetGateHit', -1, p.gate, true)
        openDoor(src, Config.Gates[p.gate].gatekey)
        if math.random(1, 100) <= Config.Hack.AlertChance then P.AlertPolice(src) end
    else
        lockdown = true
        TriggerClientEvent('prison:client:SetLockDown', -1, true)
        P.Alarm(src)
    end
    scheduleReset()
    return true
end

Core.Functions.CreateUseableItem('electronickit', function(source) P.HackStart(source) end)
RegisterNetEvent('vanta-prison:server:Hack', function() P.HackStart(source) end)
RegisterNetEvent('vanta-prison:server:HackDone', function(success) P.HackFinish(source, success) end)

-- ── Canteen ────────────────────────────────────────────────────────────────

local CANTEEN = 'prison-canteen'

function P.SetupCanteen()
    local inv = inventory()
    if not inv then return false end
    inv:CreateShop({ name = CANTEEN, label = Config.Canteen.label, coords = Config.Canteen.coords, items = Config.Canteen.items })
    return true
end

--- Opens the canteen for prisoners standing at it. Prices and stock are the inventory's (server side).
function P.OpenCanteen(src)
    local Player = getPlayer(src)
    if not Player or (P.TimeOf(Player) <= 0 and not sessions[src]) then return false end
    if distanceTo(src, Config.Canteen.coords) > 3.0 or tooSoon(src, 'canteen', 1000) then return false end
    local inv = inventory()
    if not inv then return false end
    inv:OpenShop(src, CANTEEN)
    return true
end

RegisterNetEvent('vanta-prison:server:Canteen', function() P.OpenCanteen(source) end)

CreateThread(function()
    while GetResourceState('vanta-inventory') ~= 'started' do Wait(1000) end
    P.SetupCanteen()
end)

AddEventHandler('onResourceStart', function(name)
    if name == 'vanta-inventory' then SetTimeout(1000, P.SetupCanteen) end -- its shops are lost on a restart
end)

-- ── Client requests ────────────────────────────────────────────────────────

--- A client loaded in (or this resource restarted): if they have time to serve, put them inside.
function P.Sync(src)
    local Player = getPlayer(src)
    if not Player or tooSoon(src, 'sync', 5000) then return false end
    if P.TimeOf(Player) <= 0 then return false end
    local s = sessions[src]
    if s and s.seenInside then
        TriggerClientEvent('vanta-prison:client:Enter', src, { time = P.TimeOf(Player), job = s.job, location = s.location, resume = true })
    else
        P.Arrive(src, Player)
    end
    return true
end

RegisterNetEvent('vanta-prison:server:Sync', function() P.Sync(source) end)
RegisterNetEvent('vanta-prison:server:CheckOut', function() P.CheckOut(source) end)

Core.Functions.CreateCallback('prison:server:IsAlarmActive', function(_, cb) cb(P.AlarmActive()) end)
Core.Functions.CreateCallback('vanta-prison:server:Status', function(_, cb)
    cb({ alarm = P.AlarmActive(), lockdown = lockdown, gates = gatesHit })
end)

-- qb-prison's old server events. In qb a client sent these to set its own jail time (or 0 to free itself),
-- get its items back, wipe them, roll for a phone, or set off alarms. The server does all of that itself
-- now, so they are accepted and ignored.
for _, name in ipairs({
    'prison:server:SetJailStatus', 'prison:server:SaveJailItems', 'prison:server:GiveJailItems',
    'prison:server:ResetJailItems', 'prison:server:SecurityLockdown', 'prison:server:SetGateHit',
    'prison:server:CheckRecordStatus', 'prison:server:JailAlarm', 'prison:server:CheckChance',
}) do
    RegisterNetEvent(name, function() end)
end

AddEventHandler('playerDropped', function()
    local src = source
    sessions[src], pending[src], lastAt[src], escaped[src] = nil, nil, nil, nil
end)

-- ── Exports ────────────────────────────────────────────────────────────────

exports('Jail', P.Jail)
exports('Release', P.Release)
exports('GetTime', P.GetTime)
