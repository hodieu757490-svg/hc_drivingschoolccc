package.path = './?.lua;./?/init.lua;' .. package.path

function vec3(x, y, z)
    return { x = x, y = y, z = z }
end

function vec4(x, y, z, w)
    return { x = x, y = y, z = z, w = w, xyz = vec3(x, y, z) }
end

local config = require 'config.shared'
local course = require 'server.course'
local practical = config.motorcyclePractical
local route = practical.route
local offsets = practical.wheelOffsets
local contacts = {}

local function headingBetween(first, second)
    local deltaX, deltaY = second.coords.x - first.coords.x, second.coords.y - first.coords.y
    return math.deg(math.atan(-deltaX, deltaY))
end

for routeIndex = 1, #route - 1 do
    local current, following = route[routeIndex], route[routeIndex + 1]
    if current.section == following.section then
        local heading = headingBetween(current, following)
        local currentWheels = course.vehicleWheelPoints(
            current.coords,
            heading,
            offsets.front,
            offsets.rear,
            offsets.halfTrack
        )
        local followingWheels = course.vehicleWheelPoints(
            following.coords,
            heading,
            offsets.front,
            offsets.rear,
            offsets.halfTrack
        )
        for lineIndex = 1, #practical.laneMarkings do
            local marking = practical.laneMarkings[lineIndex]
            if marking.section == current.section then
                local contactDistance = practical.laneMarkingWidth * 0.5
                    + practical.laneMarkingWheelHalfWidth
                for wheelIndex = 1, #currentWheels do
                    for pointIndex = 1, #marking.centerline - 1 do
                        local distance = math.huge
                        if not (type(marking.breakAfter) == 'table' and marking.breakAfter[pointIndex]) then
                            distance = course.segmentsDistance2D(
                                currentWheels[wheelIndex],
                                followingWheels[wheelIndex],
                                marking.centerline[pointIndex],
                                marking.centerline[pointIndex + 1],
                                contactDistance
                            )
                        end
                        if distance <= contactDistance then
                            contacts[#contacts + 1] = ('route %d -> %d touches %s segment %d (%.3fm)'):format(
                                routeIndex,
                                routeIndex + 1,
                                marking.id,
                                pointIndex,
                                distance
                            )
                            break
                        end
                    end
                    if contacts[#contacts]
                        and contacts[#contacts]:find(('route %d -> %d '):format(routeIndex, routeIndex + 1), 1, true)
                    then
                        break
                    end
                end
            end
        end
    end
end

if #contacts > 0 then
    error(('planned A1 route produces %d false line contacts:\n%s'):format(#contacts, table.concat(contacts, '\n')))
end

print('hc_drivingschool_MOTORCYCLE_ROUTE_CLEARANCE_OK')
