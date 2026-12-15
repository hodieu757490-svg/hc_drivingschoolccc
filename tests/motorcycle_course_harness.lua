package.path = './?.lua;./?/init.lua;' .. package.path

function vec3(x, y, z)
    return { x = x, y = y, z = z }
end

function vec4(x, y, z, w)
    return { x = x, y = y, z = z, w = w, xyz = vec3(x, y, z) }
end

local config = require 'config.shared'
local practical = config.motorcyclePractical
local route = practical.route

assert(practical.examKind == 'motorcycle', 'A1 exam kind changed')
assert(practical.vehicleModel == 'faggio', 'A1 exam vehicle changed')
assert(practical.spawn.x == -535.167 and practical.spawn.y == -2142.25
    and practical.spawn.z == 5.09987 and practical.spawn.w == 30.0,
    'A1 Faggio spawn coordinate changed')
assert(config.motorcycleLicense.practicalFee == 5000 and config.motorcycleLicense.renewalFee == 3000,
    'A1 practical or renewal fee changed')
assert(practical.maximumSeconds == 300, 'A1 exam must be limited to five minutes')
assert(practical.maximumScore == 100 and practical.passingScore == 80, 'A1 score contract changed')
assert(practical.accelerationMinimumKph == 40.0, 'A1 speed test must require 40 km/h')
assert(#practical.sections == 4, 'A1 must retain four ordered sections')
assert(#route == 114, 'A1 route point count changed')
assert(#practical.laneMarkings == 16, 'A1 must retain all sixteen measured lane markings')

local expectedSections = { 1, 2, 3, 4 }
local previousSection = 1
for index = 1, #route do
    local section = route[index].section
    assert(section and expectedSections[section] == section, ('route %d has an invalid section'):format(index))
    assert(section >= previousSection, ('route %d goes backwards to an earlier section'):format(index))
    previousSection = section
end

local linePointCounts = { 21, 25, 25, 25, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2 }
for index = 1, #practical.laneMarkings do
    local marking = practical.laneMarkings[index]
    assert(marking.id == ('motorcycle_line_%d'):format(index), ('line %d id changed'):format(index))
    assert(marking.section == (index <= 4 and 1 or index <= 6 and 2 or index <= 14 and 3 or 4),
        ('line %d section changed'):format(index))
    assert(#marking.centerline == linePointCounts[index], ('line %d point count changed'):format(index))
end

assert(practical.laneMarkings[1].centerline[1].x == -547.691, 'line 1 start coordinate changed')
assert(practical.laneMarkings[1].breakAfter[2] == true and practical.laneMarkings[1].breakAfter[19] == true,
    'line 1 disconnected measured strokes must not be joined by penalty chords')
assert(practical.laneMarkings[4].centerline[25].x == -555.586, 'line 4 closure coordinate changed')
assert(practical.laneMarkings[16].centerline[2].y == -2102.84, 'line 16 end coordinate changed')

local speedStage
local finishStage
for index = 1, #route do
    if route[index].kind == 'speed_zone' then speedStage = route[index] end
    if route[index].kind == 'finish' then finishStage = route[index] end
end
assert(speedStage and #speedStage.zone == 4 and speedStage.section == 2, 'A1 speed zone is incomplete')
assert(finishStage and #finishStage.line == 2 and finishStage.section == 4, 'A1 finish line is incomplete')
assert(finishStage.line[1].x == -588.708 and finishStage.line[2].x == -592.380,
    'A1 measured finish line changed')
assert(practical.coneObstacle.model == 'prop_roadcone02a' and practical.coneObstacle.penalty == 5,
    'A1 cone penalty contract changed')

print('hc_drivingschool_MOTORCYCLE_COURSE_OK')
