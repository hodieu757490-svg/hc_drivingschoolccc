local domain = {}

function domain.licenseState(record, now)
    now = math.floor(tonumber(now) or os.time())
    if type(record) ~= 'table' then return 'none' end
    if record.status == 'revoked' then return 'revoked' end
    if record.status ~= 'active' then return record.status or 'none' end
    if math.floor(tonumber(record.expiresAt) or 0) <= now then return 'expired' end
    return 'active'
end

function domain.canRenew(record, now, licenseConfig)
    now = math.floor(tonumber(now) or os.time())
    local state = domain.licenseState(record, now)
    if state == 'revoked' or state == 'none' then return false, state end

    local expiresAt = math.floor(tonumber(record.expiresAt) or 0)
    local day = 86400
    if state == 'active' then
        local window = math.max(0, math.floor(tonumber(licenseConfig.renewalWindowDays) or 0)) * day
        return expiresAt - now <= window, expiresAt - now <= window and nil or 'too_early'
    end

    local grace = math.max(0, math.floor(tonumber(licenseConfig.renewalGraceDays) or 0)) * day
    return now - expiresAt <= grace, now - expiresAt <= grace and nil or 'grace_expired'
end

function domain.hasUsableTheoryQualification(record, qualification, now, licenseConfig)
    if type(qualification) ~= 'table' then return false end
    if type(record) ~= 'table' then return true end

    local state = domain.licenseState(record, now)
    if state ~= 'expired' then return state ~= 'revoked' end

    local canRenew = domain.canRenew(record, now, licenseConfig)
    if canRenew then return true end

    local passedAt = math.floor(tonumber(qualification.passedAt) or 0)
    local expiresAt = math.floor(tonumber(record.expiresAt) or 0)
    return passedAt > expiresAt
end

function domain.questionIndex(questions)
    local index = {}
    for i = 1, #questions do index[questions[i].id] = questions[i] end
    return index
end

function domain.selectQuestionIds(questions, count, random)
    local pool = {}
    for i = 1, #questions do pool[i] = questions[i].id end
    count = math.min(#pool, math.max(1, math.floor(tonumber(count) or 1)))
    random = random or math.random

    for i = #pool, 2, -1 do
        local j = random(1, i)
        pool[i], pool[j] = pool[j], pool[i]
    end

    local selected = {}
    for i = 1, count do selected[i] = pool[i] end
    return selected
end

function domain.publicQuestions(questionIds, questionIndex)
    local result = {}
    for i = 1, #questionIds do
        local question = questionIndex[questionIds[i]]
        if question then
            result[#result + 1] = {
                id = question.id,
                prompt = question.prompt,
                options = question.options,
                critical = question.critical == true,
            }
        end
    end
    return result
end

function domain.scoreTheory(questionIds, answers, questionIndex)
    local submitted = {}
    if type(answers) == 'table' then
        for i = 1, #answers do
            local answer = answers[i]
            if type(answer) == 'table' and type(answer.questionId) == 'string' then
                submitted[answer.questionId] = math.floor(tonumber(answer.answer) or 0)
            end
        end
    end

    local correct = 0
    local criticalFailed = false
    for i = 1, #questionIds do
        local id = questionIds[i]
        local question = questionIndex[id]
        if question and submitted[id] == question.answer then
            correct = correct + 1
        elseif question and question.critical == true then
            criticalFailed = true
        end
    end
    return correct, #questionIds, criticalFailed
end

function domain.makeSerial(citizenId, now, random, prefix)
    local clean = tostring(citizenId or ''):upper():gsub('[^A-Z0-9]', '')
    clean = clean:sub(-6)
    random = random or math.random
    prefix = tostring(prefix or 'B'):upper():gsub('[^A-Z0-9]', ''):sub(1, 4)
    if prefix == '' then prefix = 'B' end
    return ('PRP-%s-%s-%s-%04d'):format(prefix, os.date('!%y%m', now or os.time()), clean, random(0, 9999))
end

return domain
