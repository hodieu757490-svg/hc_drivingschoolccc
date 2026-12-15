local course = {}

local function x(point)
    return tonumber(point and point.x) or 0.0
end

local function y(point)
    return tonumber(point and point.y) or 0.0
end

local function orientation(a, b, c)
    return (x(b) - x(a)) * (y(c) - y(a)) - (y(b) - y(a)) * (x(c) - x(a))
end

local function onSegment(a, point, b)
    local epsilon = 0.001
    return x(point) <= math.max(x(a), x(b)) + epsilon
        and x(point) >= math.min(x(a), x(b)) - epsilon
        and y(point) <= math.max(y(a), y(b)) + epsilon
        and y(point) >= math.min(y(a), y(b)) - epsilon
end

function course.distance2D(a, b)
    local dx = x(a) - x(b)
    local dy = y(a) - y(b)
    return math.sqrt(dx * dx + dy * dy)
end

function course.pointToSegmentDistance2D(point, segmentStart, segmentEnd)
    local startX, startY = x(segmentStart), y(segmentStart)
    local deltaX = x(segmentEnd) - startX
    local deltaY = y(segmentEnd) - startY
    local lengthSquared = deltaX * deltaX + deltaY * deltaY
    if lengthSquared <= 0.000001 then return course.distance2D(point, segmentStart) end

    local projection = ((x(point) - startX) * deltaX + (y(point) - startY) * deltaY) / lengthSquared
    projection = math.max(0.0, math.min(1.0, projection))
    local closest = {
        x = startX + deltaX * projection,
        y = startY + deltaY * projection,
    }
    return course.distance2D(point, closest)
end

function course.pointInPolygon(point, vertices)
    if type(vertices) ~= 'table' or #vertices < 3 then return false end
    local inside = false
    local j = #vertices
    local px, py = x(point), y(point)

    for i = 1, #vertices do
        local ix, iy = x(vertices[i]), y(vertices[i])
        local jx, jy = x(vertices[j]), y(vertices[j])
        local intersects = ((iy > py) ~= (jy > py))
            and (px < (jx - ix) * (py - iy) / ((jy - iy) ~= 0 and (jy - iy) or 0.000001) + ix)
        if intersects then inside = not inside end
        j = i
    end

    return inside
end

function course.orientedBoxInPolygon(center, headingDegrees, halfLength, halfWidth, vertices)
    halfLength = tonumber(halfLength) or 0.0
    halfWidth = tonumber(halfWidth) or 0.0
    if not center or halfLength <= 0.0 or halfWidth <= 0.0 then return false end

    local heading = math.rad(tonumber(headingDegrees) or 0.0)
    local forwardX, forwardY = -math.sin(heading), math.cos(heading)
    local rightX, rightY = math.cos(heading), math.sin(heading)
    local corners = {
        { x = x(center) + forwardX * halfLength + rightX * halfWidth, y = y(center) + forwardY * halfLength + rightY * halfWidth },
        { x = x(center) + forwardX * halfLength - rightX * halfWidth, y = y(center) + forwardY * halfLength - rightY * halfWidth },
        { x = x(center) - forwardX * halfLength - rightX * halfWidth, y = y(center) - forwardY * halfLength - rightY * halfWidth },
        { x = x(center) - forwardX * halfLength + rightX * halfWidth, y = y(center) - forwardY * halfLength + rightY * halfWidth },
    }

    for i = 1, #corners do
        if not course.pointInPolygon(corners[i], vertices) then return false end
    end
    return true
end


function course.segmentsIntersect(a, b, c, d)
    if not a or not b or not c or not d then return false end
    local epsilon = 0.001
    local o1 = orientation(a, b, c)
    local o2 = orientation(a, b, d)
    local o3 = orientation(c, d, a)
    local o4 = orientation(c, d, b)

    if ((o1 > epsilon and o2 < -epsilon) or (o1 < -epsilon and o2 > epsilon))
        and ((o3 > epsilon and o4 < -epsilon) or (o3 < -epsilon and o4 > epsilon))
    then
        return true
    end
    if math.abs(o1) <= epsilon and onSegment(a, c, b) then return true end
    if math.abs(o2) <= epsilon and onSegment(a, d, b) then return true end
    if math.abs(o3) <= epsilon and onSegment(c, a, d) then return true end
    if math.abs(o4) <= epsilon and onSegment(c, b, d) then return true end
    return false
end

function course.segmentsDistance2D(a, b, c, d, maximumDistance)
    if not a or not b or not c or not d then return math.huge end

    maximumDistance = math.max(0.0, tonumber(maximumDistance) or 0.0)
    if math.max(x(a), x(b)) + maximumDistance < math.min(x(c), x(d))
        or math.max(x(c), x(d)) + maximumDistance < math.min(x(a), x(b))
        or math.max(y(a), y(b)) + maximumDistance < math.min(y(c), y(d))
        or math.max(y(c), y(d)) + maximumDistance < math.min(y(a), y(b))
    then
        return math.huge
    end

    if course.segmentsIntersect(a, b, c, d) then return 0.0 end
    return math.min(
        course.pointToSegmentDistance2D(a, c, d),
        course.pointToSegmentDistance2D(b, c, d),
        course.pointToSegmentDistance2D(c, a, b),
        course.pointToSegmentDistance2D(d, a, b)
    )
end

function course.vehicleWheelPoints(center, headingDegrees, frontOffset, rearOffset, halfTrack)
    if not center then return {} end
    local heading = math.rad(tonumber(headingDegrees) or 0.0)
    local forwardX, forwardY = -math.sin(heading), math.cos(heading)
    local rightX, rightY = math.cos(heading), math.sin(heading)
    frontOffset = tonumber(frontOffset) or 0.0
    rearOffset = tonumber(rearOffset) or 0.0
    halfTrack = math.max(0.0, tonumber(halfTrack) or 0.0)

    local function wheel(longitudinal, lateral)
        return {
            x = x(center) + forwardX * longitudinal + rightX * lateral,
            y = y(center) + forwardY * longitudinal + rightY * lateral,
        }
    end

    return {
        wheel(frontOffset, halfTrack),
        wheel(frontOffset, -halfTrack),
        wheel(rearOffset, halfTrack),
        wheel(rearOffset, -halfTrack),
    }
end

function course.sweptWheelsTouchPolyline(previousWheels, currentWheels, centerline, contactDistance, breakAfter)
    if type(currentWheels) ~= 'table'
        or type(centerline) ~= 'table'
        or #currentWheels == 0
        or #centerline < 2
    then
        return false
    end

    contactDistance = math.max(0.0, tonumber(contactDistance) or 0.0)
    for wheelIndex = 1, #currentWheels do
        local current = currentWheels[wheelIndex]
        local previous = type(previousWheels) == 'table' and previousWheels[wheelIndex] or current
        previous = previous or current
        for pointIndex = 1, #centerline - 1 do
            if not (type(breakAfter) == 'table' and breakAfter[pointIndex])
                and course.segmentsDistance2D(
                previous,
                current,
                centerline[pointIndex],
                centerline[pointIndex + 1],
                contactDistance
            ) <= contactDistance then
                return true
            end
        end
    end
    return false
end

return course
