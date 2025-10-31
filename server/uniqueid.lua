CreateThread(function()
    MySQL.query([[
        CREATE TABLE IF NOT EXISTS unique_ids (
            uid INT NOT NULL AUTO_INCREMENT,
            identifier VARCHAR(80) NOT NULL UNIQUE,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (uid)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])
end)

local function getBothIdentifiers(src)
    local lic2 = GetPlayerIdentifierByType(src, 'license2')
    local lic  = GetPlayerIdentifierByType(src, 'license')
    return lic2, lic
end

local function getAnyIdentifier(src)
    local ids = GetPlayerIdentifiers(src)
    if not ids or #ids == 0 then return nil end
    if Config and Config.IdentifierPriority and next(Config.IdentifierPriority) then
        for _, p in ipairs(Config.IdentifierPriority) do
            for _, id in ipairs(ids) do
                if id:sub(1, #p) == p then
                    return id
                end
            end
        end
    end
    return ids[1]
end

local function pickUidFromRows(rows, preferIdentifier)
    if not rows or #rows == 0 then return nil end
    if preferIdentifier then
        for _, r in ipairs(rows) do
            if r.identifier == preferIdentifier then
                return r.uid
            end
        end
    end
    return rows[1].uid
end

local function makePlaceholders(n)
    local t = {}
    for i = 1, n do t[i] = '?' end
    return table.concat(t, ',')
end

local function ensureUIDForSource(src, cb)
    local lic2, lic = getBothIdentifiers(src)

    local candidates = {}
    if lic2 then candidates[#candidates+1] = lic2 end
    if lic  then candidates[#candidates+1] = lic  end

    if #candidates == 0 then
        local any = getAnyIdentifier(src)
        if any then candidates[#candidates+1] = any end
    end

    if #candidates == 0 then
        cb(nil)
        return
    end

    local ph = makePlaceholders(#candidates)
    local sql = ('SELECT uid, identifier FROM unique_ids WHERE identifier IN (%s)'):format(ph)

    MySQL.query(sql, candidates, function(rows)
        if rows and #rows > 0 then
            local chosen = pickUidFromRows(rows, lic2)
            cb(chosen)
            return
        end

        local toInsert = lic2 or lic or candidates[1]
        MySQL.insert('INSERT INTO unique_ids (identifier) VALUES (?)', { toInsert }, function(insertId)
            if insertId and insertId > 0 then
                cb(insertId)
                return
            end
            MySQL.single('SELECT uid FROM unique_ids WHERE identifier = ? LIMIT 1', { toInsert }, function(row2)
                cb(row2 and row2.uid or nil)
            end)
        end)
    end)
end

local function setPlayerUID(src, uid)
    if not src or not uid then return end

    local ply = Player(src)
    if ply then
        ply.state:set('uid', uid, true)
    end

    local xPlayer = Core and Core.ESX and Core.ESX.GetPlayerFromId and Core.ESX.GetPlayerFromId(src)
    if xPlayer and xPlayer.setMeta then
        xPlayer.setMeta('uid', uid)
    end
end

AddEventHandler('playerConnecting', function(name, setKickReason, deferrals)
    deferrals.defer()
    local src = source
    deferrals.update('Vérification de votre identifiant…')

    ensureUIDForSource(src, function(uid)
        if not uid then
            if Config and Config.BlockIfNoIdentifier then
                deferrals.done('Impossible de récupérer vos identifiants. Relancez FiveM.')
            else
                deferrals.done()
            end
            return
        end
        deferrals.update(('Votre UID permanent est #%d'):format(uid))
        deferrals.done()
    end)
end)

RegisterNetEvent('esx:playerLoaded', function(playerId)
    local src = playerId or source
    ensureUIDForSource(src, function(uid)
        if uid then
            setPlayerUID(src, uid)
            TriggerClientEvent('core:uidReady', src, uid) -- compat éventuelle
        end
    end)
end)

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    CreateThread(function()
        Wait(500)
        for _, src in ipairs(GetPlayers()) do
            src = tonumber(src)
            ensureUIDForSource(src, function(uid)
                if uid then
                    setPlayerUID(src, uid)
                    TriggerClientEvent('core:uidReady', src, uid)
                end
            end)
        end
    end)
end)

exports('getUID', function(src)
    local p = promise.new()
    local st = Player(src) and Player(src).state
    if st and st.uid then
        p:resolve(st.uid)
        return Citizen.Await(p)
    end
    ensureUIDForSource(src, function(uid) p:resolve(uid) end)
    return Citizen.Await(p)
end)


local function isAdmin(src)
    local xP = Core and Core.ESX and Core.ESX.GetPlayerFromId and Core.ESX.GetPlayerFromId(src)
    if not xP or not xP.getGroup then return false end
    if not (Config and Config.AdminGroups) then return false end
    for _, g in ipairs(Config.AdminGroups) do
        if g == xP.getGroup() then return true end
    end
    return false
end

if Config and Config.EnableUserCommand then
    RegisterCommand('uid', function(src)
        local st = Player(src) and Player(src).state
        local uid = st and st.uid
        if uid then
            TriggerClientEvent('chat:addMessage', src, { args = { '^2UID', ('Votre UID est ^3#%d'):format(uid) } })
            return
        end
        local p = promise.new()
        ensureUIDForSource(src, function(_uid) p:resolve(_uid) end)
        uid = Citizen.Await(p)
        if uid then
            setPlayerUID(src, uid)
            TriggerClientEvent('chat:addMessage', src, { args = { '^2UID', ('Votre UID est ^3#%d'):format(uid) } })
        else
            TriggerClientEvent('chat:addMessage', src, { args = { '^1UID', 'UID pas encore dispo.' } })
        end
    end)
end
