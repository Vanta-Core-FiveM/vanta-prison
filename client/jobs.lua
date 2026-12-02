-- Prison work: go to the marked spot and do the job. The server gave us the spot, picks how long it takes,
-- checks we stayed there and rolls the time off; this side shows the blip, the prompt and the timer.

local workBlip = nil
local working = false

local function refreshBlip()
    if workBlip then RemoveBlip(workBlip) workBlip = nil end
    if not Jail.inJail or not Jail.job or not Jail.location then return end
    local c = Config.Locations.jobs[Jail.job][Jail.location].coords
    workBlip = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(workBlip, 402)
    SetBlipDisplay(workBlip, 4)
    SetBlipScale(workBlip, 0.8)
    SetBlipAsShortRange(workBlip, true)
    SetBlipColour(workBlip, 1)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(Lang:t('info.work_blip'))
    EndTextCommandSetBlipName(workBlip)
end

AddEventHandler('vanta-prison:client:WorkChanged', refreshBlip)

RegisterNetEvent('vanta-prison:client:Work', function(job, location)
    Jail.job, Jail.location = job, location
    refreshBlip()
end)

local function isCurrent(job, i)
    return Jail.inJail and not working and Jail.job == job and Jail.location == i
end

local function startWork(job, i)
    if not isCurrent(job, i) or Util.Busy() then return end
    working = true
    local duration = Core.Functions.TriggerCallback('vanta-prison:server:WorkStart', i)
    if not duration then working = false return end
    Util.Progress({
        label = Lang:t('info.working_electricity'),
        duration = duration,
        disableMovement = true,
        anim = { dict = 'anim@gangops@facility@servers@', clip = 'hotwire', flags = 16 },
    }, function()
        working = false
        TriggerServerEvent('vanta-prison:server:WorkFinish')
    end, function()
        working = false
        TriggerServerEvent('vanta-prison:server:Cancel')
        Util.Notify(Lang:t('error.cancelled'), 'error')
    end)
end

CreateThread(function()
    if Config.UseTarget then while GetResourceState('vanta-target') ~= 'started' do Wait(100) end end -- target points need it running
    for job, spots in pairs(Config.Locations.jobs) do
        for i, spot in ipairs(spots) do
            local c = spot.coords
            if Config.UseTarget then
                exports['vanta-target']:AddBoxZone('vanta_prison_work_' .. job .. '_' .. i, vector3(c.x, c.y, c.z), 1.5, 1.6, {
                    name = 'vanta_prison_work_' .. job .. '_' .. i, heading = 12.0, minZ = c.z - 2.0, maxZ = c.z + 2.0,
                }, {
                    options = { {
                        icon = 'fas fa-bolt',
                        label = Lang:t('info.job_interaction_target', { job = Config.Jobs[job] or job }),
                        canInteract = function() return isCurrent(job, i) end,
                        action = function() CreateThread(function() startWork(job, i) end) end,
                    } },
                    distance = 2.5,
                })
            else
                local inside = false
                Zones.AddBox(c, 3.0, 3.0, { minZ = c.z - 2.0, maxZ = c.z + 2.0 }, function()
                    inside = true
                    CreateThread(function()
                        local shown = false
                        while inside do
                            local can = isCurrent(job, i)
                            if can ~= shown then
                                shown = can
                                if can then exports['vanta-core']:DrawText(Lang:t('info.job_interaction'), 'left') else exports['vanta-core']:HideText() end
                            end
                            if can and IsControlJustReleased(0, 38) then
                                exports['vanta-core']:HideText()
                                shown = false
                                startWork(job, i)
                            end
                            Wait(0)
                        end
                        if shown then exports['vanta-core']:HideText() end
                    end)
                end, function()
                    inside = false
                end)
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() and workBlip then RemoveBlip(workBlip) end
end)
