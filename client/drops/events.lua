-- Меню сумок на земле вешается один раз на модель сумки через rsg-target (AddTargetModel).
-- action в этом API получает сам объект (entity), canInteract — (entity, distance, coords, name).
-- Сервер ничего не рассылает: объект сумки сетевой, игра сама подгружает его рядом,
-- а своя ли это сумка, клиент узнаёт по state bag `invDrop` (его ставит сервер).
local config = require 'shared.config'
local targetRegistered = false

-- Меню доступно только у нашей сумки, которая лежит (не в руках) и только у вошедшего персонажа.
local function canUseBag(entity)
    return InventorySession.IsActive() and Drops.GetBagId(entity) ~= nil and not IsEntityAttached(entity)
end

local function openBag(entity)
    if not InventorySession.IsActive() then return end
    local dropId = Drops.GetBagId(entity)
    if not dropId then return end
    TriggerServerEvent('rsg-inventory:server:openDrop', dropId)
    LocalPlayer.state.currentDrop = dropId
end

local function pickupBag(entity)
    if not InventorySession.IsActive() then return end
    local bag, dropId = entity, Drops.GetBagId(entity)
    if not dropId then return end
    local interactionSession = InventorySession.GetGeneration()

    -- Prevent picking up while holding weapon or another drop
    if GetPedCurrentHeldWeapon(PlayerPedId()) ~= `WEAPON_UNARMED` then
        return lib.notify({
            title       = locale('error.error'),
            description = locale('error.error_gun_and_bag'),
            type        = 'error',
            duration    = 5500
        })
    end
    if LocalPlayer.state.holdingDrop then
        return lib.notify({
            title       = locale('error.error'),
            description = locale('error.error_already_holding_bag'),
            type        = 'error',
            duration    = 5500
        })
    end

    -- Сервер отмечает, что сумку несём: её нельзя открыть, склеить или удалить очисткой.
    if not lib.callback.await('rsg-inventory:server:holdDrop', false, dropId) then return end
    if not InventorySession.IsCurrent(interactionSession) then
        TriggerServerEvent('rsg-inventory:server:releaseDrop', dropId)
        return
    end

    -- Play pickup animation
    Citizen.InvokeNative(0x524B54361229154F, PlayerPedId(), GetHashKey("RANSACK_FALLBACK_PICKUP_CROUCH"), 0, 1, GetHashKey("RANSACK_PICKUP_H_0m0_FALLBACK_CROUCH"), -1.0, 0)

    Wait(1000)
    if not InventorySession.IsCurrent(interactionSession) or not DoesEntityExist(bag) then
        TriggerServerEvent('rsg-inventory:server:releaseDrop', dropId)
        return
    end

    -- Attach bag to player's bone
    local boneIndex = GetEntityBoneIndexByName(PlayerPedId(), config.ItemDropObjectBone)
    AttachEntityToEntity(
        bag,
        PlayerPedId(),
        boneIndex,
        config.ItemDropObjectOffset[1].x,
        config.ItemDropObjectOffset[1].y,
        config.ItemDropObjectOffset[1].z,
        config.ItemDropObjectOffset[2].x,
        config.ItemDropObjectOffset[2].y,
        config.ItemDropObjectOffset[2].z,
        true, true, false, true, 1, true
    )

    -- Set client state
    LocalPlayer.state.dropBagObject = bag
    LocalPlayer.state.holdingDrop   = true
    LocalPlayer.state.heldDrop      = dropId
end

-- Сумки и их взаимодействия инициализируются только для вошедшего персонажа.
InventorySession.OnStart(function()
    Drops.ResetPlayerState()
    if targetRegistered then return end
    exports['rsg-target']:AddTargetModel(config.ItemDropObject, {
        options = {
            {
                name        = 'rsg_inventory_open_drop',
                icon        = 'fas fa-box',
                label       = locale('info.o_bag'),
                canInteract = canUseBag,
                action      = openBag,
            },
            {
                name        = 'rsg_inventory_pickup_drop',
                icon        = 'fas fa-hand-pointer',
                label       = locale('info.Pickup_bag'),
                canInteract = canUseBag,
                action      = pickupBag,
            },
        },
        distance = 2.5,
    })
    targetRegistered = true
end)
