-- Регистрация взаимодействия выполняется один раз после входа.
local targetRegistered = false
InventorySession.OnStart(function(session)
    if targetRegistered then return end
    Wait(5000)
    if not InventorySession.IsCurrent(session) then return end

    -- rsg-target (AddGlobalPlayer): action получает ped выбранного игрока.
    local ok = pcall(function()
        exports['rsg-target']:AddGlobalPlayer({
            options = {
                {
                    name = 'trade',
                    label = locale('ui.trade') or 'Trade',
                    icon = 'fas fa-handshake',
                    canInteract = function() return InventorySession.IsActive() end,
                    action = function(entity)
                        if not InventorySession.IsActive() then return end
                        if IsPedAPlayer(entity) then
                            local playerIndex = NetworkGetPlayerIndexFromPed(entity)
                            local serverId = GetPlayerServerId(playerIndex)
                            if serverId then
                                TriggerServerEvent('rsg-inventory:server:initiateTrade', serverId)
                            end
                        end
                    end,
                },
            },
            distance = 2.5,
        })
    end)
    if not ok then return end
    targetRegistered = true
end)
