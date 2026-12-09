local RSGCore = exports['rsg-core']:GetCoreObject()
local config = require 'shared.config'
lib.locale()


lib.callback.register('rsg-inventory:client:isInMelee', function()
    if not InventorySession.IsActive() then return false end
    local ped = cache.ped
    return IsPedInMeleeCombat(ped)
end)

-- Регистрируем автоматы после первого входа, без повторов при смене персонажа.
local vendingRegistered = false
InventorySession.OnStart(function()
    if vendingRegistered then return end
    local models = config.VendingObjects
    if not models or #models == 0 then return end -- exit if no vending models defined

    -- rsg-target (AddTargetModel): action получает сам объект автомата.
    exports['rsg-target']:AddTargetModel(models, {
        options = {
            {
                name = 'rsg_inventory_vending',
                label = locale('info.vending'),             -- label displayed in the target menu
                icon = 'fa-solid fa-cash-register',         -- icon for the interaction
                canInteract = function() return InventorySession.IsActive() end,
                action = function(entity)                   -- player selected the vending machine
                    if not InventorySession.IsActive() then return end
                    -- Сервер строит id магазина по координатам автомата.
                    TriggerServerEvent('rsg-inventory:server:openVending', { coords = GetEntityCoords(entity) })
                end,
            },
        },
        distance = 2.5,                                     -- maximum distance to interact
    })
    vendingRegistered = true
end)

-- До входа обработчик клавиш вообще не создаётся. После выхода его сессия устаревает.
InventorySession.OnStart(function(session)
    -- Mapping of keys to commands and whether the key is disabled (hold vs press)
    local commands = {
        [config.Keybinds.Open]             = { command = "inventory", disabled = false }, -- open inventory
        [config.Keybinds.Hotbar]           = { command = "hotbar",    disabled = false }, -- toggle hotbar
        [RSGCore.Shared.Keybinds["1"]]     = { command = "slot_1",    disabled = true  }, -- use slot 1 (hold)
        [RSGCore.Shared.Keybinds["2"]]     = { command = "slot_2",    disabled = true  }, -- use slot 2 (hold)
        [RSGCore.Shared.Keybinds["3"]]     = { command = "slot_3",    disabled = true  }, -- use slot 3 (hold)
        [RSGCore.Shared.Keybinds["4"]]     = { command = "slot_4",    disabled = true  }, -- use slot 4 (hold)
        [RSGCore.Shared.Keybinds["5"]]     = { command = "slot_5",    disabled = true  }, -- use slot 5 (hold)
    }

    -- Main loop to check key inputs every frame
    while InventorySession.IsCurrent(session) do
        Wait(0)
        if not InventorySession.IsCurrent(session) then return end
        for control, meta in pairs(commands) do
            if meta.disabled then
                -- If the key is disabled, prevent default behavior
                DisableControlAction(0, control, true)
                if IsDisabledControlPressed(0, control) then
                    if Inventory.CanPlayerUseInventory() then -- check if player can interact with inventory
                        ExecuteCommand(meta.command)        -- execute the associated command
                    end
                    break
                end
            else
                -- If the key is enabled, execute command on key release
                if IsControlJustReleased(0, control) then
                    if Inventory.CanPlayerUseInventory() then
                        ExecuteCommand(meta.command)
                    end
                    break
                end
            end
        end
    end
end)

-- ================================================
-- SHIW-NOTEPAD INTEGRATION
-- ================================================

-- Прикрепить блокнот
RegisterNUICallback('attachNotepad', function(data, cb)
    local item = data.item
    local slot = data.slot    
    if item and item.name == 'notepad' then
        TriggerEvent('shiw-notepad:client:attach', slot)
    end    
    cb('ok')
end)
-- Переименовать блокнот
RegisterNUICallback('renameNotepad', function(data, cb)
    local item = data.item
    local slot = data.slot    
    if item and item.name == 'notepad' then
        TriggerEvent('shiw-notepad:client:rename', slot)
    end   
    cb('ok')
end)
