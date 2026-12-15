package.path = './?.lua;./?/init.lua;' .. package.path

function vec3(x, y, z)
    return { x = x, y = y, z = z }
end

function vec4(x, y, z, w)
    return { x = x, y = y, z = z, w = w, xyz = vec3(x, y, z) }
end

local course = require 'server.course'
local config = require 'config.shared'
local practical = config.practical
local route = practical.route

local function point(x, y)
    return { x = x, y = y }
end

local function assertInside(label, candidate, polygon)
    assert(course.pointInPolygon(candidate, polygon), label .. ' must be inside its polygon')
end

assert(#route == 89, 'full practical route must contain 89 ordered stages')
assert(#practical.laneMarkings == 6, 'six trial lane-marking centerlines must remain configured')
assert(practical.laneMarkingWidth == 0.10, 'lane-marking width must match the measured 0.1m paint')
assert(#practical.laneMarkings[1].centerline == 12, 'line 1 centerline changed')
assert(#practical.laneMarkings[2].centerline == 32, 'line 2 centerline changed')
assert(#practical.laneMarkings[3].centerline == 10, 'line 3 centerline changed')
assert(#practical.laneMarkings[4].centerline == 11, 'line 4 centerline changed')
assert(#practical.laneMarkings[5].centerline == 2, 'line 5 centerline changed')
assert(#practical.laneMarkings[6].centerline == 7, 'line 6 centerline changed')
assert(#practical.curbs == 7, 'seven measured curb centerlines must remain configured')
assert(practical.curbWidth == 0.35, 'curb width must match the measured 0.35m edge')
local curbPointCounts = { 4, 92, 35, 46, 73, 46, 51 }
for curbIndex = 1, #curbPointCounts do
    assert(#practical.curbs[curbIndex].centerline == curbPointCounts[curbIndex],
        ('curb %d centerline changed'):format(curbIndex))
end
assert(practical.curbs[1].centerline[1].x ~= practical.curbs[1].centerline[4].x
    or practical.curbs[1].centerline[1].y ~= practical.curbs[1].centerline[4].y,
    'curb 1 must remain an open four-point line')
assert(route[5].kind == 'hold_zone', 'five-second hold stage index changed')
assert(route[13].kind == 'line_stop' and route[25].kind == 'line_stop' and route[64].kind == 'line_stop',
    'mandatory line-stop stage indexes changed')
assert(route[49].kind == 'parking' and route[78].kind == 'parking', 'parking stage indexes changed')
assert(route[68].kind == 'speed_zone', 'speed-zone stage index changed')
assert(route[89].kind == 'finish', 'finish stage index changed')

assertInside('Prairie spawn', practical.spawn, practical.seatbeltGate.zone)

assertInside('five-second stop target', route[5].coords, route[5].zone)
assert(course.orientedBoxInPolygon(
    route[5].coords,
    320.0,
    practical.parkingVehicleHalfLength,
    practical.parkingVehicleHalfWidth,
    route[5].zone
), 'five-second hill stop must fit the full Prairie footprint')

assertInside('vertical parking target', route[49].coords, route[49].zone)
assert(route[49].durationSeconds == practical.parkingHoldSeconds, 'vertical parking hold duration changed')
assert(course.orientedBoxInPolygon(
    route[49].coords,
    140.0,
    practical.parkingVehicleHalfLength,
    practical.parkingVehicleHalfWidth,
    route[49].zone
), 'vertical parking must fit the full Prairie footprint')

local speedZone = route[68].zone
assertInside('speed-zone midpoint', point(-623.98, -2136.73), speedZone)
assert(not course.segmentsIntersect(speedZone[1], speedZone[2], speedZone[3], speedZone[4]),
    'speed-zone short edges must not cross')
assert(not course.segmentsIntersect(speedZone[2], speedZone[3], speedZone[4], speedZone[1]),
    'speed-zone long edges must not cross')

assertInside('horizontal parking target', route[78].coords, route[78].zone)
assert(route[78].durationSeconds == practical.parkingHoldSeconds, 'horizontal parking hold duration changed')
assert(course.orientedBoxInPolygon(
    route[78].coords,
    140.0,
    practical.parkingVehicleHalfLength,
    practical.parkingVehicleHalfWidth,
    route[78].zone
), 'horizontal parking must fit the full Prairie footprint')

local lineStops = {
    {
        previous = point(-547.97, -2148.01),
        target = point(-554.25, -2142.86),
        next = point(-562.70, -2136.81),
        line = route[13].line,
    },
    {
        previous = point(-591.08, -2177.32),
        target = point(-598.15, -2171.40),
        next = point(-616.68, -2156.23),
        line = route[25].line,
    },
    {
        previous = point(-577.86, -2123.66),
        target = point(-582.73, -2119.09),
        next = point(-591.04, -2111.99),
        line = route[64].line,
    },
}

for index, stage in ipairs(lineStops) do
    assert(not course.segmentsIntersect(stage.previous, stage.target, stage.line[1], stage.line[2]),
        ('stop %d approach must remain before the line'):format(index))
    assert(course.segmentsIntersect(stage.target, stage.next, stage.line[1], stage.line[2]),
        ('stop %d exit must cross the line after the timer completes'):format(index))
end

assert(course.segmentsIntersect(
    point(-619.59, -2209.04),
    point(-611.40, -2215.92),
    route[89].line[1],
    route[89].line[2]
), 'final route segment must cross the finish line')

local wheelsAtHeadingZero = course.vehicleWheelPoints(point(10.0, 20.0), 0.0, 1.30, -1.25, 0.75)
assert(#wheelsAtHeadingZero == 4, 'Prairie wheel footprint must expose all four wheels')
assert(math.abs(wheelsAtHeadingZero[1].x - 10.75) < 0.001
    and math.abs(wheelsAtHeadingZero[1].y - 21.30) < 0.001,
    'front-right Prairie wheel transform is incorrect')
assert(math.abs(wheelsAtHeadingZero[4].x - 9.25) < 0.001
    and math.abs(wheelsAtHeadingZero[4].y - 18.75) < 0.001,
    'rear-left Prairie wheel transform is incorrect')

assert(course.sweptWheelsTouchPolyline(
    { point(-0.50, 0.0) },
    { point(0.50, 0.0) },
    { point(0.0, -1.0), point(0.0, 1.0) },
    0.16
), 'swept wheel path must detect a narrow line crossed between server ticks')
assert(not course.sweptWheelsTouchPolyline(
    { point(-0.50, 0.50) },
    { point(0.50, 0.50) },
    { point(-1.0, 0.0), point(1.0, 0.0) },
    0.16
), 'wheel path outside the tyre-plus-paint threshold must remain clear')

print('hc_drivingschool_COURSE_OK')
