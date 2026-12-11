--[[
    ff_lawyercard - server
    Server-authoritative card builder. The client never supplies card data;
    everything is derived from the player's framework character, job grade
    and the persistent license registry.
]]

local RESOURCE = GetCurrentResourceName()

local ESX, QBCore
local FwName, Fw
local dbReady = false

local recordCache = {}
local lastDbAttempt = 0
local memoryStore = {}
local photoCache = {}
local lastAction = {}

-- ============================================================
--  Database abstraction (oxmysql)
--  Without oxmysql the resource still works, but license numbers
--  are generated deterministically and kept in memory.
-- ============================================================
local Db = {}

local function oxmysql()
    return GetResourceState('oxmysql') == 'started'
end

function Db.available()
    return oxmysql()
end

function Db.execute(query, params)
    if not oxmysql() then
        return nil
    end
    local ok, result = pcall(function()
        return exports.oxmysql:query_async(query, params or {})
    end)
    if not ok then
        return nil
    end
    return result
end

function Db.single(query, params)
    if not oxmysql() then
        return nil
    end
    local ok, row = pcall(function()
        return exports.oxmysql:single_async(query, params or {})
    end)
    if not ok then
        return nil
    end
    return row
end

-- ============================================================
--  Small utilities
-- ============================================================
local function fnv1a(value, seed)
    local hash = seed or 2166136261
    value = tostring(value or '')
    for i = 1, #value do
        hash = hash ~ value:byte(i)
        hash = (hash * 16777619) & 0xFFFFFFFF
    end
    return hash
end

local function generateLicense(identifier)
    local a = fnv1a(identifier)
    local b = fnv1a(identifier .. ':ff_lawyercard')
    return ('LAW-%04X-%04X'):format(a & 0xFFFF, b & 0xFFFF)
end

local function addYears(timestamp, years)
    local parts = os.date('*t', timestamp)
    parts.year = parts.year + years
    return os.time(parts)
end

local function firstUtf8Char(value)
    if type(value) ~= 'string' or value == '' then
        return ''
    end
    local ok, second = pcall(utf8.offset, value, 2)
    if not ok then
        return value:sub(1, 1)
    end
    if second then
        return value:sub(1, second - 1)
    end
    return value
end

local function initialsOf(name)
    name = tostring(name or ''):gsub('%s+', ' '):gsub('^%s*(.-)%s*$', '%1')
    local words = {}
    for word in name:gmatch('%S+') do
        words[#words + 1] = word
    end
    if #words == 0 then
        return '?'
    end
    if #words == 1 then
        return firstUtf8Char(words[1])
    end
    return firstUtf8Char(words[1]) .. firstUtf8Char(words[#words])
end

local function normalizePhoto(value)
    if type(value) ~= 'string' or value == '' then
        return nil
    end
    if #value > 8000000 then
        return nil
    end
    local lower = value:lower()
    if lower:sub(1, 8) == 'https://'
        or lower:sub(1, 7) == 'http://'
        or lower:sub(1, 11) == 'data:image/'
    then
        return value
    end
    local base = Config.Photo.baseUrl
    if type(base) == 'string' and base ~= '' then
        return base .. value
    end
    return nil
end

-- ============================================================
--  Framework adapter
-- ============================================================
local function detectFramework()
    if Config.Framework == 'esx' or Config.Framework == 'qbcore' then
        return Config.Framework
    end
    if GetResourceState('es_extended') == 'started' then
        return 'esx'
    end
    if GetResourceState('qb-core') == 'started' then
        return 'qbcore'
    end
    return nil
end

local function buildEsxAdapter()
    if not ESX then
        return false
    end
    FwName = 'esx'
    Fw = {
        getPlayer = function(src)
            return ESX.GetPlayerFromId(src)
        end,
        getName = function(player)
            if type(player.getName) == 'function' then
                return player.getName()
            end
            return player.name or 'Unknown'
        end,
        getIdentifier = function(player)
            return player.identifier
        end,
        getJob = function(player)
            local job = player.job or {}
            return {
                name = job.name or 'unemployed',
                grade = tonumber(job.grade) or 0,
                label = job.label or job.name or 'Unemployed',
            }
        end,
        hasItem = function(player, item)
            if type(player.getInventoryItem) ~= 'function' then
                return false
            end
            local entry = player.getInventoryItem(item)
            return entry ~= nil and (tonumber(entry.count) or 0) > 0
        end,
        getPhoto = function(player, identifier)
            if not Config.Photo.enabled or not Db.available() then
                return nil
            end
            local ok, row = pcall(Db.single,
                'SELECT `mugshot` FROM `users` WHERE `identifier` = ? LIMIT 1',
                { identifier })
            if ok and type(row) == 'table' then
                return normalizePhoto(row.mugshot)
            end
            return nil
        end,
    }
    return true
end

local function buildQbAdapter()
    if not QBCore then
        return false
    end
    FwName = 'qbcore'
    Fw = {
        getPlayer = function(src)
            return QBCore.Functions.GetPlayer(src)
        end,
        getName = function(player)
            local info = player.PlayerData and player.PlayerData.charinfo or {}
            local first = info.firstname or ''
            local last = info.lastname or ''
            local name = (first .. ' ' .. last):gsub('^%s+', ''):gsub('%s+$', '')
            if name == '' then
                return 'Unknown'
            end
            return name
        end,
        getIdentifier = function(player)
            return player.PlayerData and player.PlayerData.citizenid
        end,
        getJob = function(player)
            local job = player.PlayerData and player.PlayerData.job or {}
            local grade = job.grade
            if type(grade) == 'table' then
                grade = grade.level
            end
            return {
                name = job.name or 'unemployed',
                grade = tonumber(grade) or 0,
                label = job.label or job.name or 'Unemployed',
            }
        end,
        hasItem = function(player, item)
            if not player.Functions or type(player.Functions.GetItemByName) ~= 'function' then
                return false
            end
            return player.Functions.GetItemByName(item) ~= nil
        end,
        getPhoto = function(player, identifier)
            if not Config.Photo.enabled or not Db.available() then
                return nil
            end
            local ok, row = pcall(Db.single,
                'SELECT `metadata` FROM `players` WHERE `citizenid` = ? LIMIT 1',
                { identifier })
            if not ok or type(row) ~= 'table' or type(row.metadata) ~= 'string' then
                return nil
            end
            local decodedOk, decoded = pcall(json.decode, row.metadata)
            if not decodedOk or type(decoded) ~= 'table' then
                return nil
            end
            return normalizePhoto(decoded.mugshot or decoded.photo)
        end,
    }
    return true
end

local function initFramework()
    local detected = detectFramework()
    if not detected then
        return false
    end

    if detected == 'esx' then
        if not ESX then
            local ok, shared = pcall(function()
                return exports['es_extended']:getSharedObject()
            end)
            if ok and type(shared) == 'table' then
                ESX = shared
            end
        end
        if not ESX then
            TriggerEvent('esx:getSharedObject', function(shared)
                ESX = shared
            end)
        end
        return buildEsxAdapter()
    end

    if detected == 'qbcore' then
        if not QBCore then
            local ok, shared = pcall(function()
                return exports['qb-core']:GetCoreObject()
            end)
            if ok and type(shared) == 'table' then
                QBCore = shared
            end
        end
        return buildQbAdapter()
    end

    return false
end

-- ============================================================
--  Persistent license record
-- ============================================================
local function initDatabase()
    if not Db.available() then
        print(('[%s] ^3oxmysql not found - license numbers will be kept in memory only.^7'):format(RESOURCE))
        return
    end
    local ok, err = pcall(function()
        Db.execute([[
            CREATE TABLE IF NOT EXISTS `ff_lawyer_cards` (
                `identifier` VARCHAR(96) NOT NULL,
                `license_no` VARCHAR(32) NOT NULL,
                `issued_at` BIGINT UNSIGNED NOT NULL,
                `updated_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
                PRIMARY KEY (`identifier`),
                UNIQUE KEY `license_no` (`license_no`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        ]])
    end)
    if not ok then
        print(('[%s] ^1Failed to create ff_lawyer_cards table: %s^7'):format(RESOURCE, tostring(err)))
        return
    end

    -- Verify the table is actually reachable before trusting the database.
    local selectOk = pcall(function()
        return exports.oxmysql:query_async('SELECT 1 FROM `ff_lawyer_cards` LIMIT 1')
    end)
    if not selectOk then
        print(('[%s] ^1Database not reachable - falling back to in-memory licenses.^7'):format(RESOURCE))
        return
    end

    dbReady = true

    -- Persist any licenses issued while the database was unavailable.
    local flushed = false
    for id, record in pairs(memoryStore) do
        pcall(Db.execute,
            'INSERT IGNORE INTO `ff_lawyer_cards` (`identifier`, `license_no`, `issued_at`, `updated_at`) VALUES (?, ?, ?, ?)',
            { id, record.license_no, record.issued_at, os.time() })
        recordCache[id] = nil
        flushed = true
    end
    if flushed then
        memoryStore = {}
    end
end

local function ensureRecord(identifier)
    if type(identifier) ~= 'string' or identifier == '' then
        identifier = 'unknown'
    end

    if not dbReady and Db.available() and (GetGameTimer() - lastDbAttempt) > 15000 then
        lastDbAttempt = GetGameTimer()
        initDatabase()
    end

    local cached = recordCache[identifier]
    if cached then
        return cached
    end

    local record
    if dbReady and Db.available() then
        local ok, row = pcall(Db.single,
            'SELECT `license_no`, `issued_at` FROM `ff_lawyer_cards` WHERE `identifier` = ? LIMIT 1',
            { identifier })
        if ok and type(row) == 'table' then
            record = { license_no = row.license_no, issued_at = tonumber(row.issued_at) or os.time() }
        else
            local license = generateLicense(identifier)
            local now = os.time()
            pcall(Db.execute,
                'INSERT IGNORE INTO `ff_lawyer_cards` (`identifier`, `license_no`, `issued_at`, `updated_at`) VALUES (?, ?, ?, ?)',
                { identifier, license, now, now })
            local ok2, row2 = pcall(Db.single,
                'SELECT `license_no`, `issued_at` FROM `ff_lawyer_cards` WHERE `identifier` = ? LIMIT 1',
                { identifier })
            if ok2 and type(row2) == 'table' then
                record = { license_no = row2.license_no, issued_at = tonumber(row2.issued_at) or now }
            end
        end
    end

    if not record then
        record = memoryStore[identifier]
        if not record then
            record = { license_no = generateLicense(identifier), issued_at = os.time() }
            memoryStore[identifier] = record
        end
    end

    recordCache[identifier] = record
    return record
end

-- ============================================================
--  Permissions & card data
-- ============================================================
local function jobAllowed(job, rules)
    if type(job) ~= 'table' or type(rules) ~= 'table' then
        return false
    end
    local rule = rules[job.name]
    if rule == nil then
        return false
    end
    if rule == true then
        return true
    end
    if type(rule) == 'table' then
        return (tonumber(job.grade) or 0) >= (tonumber(rule.minGrade) or 0)
    end
    return false
end

local function isAuthorized(player)
    local identifier = Fw.getIdentifier(player)
    if Config.Whitelist[identifier] ~= nil then
        return true
    end
    if jobAllowed(Fw.getJob(player), Config.AuthorizedJobs) then
        return true
    end
    if Config.UseItem and Config.ItemGrantsAccess and Fw.hasItem(player, Config.ItemName) then
        return true
    end
    return false
end

local function isVerifier(player)
    local identifier = Fw.getIdentifier(player)
    if Config.Whitelist[identifier] ~= nil then
        return true
    end
    return jobAllowed(Fw.getJob(player), Config.VerifyJobs)
end

local function rankForGrade(grade)
    grade = math.floor(tonumber(grade) or 0)
    for level = grade, 0, -1 do
        if Config.Ranks[level] then
            return Config.Ranks[level]
        end
    end
    return Config.DefaultRank
end

local function resolveRank(job, identifier)
    local entry = Config.Whitelist[identifier]
    if type(entry) == 'table' and entry.rank ~= nil then
        local whitelisted = Config.Ranks[entry.rank]
        if whitelisted then
            return whitelisted
        end
    end
    return rankForGrade(job.grade)
end

local function getPhoto(player)
    local identifier = Fw.getIdentifier(player)
    if type(identifier) ~= 'string' then
        return nil
    end
    local cached = photoCache[identifier]
    local now = os.time()
    if cached and (now - cached.at) < 120 then
        return cached.value
    end
    local ok, value = pcall(Fw.getPhoto, player, identifier)
    if not ok then
        value = nil
    end
    photoCache[identifier] = { at = now, value = value }
    return value
end

local function buildCard(player)
    local identifier = Fw.getIdentifier(player)
    if type(identifier) ~= 'string' or identifier == '' then
        return nil
    end

    local record = ensureRecord(identifier)
    local now = os.time()
    local validity = math.max(1, math.floor(tonumber(Config.ValidityYears) or 4))
    local expiresAt = addYears(record.issued_at, validity)

    local job = Fw.getJob(player)
    local rank = resolveRank(job, identifier)
    local name = Fw.getName(player)
    local license = tostring(record.license_no)

    local issuedYear = os.date('%y', record.issued_at)
    local serialHash = fnv1a(identifier .. ':serial')
    local securityA = fnv1a(identifier .. ':security')
    local securityB = fnv1a(license .. ':security')

    return {
        name = name,
        initials = initialsOf(name),
        rankAr = rank.ar,
        rankEn = rank.en,
        jobLabel = job.label,
        licenseNo = license,
        serial = ('%s-%04d'):format(issuedYear, serialHash % 10000),
        securityCode = ('%04X-%04X'):format(securityA & 0xFFFF, securityB & 0xFFFF),
        issuedAt = os.date('%Y/%m/%d', record.issued_at),
        expiresAt = os.date('%Y/%m/%d', expiresAt),
        status = (now <= expiresAt) and 'active' or 'expired',
        photo = getPhoto(player),
        firmAr = Config.Branding.firmAr,
        firmLatin = Config.Branding.firmLatin,
        barAr = Config.Branding.barAr,
        barLatin = Config.Branding.barLatin,
        motto = Config.Branding.motto,
        website = Config.Branding.website,
        phone = Config.Branding.phone,
    }
end

local function notify(src, message, kind)
    if not message or message == '' then
        return
    end
    TriggerClientEvent('ff_lawyercard:client:notify', src, message, kind)
end

local function throttle(src, key, windowMs)
    local now = GetGameTimer()
    local cacheKey = ('%s:%s'):format(src, key)
    local last = lastAction[cacheKey]
    if last and (now - last) < (windowMs or 1000) then
        return false
    end
    lastAction[cacheKey] = now
    return true
end

local function ready(src)
    if Fw and FwName then
        return true
    end
    notify(src, Config.Messages.notReady, 'error')
    return false
end

local function getCardPayload(mode)
    return {
        mode = mode,
        card = nil,
        theme = Config.Theme,
        labels = Config.Labels,
    }
end

-- ============================================================
--  Card flows
-- ============================================================
local function openOwnCard(src)
    src = tonumber(src)
    if not src or not ready(src) then
        return
    end

    local player = Fw.getPlayer(src)
    if not player then
        return
    end

    if not isAuthorized(player) then
        notify(src, Config.Messages.notAuthorized, 'error')
        return
    end

    if not throttle(src, 'open', Config.CooldownMs) then
        notify(src, Config.Messages.cooldown, 'error')
        return
    end

    local ok, card = pcall(buildCard, player)
    if not ok or not card then
        print(('[%s] ^1Failed to build card for source %s^7'):format(RESOURCE, tostring(src)))
        notify(src, Config.Messages.notReady, 'error')
        return
    end

    local payload = getCardPayload('self')
    payload.card = card
    TriggerClientEvent('ff_lawyercard:client:openCard', src, payload)
end

local function verifyCard(src, targetRaw)
    src = tonumber(src)
    if not src or not ready(src) then
        return
    end

    local requester = Fw.getPlayer(src)
    if not requester then
        return
    end

    local target = tonumber(targetRaw)
    if not target or target < 1 or target ~= math.floor(target) then
        notify(src, Config.Messages.invalidTarget, 'error')
        return
    end

    if target ~= src and not isVerifier(requester) then
        notify(src, Config.Messages.verifyDenied, 'error')
        return
    end

    local targetPlayer = Fw.getPlayer(target)
    if not targetPlayer then
        notify(src, Config.Messages.playerNotFound, 'error')
        return
    end

    if not isAuthorized(targetPlayer) then
        notify(src, Config.Messages.targetNoCard, 'error')
        return
    end

    if not throttle(src, 'verify', Config.VerifyCooldownMs) then
        notify(src, Config.Messages.verifyCooldown, 'error')
        return
    end

    local ok, card = pcall(buildCard, targetPlayer)
    if not ok or not card then
        notify(src, Config.Messages.notReady, 'error')
        return
    end

    local payload = getCardPayload((target == src) and 'self' or 'verify')
    payload.card = card
    TriggerClientEvent('ff_lawyercard:client:openCard', src, payload)
end

-- ============================================================
--  Events
-- ============================================================
RegisterNetEvent('ff_lawyercard:server:requestCard', function()
    openOwnCard(source)
end)

RegisterNetEvent('ff_lawyercard:server:requestVerify', function(target)
    verifyCard(source, target)
end)

AddEventHandler('playerDropped', function()
    local src = source
    for key in pairs(lastAction) do
        if key:sub(1, #tostring(src) + 1) == (tostring(src) .. ':') then
            lastAction[key] = nil
        end
    end
end)

-- ============================================================
--  Inventory item
-- ============================================================
local function initItem()
    if not Config.UseItem or type(Config.ItemName) ~= 'string' or Config.ItemName == '' then
        return
    end
    if FwName == 'esx' and ESX and ESX.RegisterUsableItem then
        ESX.RegisterUsableItem(Config.ItemName, function(src)
            openOwnCard(src)
        end)
    elseif FwName == 'qbcore' and QBCore and QBCore.Functions and QBCore.Functions.CreateUseableItem then
        QBCore.Functions.CreateUseableItem(Config.ItemName, function(src)
            openOwnCard(src)
        end)
    end
end

-- ============================================================
--  Exports (for other resources)
-- ============================================================
exports('IsLicensedLawyer', function(src)
    src = tonumber(src)
    if not Fw or not src then
        return false
    end
    local player = Fw.getPlayer(src)
    if not player then
        return false
    end
    local ok, authorized = pcall(isAuthorized, player)
    return ok and authorized or false
end)

exports('GetLicenseNumber', function(src)
    src = tonumber(src)
    if not Fw or not src then
        return nil
    end
    local player = Fw.getPlayer(src)
    if not player then
        return nil
    end
    local authorizedOk, authorized = pcall(isAuthorized, player)
    if not authorizedOk or not authorized then
        return nil
    end
    local ok, record = pcall(ensureRecord, Fw.getIdentifier(player))
    if ok and record then
        return record.license_no
    end
    return nil
end)

-- ============================================================
--  Boot
-- ============================================================
CreateThread(function()
    local deadline = GetGameTimer() + 60000
    while GetGameTimer() < deadline do
        if not FwName then
            FwName = detectFramework()
        end
        if FwName and initFramework() then
            break
        end
        Wait(500)
    end

    if not Fw then
        print(('[%s] ^1No supported framework (es_extended / qb-core) found. Resource idle.^7'):format(RESOURCE))
        return
    end

    initDatabase()
    initItem()
    print(('[%s] ^2Ready^7 - framework: %s'):format(RESOURCE, tostring(FwName)))
end)

-- Re-bind when the framework restarts (clear cached shared object)
AddEventHandler('onResourceStart', function(resourceName)
    if resourceName == 'es_extended' then
        ESX = nil
    elseif resourceName == 'qb-core' then
        QBCore = nil
    else
        return
    end
    CreateThread(function()
        Wait(1000)
        if initFramework() then
            initItem()
            print(('[%s] Re-bound framework: %s^7'):format(RESOURCE, tostring(FwName)))
        end
    end)
end)
