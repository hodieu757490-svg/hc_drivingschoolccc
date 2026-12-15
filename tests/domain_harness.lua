package.path = './?.lua;./?/init.lua;' .. package.path

local domain = require 'server.domain'

local function assertEqual(actual, expected, label)
    if actual ~= expected then
        error(('%s: expected %s, got %s'):format(label, tostring(expected), tostring(actual)), 2)
    end
end

local now = 2000000
local licenseConfig = { renewalWindowDays = 7, renewalGraceDays = 30 }

assert(domain.makeSerial('ABC123', now, function() return 7 end):match('^PRP%-B%-'), 'B2 serial prefix changed')
assert(domain.makeSerial('ABC123', now, function() return 7 end, 'A1'):match('^PRP%-A1%-'), 'A1 serial prefix missing')

assertEqual(domain.licenseState(nil, now), 'none', 'missing license')
assertEqual(domain.licenseState({ status = 'active', expiresAt = now + 60 }, now), 'active', 'active license')
assertEqual(domain.licenseState({ status = 'active', expiresAt = now }, now), 'expired', 'expiry boundary')
assertEqual(domain.licenseState({ status = 'revoked', expiresAt = now + 60 }, now), 'revoked', 'revocation wins')

local earlyRenew, earlyReason = domain.canRenew({ status = 'active', expiresAt = now + 8 * 86400 }, now, licenseConfig)
assertEqual(earlyRenew, false, 'renewal cannot start too early')
assertEqual(earlyReason, 'too_early', 'early renewal reason')

local windowRenew = domain.canRenew({ status = 'active', expiresAt = now + 7 * 86400 }, now, licenseConfig)
assertEqual(windowRenew, true, 'renewal starts at window boundary')

local graceRenew = domain.canRenew({ status = 'active', expiresAt = now - 30 * 86400 }, now, licenseConfig)
assertEqual(graceRenew, true, 'expired license renews at grace boundary')

local staleRenew, staleReason = domain.canRenew({ status = 'active', expiresAt = now - 31 * 86400 }, now, licenseConfig)
assertEqual(staleRenew, false, 'stale license requires full exam')
assertEqual(staleReason, 'grace_expired', 'stale renewal reason')

local expiredRecord = { status = 'active', expiresAt = now - 31 * 86400 }
assertEqual(domain.hasUsableTheoryQualification(nil, { passedAt = now - 60 }, now, licenseConfig), true, 'theory pass survives practical retries')
assertEqual(domain.hasUsableTheoryQualification(expiredRecord, { passedAt = now - 40 * 86400 }, now, licenseConfig), false, 'old theory pass expires after renewal grace')
assertEqual(domain.hasUsableTheoryQualification(expiredRecord, { passedAt = now - 60 }, now, licenseConfig), true, 'new theory pass unlocks practical retake')

local questions = {
    { id = 'q1', prompt = 'one', options = { 'a', 'b' }, answer = 2, critical = true },
    { id = 'q2', prompt = 'two', options = { 'a', 'b' }, answer = 1 },
    { id = 'q3', prompt = 'three', options = { 'a', 'b' }, answer = 2 },
}
local index = domain.questionIndex(questions)
local public = domain.publicQuestions({ 'q1' }, index)
assertEqual(public[1].answer, nil, 'correct answer is not exposed')
assertEqual(public[1].critical, true, 'critical-question warning is public')

local score, total, criticalFailed = domain.scoreTheory({ 'q1', 'q2', 'q3' }, {
    { questionId = 'q1', answer = 2 },
    { questionId = 'q2', answer = 2 },
    { questionId = 'q3', answer = 2 },
}, index)
assertEqual(score, 2, 'server theory score')
assertEqual(total, 3, 'server theory total')
assertEqual(criticalFailed, false, 'correct critical answer does not fail')

local _, _, missedCritical = domain.scoreTheory({ 'q1' }, {
    { questionId = 'q1', answer = 1 },
}, index)
assertEqual(missedCritical, true, 'wrong critical answer fails theory')

local sequence = { 1, 1 }
local cursor = 0
local selected = domain.selectQuestionIds(questions, 3, function()
    cursor = cursor + 1
    return sequence[cursor]
end)
local seen = {}
for i = 1, #selected do
    assertEqual(seen[selected[i]], nil, 'question ids stay unique')
    seen[selected[i]] = true
end

print('hc_drivingschool_DOMAIN_OK')
