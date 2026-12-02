-- Prison break: hacking the gates with an electronickit (and a gatecrack), the lockdown, the alarm and the
-- police alert. The server checks the gate, the items and the time, and decides what happens; escapes
-- are noticed by the server too (it watches where prisoners are).

local gatesHit = {}
local lockdown = false
local requiredShown = false

local function drawText3D(c, text)
    SetTextScale(0.35, 0.35)
    SetTextFont(4)
    SetTextProportional(1)
    SetTextColour(255, 255, 255, 215)
    BeginTextCommandDisplayText('STRING')
    SetTextCentre(true)
    AddTextComponentSubstringPlayerName(text)
    SetDrawOrigin(c.x, c.y, c.z, 0)
    EndTextCommandDisplayText(0.0, 0.0)
    DrawRect(0.0, 0.0125, 0.017 + string.len(text) / 370, 0.03, 0, 0, 0, 75)
    ClearDrawOrigin()
end

local function isPolice()
    local data = Core.Functions.GetPlayerData()
    local job = data and data.job or {}
    return Config.JailJobs[job.name] == true or job.type == 'leo'
end

-- Using the kit (the server also starts this when the item is used from the inventory)
RegisterNetEvent('electronickit:UseElectronickit', function()
    TriggerServerEvent('vanta-prison:server:Hack')
end)

-- The server accepted the hack: connect the device for as long as it said, then the skill check
RegisterNetEvent('vanta-prison:client:Hack', function(_, duration, difficulty)
    if Util.Busy() then return end
    Util.Progress({
        label = Lang:t('info.connecting_device'),
        duration = tonumber(duration) or 5000,
        disableMovement = true,
        anim = { dict = 'anim@gangops@facility@servers@', clip = 'hotwire', flags = 16 },
    }, function()
        local success = Util.SkillCheck(difficulty)
        TriggerServerEvent('vanta-prison:server:HackDone', success)
    end, function()
        TriggerServerEvent('vanta-prison:server:Cancel')
        Util.Notify(Lang:t('error.cancelled'), 'error')
    end)
end)

RegisterNetEvent('prison:client:SetLockDown', function(isLockdown)
    lockdown = isLockdown == true
    if not lockdown or not Jail.inJail then return end
    TriggerEvent('chat:addMessage', { color = { 255, 0, 0 }, multiline = true, args = { 'HOSTAGE', Lang:t('error.security_activated') } })
end)

RegisterNetEvent('prison:client:SetGateHit', function(key, isHit)
    if Config.Gates[key] then gatesHit[key] = isHit == true end
end)

AddEventHandler('vanta-prison:client:Status', function(status)
    lockdown = status.lockdown == true
    gatesHit = {}
    for k, v in pairs(status.gates or {}) do gatesHit[tonumber(k) or k] = v == true end
end)

-- Sent by the server to police on duty
RegisterNetEvent('prison:client:PrisonBreakAlert', function()
    local c = Config.Locations.middle
    TriggerEvent('police:client:policeAlert', vector3(c.x, c.y, c.z), Lang:t('info.police_alert_description'))
    local breakBlip = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(breakBlip, 161)
    SetBlipScale(breakBlip, 3.0)
    SetBlipColour(breakBlip, 3)
    PulseBlip(breakBlip)
    PlaySound(-1, 'Lose_1st', 'GTAO_FM_Events_Soundset', 0, 0, 1)
    Wait(100)
    PlaySoundFrontend(-1, 'Beep_Red', 'DLC_HEIST_HACKING_SNAKE_SOUNDS', 1)
    Wait(100)
    PlaySound(-1, 'Lose_1st', 'GTAO_FM_Events_Soundset', 0, 0, 1)
    Wait(100)
    PlaySoundFrontend(-1, 'Beep_Red', 'DLC_HEIST_HACKING_SNAKE_SOUNDS', 1)
    Wait(Config.AlarmMinutes * 60000)
    RemoveBlip(breakBlip)
end)

-- The prison alarm (an interior prop from prison_map plus the alarm sound)
RegisterNetEvent('prison:client:JailAlarm', function(toggle)
    local interior = GetInteriorAtCoordsWithType(1787.004, 2593.1984, 45.7978, 'int_prison_main')
    if interior ~= 0 then
        RefreshInterior(interior)
        if toggle then EnableInteriorProp(interior, 'prison_alarm') else DisableInteriorProp(interior, 'prison_alarm') end
    end
    CreateThread(function()
        local tries = 0
        while not PrepareAlarm('PRISON_ALARMS') and tries < 50 do tries = tries + 1 Wait(100) end
        if toggle then StartAlarm('PRISON_ALARMS', true) else StopAllAlarms(true) end
    end)
end)

-- Gate text and the required-items hint
CreateThread(function()
    while true do
        local sleep = 1000
        local near = nil
        if LocalPlayer.state.isLoggedIn and not isPolice() then
            local pos = GetEntityCoords(PlayerPedId())
            for k, gate in pairs(Config.Gates) do
                if #(pos - gate.coords) < 1.5 then near = k break end
            end
        end
        if near then
            local gate = Config.Gates[near]
            if lockdown then
                sleep = 0
                drawText3D(gate.coords, '~r~' .. Lang:t('info.system_lockdown'))
            elseif gatesHit[near] then
                sleep = 0
                drawText3D(gate.coords, Lang:t('info.system_breach'))
            elseif not requiredShown then
                requiredShown = true
                local items = Core.Shared.Items
                if items.electronickit and items.gatecrack then
                    TriggerEvent('vanta-inventory:client:requiredItems', {
                        { name = items.electronickit.name, image = items.electronickit.image },
                        { name = items.gatecrack.name, image = items.gatecrack.image },
                    }, true)
                end
            end
        elseif requiredShown then
            requiredShown = false
            TriggerEvent('vanta-inventory:client:requiredItems', {}, false)
        end
        Wait(sleep)
    end
end)
