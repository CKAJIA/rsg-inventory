local RSGCore = exports['rsg-core']:GetCoreObject()
-- Сумки не рассылаются клиентам: объект сумки сетевой, а меню вешается на модель (rsg-target).
-- Сервер только отмечает объект state bag `invDrop` = id сумки, по нему клиент узнаёт свою сумку.

-- Общее создание сумок для ручного выброса и выдачи наград.
-- Создаёт объект и проверяет сетевой ID до списания ручного выброса.
-- Ручной выброс берёт настоящий предмет и info из серверного слота.
-- preparedItems используется только внутренней выдачей награды для нескольких unique-предметов.
local function CreateItemDrop(coords, itemData, shouldRemoveFromInventory, source, preparedItems)
    local config = require 'shared.config'
    if type(itemData) ~= 'table' or type(itemData.name) ~= 'string' then return false end
    local amount = Inventory.ValidAmount(itemData.amount)
    if not amount then return false end
    itemData = Inventory.CopyItemData(itemData)
    itemData.amount = amount
    if shouldRemoveFromInventory and not Inventory.ValidAmount(itemData.fromSlot) then return false end


    -- Сначала создаём объект; до подтверждения предмет остаётся у игрока.
    local bag = CreateObjectNoOffset(
        config.ItemDropObject,
        coords.x + 0.5,
        coords.y + 0.5,
        coords.z,
        true, true, false
    )

    -- Ожидание появления объекта ограничено по времени.
    local timeout = 100
    while not DoesEntityExist(bag) and timeout > 0 do
        Wait(50)
        timeout -= 1
    end

    if not DoesEntityExist(bag) then return false end

    local networkId = NetworkGetNetworkIdFromEntity(bag)
    if not networkId or networkId == 0 or Drops[Helpers.CreateDropId(networkId)] then
        DeleteEntity(bag)
        return false
    end

    -- Списываем только после появления объекта и проверки его сетевого ID.
    if shouldRemoveFromInventory and source then
        -- Получаем настоящий серверный предмет по слоту, не доверяя метаданным клиента.
        local realItem = Inventory.GetItemBySlot(source, itemData.fromSlot)
        if not realItem or realItem.name:lower() ~= itemData.name:lower() or realItem.amount < itemData.amount then
            DeleteEntity(bag)
            return false
        end

        -- Все свойства и info копируются из настоящего серверного стака.
        local requestedAmount, fromSlot = itemData.amount, itemData.fromSlot
        itemData = Inventory.CopyItemData(realItem)
        itemData.amount, itemData.fromSlot, itemData.slot = requestedAmount, fromSlot, 1

        -- Оружие снимет с персонажа сам RemoveItem по серийному номеру.
        local isMove = realItem.type == 'weapon'

        if not Inventory.RemoveItem(source, realItem.name, itemData.amount, itemData.fromSlot, 'dropped item', isMove) then
            DeleteEntity(bag)
            return false
        end

        -- Анимацию запускает клиент после подтверждения. Серверный TaskPlayAnim здесь
        -- вызывал RPC-ошибку уже после списания и до регистрации содержимого сумки.
        -- Между успешным списанием и записью Drops не выполняем косметических нативов.
    end

    -- Создаём идентификатор сумки из уже проверенного сетевого ID.
    local newDropId = Helpers.CreateDropId(networkId)

    -- Внутренняя награда может содержать несколько заранее подготовленных unique-предметов.
    local itemsTable = not shouldRemoveFromInventory and preparedItems or { itemData }

    -- Регистрируем содержимое сумки в серверной таблице Drops.
    if not Drops[newDropId] then
        -- Метка объекта для меню у клиентов: без неё модель сумки ничем не отличается от пропа.
        Entity(bag).state:set('invDrop', newDropId, true)
        Drops[newDropId] = {
            name = newDropId,
            label = 'Drop',
            items = itemsTable,
            entityId = networkId,
            createdTime = os.time(),
            coords = coords,
            maxweight = config.DropSize.maxweight,
            slots = config.DropSize.slots,
            isOpen = false
        }

    else
        -- Дополнение уже зарегистрированной сумки.
        table.insert(Drops[newDropId].items, itemData)
    end

    return networkId
end

Helpers.CreateItemDrop = CreateItemDrop

-- Ближайшая сумка в радиусе склейки: не открыта, никто её не несёт, объект существует.
-- Расстояние считается по настоящему положению объекта, а не по записанным координатам.
local function findMergeDrop(coords)
    local config = require 'shared.config'
    local radius = tonumber(config.DropMergeDistance) or 0
    if radius <= 0 then return nil end
    local best, bestDist
    for dropId, drop in pairs(Drops) do
        if not drop.isOpen and not drop.heldBy then
            local entity = NetworkGetEntityFromNetworkId(drop.entityId)
            if entity and entity ~= 0 and DoesEntityExist(entity) then
                local dist = #(GetEntityCoords(entity) - coords)
                if dist <= radius and (not bestDist or dist < bestDist) then best, bestDist = dropId, dist end
            end
        end
    end
    return best
end

Helpers.FindMergeDrop = findMergeDrop

-- Кладёт выброшенный предмет в уже лежащую сумку. Сначала план добавления в сумку,
-- затем списание у игрока; при нехватке места ничего не меняется и возвращается nil.
local function mergeIntoDrop(dropId, source, itemData)
    local drop = Drops[dropId]
    if not drop or type(itemData) ~= 'table' or type(itemData.name) ~= 'string' then return nil end
    local amount, fromSlot = Inventory.ValidAmount(itemData.amount), Inventory.ValidAmount(itemData.fromSlot)
    if not amount or not fromSlot then return nil end
    local realItem = Inventory.GetItemBySlot(source, fromSlot)
    if not realItem or realItem.name:lower() ~= itemData.name:lower() or realItem.amount < amount then return nil end
    local plan = Inventory.PlanAddItem(drop.items, drop.maxweight, drop.slots, realItem.name, amount, nil, realItem.info)
    if not plan then return nil end
    if not Inventory.RemoveItem(source, realItem.name, amount, fromSlot, 'dropped item', realItem.type == 'weapon') then return nil end
    drop.items = plan
    drop.createdTime = os.time() -- Пополненная сумка живёт заново, как новая.
    return drop.entityId
end

-- Ограничение частоты ручного создания сумок.
local dropCooldowns = {}

-- Ручной выброс: количество и исходный слот дополнительно проверяются сервером.
lib.callback.register('rsg-inventory:server:createDrop', function(source, item)
    local Player = RSGCore.Functions.GetPlayer(source)
    if not Player then return false end

    -- Проверяем задержку между запросами.
    local now = os.time()
    if dropCooldowns[source] and now - dropCooldowns[source] < 1 then return false end
    dropCooldowns[source] = now

    local playerPed = GetPlayerPed(source)
    local playerCoords = GetEntityCoords(playerPed)

    -- Рядом лежит сумка — кладём в неё; второй ответ сообщает клиенту, что новой сумки нет.
    local mergeId = findMergeDrop(playerCoords)
    if mergeId then
        local networkId = mergeIntoDrop(mergeId, source, item)
        if networkId then return networkId, true end
    end

    -- Используем общий путь создания и проверки сумки.
    return CreateItemDrop(playerCoords, item, true, source)
end)
