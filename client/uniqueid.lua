local myUID = nil

RegisterNetEvent('core:uidReady', function(uid)
    myUID = uid
end)

CreateThread(function()
    Wait(3000)
    TriggerServerEvent('esc_uniqueid:requestUID')
end)

exports('getUID', function()
    return myUID or LocalPlayer.state.uid
end)