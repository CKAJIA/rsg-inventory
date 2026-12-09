-- Toggle the hotbar UI with given items
local RSGCore = exports['rsg-core']:GetCoreObject()

-- Окно получает сроки один раз при открытии и затем считает проценты само.
function BuildInventoryDecayRules()
    local rules = {}
    for name, definition in pairs(RSGCore.Shared.Items) do
        local minutes = InventoryRules.GetDecayMinutes(definition)
        if minutes then rules[name] = { minutes = minutes, delete = definition.delete == true } end
    end
    return rules
end

-- Категории и папки предметов из rsg-core/shared/items.lua для окна.
-- Определения не меняются во время игры, поэтому окно получает их один раз:
-- при первом открытии; перезапуск ресурса сбрасывает и окно, и этот флаг.
local itemMetaSent = false
function BuildInventoryItemMeta()
    if itemMetaSent then return nil end
    itemMetaSent = true
    local categories, folderOf, folders = {}, {}, {}
    for name, definition in pairs(RSGCore.Shared.Items) do
        if definition.type == 'folder' then
            folders[name] = { label = definition.label, image = definition.image, category = definition.category or 'misc', description = definition.description or '' }
        else
            if definition.category then categories[name] = definition.category end
            if definition.folder then folderOf[name] = definition.folder end
        end
    end
    return { categories = categories, folderOf = folderOf, folders = folders }
end

-- @param items: table of items to display on the hotbar
RegisterNetEvent('rsg-inventory:client:hotbar', function(items)
    local token = exports['rsg-core']:GenerateCSRFToken() -- CSRF token for NUI security
    local invToken = GenerateInventoryCbToken()
    LocalPlayer.state.hotbarShown = not LocalPlayer.state.hotbarShown -- toggle state
    SendNUIMessage({
        action = 'toggleHotbar',
        open = LocalPlayer.state.hotbarShown,
        items = items,
        token = token,
        invToken = invToken,
    })
end)

-- Close the inventory UI
RegisterNetEvent('rsg-inventory:client:closeInv', function()
    local invToken = GenerateInventoryCbToken()
    SendNUIMessage({
        action = 'close',
        invToken = invToken,
    })
end)

-- Update the player's inventory UI with current items
RegisterNetEvent('rsg-inventory:client:updateInventory', function()
    local token = exports['rsg-core']:GenerateCSRFToken()
    local invToken = GenerateInventoryCbToken()
    local playerData = RSGCore.Functions.GetPlayerData() -- fetch current player data
    SendNUIMessage({
        action = 'update',
        inventory = playerData.items,
        cash = playerData.money.cash,
        token = token,
        invToken = invToken,
    })
end)

RegisterNetEvent('rsg-inventory:client:updateShopInventory', function(shopItems)
    local RSGCore = exports['rsg-core']:GetCoreObject()
    local token = exports['rsg-core']:GenerateCSRFToken()
    local invToken = GenerateInventoryCbToken()
    local playerData = RSGCore.Functions.GetPlayerData()
    local playerItems = playerData.items
    
    -- ОПТИМИЗАЦИЯ: Карта цен
    local shopPriceCache = {}
    if shopItems then
        for _, shopItem in pairs(shopItems) do
            if shopItem and shopItem.name and shopItem.buyPrice then
                shopPriceCache[shopItem.name] = shopItem.buyPrice
            end
        end
    end

    local EnrichedPlayerItems = {}
    
    if playerItems then
        for _, playerItem in pairs(playerItems) do
            local newItem = {}
            for k, v in pairs(playerItem) do newItem[k] = v end

            -- Быстрая подстановка
            if playerItem.name and shopPriceCache[playerItem.name] then
                newItem.buyPrice = shopPriceCache[playerItem.name]
            end
            
            table.insert(EnrichedPlayerItems, newItem)
        end
    end

    SendNUIMessage({
        action = 'update',
        inventory = EnrichedPlayerItems,
        token = token,
        invToken = invToken,
    })
end)

-- Show an item box notification for adding/removing items
-- @param itemData: table with item info
-- @param type: string, type of update ('add', 'remove', 'info', etc.)
-- @param amount: number of items affected
RegisterNetEvent('rsg-inventory:client:ItemBox', function(itemData, type, amount)
    local function sendItemBox()
        local invToken = GenerateInventoryCbToken()

		SendNUIMessage({
			action = 'itemBox',
			item = itemData,
			type = type,
			amount = amount,
			labels = buildLabels(),
			invToken = invToken,
		})
    end

    -- Throttle item box display to avoid spamming
    local lastItemBoxCall = LocalPlayer.state.lastItemBoxCall or 0
    local currentTime = GetGameTimer()
    local timeElapsed = currentTime - lastItemBoxCall

    if timeElapsed >= 1000 then
        sendItemBox()
        lastItemBoxCall = currentTime
    else
        local delay = 1000 - timeElapsed
        lib.timer(delay, function()
            sendItemBox()
        end, true)
        lastItemBoxCall = currentTime + delay
    end

    LocalPlayer.state.lastItemBoxCall = lastItemBoxCall
end)

-- Update hotbar UI with new items
-- @param items: table of items to display
RegisterNetEvent('rsg-inventory:client:updateHotbar', function(items)
    local token = exports['rsg-core']:GenerateCSRFToken()
    local invToken = GenerateInventoryCbToken()
	
    SendNUIMessage({
        action = 'updateHotbar',
        items = items,
        token = token,
        invToken = invToken,
    })
end)

local function L(k, d) return locale(k) or d end

function buildLabels()
    return {
        title   = L('ui.title', 'RSG Inventory'),
        close   = L('ui.close', 'Close'),
        close_aria = L('ui.close_aria', 'Close inventory'),
        use     = L('ui.use', 'Use'),
        give    = L('ui.give', 'Give'),
        single  = L('ui.single', 'Single'),
        half    = L('ui.half', 'Half'),
        all     = L('ui.all', 'All'),
        split   = L('ui.split', 'Split'),
        amount  = L('ui.amount', 'Amount'),
        amount_placeholder = L('ui.amount_placeholder', 'amount'),
        drop    = L('ui.drop', 'Drop'),
        copy_serial = L('ui.copy_serial', 'Copy Serial'),
        sell    = L('ui.sell', 'Sell'),
        satchel = L('ui.satchel', 'Satchel'),
        weight  = L('ui.weight', 'Weight'),
        id      = L('ui.id', 'ID'),
        cash    = L('ui.cash', 'Cash'),
        received = L('ui.received', 'Received'),
        used     = L('ui.used', 'Used'),
        removed  = L('ui.removed', 'Removed'),
		
        trade    = L('ui.trade', 'Trade'),
        your_offer = L('ui.your_offer', 'Your Offer'),
        their_offer = L('ui.their_offer', 'Their Offer'),
        accept   = L('ui.accept', 'Accept'),
        waiting  = L('ui.waiting', 'Waiting for other player...'),
        cancel   = L('ui.cancel', 'Cancel'),
        accepted = L('ui.accepted', 'Accepted'),
        no_items_offered = L('ui.no_items_offered', 'No items offered'),
		trade_request = L('ui.trade_request', ' wants to trade with you3!'),
		
		
		amount_start = L('ui.amount_start', 'Amount:'),
		amount_end = L('ui.amount_end', ''),
		quality = L('ui.quality', 'Quality:'),
		quality_full = L('ui.quality_full', 'Quality:'),
		serial = L('ui.serial', 'Serial Number:'),
		buy_price = L('ui.buy_price', 'Buy Price'),
		sell_price = L('ui.sell_price', 'Sell Price'),
		buy = L('ui.buy', 'Buy'),
		sellable = L('ui.sellable', 'Sellable'),
		price = L('ui.price', 'Price'),
		value = L('ui.value', 'Value'),
		modifications = L('ui.modifications', 'Modifications'),
		enter_ammount = L('ui.enter_ammount', 'Enter amount'),
		confirm = L('ui.confirm', 'Confirm'),
		cancel = L('ui.cancel', 'Cancel'),
		equipped= L('ui.equipped', 'Equipped'),
		
		categories = {
			all = L('ui.categories.all', 'All'),
			clothes = L('ui.categories.clothes', 'Clothes'),
			weapons = L('ui.categories.weapons', 'Weapons'),
			provision = L('ui.categories.provision', 'Provision'),
			remedies = L('ui.categories.remedies', 'Remedies'),
			ingridient = L('ui.categories.ingridient', 'Ingridient'),
			material = L('ui.categories.material', 'Material'),
			kit = L('ui.categories.kit', 'Kit'),
			valuable = L('ui.categories.valuable', 'Valuable'),
			documents = L('ui.categories.documents', 'Documents'),
			herbs = L('ui.categories.herbs', 'Herbs'),
			animals = L('ui.categories.animals', 'Animals'),
			collections = L('ui.categories.collections', 'Collections'),
			horse = L('ui.categories.horse', 'Horse'),
			sell = L('ui.categories.sell', 'Sell'),
			misc = L('ui.categories.misc', 'Misc'),
		}
    }
end

-- Open the inventory UI with specified items and optional extra context
-- @param items: table of inventory items
-- @param other: optional table with extra info (trunk, stash, etc.)
RegisterNetEvent('rsg-inventory:client:openInventory', function(items, other, serverTime)
    local token = exports['rsg-core']:GenerateCSRFToken()
    local invToken = GenerateInventoryCbToken()
    local Player = RSGCore.Functions.GetPlayerData()
    local config = require 'shared.config'
    local labels = buildLabels()
    SetNuiFocus(true, true) -- focus mouse and keyboard on NUI
    -- bss-hud: скрыть показатели и мини-карту, показать деньги (hud, radar, money).
    TriggerEvent('bss-hud:client:SetHudVisible', false, false, true)
	
    SendNUIMessage({
        action     = 'open',
        serverTime = serverTime,
        decayRules = BuildInventoryDecayRules(),
		categories = config.categories,
        itemMeta   = BuildInventoryItemMeta(),
        inventory  = items,
        slots      = Player.slots,      -- max inventory slots
        maxweight  = Player.weight,     -- max inventory weight
        playerId   = Player.source or Player.id or Player.citizenid, -- unique player identifier
        playerName = (Player.charinfo and Player.charinfo.firstname)
            and (Player.charinfo.firstname .. ' ' .. Player.charinfo.lastname)
            or Player.source,
        other      = other,             -- context, e.g., trunk inventory
        token      = token,
        invToken   = invToken,
        closeKey   = config.Keybinds.Close,
        cash       = Player.money.cash,         -- player's money
        labels     = labels,		
    })
end)

------------------------------------------------
-- on money change
------------------------------------------------
-- Сумму берём из самих данных игрока. rsg-core отправляет hud:client:OnMoneyChange
-- раньше новых PlayerData, поэтому чтение данных ядра в том событии давало прошлую сумму:
-- после переноса стопки денег окно оставалось на сумме без этой стопки.
-- Каждое изменение денег в rsg-core заканчивается этим событием. Окно обновляем только при смене суммы.
local shownCash
RegisterNetEvent('RSGCore:Player:SetPlayerData', function(data)
    local cash = type(data) == 'table' and type(data.money) == 'table' and data.money.cash
    if type(cash) ~= 'number' or cash == shownCash then return end
    shownCash = cash
    SendNUIMessage({
        action = 'updateMoney',
        cash = cash,
    })
end)
