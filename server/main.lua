local config = require 'config.shared'
local serverConfig = require 'config.server'
local domain = require 'server.domain'
local storage = require 'server.storage'
local course = require 'server.course'

local practicalConfigs = {
    car = config.practical,
    motorcycle = config.motorcyclePractical,
}

local licenseConfigs = {
    car = config.license,
    motorcycle = config.motorcycleLicense,
}

local function practicalConfigFor(sessionOrKind)
    local kind = type(sessionOrKind) == 'table' and sessionOrKind.practicalType or sessionOrKind
    return practicalConfigs[kind or 'car'] or config.practical
end

local function licenseConfigFor(sessionOrKind)
    local kind = type(sessionOrKind) == 'table' and sessionOrKind.practicalType or sessionOrKind
    return licenseConfigs[kind or 'car'] or config.license
end

local function licenseConfigForType(licenseType)
    if config.motorcycleLicense and licenseType == config.motorcycleLicense.type then
        return config.motorcycleLicense
    end
    return config.license
end

local RESOURCE_NAME = GetCurrentResourceName()
local questionPools = {
    car = serverConfig.questions or {},
    motorcycle = serverConfig.motorcycleQuestions or serverConfig.questions or {},
}
local questionIndexes = {
    car = domain.questionIndex(questionPools.car),
    motorcycle = domain.questionIndex(questionPools.motorcycle),
}
local function countCriticalQuestions(questions)
    local count = 0
    for i = 1, #questions do
        if questions[i].critical == true then count = count + 1 end
    end
    return count
end
local criticalQuestionCounts = {
    car = countCriticalQuestions(questionPools.car),
    motorcycle = countCriticalQuestions(questionPools.motorcycle),
}
local sessions = {}
local requestBusy = {}
local requestAt = {}
local metadataSync = {}
local courseOwner
-- These YMAP traffic-light archetypes use the in-game visual order:
-- green = 0, red = 1, amber = 2, reset = 3.
local TRAFFIC_LIGHT_RED = 1
local TRAFFIC_LIGHT_GREEN = 0
local TRAFFIC_LIGHT_NONE = 3
local trafficLightStates = {}
local trafficLightRevisions = {}
for key in pairs(config.practical.trafficLights or {}) do
    trafficLightStates[key] = TRAFFIC_LIGHT_NONE
    trafficLightRevisions[key] = 0
end

local function result(ok, code, extra)
    extra = type(extra) == 'table' and extra or {}
    extra.ok = ok == true
    extra.code = code
    return extra
end

local function makeToken(source, citizenId)
    return ('%s:%d:%d:%06d'):format(citizenId, source, os.time(), math.random(0, 999999))
end

local function formatDate(timestamp)
    timestamp = math.floor(tonumber(timestamp) or 0)
    return timestamp > 0 and os.date('%d/%m/%Y', timestamp) or '—'
end

local function playerFor(source)
    local player = exports.qbx_core:GetPlayer(source)
    if not player or not player.PlayerData or not player.PlayerData.citizenid then return end
    return player
end

local function isPlayerAvailable(source, player)
    if not player then return false, 'player_unavailable' end
    local ped = GetPlayerPed(source)
    if ped <= 0 or not DoesEntityExist(ped) or GetEntityHealth(ped) <= 0 then
        return false, 'player_unavailable'
    end
    local metadata = player.PlayerData.metadata or {}
    if metadata.isdead == true or metadata.inlaststand == true then
        return false, 'player_unavailable'
    end
    if GetPlayerRoutingBucket(source) ~= 0 then return false, 'routing_bucket_blocked' end
    return true, nil, ped
end

local function isNearOffice(source)
    local ped = GetPlayerPed(source)
    if ped <= 0 or not DoesEntityExist(ped) then return false end
    return #(GetEntityCoords(ped) - config.office.coords) <= config.office.serverDistance
end

local function copyTable(value)
    local copied = {}
    if type(value) == 'table' then
        for key, item in pairs(value) do copied[key] = item end
    end
    return copied
end

local function metadataDetails(record, state)
    if type(record) ~= 'table' then return nil end
    return {
        type = record.type,
        class = record.class,
        serial = record.serial,
        status = state,
        issuedAt = record.issuedAt,
        expiresAt = record.expiresAt,
    }
end

local function syncMetadata(source, player, record, licenseConfig)
    if not player then return end
    licenseConfig = licenseConfig or config.license
    local state = domain.licenseState(record, os.time())
    local metadata = player.PlayerData.metadata or {}
    local licences = copyTable(metadata.licences)
    local valid = state == 'active'
    local licenceKey = licenseConfig.metadataLicenceKey or 'driver'

    metadataSync[source] = true
    if licences[licenceKey] ~= valid then
        licences[licenceKey] = valid
        player.Functions.SetMetaData('licences', licences)
    end

    local details = metadataDetails(record, state)
    local current = metadata[licenseConfig.metadataKey]
    local changed = type(current) ~= type(details)
    if not changed and details then
        for key, value in pairs(details) do
            if current[key] ~= value then changed = true break end
        end
    end
    if changed then player.Functions.SetMetaData(licenseConfig.metadataKey, details) end
    metadataSync[source] = nil
end

local function issueRecord(data)
    local ok, reason = storage.issueLicense(data)
    if not ok then return false, reason end

    local record, lookupReason = storage.getLicense(data.citizenId, data.type)
    if not record then return false, lookupReason or 'database_error' end
    if record.status ~= 'active'
        or record.serial ~= data.serial
        or record.class ~= data.class
        or record.expiresAt ~= data.expiresAt
    then
        return false, 'database_error'
    end
    if data.source then
        local player = playerFor(data.source)
        if player and player.PlayerData.citizenid == data.citizenId then
            syncMetadata(data.source, player, record, licenseConfigForType(data.type))
        end
    end
    return true, record
end

local function syncMotorcycleLicense(source, player)
    player = player or playerFor(source)
    if not player then return nil, 'player_unavailable' end
    local record, reason = storage.getLicense(player.PlayerData.citizenid, config.motorcycleLicense.type)
    if reason then return nil, reason end
    syncMetadata(source, player, record, config.motorcycleLicense)
    return record
end

local function syncPlayerLicense(source)
    local player = playerFor(source)
    if not player then return nil, 'player_unavailable' end

    local citizenId = player.PlayerData.citizenid
    local record, reason = storage.getLicense(citizenId, config.license.type)
    if reason then return nil, reason end

    syncMetadata(source, player, record)
    return record
end

local function publicVector(coords)
    if not coords then return nil end
    return { x = coords.x, y = coords.y, z = coords.z }
end

local function publicPolygon(vertices)
    if type(vertices) ~= 'table' then return nil end
    local result = {}
    for i = 1, #vertices do result[i] = publicVector(vertices[i]) end
    return result
end

local function sectionForCheckpoint(practicalConfig, index)
    practicalConfig = practicalConfig or config.practical
    local checkpoint = practicalConfig.route[index]
    if checkpoint and checkpoint.section then
        for i = 1, #practicalConfig.sections do
            if practicalConfig.sections[i].number == checkpoint.section then return practicalConfig.sections[i] end
        end
    end
    for i = 1, #practicalConfig.sections do
        local section = practicalConfig.sections[i]
        if index >= section.first and index <= section.last then return section end
    end
end

local function setTrafficLightState(key, state, force)
    if not config.practical.trafficLights[key] then return end
    state = math.floor(tonumber(state) or TRAFFIC_LIGHT_NONE)
    trafficLightRevisions[key] = (trafficLightRevisions[key] or 0) + 1
    if trafficLightStates[key] == state and force ~= true then return trafficLightRevisions[key] end
    trafficLightStates[key] = state
    TriggerClientEvent('hc_drivingschool:client:trafficLightState', -1, key, state)
    return trafficLightRevisions[key]
end

local function resetTrafficLights()
    for key in pairs(config.practical.trafficLights or {}) do
        setTrafficLightState(key, TRAFFIC_LIGHT_NONE, true)
    end
end

local function turnTrafficLightGreenThenReset(key)
    if not key then return end
    local revision = setTrafficLightState(key, TRAFFIC_LIGHT_GREEN)
    SetTimeout((config.practical.trafficLightGreenSeconds or 5) * 1000, function()
        if trafficLightRevisions[key] == revision and trafficLightStates[key] == TRAFFIC_LIGHT_GREEN then
            setTrafficLightState(key, TRAFFIC_LIGHT_NONE)
        end
    end)
end

local function syncSessionTrafficLight(session)
    if session.practicalType ~= 'car' then return end
    local section = sectionForCheckpoint(config.practical, session.checkpoint)
    local nextKey = section and section.trafficLight or nil
    if session.activeTrafficLight == nextKey then return end

    if session.activeTrafficLight then turnTrafficLightGreenThenReset(session.activeTrafficLight) end
    session.activeTrafficLight = nextKey
    if nextKey then setTrafficLightState(nextKey, TRAFFIC_LIGHT_RED) end
end

local function publicRoute(practicalConfig)
    practicalConfig = practicalConfig or config.practical
    local route = {}
    for i = 1, #practicalConfig.route do
        local checkpoint = practicalConfig.route[i]
        local section = sectionForCheckpoint(practicalConfig, i)
        route[i] = {
            index = i,
            x = checkpoint.coords.x,
            y = checkpoint.coords.y,
            z = checkpoint.coords.z,
            label = checkpoint.label,
            radius = checkpoint.radius or practicalConfig.checkpointRadius,
            kind = checkpoint.kind,
            durationSeconds = checkpoint.durationSeconds,
            zone = publicPolygon(checkpoint.zone),
            line = publicPolygon(checkpoint.line),
            section = section and section.number or nil,
            sectionName = section and section.name or nil,
            sectionTag = section and section.tag or nil,
            sectionHint = section and section.hint or nil,
        }
    end
    return route
end

local function publicSeatbeltGate(practicalConfig)
    practicalConfig = practicalConfig or config.practical
    if not practicalConfig.seatbeltGate then return nil end
    return {
        section = practicalConfig.seatbeltGate.section,
        tag = practicalConfig.seatbeltGate.tag,
        label = practicalConfig.seatbeltGate.label,
        hint = practicalConfig.seatbeltGate.hint,
        zone = publicPolygon(practicalConfig.seatbeltGate.zone),
    }
end

local function publicTheory(session)
    local theoryType = session.theoryType or 'car'
    local index = questionIndexes[theoryType] or questionIndexes.car
    return {
        token = session.token,
        mode = session.mode,
        theoryType = theoryType,
        licenseClass = session.licenseClass or config.license.class,
        expiresAt = session.expiresAt,
        passCount = session.passCount,
        questions = domain.publicQuestions(session.questionIds, index),
    }
end

local function sessionSnapshot(session)
    if not session then return nil end
    local snapshot = {
        phase = session.phase,
        mode = session.mode,
        token = session.token,
        expiresAt = session.expiresAt,
    }
    if session.phase == 'theory' then snapshot.theory = publicTheory(session) end
    if session.phase == 'practical' then
        snapshot.practicalType = session.practicalType
        snapshot.score = session.score
        snapshot.violations = session.violations
        snapshot.checkpoint = session.checkpoint
    end
    return snapshot
end

local function menuSnapshot(source, player, record, motorcycleRecord, qualification, motorcycleQualification, courseBusy)
    local now = os.time()
    local state = domain.licenseState(record, now)
    local canRenew, renewReason = domain.canRenew(record, now, config.license)
    local theoryQualified = domain.hasUsableTheoryQualification(record, qualification, now, config.license)
    local action = 'none'
    if state == 'none' then
        action = theoryQualified and 'practical' or 'theory'
    elseif state == 'active' and canRenew then
        action = 'renew'
    elseif state == 'expired' then
        action = canRenew and 'renew' or (theoryQualified and 'practical' or 'theory')
    end

    local daysRemaining = record and math.ceil((record.expiresAt - now) / 86400) or nil
    local motorcycleState = domain.licenseState(motorcycleRecord, now)
    local motorcycleCanRenew, motorcycleRenewReason = domain.canRenew(
        motorcycleRecord,
        now,
        config.motorcycleLicense
    )
    local motorcycleTheoryQualified = domain.hasUsableTheoryQualification(
        motorcycleRecord,
        motorcycleQualification,
        now,
        config.motorcycleLicense
    )
    local motorcycleAction = 'none'
    if motorcycleState == 'none' then
        motorcycleAction = motorcycleTheoryQualified and 'practical' or 'theory'
    elseif motorcycleState == 'active' and motorcycleCanRenew then
        motorcycleAction = 'renew'
    elseif motorcycleState == 'expired' then
        motorcycleAction = motorcycleCanRenew and 'renew' or (motorcycleTheoryQualified and 'practical' or 'theory')
    end
    local motorcycleDaysRemaining = motorcycleRecord
        and math.max(0, math.ceil((motorcycleRecord.expiresAt - now) / 86400)) or nil
    local carQuestionTotal = math.min(config.theory.questionCount, #questionPools.car)
    local carPassCount = math.min(config.theory.passCount, carQuestionTotal)
    local motoQuestionTotal = math.min(config.theory.questionCount, #questionPools.motorcycle)
    local motoPassCount = math.min(config.theory.passCount, motoQuestionTotal)
    return {
        serverNow = now,
        citizenId = player.PlayerData.citizenid,
        name = (('%s %s'):format(
            player.PlayerData.charinfo and player.PlayerData.charinfo.firstname or '',
            player.PlayerData.charinfo and player.PlayerData.charinfo.lastname or ''
        )):gsub('^%s+', ''):gsub('%s+$', ''),
        balances = {
            bank = player.Functions.GetMoney('bank') or 0,
            cash = player.Functions.GetMoney('cash') or 0,
        },
        paymentAccount = config.license.paymentAccount,
        theory = {
            qualified = theoryQualified,
            passedAt = theoryQualified and qualification.passedAt or nil,
            passedDate = theoryQualified and formatDate(qualification.passedAt) or nil,
            score = theoryQualified and qualification.score or nil,
            total = theoryQualified and qualification.total or nil,
        },
        motorcycleTheory = {
            qualified = motorcycleTheoryQualified,
            passedAt = motorcycleTheoryQualified and motorcycleQualification.passedAt or nil,
            passedDate = motorcycleTheoryQualified and formatDate(motorcycleQualification.passedAt) or nil,
            score = motorcycleTheoryQualified and motorcycleQualification.score or nil,
            total = motorcycleTheoryQualified and motorcycleQualification.total or nil,
        },
        availability = {
            motorcycleBusy = courseBusy == true,
            carBusy = courseBusy == true,
        },
        motorcycleLicense = {
            state = motorcycleState,
            class = motorcycleRecord and motorcycleRecord.class or config.motorcycleLicense.class,
            serial = motorcycleRecord and motorcycleRecord.serial or nil,
            issuedAt = motorcycleRecord and motorcycleRecord.issuedAt or nil,
            issuedDate = motorcycleRecord and formatDate(motorcycleRecord.issuedAt) or '—',
            expiresAt = motorcycleRecord and motorcycleRecord.expiresAt or nil,
            expiresDate = motorcycleRecord and formatDate(motorcycleRecord.expiresAt) or '—',
            daysRemaining = motorcycleDaysRemaining,
            revokedReason = motorcycleRecord and motorcycleRecord.revokedReason or nil,
        },
        license = {
            state = state,
            class = record and record.class or config.license.class,
            serial = record and record.serial or nil,
            issuedAt = record and record.issuedAt or nil,
            issuedDate = record and formatDate(record.issuedAt) or '—',
            expiresAt = record and record.expiresAt or nil,
            expiresDate = record and formatDate(record.expiresAt) or '—',
            daysRemaining = daysRemaining,
            revokedReason = record and record.revokedReason or nil,
        },
        eligibility = {
            action = action,
            renewReason = renewReason,
            renewalWindowDays = config.license.renewalWindowDays,
            renewalGraceDays = config.license.renewalGraceDays,
        },
        motorcycleEligibility = {
            action = motorcycleAction,
            renewReason = motorcycleRenewReason,
            renewalWindowDays = config.motorcycleLicense.renewalWindowDays,
            renewalGraceDays = config.motorcycleLicense.renewalGraceDays,
        },
        fees = {
            theory = config.license.theoryFee,
            motorcycleTheory = config.motorcycleLicense.theoryFee or config.license.theoryFee,
            practical = config.license.practicalFee,
            motorcyclePractical = config.motorcycleLicense.practicalFee,
            motorcycleRenew = config.motorcycleLicense.renewalFee,
            renew = config.license.renewalFee,
        },
        requirements = {
            theoryQuestions = carQuestionTotal,
            theoryPass = carPassCount,
            criticalQuestions = criticalQuestionCounts.car,
            motorcycleTheoryQuestions = motoQuestionTotal,
            motorcycleTheoryPass = motoPassCount,
            motorcycleCriticalQuestions = criticalQuestionCounts.motorcycle,
            practicalPass = config.practical.passingScore,
            practicalSeconds = config.practical.maximumSeconds,
            motorcyclePracticalPass = config.motorcyclePractical.passingScore,
            motorcyclePracticalSeconds = config.motorcyclePractical.maximumSeconds,
            standardPenalty = config.practical.standardPenalty,
            licenseDays = config.license.durationDays,
        },
        activeExam = sessionSnapshot(sessions[source]),
    }
end

local function rateLimited(source, action, milliseconds)
    local now = GetGameTimer()
    requestAt[source] = requestAt[source] or {}
    local last = requestAt[source][action] or 0
    if now - last < (milliseconds or 500) then return true end
    requestAt[source][action] = now
    return false
end

local function withRequestLock(source, action, callback, milliseconds)
    if requestBusy[source] then return result(false, 'player_busy') end
    if rateLimited(source, action, milliseconds or 500) then return result(false, 'rate_limited') end
    requestBusy[source] = true
    local ok, response = xpcall(callback, debug.traceback)
    requestBusy[source] = nil
    if not ok then
        print(('[hc_drivingschool] %s failed for %s: %s'):format(action, source, response))
        return result(false, 'internal_error')
    end
    return response
end

local function deleteExamVehicle(session)
    local netId = session and math.floor(tonumber(session.netId) or 0) or 0
    if netId <= 0 then return end
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if vehicle <= 0 or not DoesEntityExist(vehicle) then return end
    local practicalConfig = practicalConfigFor(session)
    if GetEntityModel(vehicle) ~= joaat(practicalConfig.vehicleModel) then return end
    pcall(function() exports.qbx_vehiclekeys:RemoveKeys(session.source, vehicle, true) end)
    pcall(function() exports.qbx_core:DeleteVehicle(vehicle) end)
end

local function returnExamPlayer(source, session)
    local ped = GetPlayerPed(source)
    if ped <= 0 or not DoesEntityExist(ped) then return end
    local destination = practicalConfigFor(session).returnCoords
    SetEntityCoords(ped, destination.x, destination.y, destination.z, false, false, false, false)
    SetEntityHeading(ped, destination.w)
end

local function clearSession(source, session, shouldReturnPlayer)
    session = session or sessions[source]
    if not session then return end
    deleteExamVehicle(session)
    if shouldReturnPlayer then returnExamPlayer(source, session) end
    if sessions[source] == session then sessions[source] = nil end
    if courseOwner == source then
        resetTrafficLights()
        courseOwner = nil
    end
end

local function addViolation(source, session, code, penalty)
    if sessions[source] ~= session or session.phase ~= 'practical' then return end
    session.violations = session.violations + 1
    session.score = math.max(0, session.score - math.max(0, math.floor(penalty or 0)))
    TriggerClientEvent('hc_drivingschool:client:violation', source, {
        code = code,
        score = session.score,
        violations = session.violations,
    })
end

local function practicalWheelPoints(vehicle, practicalConfig)
    practicalConfig = practicalConfig or config.practical
    local offsets = practicalConfig.wheelOffsets or practicalConfig.prairieWheelOffsets or {}
    return course.vehicleWheelPoints(
        GetEntityCoords(vehicle),
        GetEntityHeading(vehicle),
        offsets.front,
        offsets.rear,
        offsets.halfTrack
    )
end

local function touchedRoadSurface(previousWheels, currentWheels, surfaces, defaultWidth, code, wheelHalfWidth, section)
    if type(surfaces) ~= 'table' then return end
    wheelHalfWidth = math.max(0.0, tonumber(wheelHalfWidth) or 0.11)
    for surfaceIndex = 1, #surfaces do
        local surface = surfaces[surfaceIndex]
        if not surface.section or surface.section == section then
        local surfaceWidth = math.max(0.0, tonumber(surface.width) or defaultWidth or 0.0)
        local contactDistance = surfaceWidth * 0.5 + wheelHalfWidth
        if course.sweptWheelsTouchPolyline(
            previousWheels,
            currentWheels,
            surface.centerline,
            contactDistance,
            surface.breakAfter
        ) then
            return {
                code = code,
                id = surface.id or tostring(surfaceIndex),
            }
        end
        end
    end
end

local function monitorRoadSurfaceViolations(source, session, vehicle, nowMs)
    local practicalConfig = practicalConfigFor(session)
    local section = sectionForCheckpoint(practicalConfig, session.checkpoint)
    local currentWheels = practicalWheelPoints(vehicle, practicalConfig)
    local previousWheels = session.previousRoadSurfaceWheelPoints or currentWheels
    local touchedSurface = touchedRoadSurface(
        previousWheels,
        currentWheels,
        practicalConfig.laneMarkings,
        practicalConfig.laneMarkingWidth or 0.10,
        'lane_marking',
        practicalConfig.laneMarkingWheelHalfWidth,
        section and section.number or nil
    ) or touchedRoadSurface(
        previousWheels,
        currentWheels,
        practicalConfig.curbs,
        practicalConfig.curbWidth or 0.35,
        'curb',
        practicalConfig.laneMarkingWheelHalfWidth,
        section and section.number or nil
    )

    local contact = session.roadSurfaceContact or { active = false }
    session.roadSurfaceContact = contact
    if touchedSurface then
        contact.clearSinceMs = nil
        contact.code = touchedSurface.code
        contact.surfaceId = touchedSurface.id
        if not contact.active then
            contact.active = true
            local penalty = touchedSurface.code == 'curb'
                and practicalConfig.curbPenalty
                or practicalConfig.laneMarkingPenalty
            addViolation(source, session, touchedSurface.code, penalty)
        end
    elseif contact.active then
        contact.clearSinceMs = contact.clearSinceMs or nowMs
        if nowMs - contact.clearSinceMs >= (practicalConfig.laneMarkingClearDelayMs or 900) then
            contact.active = false
            contact.clearSinceMs = nil
            contact.code = nil
            contact.surfaceId = nil
        end
    end

    session.previousRoadSurfaceWheelPoints = currentWheels
end

local function examVehicle(session)
    local netId = math.floor(tonumber(session and session.netId) or 0)
    if netId <= 0 then return end
    local entity = NetworkGetEntityFromNetworkId(netId)
    if entity <= 0 or not DoesEntityExist(entity) or GetEntityType(entity) ~= 2 then return end
    if GetEntityModel(entity) ~= joaat(practicalConfigFor(session).vehicleModel) then return end
    local state = Entity(entity).state
    if state.prpDrivingExam ~= true or state.prpDrivingExamOwner ~= session.source then return end
    return entity
end

local function spawnPointClear(bucket, practicalConfig)
    practicalConfig = practicalConfig or config.practical
    for _, vehicle in ipairs(GetAllVehicles()) do
        if DoesEntityExist(vehicle)
            and GetEntityRoutingBucket(vehicle) == bucket
            and #(GetEntityCoords(vehicle) - practicalConfig.spawn.xyz) < practicalConfig.spawnClearRadius
        then
            return false
        end
    end
    return true
end

local function courseBusyFor(source)
    if not courseOwner then return false end
    local ownerSession = sessions[courseOwner]
    if not ownerSession or (ownerSession.phase ~= 'practical' and ownerSession.phase ~= 'practical_spawning') then
        courseOwner = nil
        return false
    end
    return courseOwner ~= source
end

lib.callback.register('hc_drivingschool:server:getMenu', function(source)
    return withRequestLock(source, 'menu', function()
        local player = playerFor(source)
        local available, code = isPlayerAvailable(source, player)
        if not available then return result(false, code) end
        if not isNearOffice(source) then return result(false, 'too_far') end

        local record, reason = syncPlayerLicense(source)
        if reason then return result(false, reason) end
        local motorcycleRecord
        motorcycleRecord, reason = syncMotorcycleLicense(source, player)
        if reason then return result(false, reason) end
        local qualification
        qualification, reason = storage.getTheoryQualification(player.PlayerData.citizenid, config.license.type)
        if reason then return result(false, reason) end
        local motorcycleQualification
        motorcycleQualification, reason = storage.getTheoryQualification(
            player.PlayerData.citizenid,
            config.motorcycleLicense.type
        )
        if reason then return result(false, reason) end
        return result(true, 'ok', {
            data = menuSnapshot(
                source,
                player,
                record,
                motorcycleRecord,
                qualification,
                motorcycleQualification,
                courseBusyFor(source)
            ),
        })
    end)
end)

local function startTheoryExam(source, theoryType)
    theoryType = theoryType == 'motorcycle' and 'motorcycle' or 'car'
    local licenseConfig = licenseConfigFor(theoryType)
    local pool = questionPools[theoryType] or questionPools.car
    return withRequestLock(source, 'start_' .. theoryType .. '_theory', function()
        local player = playerFor(source)
        local available, code = isPlayerAvailable(source, player)
        if not available then return result(false, code) end
        if not isNearOffice(source) then return result(false, 'too_far') end

        local active = sessions[source]
        if active and active.expiresAt > os.time() then
            return result(false, 'active_exam', { activeExam = sessionSnapshot(active) })
        end
        if active then
            storage.finishAttempt(active.attemptId, 'failed', 'exam_timeout', active.score, active.violations or 0)
            clearSession(source, active)
        end

        local citizenId = player.PlayerData.citizenid
        local record, reason
        if theoryType == 'motorcycle' then
            record, reason = syncMotorcycleLicense(source, player)
        else
            record, reason = syncPlayerLicense(source)
        end
        if reason then return result(false, reason) end
        local state = domain.licenseState(record, os.time())
        if state == 'revoked' then return result(false, 'license_revoked') end
        if state == 'active' then return result(false, 'already_licensed') end
        local canRenew = domain.canRenew(record, os.time(), licenseConfig)
        if state == 'expired' and canRenew then return result(false, 'renewal_available') end

        local qualification
        qualification, reason = storage.getTheoryQualification(citizenId, licenseConfig.type)
        if reason then return result(false, reason) end
        if domain.hasUsableTheoryQualification(record, qualification, os.time(), licenseConfig) then
            return result(false, 'theory_already_passed')
        end

        local fee = licenseConfig.theoryFee or config.license.theoryFee
        local account = licenseConfig.paymentAccount
        if (player.Functions.GetMoney(account) or 0) < fee then return result(false, 'insufficient_funds') end
        if not player.Functions.RemoveMoney(account, fee, 'driving_license:theory') then
            return result(false, 'payment_failed')
        end

        local attemptId, attemptReason = storage.createAttempt(
            citizenId,
            theoryType == 'motorcycle' and 'a1_theory' or 'theory',
            fee
        )
        if not attemptId then
            player.Functions.AddMoney(account, fee, 'driving_license_refund:theory')
            return result(false, attemptReason or 'database_error')
        end

        local questionIds = domain.selectQuestionIds(pool, config.theory.questionCount)
        local session = {
            source = source,
            citizenId = citizenId,
            token = makeToken(source, citizenId),
            mode = 'theory',
            theoryType = theoryType,
            licenseType = licenseConfig.type,
            licenseClass = licenseConfig.class,
            phase = 'theory',
            fee = fee,
            attemptId = attemptId,
            questionIds = questionIds,
            passCount = math.min(config.theory.passCount, #questionIds),
            expiresAt = os.time() + config.theory.sessionSeconds,
        }
        sessions[source] = session
        return result(true, 'theory_started', {
            theory = publicTheory(session),
            balance = player.Functions.GetMoney(account) or 0,
        })
    end)
end

lib.callback.register('hc_drivingschool:server:startTheory', function(source)
    return startTheoryExam(source, 'car')
end)

lib.callback.register('hc_drivingschool:server:startMotorcycleTheory', function(source)
    return startTheoryExam(source, 'motorcycle')
end)

lib.callback.register('hc_drivingschool:server:submitTheory', function(source, token, answers)
    return withRequestLock(source, 'submit_theory', function()
        local session = sessions[source]
        if not session or session.phase ~= 'theory' or session.token ~= token then
            return result(false, 'invalid_exam_session')
        end
        if session.expiresAt <= os.time() then
            storage.finishAttempt(session.attemptId, 'failed', 'theory_timeout', nil, 0)
            sessions[source] = nil
            return result(false, 'theory_timeout')
        end

        local player = playerFor(source)
        local available, code = isPlayerAvailable(source, player)
        if not available then return result(false, code) end
        if player.PlayerData.citizenid ~= session.citizenId then return result(false, 'invalid_exam_session') end
        local theoryType = session.theoryType or 'car'
        local index = questionIndexes[theoryType] or questionIndexes.car
        local score, total, criticalFailed = domain.scoreTheory(session.questionIds, answers, index)
        if score < session.passCount or criticalFailed then
            local failureReason = criticalFailed and 'theory_critical_failed' or 'theory_failed'
            if not storage.recordTheory(session.attemptId, score, total, 'failed', failureReason) then
                return result(false, 'database_error')
            end
            sessions[source] = nil
            return result(true, 'theory_failed', {
                passed = false,
                theoryType = theoryType,
                licenseClass = session.licenseClass or config.license.class,
                score = score,
                total = total,
                required = session.passCount,
                criticalFailed = criticalFailed,
            })
        end

        local recorded, qualification = storage.recordTheoryPass({
            attemptId = session.attemptId,
            citizenId = session.citizenId,
            type = session.licenseType or config.license.type,
            score = score,
            total = total,
        })
        if not recorded then
            return result(false, qualification or 'database_error')
        end

        sessions[source] = nil
        return result(true, 'theory_passed', {
            passed = true,
            theoryType = theoryType,
            licenseClass = session.licenseClass or config.license.class,
            score = score,
            total = total,
            qualifiedAt = qualification.passedAt,
        })
    end)
end)

local function renewLicense(source, practicalType)
    local licenseConfig = licenseConfigFor(practicalType)
    return withRequestLock(source, 'renew_' .. practicalType .. '_license', function()
        local player = playerFor(source)
        local available, code = isPlayerAvailable(source, player)
        if not available then return result(false, code) end
        if not isNearOffice(source) then return result(false, 'too_far') end

        local active = sessions[source]
        if active and active.expiresAt > os.time() then
            return result(false, 'active_exam', { activeExam = sessionSnapshot(active) })
        end
        if active then
            storage.finishAttempt(active.attemptId, 'failed', 'exam_timeout', active.score, active.violations or 0)
            clearSession(source, active, false)
        end

        local citizenId = player.PlayerData.citizenid
        local record, reason
        if practicalType == 'motorcycle' then
            record, reason = syncMotorcycleLicense(source, player)
        else
            record, reason = syncPlayerLicense(source)
        end
        if reason then return result(false, reason) end
        local state = domain.licenseState(record, os.time())
        local canRenew = domain.canRenew(record, os.time(), licenseConfig)
        if not canRenew then
            return result(false, state == 'revoked' and 'license_revoked' or 'renewal_unavailable')
        end

        local fee = licenseConfig.renewalFee
        local account = licenseConfig.paymentAccount
        if (player.Functions.GetMoney(account) or 0) < fee then return result(false, 'insufficient_funds') end
        if not player.Functions.RemoveMoney(account, fee, 'driving_license:renewal') then
            return result(false, 'payment_failed')
        end

        local attemptId, attemptReason = storage.createAttempt(
            citizenId,
            practicalType == 'motorcycle' and 'a1_renewal' or 'renewal',
            fee
        )
        if not attemptId then
            player.Functions.AddMoney(account, fee, 'driving_license_refund:renewal')
            return result(false, attemptReason or 'database_error')
        end

        local now = os.time()
        local previousExpiresAt = record.expiresAt
        local renewalBase = math.max(now, previousExpiresAt)
        local issuance = {
            source = source,
            citizenId = citizenId,
            type = licenseConfig.type,
            class = licenseConfig.class,
            serial = record.serial,
            issuedAt = record.issuedAt > 0 and record.issuedAt or now,
            expiresAt = renewalBase + licenseConfig.durationDays * 86400,
            issuedBy = practicalType == 'motorcycle' and 'dmv_a1_renewal' or 'dmv_renewal',
            attemptId = attemptId,
            reason = 'renewal_passed',
            violations = 0,
        }
        local ok, issued
        for _ = 1, 3 do
            ok, issued = issueRecord(issuance)
            if ok then break end
            Wait(100)
        end
        if not ok then
            storage.finishAttempt(attemptId, 'failed', 'database_error', nil, 0)
            player.Functions.AddMoney(account, fee, 'driving_license_refund:renewal_failed')
            return result(false, issued or 'database_error')
        end

        return result(true, 'license_renewed', {
            balance = player.Functions.GetMoney(account) or 0,
            addedDays = licenseConfig.durationDays,
            licenseClass = licenseConfig.class,
            previousExpiresAt = previousExpiresAt,
            previousExpiresDate = formatDate(previousExpiresAt),
            license = {
                serial = issued.serial,
                issuedAt = issued.issuedAt,
                issuedDate = formatDate(issued.issuedAt),
                expiresAt = issued.expiresAt,
                expiresDate = formatDate(issued.expiresAt),
            },
        })
    end)
end

lib.callback.register('hc_drivingschool:server:renewLicense', function(source)
    return renewLicense(source, 'car')
end)

lib.callback.register('hc_drivingschool:server:renewMotorcycleLicense', function(source)
    return renewLicense(source, 'motorcycle')
end)

local function beginPracticalExam(source, practicalType)
    local practicalConfig = practicalConfigFor(practicalType)
    local licenseConfig = licenseConfigFor(practicalType)
    return withRequestLock(source, 'begin_' .. practicalType .. '_practical', function()
        local player = playerFor(source)
        local available, code, ped = isPlayerAvailable(source, player)
        if not available then return result(false, code) end
        if not isNearOffice(source) then return result(false, 'too_far') end
        if GetVehiclePedIsIn(ped, false) ~= 0 then return result(false, 'leave_vehicle_first') end

        local active = sessions[source]
        if active and active.expiresAt > os.time() then
            return result(false, 'active_exam', { activeExam = sessionSnapshot(active) })
        end
        if active then
            storage.finishAttempt(active.attemptId, 'failed', 'exam_timeout', active.score, active.violations or 0)
            clearSession(source, active)
        end

        if courseBusyFor(source) then return result(false, 'exam_course_busy') end
        local bucket = GetPlayerRoutingBucket(source)
        if not spawnPointClear(bucket, practicalConfig) then return result(false, 'spawn_blocked') end

        local citizenId = player.PlayerData.citizenid
        local record, reason
        if practicalType == 'motorcycle' then
            record, reason = syncMotorcycleLicense(source, player)
        else
            record, reason = syncPlayerLicense(source)
        end
        if reason then return result(false, reason) end
        local licenseState = domain.licenseState(record, os.time())
        local canRenew = domain.canRenew(record, os.time(), licenseConfig)
        if licenseState == 'active' then return result(false, 'already_licensed') end
        if licenseState == 'revoked' then return result(false, 'license_revoked') end
        if licenseState == 'expired' and canRenew then
            return result(false, 'renewal_available')
        end

        local qualification
        qualification, reason = storage.getTheoryQualification(citizenId, licenseConfig.type)
        if reason then return result(false, reason) end
        local theoryQualified = domain.hasUsableTheoryQualification(record, qualification, os.time(), licenseConfig)
        if not theoryQualified then
            return result(false, 'theory_required')
        end

        local fee = licenseConfig.practicalFee
        local account = licenseConfig.paymentAccount
        if (player.Functions.GetMoney(account) or 0) < fee then return result(false, 'insufficient_funds') end

        local session = {
            source = source,
            citizenId = citizenId,
            token = makeToken(source, citizenId),
            mode = 'practical',
            practicalType = practicalType,
            phase = 'practical_spawning',
            fee = fee,
            expiresAt = os.time() + 60,
            score = practicalConfig.maximumScore,
            violations = 0,
        }
        courseOwner = source
        resetTrafficLights()
        sessions[source] = session

        if not player.Functions.RemoveMoney(account, fee, 'driving_license:practical') then
            clearSession(source, session, false)
            return result(false, 'payment_failed')
        end
        session.feePaid = true

        local attemptId, attemptReason = storage.createAttempt(
            citizenId,
            practicalType == 'motorcycle' and 'a1_practical' or 'practical',
            fee
        )
        if not attemptId then
            player.Functions.AddMoney(account, fee, 'driving_license_refund:practical')
            session.feePaid = false
            clearSession(source, session, false)
            return result(false, attemptReason or 'database_error')
        end
        session.attemptId = attemptId

        local function refundSpawnFailure()
            storage.finishAttempt(attemptId, 'cancelled', 'spawn_failed', nil, 0)
            if session.feePaid then
                player.Functions.AddMoney(account, fee, 'driving_license_refund:spawn_failed')
                session.feePaid = false
            end
            clearSession(source, session, false)
        end

        local plate = ('%s%04d'):format(practicalConfig.platePrefix, math.random(0, 9999))
        local spawnOk, netId, vehicle = pcall(function()
            return qbx.spawnVehicle({
                model = practicalConfig.vehicleModel,
                spawnSource = practicalConfig.spawn,
                warp = ped,
                bucket = bucket,
                props = {
                    plate = plate,
                    fuelLevel = 100.0,
                    bodyHealth = 1000.0,
                    engineHealth = 1000.0,
                },
            })
        end)
        if not spawnOk or not netId or netId <= 0 or not vehicle or vehicle <= 0 or not DoesEntityExist(vehicle) then
            if vehicle and vehicle > 0 and DoesEntityExist(vehicle) then pcall(function() exports.qbx_core:DeleteVehicle(vehicle) end) end
            refundSpawnFailure()
            return result(false, 'spawn_failed')
        end

        local setupOk, setupReason = xpcall(function()
            Entity(vehicle).state:set('prpDrivingExam', true, true)
            Entity(vehicle).state:set('prpDrivingExamOwner', source, false)
            SetVehicleDoorsLocked(vehicle, 1)
            if exports.qbx_vehiclekeys:GiveKeys(source, vehicle, true) ~= true then error('key_grant_failed') end
        end, debug.traceback)
        if not setupOk then
            pcall(function() exports.qbx_core:DeleteVehicle(vehicle) end)
            refundSpawnFailure()
            print(('[hc_drivingschool] Exam vehicle setup failed: %s'):format(setupReason))
            return result(false, 'spawn_failed')
        end

        session.phase = 'practical'
        session.expiresAt = os.time() + practicalConfig.maximumSeconds
        session.netId = netId
        session.plate = plate
        session.bucket = bucket
        session.checkpoint = 1
        session.startedAtMs = GetGameTimer()
        session.lastCheckpointAtMs = session.startedAtMs
        session.deadlineMs = session.startedAtMs + practicalConfig.maximumSeconds * 1000
        session.score = practicalConfig.maximumScore
        session.violations = 0
        session.lastBodyHealth = GetVehicleBodyHealth(vehicle)
        session.seatbeltGateInside = practicalConfig.seatbeltGate
            and course.pointInPolygon(GetEntityCoords(vehicle), practicalConfig.seatbeltGate.zone) or false
        session.seatbeltGatePassed = practicalConfig.seatbeltGate == nil
        session.previousVehicleCoords = GetEntityCoords(vehicle)
        session.previousRoadSurfaceWheelPoints = practicalWheelPoints(vehicle, practicalConfig)
        session.roadSurfaceContact = { active = false }
        session.stageActivatedAtMs = session.startedAtMs
        session.nextParkingPenaltyAtMs = nil
        session.stageHoldStartedAtMs = nil
        session.stageEngaged = false
        session.speedZonePeakKph = 0.0
        session.stageZoneReady = false
        session.lastProgressReadiness = nil
        session.lastProgressAtMs = 0
        syncSessionTrafficLight(session)

        return result(true, 'practical_started', {
            practical = {
                token = session.token,
                netId = netId,
                examKind = practicalConfig.examKind or practicalType,
                route = publicRoute(practicalConfig),
                spawn = publicVector(practicalConfig.spawn),
                score = session.score,
                passingScore = practicalConfig.passingScore,
                maximumSpeedKph = practicalConfig.maximumSpeedKph,
                accelerationMinimumKph = practicalConfig.accelerationMinimumKph,
                maximumSeconds = practicalConfig.maximumSeconds,
                totalSections = #practicalConfig.sections,
                checkpointPollMs = practicalConfig.checkpointPollMs,
                checkpointRequestCooldownMs = practicalConfig.checkpointRequestCooldownMs,
                renderDistance = practicalConfig.routeRenderDistance,
                seatbeltGate = publicSeatbeltGate(practicalConfig),
                endsAtMs = session.deadlineMs,
            },
        })
    end)
end

lib.callback.register('hc_drivingschool:server:beginPractical', function(source)
    return beginPracticalExam(source, 'car')
end)

lib.callback.register('hc_drivingschool:server:beginMotorcyclePractical', function(source)
    return beginPracticalExam(source, 'motorcycle')
end)

local function currentStage(session)
    return session and practicalConfigFor(session).route[session.checkpoint] or nil
end

local function activateCurrentStage(session, vehicle)
    local nowMs = GetGameTimer()
    local stage = currentStage(session)
    local practicalConfig = practicalConfigFor(session)
    session.stageActivatedAtMs = nowMs
    session.stageHoldStartedAtMs = nil
    session.stageEngaged = false
    session.stageZoneReady = false
    session.speedZonePeakKph = 0.0
    session.speedZoneEntered = false
    session.lastProgressReadiness = nil
    session.nextParkingPenaltyAtMs = stage and stage.kind == 'parking'
        and nowMs + practicalConfig.parkingPenaltySeconds * 1000
        or nil
    session.previousVehicleCoords = vehicle and GetEntityCoords(vehicle) or session.previousVehicleCoords
    syncSessionTrafficLight(session)
end

local function stagePayload(session, elapsedSeconds)
    local stage = currentStage(session)
    local practicalConfig = practicalConfigFor(session)
    return {
        checkpoint = session.checkpoint,
        total = #practicalConfig.route,
        kind = stage and stage.kind or nil,
        label = stage and stage.label or nil,
        score = session.score,
        violations = session.violations,
        elapsedSeconds = elapsedSeconds,
        requiredSeconds = stage and stage.durationSeconds or nil,
        zoneReady = session.stageZoneReady == true,
        speedPeakKph = math.floor((session.speedZonePeakKph or 0.0) + 0.5),
        speedReady = (session.speedZonePeakKph or 0.0) >= (practicalConfig.accelerationMinimumKph or 0),
        speedRequiredKph = practicalConfig.accelerationMinimumKph,
    }
end

local function advanceStage(source, session, vehicle)
    if sessions[source] ~= session then return end
    session.checkpoint = session.checkpoint + 1
    session.lastCheckpointAtMs = GetGameTimer()
    activateCurrentStage(session, vehicle)
    TriggerClientEvent('hc_drivingschool:client:checkpointAdvanced', source, stagePayload(session))
end

local function completePractical(source, session)
    if sessions[source] ~= session
        or (session.phase ~= 'practical' and session.phase ~= 'practical_finishing')
        or session.completing
    then
        return
    end
    session.completing = true
    local practicalConfig = practicalConfigFor(session)
    local licenseConfig = licenseConfigFor(session)
    local score = math.max(0, session.score)
    local violations = session.violations
    local fadeInMs = session.phase == 'practical_finishing' and config.practical.finishFadeInMs or nil
    if score < practicalConfig.passingScore then
        storage.finishAttempt(session.attemptId, 'failed', 'practical_failed', score, violations)
        clearSession(source, session, true)
        TriggerClientEvent('hc_drivingschool:client:examEnded', source, {
            ok = false,
            code = 'practical_failed',
            score = score,
            violations = violations,
            fadeInMs = fadeInMs,
        })
        return
    end

    local now = os.time()
    local issuance = {
        source = source,
        citizenId = session.citizenId,
        type = licenseConfig.type,
        class = licenseConfig.class,
        serial = domain.makeSerial(
            session.citizenId,
            now,
            nil,
            session.practicalType == 'motorcycle' and 'A1' or nil
        ),
        issuedAt = now,
        expiresAt = now + licenseConfig.durationDays * 86400,
        issuedBy = session.practicalType == 'motorcycle' and 'dmv_motorcycle_exam' or 'dmv_exam',
        attemptId = session.attemptId,
        reason = session.practicalType == 'motorcycle' and 'motorcycle_exam_passed' or 'full_exam_passed',
        practicalScore = score,
        violations = violations,
    }
    local ok, issued
    for _ = 1, 3 do
        ok, issued = issueRecord(issuance)
        if ok then break end
        Wait(100)
    end
    if not ok then
        storage.finishAttempt(session.attemptId, 'failed', 'database_error', score, violations)
        clearSession(source, session, true)
        TriggerClientEvent('hc_drivingschool:client:examEnded', source, {
            ok = false,
            code = issued or 'database_error',
            score = score,
            violations = violations,
            fadeInMs = fadeInMs,
        })
        return
    end

    clearSession(source, session, true)
    TriggerClientEvent('hc_drivingschool:client:examEnded', source, {
        ok = true,
        code = session.practicalType == 'motorcycle' and 'motorcycle_license_issued' or 'license_issued',
        score = score,
        violations = violations,
        fadeInMs = fadeInMs,
        license = {
            serial = issued.serial,
            expiresAt = issued.expiresAt,
            expiresDate = formatDate(issued.expiresAt),
        },
    })
end

local function finalizePracticalFailure(source, session)
    if sessions[source] ~= session or session.phase ~= 'practical_failing' or session.completing then return false end
    session.completing = true
    local failure = session.pendingFailure or {}
    clearSession(source, session, true)
    TriggerClientEvent('hc_drivingschool:client:examEnded', source, {
        ok = false,
        code = failure.code or 'practical_failed',
        score = failure.score or 0,
        violations = failure.violations or 0,
        fadeInMs = config.practical.finishFadeInMs,
    })
    return true
end

local function beginPracticalEndTransition(source, session, nextPhase)
    if sessions[source] ~= session or session.phase ~= 'practical' or session.endTransitionStarted then return false end
    session.endTransitionStarted = true
    session.phase = nextPhase
    local practicalConfig = practicalConfigFor(session)
    TriggerClientEvent('hc_drivingschool:client:endTransition', source, {
        token = session.token,
        fadeOutMs = practicalConfig.finishFadeOutMs or config.practical.finishFadeOutMs,
    })

    SetTimeout(practicalConfig.finishTransitionFallbackMs or config.practical.finishTransitionFallbackMs, function()
        if sessions[source] ~= session then return end
        if session.phase == 'practical_finishing' then
            completePractical(source, session)
        elseif session.phase == 'practical_failing' then
            finalizePracticalFailure(source, session)
        end
    end)
    return true
end

local function beginPracticalFinish(source, session)
    beginPracticalEndTransition(source, session, 'practical_finishing')
end

local function failPractical(source, code, notifyClient)
    local session = sessions[source]
    if not session or session.phase ~= 'practical' then return false end
    local score = math.max(0, session.score)
    local violations = session.violations
    storage.finishAttempt(session.attemptId, 'failed', code, score, violations)

    if notifyClient == false then
        clearSession(source, session, true)
        return true
    end

    session.pendingFailure = {
        code = code,
        score = score,
        violations = violations,
    }
    return beginPracticalEndTransition(source, session, 'practical_failing')
end

RegisterNetEvent('hc_drivingschool:server:endTransitionReady', function(token)
    local source = source
    local session = sessions[source]
    if not session
        or (session.phase ~= 'practical_finishing' and session.phase ~= 'practical_failing')
        or session.token ~= tostring(token or '')
    then
        return
    end
    if session.phase == 'practical_failing' then
        finalizePracticalFailure(source, session)
    else
        completePractical(source, session)
    end
end)

RegisterNetEvent('hc_drivingschool:server:syncSeatbelt', function(token, buckled)
    local source = source
    local session = sessions[source]
    if not session or session.phase ~= 'practical' or session.token ~= token then return end
    session.seatbeltBuckled = buckled == true
end)

lib.callback.register('hc_drivingschool:server:reachCheckpoint', function(source, token, checkpointIndex)
    return withRequestLock(source, 'checkpoint', function()
        local session = sessions[source]
        checkpointIndex = math.floor(tonumber(checkpointIndex) or 0)
        if not session or session.phase ~= 'practical' or session.token ~= token then
            return result(false, 'invalid_exam_session')
        end
        if checkpointIndex ~= session.checkpoint then return result(false, 'checkpoint_order') end
        local practicalConfig = practicalConfigFor(session)
        if GetGameTimer() - session.lastCheckpointAtMs < (practicalConfig.checkpointMinimumIntervalMs or 250) then
            return result(false, 'checkpoint_too_fast')
        end

        local player = playerFor(source)
        if not player or player.PlayerData.citizenid ~= session.citizenId then
            return result(false, 'invalid_exam_session')
        end
        local vehicle = examVehicle(session)
        local ped = GetPlayerPed(source)
        if not vehicle or ped <= 0 or GetPedInVehicleSeat(vehicle, -1) ~= ped then
            return result(false, 'not_exam_driver')
        end

        local stage = currentStage(session)
        if not stage or (stage.kind ~= 'guide' and stage.kind ~= 'speed_zone') then
            return result(false, 'checkpoint_managed')
        end
        local radius = stage.radius or practicalConfig.checkpointRadius
        local vehicleCoords = GetEntityCoords(vehicle)
        local previousVehicleCoords = session.previousVehicleCoords or vehicleCoords
        local checkpointDistance = math.min(
            course.distance2D(vehicleCoords, stage.coords),
            course.pointToSegmentDistance2D(stage.coords, previousVehicleCoords, vehicleCoords)
        )
        if checkpointDistance > radius then
            return result(false, 'checkpoint_distance')
        end
        if stage.kind == 'speed_zone'
            and (not session.speedZoneEntered or session.speedZonePeakKph < practicalConfig.accelerationMinimumKph)
        then
            failPractical(source, 'speed_requirement_failed')
            return result(false, 'speed_requirement_failed')
        end

        advanceStage(source, session, vehicle)
        return result(true, 'checkpoint_accepted', stagePayload(session))
    end, 60)
end)

local function pushStageProgress(source, session, elapsedSeconds, nowMs)
    local practicalConfig = practicalConfigFor(session)
    local readiness = ('%s:%s'):format(
        session.stageZoneReady == true and '1' or '0',
        (session.speedZonePeakKph or 0.0) >= (practicalConfig.accelerationMinimumKph or 0) and '1' or '0'
    )
    if readiness == session.lastProgressReadiness and nowMs - (session.lastProgressAtMs or 0) < 500 then return end
    session.lastProgressReadiness = readiness
    session.lastProgressAtMs = nowMs
    TriggerClientEvent('hc_drivingschool:client:stageProgress', source, stagePayload(session, elapsedSeconds))
end

RegisterNetEvent('hc_drivingschool:server:motorcycleConeCollision', function(token, reportedCoords)
    local source = source
    local session = sessions[source]
    if not session
        or session.phase ~= 'practical'
        or session.practicalType ~= 'motorcycle'
        or session.token ~= tostring(token or '')
    then
        return
    end

    local practicalConfig = practicalConfigFor(session)
    local obstacle = practicalConfig.coneObstacle
    local section = sectionForCheckpoint(practicalConfig, session.checkpoint)
    if not obstacle or not section or section.number ~= obstacle.section then return end
    if type(reportedCoords) ~= 'table' then return end

    local x, y, z = tonumber(reportedCoords.x), tonumber(reportedCoords.y), tonumber(reportedCoords.z)
    if not x or not y or not z then return end
    local vehicle = examVehicle(session)
    if not vehicle then return end
    local coneCoords = vec3(x, y, z)
    if #(GetEntityCoords(vehicle) - coneCoords) > (obstacle.verifyDistance or 2.2) then return end

    local nowMs = GetGameTimer()
    if nowMs - (session.lastConeCollisionAtMs or 0) < (obstacle.clearDelayMs or 900) then return end
    session.lastConeCollisionAtMs = nowMs
    addViolation(source, session, 'cone_collision', obstacle.penalty or practicalConfig.standardPenalty)
end)

RegisterNetEvent('hc_drivingschool:server:cancelExam', function(token)
    local source = source
    local session = sessions[source]
    if not session or session.token ~= token then return end
    if session.phase == 'practical' then
        failPractical(source, 'cancelled', false)
    else
        storage.finishAttempt(session.attemptId, 'cancelled', 'cancelled', nil, 0)
        sessions[source] = nil
    end
end)

RegisterNetEvent('hc_drivingschool:server:requestTrafficLightStates', function()
    if rateLimited(source, 'traffic_light_snapshot', 1000) then return end
    TriggerClientEvent('hc_drivingschool:client:trafficLightSnapshot', source, trafficLightStates)
end)

lib.callback.register('hc_drivingschool:server:cancelTheory', function(source, token)
    return withRequestLock(source, 'cancel_theory', function()
        local session = sessions[source]
        if not session or session.phase ~= 'theory' or session.token ~= token then
            return result(false, 'invalid_exam_session')
        end
        storage.finishAttempt(session.attemptId, 'cancelled', 'cancelled', nil, 0)
        sessions[source] = nil
        return result(true, 'cancelled')
    end)
end)

CreateThread(function()
    while true do
        Wait(250)
        local nowMs = GetGameTimer()
        for source, session in pairs(sessions) do
            if session.phase == 'theory' or session.phase == 'practical_spawning' then
                if session.expiresAt <= os.time() then
                    storage.finishAttempt(session.attemptId, 'failed', 'exam_timeout', nil, 0)
                    clearSession(source, session, false)
                end
            elseif session.phase == 'practical' then
                local practicalConfig = practicalConfigFor(session)
                local vehicle = examVehicle(session)
                local ped = GetPlayerPed(source)
                local player = playerFor(source)
                if nowMs >= session.deadlineMs then
                    failPractical(source, 'practical_timeout')
                elseif not vehicle then
                    failPractical(source, 'exam_vehicle_missing')
                elseif not player or player.PlayerData.citizenid ~= session.citizenId then
                    failPractical(source, 'player_unavailable')
                elseif ped <= 0 or not DoesEntityExist(ped) or GetEntityHealth(ped) <= 0 then
                    failPractical(source, 'player_unavailable')
                elseif GetPlayerRoutingBucket(source) ~= session.bucket or GetEntityRoutingBucket(vehicle) ~= session.bucket then
                    failPractical(source, 'routing_bucket_mismatch')
                elseif #(GetEntityCoords(vehicle) - practicalConfig.courseCenter) > practicalConfig.courseMaximumRadius then
                    failPractical(source, 'left_exam_course')
                else
                    local vehicleCoords = GetEntityCoords(vehicle)
                    local driverSeated = GetPedInVehicleSeat(vehicle, -1) == ped
                    if not driverSeated then
                        session.driverMissingSince = session.driverMissingSince or nowMs
                        if nowMs - session.driverMissingSince >= practicalConfig.driverGraceSeconds * 1000 then
                            failPractical(source, 'left_driver_seat')
                        end
                    else
                        session.driverMissingSince = nil
                    end

                    if sessions[source] == session and session.phase == 'practical' then
                        local speedKph = GetEntitySpeed(vehicle) * 3.6
                        local gateInside = practicalConfig.seatbeltGate
                            and course.pointInPolygon(vehicleCoords, practicalConfig.seatbeltGate.zone) or false
                        if practicalConfig.seatbeltGate and not session.seatbeltGatePassed then
                            if session.seatbeltGateInside and not gateInside then
                                if Player(source).state.seatbelt ~= true and session.seatbeltBuckled ~= true then
                                    failPractical(source, 'seatbelt_required')
                                else
                                    session.seatbeltGatePassed = true
                                    TriggerClientEvent('hc_drivingschool:client:seatbeltGatePassed', source)
                                end
                            end
                            session.seatbeltGateInside = gateInside
                        end

                        local stage = currentStage(session)
                        if sessions[source] == session and session.phase == 'practical' and driverSeated and stage then
                            if stage.kind == 'hold_zone' then
                                local fullyInside = course.orientedBoxInPolygon(
                                    vehicleCoords,
                                    GetEntityHeading(vehicle),
                                    practicalConfig.parkingVehicleHalfLength,
                                    practicalConfig.parkingVehicleHalfWidth,
                                    stage.zone
                                )
                                session.stageZoneReady = fullyInside
                                if fullyInside and speedKph <= practicalConfig.stopSpeedKph then
                                    session.stageHoldStartedAtMs = session.stageHoldStartedAtMs or nowMs
                                    local elapsed = (nowMs - session.stageHoldStartedAtMs) / 1000
                                    if elapsed >= stage.durationSeconds then
                                        advanceStage(source, session, vehicle)
                                    else
                                        pushStageProgress(source, session, elapsed, nowMs)
                                    end
                                else
                                    session.stageHoldStartedAtMs = nil
                                    pushStageProgress(source, session, 0, nowMs)
                                end
                            elseif stage.kind == 'line_stop' then
                                local radius = stage.radius or practicalConfig.checkpointRadius
                                local distance = course.distance2D(vehicleCoords, stage.coords)
                                if not session.stageEngaged and distance <= radius then session.stageEngaged = true end
                                if course.segmentsIntersect(
                                    session.previousVehicleCoords,
                                    vehicleCoords,
                                    stage.line[1],
                                    stage.line[2]
                                ) then
                                    failPractical(source, 'stop_line_crossed')
                                elseif session.stageEngaged then
                                    if distance <= radius and speedKph <= practicalConfig.stopSpeedKph then
                                        session.stageHoldStartedAtMs = session.stageHoldStartedAtMs or nowMs
                                        local elapsed = (nowMs - session.stageHoldStartedAtMs) / 1000
                                        if elapsed >= stage.durationSeconds then
                                            advanceStage(source, session, vehicle)
                                        else
                                            pushStageProgress(source, session, elapsed, nowMs)
                                        end
                                    else
                                        session.stageHoldStartedAtMs = nil
                                        pushStageProgress(source, session, 0, nowMs)
                                    end
                                end
                            elseif stage.kind == 'parking' then
                                local fullyInside = course.orientedBoxInPolygon(
                                    vehicleCoords,
                                    GetEntityHeading(vehicle),
                                    practicalConfig.parkingVehicleHalfLength,
                                    practicalConfig.parkingVehicleHalfWidth,
                                    stage.zone
                                )
                                session.stageZoneReady = fullyInside
                                local holdSeconds = stage.durationSeconds or practicalConfig.parkingHoldSeconds
                                if fullyInside and speedKph <= practicalConfig.stopSpeedKph then
                                    session.stageHoldStartedAtMs = session.stageHoldStartedAtMs or nowMs
                                    local elapsed = (nowMs - session.stageHoldStartedAtMs) / 1000
                                    if elapsed >= holdSeconds then
                                        advanceStage(source, session, vehicle)
                                    else
                                        pushStageProgress(source, session, elapsed, nowMs)
                                    end
                                else
                                    session.stageHoldStartedAtMs = nil
                                    pushStageProgress(source, session, 0, nowMs)
                                end

                                if currentStage(session) == stage
                                    and session.nextParkingPenaltyAtMs
                                    and nowMs >= session.nextParkingPenaltyAtMs
                                then
                                    addViolation(source, session, 'parking_timeout', practicalConfig.parkingPenalty)
                                    session.nextParkingPenaltyAtMs = session.nextParkingPenaltyAtMs
                                        + practicalConfig.parkingPenaltySeconds * 1000
                                end
                            elseif stage.kind == 'speed_zone' then
                                if course.pointInPolygon(vehicleCoords, stage.zone) then
                                    session.speedZoneEntered = true
                                    session.speedZonePeakKph = math.max(session.speedZonePeakKph or 0.0, speedKph)
                                end
                                pushStageProgress(source, session, 0, nowMs)
                            elseif stage.kind == 'finish'
                                and course.segmentsIntersect(session.previousVehicleCoords, vehicleCoords, stage.line[1], stage.line[2])
                            then
                                beginPracticalFinish(source, session)
                            end
                        end

                        if sessions[source] == session and session.phase == 'practical' then
                            local activeStage = currentStage(session)
                            if activeStage and activeStage.kind == 'speed_zone' then
                                session.speedingSinceMs = nil
                                session.nextSpeedPenaltyAtMs = nil
                            elseif practicalConfig.maximumSpeedKph
                                and speedKph > practicalConfig.maximumSpeedKph + 2.0
                            then
                                session.speedingSinceMs = session.speedingSinceMs or nowMs
                                session.nextSpeedPenaltyAtMs = session.nextSpeedPenaltyAtMs
                                    or session.speedingSinceMs + practicalConfig.speedingGraceSeconds * 1000
                                if nowMs >= session.nextSpeedPenaltyAtMs then
                                    addViolation(source, session, 'speeding', practicalConfig.speedPenalty)
                                    session.nextSpeedPenaltyAtMs = nowMs
                                        + practicalConfig.speedingPenaltyIntervalSeconds * 1000
                                end
                            elseif practicalConfig.maximumSpeedKph
                                and speedKph < practicalConfig.maximumSpeedKph - 3.0
                            then
                                session.speedingSinceMs = nil
                                session.nextSpeedPenaltyAtMs = nil
                            end

                            if driverSeated then
                                monitorRoadSurfaceViolations(source, session, vehicle, nowMs)
                            else
                                session.previousRoadSurfaceWheelPoints = practicalWheelPoints(vehicle, practicalConfig)
                            end
                        end
                    end

                    if sessions[source] == session and session.phase == 'practical' then
                        local bodyHealth = GetVehicleBodyHealth(vehicle)
                        if practicalConfig.damagePenalty and session.lastBodyHealth - bodyHealth >= 35.0 then
                            session.lastBodyHealth = bodyHealth
                            addViolation(source, session, 'collision', practicalConfig.damagePenalty)
                        elseif bodyHealth > session.lastBodyHealth then
                            session.lastBodyHealth = bodyHealth
                        end
                        session.previousVehicleCoords = GetEntityCoords(vehicle)
                    end
                end
            end
        end
    end
end)

CreateThread(function()
    while true do
        Wait(60000)
        for _, playerId in ipairs(GetPlayers()) do
            local source = tonumber(playerId)
            if source then
                local player = playerFor(source)
                syncPlayerLicense(source)
                syncMotorcycleLicense(source, player)
            end
        end
    end
end)

RegisterNetEvent('QBCore:Server:OnPlayerLoaded', function()
    local source = source
    SetTimeout(1500, function()
        local player = playerFor(source)
        syncPlayerLicense(source)
        syncMotorcycleLicense(source, player)
    end)
end)

local function clearPlayerRuntime(source, reason)
    source = tonumber(source)
    if not source then return end
    local session = sessions[source]
    if session then
        clearSession(source, session, false)
        CreateThread(function()
            storage.finishAttempt(session.attemptId, 'cancelled', reason, session.score, session.violations or 0)
        end)
    end
    requestBusy[source] = nil
    requestAt[source] = nil
    metadataSync[source] = nil
end

AddEventHandler('QBCore:Server:OnPlayerUnload', function(playerSource)
    clearPlayerRuntime(playerSource, 'player_unloaded')
end)

AddEventHandler('playerDropped', function()
    clearPlayerRuntime(source, 'player_dropped')
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= RESOURCE_NAME then return end
    for source, session in pairs(sessions) do
        deleteExamVehicle(session)
        sessions[source] = nil
    end
    courseOwner = nil
end)

MySQL.ready(function()
    if storage.ensureSchema() then storage.cancelPendingAttempts('resource_restart') end
end)

local function resolvePlayerAndCitizen(identifier)
    if type(identifier) == 'number' then
        local player = playerFor(identifier)
        return player, player and player.PlayerData.citizenid or nil, identifier
    end
    if type(identifier) ~= 'string' or identifier == '' then return nil end
    local player = exports.qbx_core:GetPlayerByCitizenId(identifier)
    return player, identifier, player and player.PlayerData.source or nil
end

exports('HasValidLicense', function(identifier)
    local _, citizenId = resolvePlayerAndCitizen(identifier)
    if not citizenId then return false end
    local record = storage.getLicense(citizenId, config.license.type)
    return domain.licenseState(record, os.time()) == 'active', record
end)

exports('GetLicense', function(identifier)
    local _, citizenId = resolvePlayerAndCitizen(identifier)
    if not citizenId then return nil end
    local record = storage.getLicense(citizenId, config.license.type)
    if record then record.currentState = domain.licenseState(record, os.time()) end
    return record
end)

exports('HasValidMotorcycleLicense', function(identifier)
    local _, citizenId = resolvePlayerAndCitizen(identifier)
    if not citizenId then return false end
    local record = storage.getLicense(citizenId, config.motorcycleLicense.type)
    return domain.licenseState(record, os.time()) == 'active', record
end)

exports('GetMotorcycleLicense', function(identifier)
    local _, citizenId = resolvePlayerAndCitizen(identifier)
    if not citizenId then return nil end
    local record = storage.getLicense(citizenId, config.motorcycleLicense.type)
    if record then record.currentState = domain.licenseState(record, os.time()) end
    return record
end)

exports('GrantLicense', function(identifier, issuedBy, durationDays)
    local player, citizenId, source = resolvePlayerAndCitizen(identifier)
    if not citizenId then return false, 'player_unavailable' end
    local now = os.time()
    local existing = storage.getLicense(citizenId, config.license.type)
    local ok, record = issueRecord({
        source = source,
        citizenId = citizenId,
        type = config.license.type,
        class = config.license.class,
        serial = existing and existing.serial or domain.makeSerial(citizenId, now),
        issuedAt = now,
        expiresAt = now + math.max(1, math.floor(tonumber(durationDays) or config.license.durationDays)) * 86400,
        issuedBy = tostring(issuedBy or 'external_grant'):sub(1, 64),
        reason = 'external_grant',
    })
    if ok and player and source then syncMetadata(source, player, record) end
    return ok, record
end)

exports('RevokeLicense', function(identifier, reason, revokedBy)
    local player, citizenId, source = resolvePlayerAndCitizen(identifier)
    if not citizenId then return false, 'player_unavailable' end
    local record = storage.getLicense(citizenId, config.license.type)
    if not record then return false, 'license_missing' end
    local revokeReason = ('%s [%s]'):format(tostring(reason or 'revoked'), tostring(revokedBy or 'external')):sub(1, 160)
    if not storage.revokeLicense(citizenId, config.license.type, revokeReason) then return false, 'database_error' end
    record = storage.getLicense(citizenId, config.license.type)
    if player and source then syncMetadata(source, player, record) end
    return true, record
end)

exports('GrantMotorcycleLicense', function(identifier, issuedBy, durationDays)
    local _, citizenId, source = resolvePlayerAndCitizen(identifier)
    if not citizenId then return false, 'player_unavailable' end
    local now = os.time()
    local existing = storage.getLicense(citizenId, config.motorcycleLicense.type)
    return issueRecord({
        source = source,
        citizenId = citizenId,
        type = config.motorcycleLicense.type,
        class = config.motorcycleLicense.class,
        serial = existing and existing.serial or domain.makeSerial(citizenId, now, nil, 'A1'),
        issuedAt = now,
        expiresAt = now + math.max(1, math.floor(tonumber(durationDays) or config.motorcycleLicense.durationDays)) * 86400,
        issuedBy = tostring(issuedBy or 'external_grant'):sub(1, 64),
        reason = 'external_grant',
    })
end)

exports('RevokeMotorcycleLicense', function(identifier, reason, revokedBy)
    local player, citizenId, source = resolvePlayerAndCitizen(identifier)
    if not citizenId then return false, 'player_unavailable' end
    local record = storage.getLicense(citizenId, config.motorcycleLicense.type)
    if not record then return false, 'license_missing' end
    local revokeReason = ('%s [%s]'):format(
        tostring(reason or 'revoked'),
        tostring(revokedBy or 'external')
    ):sub(1, 160)
    if not storage.revokeLicense(citizenId, config.motorcycleLicense.type, revokeReason) then
        return false, 'database_error'
    end
    record = storage.getLicense(citizenId, config.motorcycleLicense.type)
    if player and source then syncMetadata(source, player, record, config.motorcycleLicense) end
    return true, record
end)
