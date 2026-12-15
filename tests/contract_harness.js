const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..');
const resourcesRoot = path.resolve(root, '..', '..');
const read = relative => fs.readFileSync(path.join(root, relative), 'utf8');
const assert = (condition, message) => { if (!condition) throw new Error(message); };

const manifest = read('fxmanifest.lua');
const shared = read('config/shared.lua');
const serverQuestions = read('config/server.lua');
const server = read('server/main.lua');
const domain = read('server/domain.lua');
const course = read('server/course.lua');
const storage = read('server/storage.lua');
const client = read('client/main.lua');
const web = read('web/app.js');
const html = read('web/index.html');
const styles = read('web/styles.css');
const police = fs.readFileSync(path.join(resourcesRoot, '[qbx]', 'qbx_police', 'server', 'commands.lua'), 'utf8');
const pauseServer = fs.readFileSync(path.join(resourcesRoot, '[prp]', 'prp_pausemenu', 'server', 'main.lua'), 'utf8');
const pauseBridge = fs.readFileSync(path.join(resourcesRoot, '[prp]', 'prp_pausemenu', 'web', 'v4-bridge.js'), 'utf8');
const seatbelt = fs.readFileSync(path.join(resourcesRoot, '[prp]', 'prp_seatbelt', 'client', 'main.lua'), 'utf8');

assert(manifest.includes("'prp_tungao_thilaixe'"), 'gameplay resource must depend on the streamed exam map');
assert(manifest.includes("'prp_seatbelt'"), 'driving exam must wait for the replicated seatbelt resource');
assert(manifest.includes("'@oxmysql/lib/MySQL.lua'"), 'oxmysql must load before the license authority');
assert(manifest.includes("'web/assets/icons/*.png'") && manifest.includes("'web/assets/fonts/*.woff2'"), 'export UI assets must be packaged');
assert(shared.includes("coords = vec4(-612.95, -2220.55, 5.01, 228.21)"), 'exam NPC coordinate changed');
assert(shared.includes("vehicleModel = 'prairie'"), 'practical vehicle must be Prairie');
assert(shared.includes("spawn = vec4(-604.26, -2200.64, 4.66, 229.59)"), 'Prairie spawn coordinate changed');
assert(shared.includes("returnCoords = vec4(-611.46, -2221.46, 5.01, 49.69)"), 'exam return coordinate changed');
assert(shared.includes('maximumSeconds = 5 * 60'), 'practical exam must be limited to five minutes');
assert(shared.includes('maximumScore = 100') && shared.includes('passingScore = 80'), '100/80 score contract changed');
assert(shared.includes('standardPenalty = 5') && shared.includes('parkingPenaltySeconds = 10'), 'five-point repeated penalty contract changed');
assert(shared.includes('parkingHoldSeconds = 5') && shared.includes('parkingVehicleHalfLength = 2.25') && shared.includes('parkingVehicleHalfWidth = 0.95'), 'five-second full-vehicle parking contract changed');
assert(shared.includes('startFadeOutMs = 350') && shared.includes('startFadeInMs = 1000'), 'smooth vehicle pickup transition timing changed');
assert(shared.includes('routeRenderDistance = 20.0'), 'route must fade out at 20 metres');
assert(shared.includes('checkpointPollMs = 50') && client.includes('Wait(active.checkpointPollMs)'), 'checkpoint polling must not run at display-frame frequency');
assert(shared.includes('routePreviewCheckpoints = 5'), 'route preview must be limited to five upcoming checkpoints');
assert(shared.includes('routeRibbonWidth = 0.55') && shared.includes('routeHeightOffset = 0.18'), 'route ribbon visibility contract changed');
assert(shared.includes('routeMeshSegmentLength = 3.50'), 'route mesh must not be subdivided into excessive per-frame draw calls');
assert(shared.includes('routeStartAheadMeters = 2.25'), 'route must begin at the front of the exam vehicle instead of trailing behind it');
assert((shared.match(/zone = polygon\(/g) || []).length === 6, 'all five B2 frames and the measured A1 speed frame must use their exact supplied vertices');
assert(!shared.includes('expandedPolygon'), 'measured acceleration corridor must not be expanded beyond its supplied vertices');
assert(shared.includes('theoryFee = 2000'), 'theory fee must be $2,000');
assert(shared.includes('practicalFee = 5000'), 'practical fee must be $5,000');
assert(shared.includes('renewalFee = 3000'), '30-day renewal fee must be $3,000');
assert(shared.includes("class = 'B2'"), 'car license class must be B2');
assert(shared.includes('durationDays = 30'), 'license duration must be 30 days');
assert(shared.includes('questionCount = 20') && shared.includes('passCount = 16'), 'theory must use the 16/20 rule');
assert((shared.match(/number = [2-9], first =/g) || []).length === 8, 'nine-stage practical guidance map is incomplete');
assert((shared.match(/\bguide\(-/g) || []).length >= 75, 'full mapped practical route is incomplete');
assert((shared.match(/kind = 'line_stop'/g) || []).length === 3, 'all three mandatory line-stop tests are required');
assert(shared.includes("guide(-616.29, -2178.48, 4.66, 'Căn hướng vào khung ghép ngang')"), 'horizontal-parking approach waypoint is missing');
[
  "model = 'prop_traffic_01a'",
  "coords = vec3(-558.316956, -2136.08276, 5.28459454)",
  "model = 'prop_traffic_03a'",
  "coords = vec3(-598.9364, -2167.145, 5.28843)",
  "model = 'prop_traffic_rail_1a'",
  "coords = vec3(-585.7998, -2113.18677, 5.344306)",
  "trafficLight = 'pedestrian'",
  "trafficLight = 'road'",
  "trafficLight = 'railroad'",
].forEach(contract => assert(shared.includes(contract), `missing YMAP traffic-light contract: ${contract}`));
assert((shared.match(/kind = 'parking'/g) || []).length === 2, 'both parking tests are required');
assert(shared.includes("kind = 'speed_zone'") && shared.includes('accelerationMinimumKph = 60.0'), '60 km/h acceleration test is missing');
assert(shared.includes("kind = 'finish'") && shared.includes('vec3(-608.508, -2212.28, 5.09732)') && shared.includes('vec3(-612.506, -2217.05, 5.09732)'), 'measured finish line is missing');
[
  'vec3(-605.458, -2197.47, 5.09509)', 'vec3(-600.442, -2201.66, 5.09509)',
  'vec3(-602.694, -2204.35, 5.09509)', 'vec3(-607.719, -2200.16, 5.09509)',
  'vec3(-577.640, -2192.65, 5.17411)', 'vec3(-572.838, -2186.93, 6.31457)',
  'vec3(-570.248, -2189.10, 6.31457)', 'vec3(-575.050, -2194.83, 5.17411)',
  'vec3(-555.952, -2139.40, 5.09732)', 'vec3(-560.333, -2144.62, 5.09732)',
  'vec3(-599.585, -2167.69, 5.09732)', 'vec3(-604.966, -2174.11, 5.09732)',
  'vec3(-625.267, -2163.52, 5.08973)', 'vec3(-628.771, -2167.69, 5.08973)',
  'vec3(-631.329, -2165.54, 5.08973)', 'vec3(-627.825, -2161.37, 5.08973)',
  'vec3(-584.913, -2114.94, 5.19838)', 'vec3(-589.465, -2120.34, 5.21840)',
  'vec3(-607.009, -2113.91, 5.08971)', 'vec3(-604.419, -2116.09, 5.08972)',
  'vec3(-641.239, -2159.97, 5.08972)', 'vec3(-643.829, -2157.79, 5.08971)',
  'vec3(-611.960, -2177.52, 5.08972)', 'vec3(-609.607, -2179.50, 5.08972)',
  'vec3(-613.666, -2184.33, 5.08972)', 'vec3(-616.020, -2182.36, 5.08972)',
].forEach(contract => assert(shared.includes(contract), `missing measured exam geometry: ${contract}`));
assert(!shared.includes('answer ='), 'correct theory answers must not be in shared config');
assert((serverQuestions.match(/answer =/g) || []).length === 20, 'server question bank must contain 20 questions');
assert((serverQuestions.match(/critical = true/g) || []).length === 4, 'four critical theory questions are required');

[
  "GetPedInVehicleSeat(vehicle, -1) ~= ped",
  "course.pointToSegmentDistance2D(stage.coords, previousVehicleCoords, vehicleCoords)",
  "checkpointIndex ~= session.checkpoint",
  "GetPlayerRoutingBucket(source) ~= session.bucket",
  "GetVehicleBodyHealth(vehicle)",
  "GetEntitySpeed(vehicle) * 3.6",
  "monitorRoadSurfaceViolations(source, session, vehicle, nowMs)",
  "practicalConfig.laneMarkings",
  "practicalConfig.curbs",
  "touchedSurface.code == 'curb'",
  "session.expiresAt <= os.time()",
  "player.PlayerData.citizenid ~= session.citizenId",
  "player.Functions.RemoveMoney(account, fee",
].forEach(contract => assert(server.includes(contract), `missing server authority contract: ${contract}`));

[
  "courseOwner = source",
  "courseOwner ~= source",
  "Player(source).state.seatbelt ~= true",
  "failPractical(source, 'seatbelt_required')",
  "failPractical(source, 'stop_line_crossed')",
  "addViolation(source, session, 'parking_timeout'",
  'course.orientedBoxInPolygon(',
  'session.stageZoneReady = fullyInside',
  'zoneReady = session.stageZoneReady == true',
  'speedReady = (session.speedZonePeakKph or 0.0) >= (practicalConfig.accelerationMinimumKph or 0)',
  'elapsed >= holdSeconds',
  "session.speedZonePeakKph < practicalConfig.accelerationMinimumKph",
  "failPractical(source, 'speed_requirement_failed')",
  "completePractical(source, session)",
  "score < practicalConfig.passingScore",
].forEach(contract => assert(server.includes(contract), `missing practical-stage contract: ${contract}`));
[
  'local TRAFFIC_LIGHT_RED = 1',
  'local TRAFFIC_LIGHT_GREEN = 0',
  'local TRAFFIC_LIGHT_NONE = 3',
  'syncSessionTrafficLight(session)',
  'turnTrafficLightGreenThenReset(session.activeTrafficLight)',
  "client:trafficLightState",
  'resetTrafficLights()',
].forEach(contract => assert(server.includes(contract), `missing server traffic-light lifecycle: ${contract}`));

[
  "server:startTheory",
  "storage.getTheoryQualification",
  "storage.recordTheoryPass",
  "criticalFailed",
  "config.license.theoryFee",
  "if state == 'active' then return result(false, 'already_licensed') end",
  "if state == 'expired' and canRenew then return result(false, 'renewal_available') end",
  "config.license.practicalFee",
  "driving_license_refund:spawn_failed",
  "server:renewLicense",
  "local renewalBase = math.max(now, previousExpiresAt)",
  "expiresAt = renewalBase + licenseConfig.durationDays * 86400",
].forEach(contract => assert(server.includes(contract), `missing split-fee or renewal contract: ${contract}`));

assert(course.includes('function course.pointInPolygon'), 'server polygon authority is missing');
assert(course.includes('function course.orientedBoxInPolygon'), 'full-vehicle parking polygon authority is missing');
assert(course.includes('function course.segmentsIntersect'), 'server stop-line authority is missing');
assert(course.includes('function course.vehicleWheelPoints'), 'server Prairie wheel footprint is missing');
assert(course.includes('function course.sweptWheelsTouchPolyline'), 'swept lane-marking detection is missing');
assert(domain.includes('function domain.hasUsableTheoryQualification'), 'expired licenses must require a new theory cycle after the renewal grace');

assert(storage.includes('PRIMARY KEY (`citizenid`, `license_type`)'), 'license records must be unique per character and type');
assert(storage.includes("local QUALIFICATION_TABLE = 'prp_driver_theory_qualifications'"), 'persistent theory qualification table is missing');
assert(storage.includes('function storage.recordTheoryPass'), 'persistent theory pass transaction is missing');
assert(storage.includes('MySQL.transaction.await(queries)'), 'license issuance and attempt completion must be transactional');
assert(storage.includes("AND `citizenid` = ? AND `result` = 'passed' AND `reason` = ?"), 'license upsert must be guarded by the passed attempt owner');
assert(server.includes("issuedBy = 'legacy_metadata_import'"), 'legacy metadata licenses need a compatibility migration');
assert(server.includes("exports('HasValidLicense'"), 'valid-license server export is missing');
assert(server.includes("exports('RevokeLicense'"), 'license revocation export is missing');
assert(police.includes('exports.hc_drivingschool:GrantLicense'), 'police grant command bypasses the durable license record');
assert(police.includes('exports.hc_drivingschool:RevokeLicense'), 'police revoke command bypasses the durable license record');
assert(pauseServer.includes('metadata.prpDriverLicense'), 'pause menu does not receive driver license expiry metadata');
assert(pauseBridge.includes('driverExpiryText'), 'pause menu does not render the driver license expiry');

assert(client.includes("proximity = true"), 'office NPC target must work without camera raycasting');
assert(client.includes('exports.prp_target:removeLocalEntity(officePed, targetName)'), 'office target cleanup is missing');
assert(client.includes("SetVehRadioStation(entity, 'OFF')"), 'exam vehicle radio must be turned off');
assert(client.includes('SetVehicleRadioEnabled(entity, false)'), 'exam vehicle radio must stay disabled');
assert(client.includes('local function drawFadedPolygon') && client.includes('local function drawClosedRibbonLayer'), 'closed faded zone-frame renderer is missing');
assert(client.includes('if LocalPlayer.state.seatbelt == true then red, green, blue = 72, 232, 145 end'), 'seatbelt gate must change from yellow to green after buckling');
assert(client.includes("current.kind == 'speed_zone' and progress.speedReady == true"), 'speed frame must remain yellow until the server confirms 60 km/h');
assert(client.includes("(current.kind == 'hold_zone' or current.kind == 'parking') and progress.zoneReady == true"), 'stop and parking frames must remain yellow until the full vehicle is inside');
assert(client.includes('drawDoubleSidedTriangle') && client.includes('DrawPoly('), 'route must render as a wide ribbon instead of a one-pixel line');
assert(client.includes('local function buildRoundedRoutePath') && client.includes('local function drawContinuousRouteStroke'), 'route must be rebuilt as one rounded continuous stroke');
assert(client.includes('lastCheckpoint < checkpoint + previewCheckpointCount - 1') && client.includes('routeDistance >= previewDistance'), 'route renderer must cap preview by both checkpoint count and route distance');
assert(client.includes('local function drawRouteStrokeLayer') && client.includes('routeStrokeAlpha'), 'continuous route mesh and edge fade are missing');
assert(client.includes('local function routeStrokeMesh') && client.includes('practical.routeStrokeMeshes = {}'), 'route geometry must be cached per active preview window');
assert(client.includes('local function routeProgressAheadOfVehicle') && client.includes('for i = startIndex, #mesh do'), 'completed route segments behind the vehicle must be clipped');
assert(client.includes('local function drawUpwardTriangle') && client.includes('closedRibbonVertices'), 'ground ribbons must use cached single-sided meshes');
assert(shared.includes('routeRibbonWidth = 0.55') && shared.includes('routeRibbonFeather = 0.30'), 'route ribbon half-width visual contract is missing');
assert(shared.includes('zoneRibbonWidth = 0.28') && shared.includes('zoneRibbonFeather = 0.14'), 'zone frames must retain their thin visual contract');
assert(!client.includes('DrawMarker(') && !shared.includes('checkpointMarkerSize'), 'circular checkpoint and polygon-corner markers must stay removed');
assert(shared.includes('lineMarkerHeight = 1.10') && shared.includes('lineMarkerThickness = 0.12'), 'upright checkpoint-line dimensions are missing');
assert(client.includes('local function drawFadedVerticalLine') && client.includes("current.kind == 'finish'"), 'checkpoint lines must use the upright renderer with a dedicated finish style');
assert(client.includes('if current.kind == \'finish\' then red, green, blue = 72, 232, 145 end'), 'finish line must render green while mandatory stop lines stay red');
assert(client.includes('currentSectionLastCheckpoint(route, checkpoint)'), 'route must not reveal the next exam section early');
assert(client.includes('renderPracticalRoute()\n            Wait(0)'), 'route rendering must run independently from checkpoint callbacks');
assert(client.includes('GetGroundZFor_3dCoord') && client.includes('groundHeight(current) + heightOffset'), 'route and zone frames must follow the loaded ground surface');
assert(!client.includes('current.z - 1.0'), 'checkpoint marker must not be buried below the exam surface');
assert(client.includes('distance < radius'), 'route renderer must cull segments outside its radius');
assert(client.includes('GetClosestObjectOfType(') && client.includes('SetEntityTrafficlightOverride(entity, state)'), 'client must control the streamed YMAP traffic-light entities');
assert(client.includes("server:requestTrafficLightStates") && client.includes("client:trafficLightSnapshot"), 'traffic-light state recovery after stream or player load is missing');
assert(client.includes('applyTrafficLightState(key, state, false)\n                waitMs = 0'), 'nearby active traffic lights must be pinned every frame');
assert(client.includes('resetLocalTrafficLights()'), 'traffic lights must reset during client cleanup');
assert(client.includes("action = 'practicalHud:update'"), 'nine-stage practical HUD updates are missing');
assert(client.includes("code ~= 'checkpoint_distance'") && client.includes('markerRadius - 0.20'), 'expected checkpoint approach must not spam distance notifications');
assert(client.includes('nextCheckpointRequestAt = nowMs + active.checkpointRequestCooldownMs'), 'checkpoint callback retry throttle is missing');
assert(shared.includes('routePreviewDistance = 16.0') && shared.includes('routeEndFadeMeters = 4.50'), 'A1 route preview length or soft endpoint fade is missing');
assert(client.includes('segment.remainingDistance / endFadeMeters') && client.includes('longitudinalFade'), 'route ribbon must fade smoothly along its start and end');
assert(server.includes("client:endTransition") && server.includes("server:endTransitionReady") && server.includes('beginPracticalFinish(source, session)'), 'server-synchronized practical-end transition is missing');
assert(server.includes("beginPracticalEndTransition(source, session, 'practical_failing')") && server.includes("session.phase ~= 'practical_finishing' and session.phase ~= 'practical_failing'"), 'failed practical exams must use the synchronized black-screen transition');
assert(client.includes('fadeScreenOutAndWait(fadeOutMs)') && client.includes('DoScreenFadeIn(fadeInMs)') && client.includes("server:endTransitionReady"), 'smooth one-second practical-end fade is missing');
assert(client.includes('closeMenu(true)\n    Wait(50)\n    fadeScreenOutAndWait(config.practical.startFadeOutMs)') && client.includes('GetPedInVehicleSeat(vehicle, -1) ~= cache.ped'), 'vehicle pickup must close NUI before the black-screen transition');
assert(client.includes('fadeScreenInAndWait(config.practical.startFadeInMs or 1000)') && client.includes('if reopenMenuOnFailure then openMenu() end'), 'failed vehicle pickup must restore the menu only after fading back in');
assert(client.includes("RegisterNUICallback('practicalHudLayout'") && client.includes('setNotificationObstacle(notificationObstacleOwner, bottom)'), 'practical panel must move shared notifications below its measured edge');
assert(client.includes("category = 'driving_school'"), 'driving-school notifications must explicitly request the steering-wheel category');
assert(web.includes('reportPracticalHudLayout(true)') && web.includes('el.hud.offsetHeight'), 'practical NUI must report its live panel height');
assert(client.includes("TriggerServerEvent('hc_drivingschool:server:cancelExam', response.practical.token)"), 'failed vehicle sync must cancel the server exam');
assert(client.includes("RegisterNUICallback('cancelTheory'"), 'theory cancellation flow is missing');
assert(seatbelt.includes("playerState:set('seatbelt', seatbeltOn, true)"), 'seatbelt state must replicate for server validation');
assert(web.includes('previewMode'), 'NUI browser preview mode is missing');
assert(web.includes('practicalSeconds: 300'), 'NUI must show the five-minute practical limit');
assert(web.includes('standardPenalty: 5'), 'NUI must expose the standard five-point penalty');
assert(shared.includes("type = 'driver_a1'") && shared.includes("class = 'A1'") && shared.includes("vehicleModel = 'faggio'"), 'A1 license and exam vehicle contract is missing');
assert(shared.includes("examKind = 'motorcycle'") && shared.includes('accelerationMinimumKph = 40.0'), 'A1 practical configuration is missing');
assert((shared.match(/id = 'motorcycle_line_/g) || []).length === 16, 'all sixteen measured A1 line markings are required');
assert(server.includes("server:beginMotorcyclePractical") && server.includes("a1_practical") && server.includes("motorcycleConeCollision"), 'server-authoritative A1 lifecycle is incomplete');
assert(client.includes("RegisterNUICallback('beginMotorcyclePractical'") && client.includes("IsEntityTouchingEntity(vehicle, object)"), 'A1 client vehicle pickup or cone contact reporting is missing');
assert(web.includes('motorcycle_practical') && web.includes('beginMotorcyclePractical') && web.includes('buildMotorcycleService'), 'A1 registration UI is missing');
assert(web.includes('fees: { theory: 2000, practical: 5000, motorcyclePractical: 5000, motorcycleRenew: 3000, renew: 3000 }'), 'NUI fee preview is inconsistent');
assert(html.includes('assets/icons/steering-wheel.png'), 'export steering-wheel visual is missing');
['steering-wheel.png', 'theory-test.png', 'car-license.png', 'moto-license.png'].forEach(file => {
  assert(fs.existsSync(path.join(root, 'web', 'assets', 'icons', file)), `missing exported UI asset: ${file}`);
});
assert(web.includes('escapeHtml'), 'NUI must escape server-provided identity data');
assert(web.includes('state.clockOffsetSeconds'), 'NUI theory timer must follow server time');
assert(/\.service-price\s*\{[^}]*text-align:\s*right/.test(styles), 'service status values must share the right alignment edge');
assert(styles.includes('grid-template-columns: 28px minmax(0, 1fr) 92px'), 'practical stage status must keep a stable fixed-width column');
assert(/\.exam-current > span\s*\{[^}]*width:\s*92px[^}]*min-width:\s*92px[^}]*max-width:\s*92px[^}]*height:\s*27px[^}]*align-items:\s*center[^}]*justify-content:\s*center[^}]*font-size:\s*11px[^}]*font-variant-numeric:\s*tabular-nums[^}]*text-align:\s*center/.test(styles), 'practical stage status badges must have equal readable dimensions and centered content');
assert(/\.exam-stage > p\s*\{[^}]*font-size:\s*12px/.test(styles), 'practical guidance text must remain readable');
assert(!styles.includes('backdrop-filter'), 'FiveM CEF unsafe backdrop-filter is forbidden');
assert(!styles.includes('filter: blur'), 'FiveM CEF unsafe blur filter is forbidden');

console.log('hc_drivingschool_CONTRACT_OK');
