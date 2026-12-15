local config = require 'config.shared'

local nuiPage = 'bootstrap'
local menuOpen = false
local openSnapshot
local officePed
local officeBlip
local officePoint
local officeTextUiVisible = false
local practical
local interactionSignature
local TRAFFIC_LIGHT_NONE = 3
local trafficLightEntities = {}
local trafficLightStates = {}
local startTransitionActive = false

local errorMessages = {
    active_exam = 'Bạn đang có một phiên sát hạch chưa hoàn tất.',
    already_licensed = 'Giấy phép lái xe của bạn vẫn còn hiệu lực.',
    checkpoint_distance = 'Xe chưa nằm trong vùng chấm điểm.',
    checkpoint_order = 'Thứ tự checkpoint không hợp lệ.',
    checkpoint_too_fast = 'Bạn đi qua checkpoint quá nhanh.',
    database_error = 'Không thể truy cập hồ sơ sát hạch lúc này.',
    exam_course_busy = 'Sân sát hạch đang có người thi. Vui lòng chờ lượt.',
    exam_timeout = 'Phiên sát hạch đã hết thời gian.',
    insufficient_funds = 'Tài khoản ngân hàng không đủ tiền.',
    internal_error = 'Hệ thống sát hạch đang gặp lỗi.',
    invalid_exam_session = 'Phiên sát hạch không còn hợp lệ.',
    invalid_mode = 'Loại hồ sơ không hợp lệ.',
    leave_vehicle_first = 'Hãy rời phương tiện hiện tại trước khi nhận xe thi.',
    license_revoked = 'Giấy phép đã bị thu hồi. Hãy liên hệ cơ quan chức năng.',
    not_exam_driver = 'Bạn phải ngồi ở ghế lái của xe sát hạch.',
    payment_failed = 'Không thể thu lệ phí sát hạch.',
    player_busy = 'Yêu cầu trước đang được xử lý.',
    player_unavailable = 'Bạn không thể thực hiện sát hạch trong trạng thái hiện tại.',
    rate_limited = 'Bạn thao tác quá nhanh, vui lòng thử lại.',
    renewal_available = 'Bằng đã hết hạn nhưng vẫn còn trong kỳ gia hạn.',
    renewal_unavailable = 'Hiện chưa đến kỳ gia hạn bằng lái.',
    routing_bucket_blocked = 'Không thể sát hạch trong khu vực phiên riêng.',
    spawn_blocked = 'Vị trí nhận xe thi đang bị cản trở.',
    spawn_failed = 'Không thể tạo xe sát hạch, hãy thử lại.',
    speed_requirement_failed = 'Bạn không đạt tốc độ tối thiểu trong vùng tăng tốc.',
    stop_required = 'Hãy dừng xe hoàn toàn trong vùng chấm điểm.',
    theory_timeout = 'Bài thi lý thuyết đã hết thời gian.',
    theory_already_passed = 'Bạn đã đạt phần lý thuyết và không cần thi lại.',
    theory_required = 'Bạn cần đạt phần lý thuyết trước khi đăng ký sát hạch thực hành.',
    too_far = 'Hãy đến gần quầy đăng ký sát hạch.',
}

local violationMessages = {
    checkpoint_speeding = 'Vượt tốc độ tại checkpoint',
    collision = 'Va chạm làm hư hỏng xe',
    cone_collision = 'Xe va chạm cọc tiêu',
    curb = 'Bánh xe đè lên lề đường',
    lane_marking = 'Bánh xe đè lên vạch kẻ đường',
    parking_timeout = 'Quá 10 giây chưa ghép xe vào vùng đỗ',
    speeding = 'Vượt quá tốc độ cho phép',
}

local endMessages = {
    cancelled = 'Bạn đã hủy bài thi thực hành.',
    exam_vehicle_missing = 'Xe sát hạch không còn tồn tại.',
    left_driver_seat = 'Bạn rời ghế lái quá lâu.',
    left_exam_course = 'Bạn đã rời khỏi sân sát hạch.',
    player_unavailable = 'Bài thi kết thúc vì trạng thái nhân vật không hợp lệ.',
    practical_failed = 'Điểm thực hành dưới 80 nên bạn không đạt.',
    practical_timeout = 'Bạn đã hết 5 phút thi thực hành.',
    routing_bucket_mismatch = 'Bài thi kết thúc vì khu vực phiên không khớp.',
    seatbelt_required = 'Bạn rời khu xuất phát khi chưa thắt dây an toàn.',
    speed_requirement_failed = 'Bạn không đạt tốc độ tối thiểu trong vùng tăng tốc.',
    stop_line_crossed = 'Bạn vượt vạch dừng khi bài dừng bắt buộc chưa hoàn tất.',
}

local function notify(message, notificationType, duration)
    lib.notify({
        title = 'Trung tâm sát hạch',
        description = message,
        type = notificationType or 'inform',
        duration = duration or 4500,
    })
end

local function setBlipName(blip, label)
    if not blip or not DoesBlipExist(blip) then return end
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(label or '')
    EndTextCommandSetBlipName(blip)
end

local function setPracticalHudNotificationObstacle()
end

local function trafficLightEntity(key)
    local definition = config.practical.trafficLights and config.practical.trafficLights[key]
    if not definition then return end

    local entity = trafficLightEntities[key]
    local model = joaat(definition.model)
    if entity and DoesEntityExist(entity) and GetEntityModel(entity) == model then return entity end

    local coords = definition.coords
    local ped = cache.ped
    if ped and ped > 0 and DoesEntityExist(ped) and #(GetEntityCoords(ped) - coords) > 150.0 then return end
    entity = GetClosestObjectOfType(
        coords.x + 0.0,
        coords.y + 0.0,
        coords.z + 0.0,
        definition.searchRadius or 3.0,
        model,
        false,
        false,
        false
    )
    if entity and entity ~= 0 and DoesEntityExist(entity) then
        trafficLightEntities[key] = entity
        return entity
    end
    trafficLightEntities[key] = nil
end

local function applyTrafficLightState(key, state, remember)
    state = math.floor(tonumber(state) or TRAFFIC_LIGHT_NONE)
    if remember ~= false then
        if state == TRAFFIC_LIGHT_NONE then
            trafficLightStates[key] = nil
        else
            trafficLightStates[key] = state
        end
    end
    local entity = trafficLightEntity(key)
    if entity then SetEntityTrafficlightOverride(entity, state) end
end

local function resetLocalTrafficLights()
    for key in pairs(config.practical.trafficLights or {}) do
        applyTrafficLightState(key, TRAFFIC_LIGHT_NONE)
    end
    trafficLightEntities = {}
end

local function hideCheckpointInteraction()
    interactionSignature = nil
end

local function isSeatbeltBuckled()
    return LocalPlayer.state.seatbelt == true or LocalPlayer.state.harness == true
end

local function showCheckpointInteraction(checkpoint, speedKph)
    if not practical then return end
    local progress = practical.progress or {}
    local section = checkpoint.section or 1
    local name = checkpoint.sectionName or checkpoint.label or 'Đi theo đường sát hạch'
    local tag = checkpoint.sectionTag or 'THEO ĐƯỜNG'
    local hint = checkpoint.sectionHint or 'Đi theo đường hướng dẫn và lần lượt hoàn thành các mốc sát hạch.'
    if not practical.seatbeltGatePassed then
        local gate = practical.seatbeltGate or {}
        section = gate.section or 1
        name = gate.label or 'Thắt dây an toàn'
        tag = isSeatbeltBuckled() and 'ĐÃ THẮT' or (gate.tag or 'LOẠI')
        hint = gate.hint or 'Thắt dây trước khi rời khu xuất phát; chưa thắt dây sẽ bị loại ngay.'
    elseif checkpoint.kind == 'hold_zone' or checkpoint.kind == 'line_stop' then
        local elapsed = math.min(checkpoint.durationSeconds or 0, math.floor((progress.elapsedSeconds or 0) + 0.05))
        tag = ('%d / %d GIÂY'):format(elapsed, checkpoint.durationSeconds or 0)
    elseif checkpoint.kind == 'parking' then
        local required = checkpoint.durationSeconds or config.practical.parkingHoldSeconds or 5
        local elapsed = math.min(required, math.floor((progress.elapsedSeconds or 0) + 0.05))
        tag = ('%d / %d GIÂY'):format(elapsed, required)
    elseif checkpoint.kind == 'speed_zone' then
        local peakKph = progress.speedPeakKph or speedKph or 0
        tag = ('%d / %d KM/H'):format(
            math.floor(peakKph + 0.5),
            practical.accelerationMinimumKph or config.practical.accelerationMinimumKph
        )
    end

    local remainingSeconds = math.max(0, math.ceil(((practical.deadlineAtMs or GetGameTimer()) - GetGameTimer()) / 1000))
    local signature = ('%d|%s|%s|%d|%d'):format(section, name, tag, practical.score or 0, remainingSeconds)
    if interactionSignature == signature then return end
    interactionSignature = signature
    SendNUIMessage({
        action = 'practicalHud:update',
        data = {
            score = practical.score or 0,
            timeText = ('%02d:%02d'):format(math.floor(remainingSeconds / 60), remainingSeconds % 60),
            urgent = remainingSeconds <= 60,
            section = section,
            totalSections = practical.totalSections or 9,
            name = name,
            tag = tag,
            hint = hint,
        },
    })
end

local function removeCheckpointBlip()
    if practical and practical.blip and DoesBlipExist(practical.blip) then
        RemoveBlip(practical.blip)
        practical.blip = nil
    end
end

local function setCheckpointBlip(checkpoint)
    removeCheckpointBlip()
    if not practical or not checkpoint then return end
    local blip = AddBlipForCoord(checkpoint.x + 0.0, checkpoint.y + 0.0, checkpoint.z + 0.0)
    SetBlipSprite(blip, 1)
    SetBlipColour(blip, 5)
    SetBlipScale(blip, 0.82)
    setBlipName(blip, checkpoint.label or 'Checkpoint sát hạch')
    practical.blip = blip
end

local function clearPractical()
    hideCheckpointInteraction()
    removeCheckpointBlip()
    practical = nil
    setPracticalHudNotificationObstacle(nil)
    SendNUIMessage({ action = 'practicalHud:hide' })
    if not menuOpen then SendNUIMessage({ action = 'unmount' }) end
end

local function fadeScreenOutAndWait(duration)
    duration = math.max(0, math.min(2000, math.floor(tonumber(duration) or 350)))
    if IsScreenFadedOut() then return end
    DoScreenFadeOut(duration)
    local deadline = GetGameTimer() + duration + 1000
    while not IsScreenFadedOut() and GetGameTimer() < deadline do Wait(0) end
end

local function fadeScreenInAndWait(duration)
    duration = math.max(0, math.min(3000, math.floor(tonumber(duration) or 1000)))
    if IsScreenFadedIn() then return end
    DoScreenFadeIn(duration)
    local deadline = GetGameTimer() + duration + 1000
    while not IsScreenFadedIn() and GetGameTimer() < deadline do Wait(0) end
end

local function closeMenu(keepMounted)
    if not menuOpen then return false end
    menuOpen = false
    openSnapshot = nil
    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)
    SendNUIMessage({ action = 'close', keepMounted = keepMounted == true })
    return true
end

local function openMenu()
    if menuOpen or practical then return false end
    local response = lib.callback.await('hc_drivingschool:server:getMenu', false)
    if type(response) ~= 'table' or response.ok ~= true or type(response.data) ~= 'table' then
        local code = type(response) == 'table' and response.code or 'internal_error'
        notify(errorMessages[code] or 'Không thể mở hồ sơ sát hạch lúc này.', 'error')
        return false
    end

    menuOpen = true
    openSnapshot = response.data
    if nuiPage == 'dmv' then
        SetNuiFocus(true, true)
        SetNuiFocusKeepInput(false)
        SendNUIMessage({ action = 'open', data = openSnapshot })
    else
        SendNUIMessage({ action = 'mount' })
    end
    return true
end

local function currentCheckpoint()
    return practical and practical.route and practical.route[practical.checkpoint] or nil
end

local function distance2D(a, b)
    local dx = (a.x or 0.0) - (b.x or 0.0)
    local dy = (a.y or 0.0) - (b.y or 0.0)
    return math.sqrt(dx * dx + dy * dy)
end

local function pointToSegmentDistance2D(point, segmentStart, segmentEnd)
    local deltaX, deltaY = segmentEnd.x - segmentStart.x, segmentEnd.y - segmentStart.y
    local lengthSquared = deltaX * deltaX + deltaY * deltaY
    if lengthSquared <= 0.000001 then return distance2D(point, segmentStart) end
    local t = math.max(0.0, math.min(1.0,
        ((point.x - segmentStart.x) * deltaX + (point.y - segmentStart.y) * deltaY) / lengthSquared
    ))
    return distance2D(point, {
        x = segmentStart.x + deltaX * t,
        y = segmentStart.y + deltaY * t,
    })
end

local groundHeightCache = {}

local function groundHeight(point)
    local x, y = point.x + 0.0, point.y + 0.0
    local fallback = point.z + 0.0
    local key = ('%.2f:%.2f'):format(x, y)
    local cached = groundHeightCache[key]
    if cached then return cached end

    local found, resolved = GetGroundZFor_3dCoord(x, y, fallback + 4.0, false)
    local height = found and math.max(fallback, resolved + 0.0) or fallback
    groundHeightCache[key] = height
    return height
end

local function drawDoubleSidedTriangle(ax, ay, az, bx, by, bz, cx, cy, cz, red, green, blue, alpha)
    DrawPoly(ax, ay, az, bx, by, bz, cx, cy, cz, red, green, blue, alpha)
    DrawPoly(cx, cy, cz, bx, by, bz, ax, ay, az, red, green, blue, alpha)
end

local function drawUpwardTriangle(ax, ay, az, bx, by, bz, cx, cy, cz, red, green, blue, alpha)
    DrawPoly(ax, ay, az, bx, by, bz, cx, cy, cz, red, green, blue, alpha)
end

local function scaledAlpha(alpha, multiplier)
    return math.max(0, math.min(255, math.floor(alpha * multiplier + 0.5)))
end

local function buildClosedRibbonVertices(vertices, width, heightOffset)
    local result = {}
    local halfWidth = width * 0.5

    for i = 1, #vertices do
        local previous = vertices[(i - 2) % #vertices + 1]
        local current = vertices[i]
        local following = vertices[i % #vertices + 1]
        local previousX, previousY = current.x - previous.x, current.y - previous.y
        local followingX, followingY = following.x - current.x, following.y - current.y
        local previousLength = math.sqrt(previousX * previousX + previousY * previousY)
        local followingLength = math.sqrt(followingX * followingX + followingY * followingY)
        if previousLength <= 0.001 or followingLength <= 0.001 then return nil end

        local previousNormalX, previousNormalY = -previousY / previousLength, previousX / previousLength
        local followingNormalX, followingNormalY = -followingY / followingLength, followingX / followingLength
        local miterX, miterY = previousNormalX + followingNormalX, previousNormalY + followingNormalY
        local miterLength = math.sqrt(miterX * miterX + miterY * miterY)
        if miterLength <= 0.001 then
            miterX, miterY = followingNormalX, followingNormalY
        else
            miterX, miterY = miterX / miterLength, miterY / miterLength
        end

        local denominator = miterX * followingNormalX + miterY * followingNormalY
        if math.abs(denominator) < 0.25 then denominator = denominator < 0.0 and -0.25 or 0.25 end
        local offset = halfWidth / denominator
        local maximumOffset = halfWidth * 3.0
        offset = math.max(-maximumOffset, math.min(maximumOffset, offset))

        result[i] = {
            leftX = current.x + miterX * offset,
            leftY = current.y + miterY * offset,
            rightX = current.x - miterX * offset,
            rightY = current.y - miterY * offset,
            z = groundHeight(current) + heightOffset,
        }
    end

    return result
end

local function closedRibbonVertices(vertices, width, heightOffset)
    if not practical then return buildClosedRibbonVertices(vertices, width, heightOffset) end
    practical.zoneRibbonMeshes = practical.zoneRibbonMeshes or {}
    local vertexCache = practical.zoneRibbonMeshes[vertices]
    if not vertexCache then
        vertexCache = {}
        practical.zoneRibbonMeshes[vertices] = vertexCache
    end
    local widthCache = vertexCache[width]
    if not widthCache then
        widthCache = {}
        vertexCache[width] = widthCache
    end
    if not widthCache[heightOffset] then
        widthCache[heightOffset] = buildClosedRibbonVertices(vertices, width, heightOffset)
    end
    return widthCache[heightOffset]
end

local function drawClosedRibbonLayer(vertices, playerCoords, radius, width, heightOffset, red, green, blue, alphaMultiplier)
    local ribbon = closedRibbonVertices(vertices, width, heightOffset)
    if not ribbon then return end

    for i = 1, #vertices do
        local nextIndex = i % #vertices + 1
        local currentPoint, nextPoint = vertices[i], vertices[nextIndex]
        local midX, midY = (currentPoint.x + nextPoint.x) * 0.5, (currentPoint.y + nextPoint.y) * 0.5
        local distanceX, distanceY = midX - playerCoords.x, midY - playerCoords.y
        local distance = math.sqrt(distanceX * distanceX + distanceY * distanceY)
        if distance < radius then
            local alpha = scaledAlpha(math.floor(230 * (1.0 - distance / radius) ^ 1.35), alphaMultiplier)
            local current, following = ribbon[i], ribbon[nextIndex]
            drawUpwardTriangle(
                current.leftX, current.leftY, current.z,
                current.rightX, current.rightY, current.z,
                following.leftX, following.leftY, following.z,
                red, green, blue, alpha
            )
            drawUpwardTriangle(
                current.rightX, current.rightY, current.z,
                following.rightX, following.rightY, following.z,
                following.leftX, following.leftY, following.z,
                red, green, blue, alpha
            )
        end
    end
end

local function drawFadedVerticalLine(a, b, playerCoords, radius, red, green, blue)
    if not a or not b then return end

    local lineX, lineY = b.x - a.x, b.y - a.y
    local length = math.sqrt(lineX * lineX + lineY * lineY)
    if length <= 0.001 then return end

    local midX, midY = (a.x + b.x) * 0.5, (a.y + b.y) * 0.5
    local distanceX, distanceY = midX - playerCoords.x, midY - playerCoords.y
    local distance = math.sqrt(distanceX * distanceX + distanceY * distanceY)
    if distance >= radius then return end

    local alpha = math.floor(230 * (1.0 - distance / radius) ^ 1.35)
    if alpha <= 0 then return end

    local normalX, normalY = -lineY / length, lineX / length
    local height = config.practical.lineMarkerHeight or 1.10
    local thickness = config.practical.lineMarkerThickness or 0.12
    local baseAZ = groundHeight(a) + 0.04
    local baseBZ = groundHeight(b) + 0.04

    local function drawPlane(offset, alphaMultiplier)
        local ax, ay = a.x + normalX * offset, a.y + normalY * offset
        local bx, by = b.x + normalX * offset, b.y + normalY * offset
        local planeAlpha = scaledAlpha(alpha, alphaMultiplier)

        drawDoubleSidedTriangle(
            ax, ay, baseAZ,
            bx, by, baseBZ,
            bx, by, baseBZ + height,
            red, green, blue, planeAlpha
        )
        drawDoubleSidedTriangle(
            ax, ay, baseAZ,
            bx, by, baseBZ + height,
            ax, ay, baseAZ + height,
            red, green, blue, planeAlpha
        )
    end

    drawPlane(-thickness, 0.22)
    drawPlane(0.0, 0.84)
    drawPlane(thickness, 0.22)
end

local function drawFadedPolygon(vertices, playerCoords, radius, red, green, blue, width)
    if type(vertices) ~= 'table' or #vertices < 3 then return end
    width = width or config.practical.zoneRibbonWidth or 0.28
    local feather = config.practical.zoneRibbonFeather or 0.14
    local heightOffset = config.practical.routeHeightOffset or 0.18
    drawClosedRibbonLayer(vertices, playerCoords, radius, width + feather, heightOffset, red, green, blue, 0.24)
    drawClosedRibbonLayer(vertices, playerCoords, radius, width, heightOffset + 0.006, red, green, blue, 0.72)
end

local function currentSectionLastCheckpoint(route, checkpoint)
    local current = route[checkpoint]
    if not current then return checkpoint end
    local section = current.section
    local last = checkpoint
    while last < #route and route[last + 1].section == section do last = last + 1 end
    return last
end

local function currentPracticalVisualConfig()
    if practical and practical.examKind == 'motorcycle' then return config.motorcyclePractical end
    return config.practical
end

local function appendRoutePoint(points, point)
    local previous = points[#points]
    if previous and distance2D(previous, point) < 0.04 then return end
    points[#points + 1] = { x = point.x + 0.0, y = point.y + 0.0, z = point.z + 0.0 }
end

local function buildRoundedRoutePath(source, displayConfig)
    displayConfig = displayConfig or config.practical
    if #source < 3 then
        local copy = {}
        for i = 1, #source do appendRoutePoint(copy, source[i]) end
        return copy
    end

    local cornerPath = {}
    appendRoutePoint(cornerPath, source[1])
    for i = 2, #source - 1 do
        local previous, current, following = source[i - 1], source[i], source[i + 1]
        local incomingX, incomingY = current.x - previous.x, current.y - previous.y
        local outgoingX, outgoingY = following.x - current.x, following.y - current.y
        local incomingLength = math.sqrt(incomingX * incomingX + incomingY * incomingY)
        local outgoingLength = math.sqrt(outgoingX * outgoingX + outgoingY * outgoingY)

        if incomingLength < 0.05 or outgoingLength < 0.05 then
            appendRoutePoint(cornerPath, current)
        else
            local incomingUnitX, incomingUnitY = incomingX / incomingLength, incomingY / incomingLength
            local outgoingUnitX, outgoingUnitY = outgoingX / outgoingLength, outgoingY / outgoingLength
            local alignment = incomingUnitX * outgoingUnitX + incomingUnitY * outgoingUnitY
            if alignment > 0.992 then
                appendRoutePoint(cornerPath, current)
            else
                local cut = math.min(1.45, incomingLength * 0.28, outgoingLength * 0.28)
                local incomingZ = (current.z - previous.z) / incomingLength
                local outgoingZ = (following.z - current.z) / outgoingLength
                local entry = {
                    x = current.x - incomingUnitX * cut,
                    y = current.y - incomingUnitY * cut,
                    z = current.z - incomingZ * cut,
                }
                local exit = {
                    x = current.x + outgoingUnitX * cut,
                    y = current.y + outgoingUnitY * cut,
                    z = current.z + outgoingZ * cut,
                }
                appendRoutePoint(cornerPath, entry)
                local curveSteps = math.max(3, math.ceil(cut / 0.35))
                for step = 1, curveSteps do
                    local t = step / curveSteps
                    local inverse = 1.0 - t
                    appendRoutePoint(cornerPath, {
                        x = inverse * inverse * entry.x + 2.0 * inverse * t * current.x + t * t * exit.x,
                        y = inverse * inverse * entry.y + 2.0 * inverse * t * current.y + t * t * exit.y,
                        z = inverse * inverse * entry.z + 2.0 * inverse * t * current.z + t * t * exit.z,
                    })
                end
            end
        end
    end
    appendRoutePoint(cornerPath, source[#source])

    local path = {}
    appendRoutePoint(path, cornerPath[1])
    for i = 1, #cornerPath - 1 do
        local first, second = cornerPath[i], cornerPath[i + 1]
        local length = distance2D(first, second)
        local pieces = math.max(1, math.ceil(length / (displayConfig.routeMeshSegmentLength or 3.50)))
        for piece = 1, pieces do
            local t = piece / pieces
            appendRoutePoint(path, {
                x = first.x + (second.x - first.x) * t,
                y = first.y + (second.y - first.y) * t,
                z = first.z + (second.z - first.z) * t,
            })
        end
    end
    return path
end

local function currentRouteStroke(route, checkpoint)
    local displayConfig = currentPracticalVisualConfig()
    local sectionLastCheckpoint = currentSectionLastCheckpoint(route, checkpoint)
    local previewCheckpointCount = math.max(1, math.floor(displayConfig.routePreviewCheckpoints or 5))
    local previewDistance = math.max(0.0, tonumber(displayConfig.routePreviewDistance) or 0.0)
    local lastCheckpoint = checkpoint
    local routeDistance = 0.0
    while lastCheckpoint < sectionLastCheckpoint
        and lastCheckpoint < checkpoint + previewCheckpointCount - 1
    do
        routeDistance = routeDistance + distance2D(route[lastCheckpoint], route[lastCheckpoint + 1])
        lastCheckpoint = lastCheckpoint + 1
        if previewDistance > 0.0 and routeDistance >= previewDistance then break end
    end
    local firstCheckpoint = math.max(1, checkpoint - 1)
    local cacheKey = ('%d:%d:%d'):format(checkpoint, firstCheckpoint, lastCheckpoint)
    if practical.routeStrokeKey == cacheKey and practical.routeStroke then return practical.routeStroke end

    local source = {}
    if checkpoint == 1 then
        appendRoutePoint(source, practical.spawn or config.practical.spawn)
    end
    for i = firstCheckpoint, lastCheckpoint do appendRoutePoint(source, route[i]) end
    practical.routeStrokeKey = cacheKey
    practical.routeStroke = buildRoundedRoutePath(source, displayConfig)
    practical.routeStrokeMeshes = {}
    return practical.routeStroke
end

local function routeStrokeAlpha(distance, radius)
    if distance >= radius then return 0 end
    local fadeStart = radius * 0.78
    if distance <= fadeStart then return 230 end
    local progress = (distance - fadeStart) / math.max(0.01, radius - fadeStart)
    return math.floor(230 * (1.0 - progress) ^ 1.6)
end

local function routeProgressAheadOfVehicle(points, vehicleCoords)
    if #points < 2 then return 1, 0.0 end
    local bestIndex, bestT, bestDistanceSquared = 1, 0.0, math.huge

    for i = 1, #points - 1 do
        local first, second = points[i], points[i + 1]
        local deltaX, deltaY = second.x - first.x, second.y - first.y
        local lengthSquared = deltaX * deltaX + deltaY * deltaY
        if lengthSquared > 0.001 then
            local t = math.max(0.0, math.min(1.0,
                ((vehicleCoords.x - first.x) * deltaX + (vehicleCoords.y - first.y) * deltaY) / lengthSquared
            ))
            local projectedX, projectedY = first.x + deltaX * t, first.y + deltaY * t
            local distanceX, distanceY = vehicleCoords.x - projectedX, vehicleCoords.y - projectedY
            local distanceSquared = distanceX * distanceX + distanceY * distanceY
            if distanceSquared < bestDistanceSquared then
                bestIndex, bestT, bestDistanceSquared = i, t, distanceSquared
            end
        end
    end

    local displayConfig = currentPracticalVisualConfig()
    local remainingAhead = displayConfig.routeStartAheadMeters or 2.25
    while remainingAhead > 0.001 and bestIndex < #points do
        local first, second = points[bestIndex], points[bestIndex + 1]
        local segmentLength = distance2D(first, second)
        local available = segmentLength * (1.0 - bestT)
        if segmentLength <= 0.001 then
            bestIndex, bestT = bestIndex + 1, 0.0
        elseif remainingAhead < available then
            bestT = bestT + remainingAhead / segmentLength
            remainingAhead = 0.0
        else
            remainingAhead = remainingAhead - available
            bestIndex, bestT = bestIndex + 1, 0.0
        end
    end

    return bestIndex, bestT
end

local function routeStrokeMesh(points, width, zLift)
    practical.routeStrokeMeshes = practical.routeStrokeMeshes or {}
    local widthCache = practical.routeStrokeMeshes[width]
    if not widthCache then
        widthCache = {}
        practical.routeStrokeMeshes[width] = widthCache
    end
    if widthCache[zLift] then return widthCache[zLift] end

    local halfWidth = width * 0.5
    local displayConfig = currentPracticalVisualConfig()
    local heightOffset = displayConfig.routeHeightOffset or 0.18
    local vertices = {}
    for i = 1, #points do
        local previous = points[math.max(1, i - 1)]
        local following = points[math.min(#points, i + 1)]
        local tangentX, tangentY = following.x - previous.x, following.y - previous.y
        local tangentLength = math.sqrt(tangentX * tangentX + tangentY * tangentY)
        if tangentLength < 0.001 then tangentX, tangentY, tangentLength = 1.0, 0.0, 1.0 end
        local offsetX = -tangentY / tangentLength * halfWidth
        local offsetY = tangentX / tangentLength * halfWidth
        vertices[i] = {
            leftX = points[i].x + offsetX,
            leftY = points[i].y + offsetY,
            rightX = points[i].x - offsetX,
            rightY = points[i].y - offsetY,
            z = groundHeight(points[i]) + heightOffset + zLift,
        }
    end

    local mesh = {}
    local distanceFromStart = 0.0
    for i = 1, #vertices - 1 do
        local firstPoint, secondPoint = points[i], points[i + 1]
        local segmentLength = distance2D(firstPoint, secondPoint)
        local segmentStartDistance = distanceFromStart
        mesh[i] = {
            first = vertices[i],
            second = vertices[i + 1],
            midX = (firstPoint.x + secondPoint.x) * 0.5,
            midY = (firstPoint.y + secondPoint.y) * 0.5,
            length = segmentLength,
            distanceFromStart = segmentStartDistance + segmentLength * 0.5,
        }
        distanceFromStart = segmentStartDistance + segmentLength
    end
    local remainingDistance = 0.0
    for i = #mesh, 1, -1 do
        local segment = mesh[i]
        segment.remainingDistance = remainingDistance + segment.length * 0.5
        remainingDistance = remainingDistance + segment.length
    end
    widthCache[zLift] = mesh
    return mesh
end

local function drawRouteStrokeLayer(points, playerCoords, radius, width, red, green, blue, alphaMultiplier, zLift, startIndex, startT)
    if #points < 2 then return end
    local mesh = routeStrokeMesh(points, width, zLift)
    startIndex = math.max(1, math.floor(tonumber(startIndex) or 1))
    startT = math.max(0.0, math.min(1.0, tonumber(startT) or 0.0))
    local displayConfig = currentPracticalVisualConfig()
    local startFadeMeters = math.max(0.05, tonumber(displayConfig.routeStartFadeMeters) or 0.90)
    local endFadeMeters = math.max(0.05, tonumber(displayConfig.routeEndFadeMeters) or 4.50)
    local firstSegment = mesh[startIndex]
    local visibleStartDistance = firstSegment
        and firstSegment.distanceFromStart - firstSegment.length * 0.5 + firstSegment.length * startT
        or 0.0
    for i = startIndex, #mesh do
        local segment = mesh[i]
        local dx, dy = segment.midX - playerCoords.x, segment.midY - playerCoords.y
        local startFade = math.min(1.0, math.max(0.0,
            (segment.distanceFromStart - visibleStartDistance) / startFadeMeters
        ))
        local endFade = math.min(1.0, math.max(0.0, segment.remainingDistance / endFadeMeters))
        local longitudinalFade = math.min(startFade, endFade)
        local alpha = scaledAlpha(
            routeStrokeAlpha(math.sqrt(dx * dx + dy * dy), radius),
            alphaMultiplier * longitudinalFade
        )
        if alpha > 0 then
            local first, second = segment.first, segment.second
            local firstLeftX, firstLeftY = first.leftX, first.leftY
            local firstRightX, firstRightY = first.rightX, first.rightY
            local firstZ = first.z
            if i == startIndex and startT > 0.001 then
                firstLeftX = first.leftX + (second.leftX - first.leftX) * startT
                firstLeftY = first.leftY + (second.leftY - first.leftY) * startT
                firstRightX = first.rightX + (second.rightX - first.rightX) * startT
                firstRightY = first.rightY + (second.rightY - first.rightY) * startT
                firstZ = first.z + (second.z - first.z) * startT
            end
            drawUpwardTriangle(
                firstLeftX, firstLeftY, firstZ,
                firstRightX, firstRightY, firstZ,
                second.leftX, second.leftY, second.z,
                red, green, blue, alpha
            )
            drawUpwardTriangle(
                firstRightX, firstRightY, firstZ,
                second.rightX, second.rightY, second.z,
                second.leftX, second.leftY, second.z,
                red, green, blue, alpha
            )
        end
    end
end

local function drawContinuousRouteStroke(points, playerCoords, radius)
    local displayConfig = currentPracticalVisualConfig()
    local width = displayConfig.routeRibbonWidth or 0.55
    local feather = displayConfig.routeRibbonFeather or 0.30
    local startIndex, startT = routeProgressAheadOfVehicle(points, playerCoords)
    drawRouteStrokeLayer(points, playerCoords, radius, width + feather, 190, 112, 255, 0.24, 0.000, startIndex, startT)
    drawRouteStrokeLayer(points, playerCoords, radius, width, 190, 112, 255, 0.72, 0.006, startIndex, startT)
end

local function renderPracticalRoute()
    if not practical then return end
    local playerCoords = GetEntityCoords(cache.ped)
    local radius = practical.renderDistance or config.practical.routeRenderDistance
    local route = practical.route
    local checkpoint = practical.checkpoint

    drawContinuousRouteStroke(currentRouteStroke(route, checkpoint), playerCoords, radius)

    local current = currentCheckpoint()
    if current then
        if current.zone then
            local red, green, blue = 255, 205, 72
            local progress = practical.progress or {}
            local ready = current.kind == 'speed_zone' and progress.speedReady == true
                or (current.kind == 'hold_zone' or current.kind == 'parking') and progress.zoneReady == true
            if ready then red, green, blue = 72, 232, 145 end
            drawFadedPolygon(current.zone, playerCoords, radius, red, green, blue, config.practical.zoneRibbonWidth)
        end
        if current.line then
            local red, green, blue = 255, 72, 72
            if current.kind == 'finish' then red, green, blue = 72, 232, 145 end
            drawFadedVerticalLine(
                current.line[1],
                current.line[2],
                playerCoords,
                radius,
                red, green, blue
            )
        end
    end

    if not practical.seatbeltGatePassed and practical.seatbeltGate then
        local red, green, blue = 255, 205, 72
        if isSeatbeltBuckled() then red, green, blue = 72, 232, 145 end
        drawFadedPolygon(practical.seatbeltGate.zone, playerCoords, radius, red, green, blue, config.practical.zoneRibbonWidth)
    end
end

local function startPractical(data)
    if type(data) ~= 'table' or type(data.route) ~= 'table' then return false end
    local entity
    local timeoutAt = GetGameTimer() + 10000
    repeat
        if NetworkDoesEntityExistWithNetworkId(data.netId) then
            local vehicle = NetworkGetEntityFromNetworkId(data.netId)
            if DoesEntityExist(vehicle) then entity = vehicle end
        end
        if not entity then Wait(50) end
    until entity or GetGameTimer() >= timeoutAt
    if not entity then
        notify('Không thể đồng bộ xe sát hạch. Phiên thi sẽ được server thu hồi.', 'error')
        return false
    end

    SetVehRadioStation(entity, 'OFF')
    SetVehicleRadioEnabled(entity, false)

    local displayConfig = data.examKind == 'motorcycle' and config.motorcyclePractical or config.practical
    practical = {
        token = data.token,
        examKind = data.examKind or 'car',
        netId = data.netId,
        vehicle = entity,
        route = data.route,
        checkpoint = 1,
        score = data.score or 100,
        violations = 0,
        spawn = data.spawn,
        deadlineAtMs = GetGameTimer() + (data.maximumSeconds or config.practical.maximumSeconds) * 1000,
        renderDistance = data.renderDistance or config.practical.routeRenderDistance,
        totalSections = data.totalSections or 9,
        checkpointPollMs = data.checkpointPollMs or config.practical.checkpointPollMs or 50,
        checkpointRequestCooldownMs = data.checkpointRequestCooldownMs
            or displayConfig.checkpointRequestCooldownMs or 350,
        accelerationMinimumKph = data.accelerationMinimumKph,
        seatbeltGate = data.seatbeltGate,
        seatbeltGatePassed = data.seatbeltGate == nil,
        progress = {},
        busy = false,
        nextCheckpointRequestAt = 0,
    }
    -- Reserve the panel's expected lower edge immediately so the first
    -- notification cannot appear behind it; NUI reports the exact edge next.
    setPracticalHudNotificationObstacle(410)
    setCheckpointBlip(currentCheckpoint())
    local firstCheckpoint = practical.route[1] or {}
    SendNUIMessage({
        action = 'practicalHud:show',
        data = {
            score = practical.score,
            timeText = '05:00',
            licenseClass = practical.examKind == 'motorcycle' and 'A1' or 'B2',
            section = practical.seatbeltGate and practical.seatbeltGate.section or firstCheckpoint.section or 1,
            totalSections = practical.totalSections,
            name = practical.seatbeltGate and practical.seatbeltGate.label
                or firstCheckpoint.sectionName or firstCheckpoint.label or 'Đi theo đường sát hạch',
            tag = practical.seatbeltGate and practical.seatbeltGate.tag
                or firstCheckpoint.sectionTag or 'THEO ĐƯỜNG',
            hint = practical.seatbeltGate and practical.seatbeltGate.hint
                or firstCheckpoint.sectionHint or 'Đi theo đường hướng dẫn và hoàn thành các mốc sát hạch.',
        },
    })
    if practical.seatbeltGate then
        notify('Hãy thắt dây an toàn trước khi khởi hành. Rời khu xuất phát khi chưa thắt dây sẽ bị loại ngay.', 'warning', 7500)
    else
        notify('Bài sát hạch A1 bắt đầu. Đi theo đường tím và không chạm vạch hoặc cọc tiêu.', 'inform', 6500)
    end

    CreateThread(function()
        local active = practical
        while practical == active do
            renderPracticalRoute()
            Wait(0)
        end
    end)

    CreateThread(function()
        local active = practical
        while practical == active do
            local checkpoint = currentCheckpoint()
            local vehicle = active.vehicle
            if not checkpoint or not DoesEntityExist(vehicle) then
                hideCheckpointInteraction()
                Wait(500)
            else
                local vehicleCoords = GetEntityCoords(vehicle)
                local checkpointCoords = vec3(checkpoint.x, checkpoint.y, checkpoint.z)
                local distance = distance2D(vehicleCoords, checkpointCoords)
                local markerRadius = checkpoint.radius or config.practical.checkpointRadius
                local speedKph = GetEntitySpeed(vehicle) * 3.6
                showCheckpointInteraction(checkpoint, speedKph)
                if active.seatbeltGate and not active.seatbeltGatePassed then
                    local buckled = isSeatbeltBuckled()
                    if active.lastSeatbeltSynced ~= buckled then
                        active.lastSeatbeltSynced = buckled
                        TriggerServerEvent('hc_drivingschool:server:syncSeatbelt', active.token, buckled)
                    end
                end
                local previousProbeCoords = active.previousCheckpointProbeCoords or vehicleCoords
                local sweptDistance = pointToSegmentDistance2D(
                    checkpointCoords,
                    previousProbeCoords,
                    vehicleCoords
                )
                active.previousCheckpointProbeCoords = vehicleCoords

                local callbackStage = checkpoint.kind == 'guide' or checkpoint.kind == 'speed_zone'
                local nowMs = GetGameTimer()
                if callbackStage
                    and math.min(distance, sweptDistance) <= math.max(1.0, markerRadius - 0.20)
                    and cache.seat == -1
                    and cache.vehicle == vehicle
                    and not active.busy
                    and nowMs >= (active.nextCheckpointRequestAt or 0)
                then
                    active.busy = true
                    active.nextCheckpointRequestAt = nowMs + active.checkpointRequestCooldownMs
                    local requestedCheckpoint = active.checkpoint
                    local response = lib.callback.await(
                        'hc_drivingschool:server:reachCheckpoint',
                        false,
                        active.token,
                        requestedCheckpoint
                    )
                    if practical ~= active then return end
                    active.busy = false

                    if type(response) ~= 'table' or response.ok ~= true then
                        local code = type(response) == 'table' and response.code or 'internal_error'
                        if code ~= 'checkpoint_distance'
                            and code ~= 'checkpoint_too_fast'
                            and code ~= 'checkpoint_order'
                            and code ~= 'checkpoint_managed'
                            and code ~= 'rate_limited'
                        then
                            notify(errorMessages[code] or 'Checkpoint không được chấp nhận.', 'error')
                        end
                    elseif response.code == 'checkpoint_accepted' then
                        if response.checkpoint and response.checkpoint > active.checkpoint then
                            active.checkpoint = response.checkpoint
                            active.progress = {}
                            hideCheckpointInteraction()
                            setCheckpointBlip(currentCheckpoint())
                        end
                        active.score = response.score or active.score
                        active.violations = response.violations or active.violations
                    end
                end
                Wait(active.checkpointPollMs)
            end
        end
    end)

    if practical.examKind == 'motorcycle' then
        CreateThread(function()
            local active = practical
            local coneModel = joaat('prop_roadcone02a')
            local touchingCone
            while practical == active do
                local checkpoint = currentCheckpoint()
                local section = checkpoint and checkpoint.section or 0
                local vehicle = active.vehicle
                local foundCone
                if section == 3 and DoesEntityExist(vehicle) then
                    local vehicleCoords = GetEntityCoords(vehicle)
                    local object = GetClosestObjectOfType(
                        vehicleCoords.x,
                        vehicleCoords.y,
                        vehicleCoords.z,
                        3.0,
                        coneModel,
                        false,
                        false,
                        false
                    )
                    if object ~= 0 and DoesEntityExist(object) and IsEntityTouchingEntity(vehicle, object) then
                        foundCone = object
                    end
                end
                if foundCone and foundCone ~= touchingCone then
                    touchingCone = foundCone
                    local coords = GetEntityCoords(foundCone)
                    TriggerServerEvent('hc_drivingschool:server:motorcycleConeCollision', active.token, {
                        x = coords.x,
                        y = coords.y,
                        z = coords.z,
                    })
                elseif not foundCone then
                    touchingCone = nil
                end
                Wait(section == 3 and 50 or 250)
            end
        end)
    end
    return true
end

RegisterNUICallback('ready', function(data, cb)
    nuiPage = type(data) == 'table' and data.page == 'dmv' and 'dmv' or 'bootstrap'
    cb({ ok = true })
    if nuiPage == 'bootstrap' then
        if menuOpen and openSnapshot then SendNUIMessage({ action = 'mount' }) end
        return
    end
    if not menuOpen or not openSnapshot then
        SendNUIMessage({ action = 'close' })
        return
    end
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(false)
    SendNUIMessage({ action = 'open', data = openSnapshot })
end)

RegisterNUICallback('practicalHudLayout', function(data, cb)
    cb({ ok = true })
    data = type(data) == 'table' and data or {}
    if practical and data.visible == true then
        local bottom = math.max(0, math.min(2160, tonumber(data.bottom) or 0))
        setPracticalHudNotificationObstacle(bottom > 0 and bottom or 410)
    else
        setPracticalHudNotificationObstacle(nil)
    end
end)

RegisterNUICallback('close', function(_, cb)
    cb({ ok = true })
    closeMenu()
end)

RegisterNUICallback('startTheory', function(_, cb)
    if not menuOpen then cb({ ok = false, code = 'invalid_exam_session' }) return end
    local response = lib.callback.await('hc_drivingschool:server:startTheory', false)
    cb(response or { ok = false, code = 'internal_error' })
end)

RegisterNUICallback('startMotorcycleTheory', function(_, cb)
    if not menuOpen then cb({ ok = false, code = 'invalid_exam_session' }) return end
    local response = lib.callback.await('hc_drivingschool:server:startMotorcycleTheory', false)
    cb(response or { ok = false, code = 'internal_error' })
end)

RegisterNUICallback('submitTheory', function(data, cb)
    if not menuOpen or type(data) ~= 'table' then cb({ ok = false, code = 'invalid_exam_session' }) return end
    local response = lib.callback.await(
        'hc_drivingschool:server:submitTheory',
        false,
        data.token,
        data.answers
    )
    cb(response or { ok = false, code = 'internal_error' })
end)

local function beginPracticalFromMenu(cb, serverCallback)
    if not menuOpen then cb({ ok = false, code = 'invalid_exam_session' }) return end
    if startTransitionActive then cb({ ok = false, code = 'player_busy' }) return end
    startTransitionActive = true
    local reopenMenuOnFailure = closeMenu(true)
    Wait(50)
    fadeScreenOutAndWait(config.practical.startFadeOutMs)

    local response = lib.callback.await(serverCallback, false)
    if type(response) ~= 'table' or response.ok ~= true or type(response.practical) ~= 'table' then
        startTransitionActive = false
        cb(response or { ok = false, code = 'internal_error' })
        fadeScreenInAndWait(config.practical.startFadeInMs or 1000)
        if reopenMenuOnFailure then openMenu() end
        return
    end
    cb({ ok = true, code = response.code })
    if not startPractical(response.practical) then
        TriggerServerEvent('hc_drivingschool:server:cancelExam', response.practical.token)
        startTransitionActive = false
        fadeScreenInAndWait(config.practical.startFadeInMs or 1000)
        Wait(250)
        if reopenMenuOnFailure then openMenu() end
        return
    end

    local vehicle = practical and practical.vehicle
    local seatDeadline = GetGameTimer() + 2500
    while vehicle
        and DoesEntityExist(vehicle)
        and GetPedInVehicleSeat(vehicle, -1) ~= cache.ped
        and GetGameTimer() < seatDeadline
    do
        Wait(0)
    end
    Wait(100)
    startTransitionActive = false
    DoScreenFadeIn(config.practical.startFadeInMs or 1000)
end

RegisterNUICallback('beginPractical', function(_, cb)
    beginPracticalFromMenu(cb, 'hc_drivingschool:server:beginPractical')
end)

RegisterNUICallback('beginMotorcyclePractical', function(_, cb)
    beginPracticalFromMenu(cb, 'hc_drivingschool:server:beginMotorcyclePractical')
end)

RegisterNUICallback('cancelTheory', function(data, cb)
    if not menuOpen or type(data) ~= 'table' then cb({ ok = false, code = 'invalid_exam_session' }) return end
    local response = lib.callback.await('hc_drivingschool:server:cancelTheory', false, data.token)
    cb(response or { ok = false, code = 'internal_error' })
end)

RegisterNUICallback('renewLicense', function(_, cb)
    if not menuOpen then cb({ ok = false, code = 'invalid_exam_session' }) return end
    local response = lib.callback.await('hc_drivingschool:server:renewLicense', false)
    cb(response or { ok = false, code = 'internal_error' })
end)

RegisterNUICallback('renewMotorcycleLicense', function(_, cb)
    if not menuOpen then cb({ ok = false, code = 'invalid_exam_session' }) return end
    local response = lib.callback.await('hc_drivingschool:server:renewMotorcycleLicense', false)
    cb(response or { ok = false, code = 'internal_error' })
end)

RegisterNUICallback('refresh', function(_, cb)
    if not menuOpen then cb({ ok = false, code = 'invalid_exam_session' }) return end
    local response = lib.callback.await('hc_drivingschool:server:getMenu', false)
    if type(response) == 'table' and response.ok == true then openSnapshot = response.data end
    cb(response or { ok = false, code = 'internal_error' })
end)

RegisterNetEvent('hc_drivingschool:client:checkpointAdvanced', function(data)
    if not practical or type(data) ~= 'table' or type(data.checkpoint) ~= 'number' then return end
    local previous = currentCheckpoint()
    if data.checkpoint <= practical.checkpoint then return end
    practical.checkpoint = data.checkpoint
    practical.score = data.score or practical.score
    practical.violations = data.violations or practical.violations
    practical.progress = {}
    hideCheckpointInteraction()
    setCheckpointBlip(currentCheckpoint())
    if previous and previous.kind ~= 'guide' then
        notify(('Hoàn thành: %s · còn %d điểm'):format(previous.label or 'bài sát hạch', practical.score), 'success', 3000)
    end
end)

RegisterNetEvent('hc_drivingschool:client:stageProgress', function(data)
    if not practical or type(data) ~= 'table' or data.checkpoint ~= practical.checkpoint then return end
    practical.progress = data
    practical.score = data.score or practical.score
    practical.violations = data.violations or practical.violations
end)

RegisterNetEvent('hc_drivingschool:client:seatbeltGatePassed', function()
    if not practical then return end
    practical.seatbeltGatePassed = true
    hideCheckpointInteraction()
    notify('Đã xác nhận dây an toàn. Tiếp tục đi theo đường hướng dẫn.', 'success', 3500)
end)

RegisterNetEvent('hc_drivingschool:client:violation', function(data)
    if not practical or type(data) ~= 'table' then return end
    practical.score = data.score or practical.score
    practical.violations = data.violations or practical.violations
    notify(('%s · lỗi %d · còn %d điểm'):format(
        violationMessages[data.code] or 'Vi phạm bài thi',
        practical.violations,
        practical.score
    ), 'error', 4200)
end)

RegisterNetEvent('hc_drivingschool:client:endTransition', function(data)
    if not practical or type(data) ~= 'table' or data.token ~= practical.token then return end
    if practical.endTransitionActive then return end
    practical.endTransitionActive = true
    local token = practical.token
    local fadeOutMs = math.max(0, math.min(2000, math.floor(tonumber(data.fadeOutMs) or 350)))

    CreateThread(function()
        fadeScreenOutAndWait(fadeOutMs)
        TriggerServerEvent('hc_drivingschool:server:endTransitionReady', token)
    end)
end)

RegisterNetEvent('hc_drivingschool:client:examEnded', function(data)
    if not practical then return end
    data = type(data) == 'table' and data or {}
    local endTransitionActive = practical.endTransitionActive == true or tonumber(data.fadeInMs) ~= nil
    local fadeInMs = math.max(0, math.min(3000, math.floor(tonumber(data.fadeInMs) or 1000)))
    clearPractical()
    if endTransitionActive then
        local destination = config.practical.returnCoords
        local deadline = GetGameTimer() + 1200
        while distance2D(GetEntityCoords(cache.ped), destination) > 4.0 and GetGameTimer() < deadline do Wait(0) end
        Wait(100)
        DoScreenFadeIn(fadeInMs)
    end
    if data.ok == true and (data.code == 'license_issued' or data.code == 'motorcycle_license_issued') then
        local license = data.license or {}
        local licenseName = data.code == 'motorcycle_license_issued' and 'bằng A1' or 'bằng B2'
        notify(('Đạt %d điểm. Đã cấp %s số %s, hiệu lực đến %s.'):format(
            data.score or 0,
            licenseName,
            license.serial or '—',
            license.expiresDate or '—'
        ), 'success', 8000)
        return
    end
    local message = endMessages[data.code] or errorMessages[data.code]
    notify(('%s Điểm cuối: %d.'):format(message or 'Bài thi thực hành đã kết thúc.', data.score or 0), 'error', 7000)
end)

RegisterNetEvent('hc_drivingschool:client:trafficLightState', function(key, state)
    if type(key) ~= 'string' or not config.practical.trafficLights[key] then return end
    applyTrafficLightState(key, state)
end)

RegisterNetEvent('hc_drivingschool:client:trafficLightSnapshot', function(states)
    states = type(states) == 'table' and states or {}
    for key in pairs(config.practical.trafficLights or {}) do
        applyTrafficLightState(key, states[key] or TRAFFIC_LIGHT_NONE)
    end
end)

local function createOfficeBlip()
    local blipConfig = config.office.blip
    if not blipConfig.enabled or officeBlip then return end
    officeBlip = AddBlipForCoord(config.office.coords.x, config.office.coords.y, config.office.coords.z)
    SetBlipSprite(officeBlip, blipConfig.sprite)
    SetBlipColour(officeBlip, blipConfig.colour)
    SetBlipScale(officeBlip, blipConfig.scale)
    SetBlipAsShortRange(officeBlip, blipConfig.shortRange ~= false)
    setBlipName(officeBlip, blipConfig.label)
end

local function hideOfficeTextUi()
    if officeTextUiVisible then
        lib.hideTextUI()
        officeTextUiVisible = false
    end
end

local function createOfficePoint()
    if officePoint then return end
    local targetConfig = config.office.target or {}
    local prompt = ('[E] %s'):format(targetConfig.label or 'Đăng ký sát hạch lái xe')
    officePoint = lib.points.new({
        coords = config.office.coords,
        distance = targetConfig.distance or 2.0,
        nearby = function()
            if menuOpen or practical then
                hideOfficeTextUi()
                return
            end
            if not officeTextUiVisible then
                lib.showTextUI(prompt, {
                    icon = targetConfig.icon or 'fa-solid fa-id-card',
                })
                officeTextUiVisible = true
            end
            if IsControlJustReleased(0, 38) then
                hideOfficeTextUi()
                openMenu()
            end
        end,
        onExit = function()
            hideOfficeTextUi()
        end,
    })
end

local function spawnOfficePed()
    if officePed and DoesEntityExist(officePed) then return end
    local pedConfig = config.office.ped
    local model = joaat(pedConfig.model)
    lib.requestModel(model, 10000)
    officePed = CreatePed(0, model, pedConfig.coords.x, pedConfig.coords.y, pedConfig.coords.z, pedConfig.coords.w, false, false)
    SetModelAsNoLongerNeeded(model)
    FreezeEntityPosition(officePed, true)
    SetEntityInvincible(officePed, true)
    SetBlockingOfNonTemporaryEvents(officePed, true)
    TaskStartScenarioInPlace(officePed, pedConfig.scenario, 0, true)
end

local function spawnWorld()
    createOfficeBlip()
    spawnOfficePed()
    createOfficePoint()
end

local function clearWorld()
    hideOfficeTextUi()
    if officePoint then
        officePoint:remove()
        officePoint = nil
    end
    if officePed then
        if DoesEntityExist(officePed) then DeletePed(officePed) end
        officePed = nil
    end
    if officeBlip and DoesBlipExist(officeBlip) then RemoveBlip(officeBlip) end
    officeBlip = nil
end

RegisterCommand(config.command, function()
    if #(GetEntityCoords(cache.ped) - config.office.coords) > config.office.serverDistance then
        notify('Hãy đến Trung tâm sát hạch lái xe tại LSIA.', 'error')
        return
    end
    openMenu()
end, false)

CreateThread(spawnWorld)

CreateThread(function()
    Wait(1000)
    TriggerServerEvent('hc_drivingschool:server:requestTrafficLightStates')
    while true do
        local waitMs = 750
        local ped = cache.ped
        local playerCoords = ped and ped > 0 and DoesEntityExist(ped) and GetEntityCoords(ped) or nil
        for key, state in pairs(trafficLightStates) do
            local definition = config.practical.trafficLights[key]
            if definition and playerCoords and #(playerCoords - definition.coords) <= 120.0 then
                -- YMAP traffic lights can be put back into their ambient cycle by the game.
                -- Keep the active exam colour pinned every frame while the object is nearby.
                applyTrafficLightState(key, state, false)
                waitMs = 0
            end
        end
        Wait(waitMs)
    end
end)

AddEventHandler('QBCore:Client:OnPlayerLoaded', function()
    spawnWorld()
    TriggerServerEvent('hc_drivingschool:server:requestTrafficLightStates')
end)

AddEventHandler('QBCore:Client:OnPlayerUnload', function()
    local wasTransitioning = startTransitionActive or (practical and practical.endTransitionActive)
    startTransitionActive = false
    closeMenu()
    clearPractical()
    if wasTransitioning and (IsScreenFadedOut() or IsScreenFadingOut()) then DoScreenFadeIn(0) end
    resetLocalTrafficLights()
    clearWorld()
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    local wasTransitioning = startTransitionActive or (practical and practical.endTransitionActive)
    startTransitionActive = false
    closeMenu()
    clearPractical()
    if wasTransitioning and (IsScreenFadedOut() or IsScreenFadingOut()) then DoScreenFadeIn(0) end
    resetLocalTrafficLights()
    clearWorld()
end)
