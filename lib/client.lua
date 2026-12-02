-- Client helpers shared by the files in client/ (from vanta-ambulancejob's lib/client.lua).

Core = exports['vanta-core']:GetCoreObject()
RegisterNetEvent('Vanta:Client:UpdateObject', function() Core = exports['vanta-core']:GetCoreObject() end)

Util = {}

function Util.Notify(text, kind, length)
    Core.Functions.Notify(text, kind, length)
end

function Util.LoadAnimDict(dict)
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local timeout = GetGameTimer() + 5000
    while not HasAnimDictLoaded(dict) do
        if GetGameTimer() > timeout then return false end
        Wait(10)
    end
    return true
end

function Util.LoadModel(model)
    model = type(model) == 'string' and joaat(model) or model
    if HasModelLoaded(model) then return model end
    RequestModel(model)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(model) do
        if GetGameTimer() > timeout then return nil end
        Wait(10)
    end
    return model
end

-- ── Progress bar ───────────────────────────────────────────────────────────
-- Shows the time left in the corner (vanta-core's text prompt); X cancels. The duration comes from the
-- server for anything that matters; finishing early is refused there anyway.

local COMBAT_CONTROLS = { 24, 25, 47, 58, 140, 141, 142, 143, 257, 263, 264 }
local MOVE_CONTROLS = { 21, 22, 30, 31, 36 }
local CANCEL_KEY = 73 -- X
local busy = false

function Util.Busy() return busy end

--- opts: { label, duration (ms), canCancel, anim = { dict, clip, flags }, disableMovement }
function Util.Progress(opts, onDone, onCancel)
    local canCancel = opts.canCancel ~= false
    if busy then
        if onCancel then onCancel() end
        return
    end
    busy = true
    CreateThread(function()
        local ped = PlayerPedId()
        local anim = opts.anim
        if anim and Util.LoadAnimDict(anim.dict) then
            TaskPlayAnim(ped, anim.dict, anim.clip, 8.0, -8.0, -1, anim.flags or 49, 0, false, false, false)
        else
            anim = nil
        end

        local endsAt = GetGameTimer() + opts.duration
        local cancelled, shown = false, nil
        while true do
            local left = endsAt - GetGameTimer()
            if left <= 0 then break end
            local seconds = math.ceil(left / 1000)
            if seconds ~= shown then
                shown = seconds
                local text = ('%s %ds'):format(opts.label, seconds)
                if canCancel then text = text .. ' · ' .. Lang:t('progress.cancel_hint') end
                exports['vanta-core']:DrawText(text, 'left')
            end
            for i = 1, #COMBAT_CONTROLS do DisableControlAction(0, COMBAT_CONTROLS[i], true) end
            if opts.disableMovement then
                for i = 1, #MOVE_CONTROLS do DisableControlAction(0, MOVE_CONTROLS[i], true) end
            end
            if (canCancel and IsControlJustPressed(0, CANCEL_KEY)) or IsEntityDead(ped) then
                cancelled = true
                break
            end
            Wait(0)
        end

        exports['vanta-core']:HideText()
        if anim then StopAnimTask(ped, anim.dict, anim.clip, 1.0) end
        busy = false
        if cancelled then
            if onCancel then onCancel() end
        elseif onDone then
            onDone()
        end
    end)
end

-- ── Skill check (the Vanta page, from vanta-vehiclekeys) ───────────────────

local skillPromise = nil

--- Shows the skill check and waits for it. Returns true if every zone was hit.
function Util.SkillCheck(difficulty)
    if skillPromise then return false end
    skillPromise = promise.new()
    SetNuiFocus(true, false)
    SendNUIMessage({ action = 'skill', difficulty = difficulty })
    local ok = Citizen.Await(skillPromise)
    SetNuiFocus(false, false)
    skillPromise = nil
    return ok == true
end

RegisterNUICallback('skillDone', function(data, cb)
    cb({})
    if skillPromise then skillPromise:resolve(type(data) == 'table' and data.success == true) end
end)

-- The page asks for the accent colour (Config.UI.Accent in vanta-core) once it has loaded
RegisterNUICallback('vantaAccent', function(_, cb)
    cb({ accent = exports['vanta-core']:GetUIAccent() })
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    if skillPromise then SetNuiFocus(false, false) end
    if busy then exports['vanta-core']:HideText() end
end)
