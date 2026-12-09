Drops = {}

---Resets the player drop-related state.
---If the player is currently holding a dropped bag, it will trigger a skin reload
---to detach/remove the object and then reset all drop state values.
function Drops.ResetPlayerState()
    if LocalPlayer.state.holdingDrop then
        -- Forces a skin reload so the bag gets detached if still attached
        ExecuteCommand('loadskin')
        -- Сервер снимает отметку «несут» и берёт положение у самого объекта.
        if LocalPlayer.state.heldDrop then TriggerServerEvent('rsg-inventory:server:releaseDrop', LocalPlayer.state.heldDrop) end
    end

    LocalPlayer.state.holdingDrop   = nil
    LocalPlayer.state.dropBagObject = nil
    LocalPlayer.state.heldDrop      = nil
end

-- Id сумки из state bag объекта; nil — это обычный проп той же модели.
function Drops.GetBagId(entity)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end
    local id = Entity(entity).state.invDrop
    return type(id) == 'string' and id or nil
end
