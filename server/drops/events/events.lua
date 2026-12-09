local RSGCore = exports['rsg-core']:GetCoreObject()
-- Open drops
RegisterNetEvent('rsg-inventory:server:openDrop', function(dropId)
    local src = source
    local Player = RSGCore.Functions.GetPlayer(src)
    if not Player then return end

    -- Get player position
    local ped = GetPlayerPed(src)
    local playerCoords = GetEntityCoords(ped)

    -- Get the drop by ID
    local drop = Drops[dropId]
    -- Сумку, которую кто-то несёт, открыть нельзя.
    if not drop or drop.isOpen or drop.heldBy then return end

    -- Check if player is close enough to the drop
    if #(playerCoords - drop.coords) > 2.5 then return end

    -- Снимок для открытия содержит актуальное качество обеих сторон.
    Inventory.CheckItemsDecay(drop.items)
    Inventory.CheckPlayerItemsDecay(Player)

    -- Format the drop inventory for the client
    local formattedInventory = {
        name      = dropId,
        label     = dropId,
        maxweight = drop.maxweight,
        slots     = drop.slots,
        inventory = drop.items
    }

    -- Mark the drop as open
    drop.isOpen = true

    -- Send both player inventory and drop inventory to client
    TriggerClientEvent('rsg-inventory:client:openInventory', src, Player.PlayerData.items, formattedInventory, os.time())
end)
-- Игрок поднимает сумку: отмечаем, кто её несёт. Пока сумку несут, её нельзя открыть,
-- склеить с другой и удалить автоочисткой.
lib.callback.register('rsg-inventory:server:holdDrop', function(source, dropId)
    local drop = Drops[dropId]
    if not drop or drop.isOpen or drop.heldBy then return false end
    local entity = NetworkGetEntityFromNetworkId(drop.entityId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return false end
    if #(GetEntityCoords(GetPlayerPed(source)) - GetEntityCoords(entity)) > Inventory.MAX_DIST then return false end
    drop.heldBy = source
    return true
end)

-- Сумку бросили без установки (выход персонажа, сброс состояния): снимаем отметку,
-- положение берём у самого объекта.
local function releaseDrop(dropId, source)
    local drop = Drops[dropId]
    if not drop or drop.heldBy ~= source then return end
    drop.heldBy = nil
    local entity = NetworkGetEntityFromNetworkId(drop.entityId)
    if entity and entity ~= 0 and DoesEntityExist(entity) then drop.coords = GetEntityCoords(entity) end
end

RegisterNetEvent('rsg-inventory:server:releaseDrop', function(dropId)
    releaseDrop(dropId, source)
end)

AddEventHandler('playerDropped', function()
    local src = source
    for dropId, drop in pairs(Drops) do
        if drop.heldBy == src then releaseDrop(dropId, src) end
    end
end)

    -- update drops
lib.callback.register('rsg-inventory:updateDrop', function(source, dropId, coords)
    local drop = Drops and Drops[dropId]
    if not drop then
        return false, 'no bag'
    end
    -- Ставить сумку может только тот, кто её несёт; отметка снимается при любом исходе.
    if drop.heldBy ~= source then return false, 'not holder' end
    releaseDrop(dropId, source)

    -- Validate coordinates (accepts vector3 or table with x/y/z)
    local newCoords = (type(coords) == 'vector3' and coords)
        or (type(coords) == 'table' and coords.x and coords.y and coords.z and vector3(coords.x, coords.y, coords.z))

    if not newCoords then
        return false, 'no coords'
    end

    -- Check if player is close enough to update the drop
    local ped = GetPlayerPed(source)
    local pCoords = GetEntityCoords(ped)
    if #(pCoords - newCoords) > Inventory.MAX_DIST then
        return false, 'error distance'
    end

    -- Update drop coordinates
    drop.coords = newCoords
    return true, 'Good'
end)
