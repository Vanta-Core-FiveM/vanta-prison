-- vanta-prison client: getting put in a cell, the front desk, the canteen, blips and the uniform. The
-- server decides the sentence and counts it down; this side only shows it and asks.

Jail = { inJail = false, time = 0, job = nil, location = nil } -- shared with client/jobs.lua and prisonbreak.lua

local blips = {}
local peds = {}

local function blip(name, coords, sprite, label)
    if blips[name] then RemoveBlip(blips[name]) end
    local b = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(b, sprite)
    SetBlipDisplay(b, 4)
    SetBlipScale(b, 0.8)
    SetBlipAsShortRange(b, true)
    SetBlipColour(b, 4)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(label)
    EndTextCommandSetBlipName(b)
    blips[name] = b
end

local function createBlips()
    blip('cells', Config.Locations.yard, 238, Lang:t('info.cells_blip'))
    blip('desk', Config.Locations.freedom, 466, Lang:t('info.freedom_blip'))
    blip('canteen', Config.Canteen.coords, 52, Lang:t('info.canteen_blip'))
end

local function removeBlips()
    for name, b in pairs(blips) do RemoveBlip(b) blips[name] = nil end
end

local function applyUniform()
    local ped = PlayerPedId()
    SetPedArmour(ped, 0)
    ClearPedBloodDamage(ped)
    ResetPedVisibleDamage(ped)
    ClearPedLastWeaponDamage(ped)
    ResetPedMovementClipset(ped, 0)
    local data = Core.Functions.GetPlayerData()
    local gender = data and data.charinfo and data.charinfo.gender or 0
    TriggerEvent('vanta-clothing:client:loadOutfit', gender == 0 and Config.Uniforms.male or Config.Uniforms.female)
end

local function fadeTo(c)
    DoScreenFadeOut(500)
    while not IsScreenFadedOut() do Wait(10) end
    local ped = PlayerPedId()
    SetEntityCoords(ped, c.x, c.y, c.z - 0.9, false, false, false, false)
    SetEntityHeading(ped, c.w or 0.0)
    Wait(500)
    DoScreenFadeIn(1000)
end

local function leaveState()
    Jail.inJail, Jail.time, Jail.job, Jail.location = false, 0, nil, nil
    removeBlips()
    TriggerEvent('vanta-prison:client:WorkChanged')
end

-- The server put us in prison (a new sentence, a relog, or back in after not arriving)
RegisterNetEvent('vanta-prison:client:Enter', function(data)
    if type(data) ~= 'table' then return end
    Jail.inJail, Jail.time, Jail.job, Jail.location = true, tonumber(data.time) or 0, data.job, data.location
    createBlips()
    TriggerEvent('vanta-prison:client:WorkChanged')
    if data.resume then return end
    if data.fresh then
        Util.Notify(Lang:t('error.injail', { Time = Jail.time }), 'error')
        TriggerServerEvent('InteractSound_SV:PlayOnSource', 'jail', 0.5)
    end
    if data.spawn then fadeTo(data.spawn) end
    applyUniform()
    if Jail.job then Util.Notify(Lang:t('error.do_some_work', { currentjob = Config.Jobs[Jail.job] }), 'error') end
end)

RegisterNetEvent('vanta-prison:client:Time', function(time)
    Jail.time = tonumber(time) or 0
end)

RegisterNetEvent('vanta-prison:client:Released', function(out)
    leaveState()
    TriggerEvent('chat:addMessage', { color = { 3, 132, 252 }, multiline = true, args = { 'SYSTEM', Lang:t('info.received_property') } })
    if out then fadeTo(out) end
    TriggerServerEvent('vanta-clothing:loadPlayerSkin')
end)

RegisterNetEvent('vanta-prison:client:Escaped', leaveState)

-- Old qb names. 'prison:client:Enter' is still sent by resources like vanta-ambulancejob after a jailed
-- player leaves the infirmary; it only asks the server, which knows the real time left.
local function sync() TriggerServerEvent('vanta-prison:server:Sync') end
RegisterNetEvent('prison:client:Enter', sync)
RegisterNetEvent('prison:client:UnjailPerson', sync)
RegisterNetEvent('prison:client:Leave', function() TriggerServerEvent('vanta-prison:server:CheckOut') end)

local function statusOnJoin()
    local status = Core.Functions.TriggerCallback('vanta-prison:server:Status')
    if type(status) ~= 'table' then return end
    if status.alarm then TriggerEvent('prison:client:JailAlarm', true) end
    TriggerEvent('vanta-prison:client:Status', status)
end

RegisterNetEvent('Vanta:Client:OnPlayerLoaded', function()
    sync()
    CreateThread(statusOnJoin)
end)

RegisterNetEvent('Vanta:Client:OnPlayerUnload', leaveState)

AddEventHandler('onResourceStart', function(name)
    if name ~= GetCurrentResourceName() or not LocalPlayer.state.isLoggedIn then return end
    sync()
    CreateThread(statusOnJoin)
end)

-- ── Front desk and canteen ─────────────────────────────────────────────────

local function spawnPed(model, c)
    model = Util.LoadModel(model)
    if not model then return nil end
    local ped = CreatePed(0, model, c.x, c.y, c.z - 1.0, c.w, false, true)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
    SetModelAsNoLongerNeeded(model)
    peds[#peds + 1] = ped
    return ped
end

local function checkTime() TriggerServerEvent('vanta-prison:server:CheckOut') end
local function canteen() TriggerServerEvent('vanta-prison:server:Canteen') end

local function promptZone(c, text, action, show)
    local inside = false
    Zones.AddBox(c, 2.75, 2.75, { minZ = c.z - 2.0, maxZ = c.z + 2.0 }, function()
        if not show() then return end
        inside = true
        exports['vanta-core']:DrawText(text, 'left')
        CreateThread(function()
            while inside do
                if IsControlJustReleased(0, 38) then action() end
                Wait(0)
            end
        end)
    end, function()
        if inside then exports['vanta-core']:HideText() end
        inside = false
    end)
end

CreateThread(function()
    local desk = spawnPed('s_m_m_armoured_01', Config.Locations.freedom)
    local food = spawnPed(Config.Canteen.ped, Config.Canteen.coords)
    if Config.UseTarget then
        while GetResourceState('vanta-target') ~= 'started' do Wait(100) end -- target points need it running
        if desk then
            exports['vanta-target']:AddTargetEntity(desk, {
                options = { { icon = 'fas fa-clipboard', label = Lang:t('info.target_freedom_option'), action = checkTime } },
                distance = 2.5,
            })
        end
        if food then
            exports['vanta-target']:AddTargetEntity(food, {
                options = { { icon = 'fas fa-utensils', label = Lang:t('info.target_canteen_option'), action = canteen, canInteract = function() return Jail.inJail end } },
                distance = 2.5,
            })
        end
    else
        promptZone(Config.Locations.freedom, Lang:t('info.freedom_interaction'), checkTime, function() return true end)
        promptZone(Config.Canteen.coords, Lang:t('info.canteen_interaction'), canteen, function() return Jail.inJail end)
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for _, ped in ipairs(peds) do if DoesEntityExist(ped) then DeleteEntity(ped) end end
    removeBlips()
end)
