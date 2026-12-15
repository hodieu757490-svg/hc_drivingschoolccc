local storage = {}

local LICENSE_TABLE = 'prp_driver_licenses'
local ATTEMPT_TABLE = 'prp_driver_license_attempts'
local QUALIFICATION_TABLE = 'prp_driver_theory_qualifications'
local schemaReady = false

local function databaseError(context, value)
    print(('[hc_drivingschool] Database error during %s: %s'):format(context, tostring(value)))
end

function storage.ensureSchema()
    if schemaReady then return true end
    local ok, result = pcall(function()
        MySQL.query.await(([=[
            CREATE TABLE IF NOT EXISTS `%s` (
                `citizenid` VARCHAR(64) NOT NULL,
                `license_type` VARCHAR(24) NOT NULL DEFAULT 'driver',
                `license_class` VARCHAR(12) NOT NULL DEFAULT 'B2',
                `serial` VARCHAR(48) NOT NULL,
                `status` VARCHAR(16) NOT NULL DEFAULT 'active',
                `issued_at` DATETIME NOT NULL,
                `expires_at` DATETIME NOT NULL,
                `issued_by` VARCHAR(64) NOT NULL DEFAULT 'dmv_exam',
                `revoked_reason` VARCHAR(160) NULL,
                `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                PRIMARY KEY (`citizenid`, `license_type`),
                UNIQUE KEY `uq_prp_driver_license_serial` (`serial`),
                KEY `idx_prp_driver_license_expiry` (`status`, `expires_at`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        ]=]):format(LICENSE_TABLE))

        MySQL.query.await(([=[
            CREATE TABLE IF NOT EXISTS `%s` (
                `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
                `citizenid` VARCHAR(64) NOT NULL,
                `exam_type` VARCHAR(16) NOT NULL,
                `fee` INT UNSIGNED NOT NULL DEFAULT 0,
                `theory_score` SMALLINT UNSIGNED NULL,
                `theory_total` SMALLINT UNSIGNED NULL,
                `practical_score` SMALLINT UNSIGNED NULL,
                `violations` SMALLINT UNSIGNED NOT NULL DEFAULT 0,
                `result` VARCHAR(16) NOT NULL DEFAULT 'pending',
                `reason` VARCHAR(96) NULL,
                `started_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
                `completed_at` DATETIME NULL,
                PRIMARY KEY (`id`),
                KEY `idx_prp_driver_attempt_citizen` (`citizenid`, `started_at`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        ]=]):format(ATTEMPT_TABLE))

        MySQL.query.await(([=[
            CREATE TABLE IF NOT EXISTS `%s` (
                `citizenid` VARCHAR(64) NOT NULL,
                `license_type` VARCHAR(24) NOT NULL DEFAULT 'driver',
                `passed_at` DATETIME NOT NULL,
                `score` SMALLINT UNSIGNED NOT NULL,
                `total` SMALLINT UNSIGNED NOT NULL,
                `attempt_id` BIGINT UNSIGNED NULL,
                PRIMARY KEY (`citizenid`, `license_type`),
                KEY `idx_prp_driver_theory_passed` (`passed_at`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
        ]=]):format(QUALIFICATION_TABLE))

        MySQL.query.await(([=[
            INSERT IGNORE INTO `%s`
                (`citizenid`, `license_type`, `passed_at`, `score`, `total`, `attempt_id`)
            SELECT a.`citizenid`, 'driver', COALESCE(a.`completed_at`, a.`started_at`),
                   a.`theory_score`, a.`theory_total`, a.`id`
              FROM `%s` a
              JOIN (
                    SELECT `citizenid`, MAX(`id`) AS `id`
                      FROM `%s`
                     WHERE `theory_total` > 0
                       AND `theory_score` * 100 >= `theory_total` * 80
                       AND COALESCE(`reason`, '') <> 'theory_critical_failed'
                     GROUP BY `citizenid`
              ) latest ON latest.`id` = a.`id`
        ]=]):format(QUALIFICATION_TABLE, ATTEMPT_TABLE, ATTEMPT_TABLE))
        MySQL.query.await(([=[
            DELETE FROM `%s`
             WHERE `issued_by` = 'legacy_metadata_import'
        ]=]):format(LICENSE_TABLE))
        return true
    end)

    if not ok then
        databaseError('schema setup', result)
        return false
    end
    schemaReady = true
    return true
end

function storage.getTheoryQualification(citizenId, licenseType)
    if not storage.ensureSchema() then return nil, 'database_error' end
    local ok, row = pcall(function()
        return MySQL.single.await(([=[
            SELECT `citizenid`, `license_type`, UNIX_TIMESTAMP(`passed_at`) AS `passed_at_unix`,
                   `score`, `total`, `attempt_id`
              FROM `%s`
             WHERE `citizenid` = ? AND `license_type` = ?
             LIMIT 1
        ]=]):format(QUALIFICATION_TABLE), { citizenId, licenseType })
    end)
    if not ok then
        databaseError('theory qualification lookup', row)
        return nil, 'database_error'
    end
    if not row then return nil end
    return {
        citizenId = row.citizenid,
        type = row.license_type,
        passedAt = tonumber(row.passed_at_unix) or 0,
        score = tonumber(row.score) or 0,
        total = tonumber(row.total) or 0,
        attemptId = tonumber(row.attempt_id),
    }
end

function storage.getLicense(citizenId, licenseType)
    if not storage.ensureSchema() then return nil, 'database_error' end
    local ok, row = pcall(function()
        return MySQL.single.await(([=[
            SELECT `citizenid`, `license_type`, `license_class`, `serial`, `status`,
                   UNIX_TIMESTAMP(`issued_at`) AS `issued_at_unix`,
                   UNIX_TIMESTAMP(`expires_at`) AS `expires_at_unix`,
                   `issued_by`, `revoked_reason`
              FROM `%s`
             WHERE `citizenid` = ? AND `license_type` = ?
             LIMIT 1
        ]=]):format(LICENSE_TABLE), { citizenId, licenseType })
    end)
    if not ok then
        databaseError('license lookup', row)
        return nil, 'database_error'
    end
    if not row then return nil end
    return {
        citizenId = row.citizenid,
        type = row.license_type,
        class = row.license_class,
        serial = row.serial,
        status = row.status,
        issuedAt = tonumber(row.issued_at_unix) or 0,
        expiresAt = tonumber(row.expires_at_unix) or 0,
        issuedBy = row.issued_by,
        revokedReason = row.revoked_reason,
    }
end

function storage.createAttempt(citizenId, examType, fee)
    if not storage.ensureSchema() then return nil, 'database_error' end
    local ok, id = pcall(function()
        return MySQL.insert.await(([=[
            INSERT INTO `%s` (`citizenid`, `exam_type`, `fee`)
            VALUES (?, ?, ?)
        ]=]):format(ATTEMPT_TABLE), { citizenId, examType, fee })
    end)
    if not ok or not id then
        databaseError('attempt creation', id)
        return nil, 'database_error'
    end
    return tonumber(id)
end

function storage.cancelPendingAttempts(reason)
    if not storage.ensureSchema() then return false end
    local ok, changed = pcall(function()
        return MySQL.update.await(([=[
            UPDATE `%s`
               SET `result` = 'cancelled', `reason` = ?, `completed_at` = CURRENT_TIMESTAMP
             WHERE `result` = 'pending' AND `completed_at` IS NULL
        ]=]):format(ATTEMPT_TABLE), { tostring(reason or 'resource_restart'):sub(1, 96) })
    end)
    if not ok then databaseError('pending attempt cleanup', changed) return false end
    return true
end

function storage.recordTheory(attemptId, score, total, result, reason)
    local ok, changed = pcall(function()
        return MySQL.update.await(([=[
            UPDATE `%s`
               SET `theory_score` = ?, `theory_total` = ?, `result` = ?, `reason` = ?,
                   `completed_at` = CASE WHEN ? = 'failed' THEN CURRENT_TIMESTAMP ELSE `completed_at` END
             WHERE `id` = ? AND `result` = 'pending'
        ]=]):format(ATTEMPT_TABLE), { score, total, result, reason or '', result, attemptId })
    end)
    if not ok then databaseError('theory result', changed) return false end
    return tonumber(changed) == 1
end

function storage.recordTheoryPass(data)
    if not storage.ensureSchema() then return false, 'database_error' end
    local reason = 'theory_passed'
    local queries = {
        {
            query = ([=[
                UPDATE `%s`
                   SET `theory_score` = ?, `theory_total` = ?, `result` = 'passed',
                       `reason` = ?, `completed_at` = CURRENT_TIMESTAMP
                 WHERE `id` = ? AND `citizenid` = ? AND `result` = 'pending'
            ]=]):format(ATTEMPT_TABLE),
            values = { data.score, data.total, reason, data.attemptId, data.citizenId },
        },
        {
            query = ([=[
                INSERT INTO `%s`
                    (`citizenid`, `license_type`, `passed_at`, `score`, `total`, `attempt_id`)
                SELECT ?, ?, CURRENT_TIMESTAMP, ?, ?, ?
                  FROM `%s`
                 WHERE `id` = ? AND `citizenid` = ? AND `result` = 'passed' AND `reason` = ?
                ON DUPLICATE KEY UPDATE
                    `passed_at` = VALUES(`passed_at`),
                    `score` = VALUES(`score`),
                    `total` = VALUES(`total`),
                    `attempt_id` = VALUES(`attempt_id`)
            ]=]):format(QUALIFICATION_TABLE, ATTEMPT_TABLE),
            values = {
                data.citizenId,
                data.type,
                data.score,
                data.total,
                data.attemptId,
                data.attemptId,
                data.citizenId,
                reason,
            },
        },
    }
    local ok, committed = pcall(function() return MySQL.transaction.await(queries) end)
    if not ok or committed ~= true then
        databaseError('theory qualification write', ok and 'transaction_failed' or committed)
        return false, 'database_error'
    end
    local qualification, lookupReason = storage.getTheoryQualification(data.citizenId, data.type)
    if not qualification or qualification.attemptId ~= data.attemptId then
        return false, lookupReason or 'database_error'
    end
    return true, qualification
end

function storage.finishAttempt(attemptId, result, reason, practicalScore, violations)
    local ok, changed = pcall(function()
        return MySQL.update.await(([=[
            UPDATE `%s`
               SET `result` = ?, `reason` = ?, `practical_score` = ?, `violations` = ?,
                   `completed_at` = CURRENT_TIMESTAMP
             WHERE `id` = ? AND `result` = 'pending'
        ]=]):format(ATTEMPT_TABLE), { result, reason or '', practicalScore or 0, violations or 0, attemptId })
    end)
    if not ok then databaseError('attempt completion', changed) return false end
    return tonumber(changed) == 1
end

function storage.issueLicense(data)
    if not storage.ensureSchema() then return false, 'database_error' end
    local queries = {}

    if data.attemptId then
        queries[#queries + 1] = {
            query = ([=[
                UPDATE `%s`
                   SET `result` = 'passed', `reason` = ?, `practical_score` = ?, `violations` = ?,
                       `completed_at` = CURRENT_TIMESTAMP
                 WHERE `id` = ? AND `citizenid` = ? AND `result` = 'pending'
            ]=]):format(ATTEMPT_TABLE),
            values = {
                data.reason or '',
                data.practicalScore or 0,
                data.violations or 0,
                data.attemptId,
                data.citizenId,
            },
        }
        queries[#queries + 1] = {
            query = ([=[
                INSERT INTO `%s`
                    (`citizenid`, `license_type`, `license_class`, `serial`, `status`, `issued_at`, `expires_at`, `issued_by`, `revoked_reason`)
                SELECT ?, ?, ?, ?, 'active', FROM_UNIXTIME(?), FROM_UNIXTIME(?), ?, NULL
                  FROM `%s`
                 WHERE `id` = ? AND `citizenid` = ? AND `result` = 'passed' AND `reason` = ?
                ON DUPLICATE KEY UPDATE
                    `license_class` = VALUES(`license_class`),
                    `serial` = VALUES(`serial`),
                    `status` = 'active',
                    `issued_at` = VALUES(`issued_at`),
                    `expires_at` = VALUES(`expires_at`),
                    `issued_by` = VALUES(`issued_by`),
                    `revoked_reason` = NULL
            ]=]):format(LICENSE_TABLE, ATTEMPT_TABLE),
            values = {
                data.citizenId,
                data.type,
                data.class,
                data.serial,
                data.issuedAt,
                data.expiresAt,
                data.issuedBy,
                data.attemptId,
                data.citizenId,
                data.reason or '',
            },
        }
    else
        queries[#queries + 1] = {
            query = ([=[
                INSERT INTO `%s`
                    (`citizenid`, `license_type`, `license_class`, `serial`, `status`, `issued_at`, `expires_at`, `issued_by`, `revoked_reason`)
                VALUES (?, ?, ?, ?, 'active', FROM_UNIXTIME(?), FROM_UNIXTIME(?), ?, NULL)
                ON DUPLICATE KEY UPDATE
                    `license_class` = VALUES(`license_class`),
                    `serial` = VALUES(`serial`),
                    `status` = 'active',
                    `issued_at` = VALUES(`issued_at`),
                    `expires_at` = VALUES(`expires_at`),
                    `issued_by` = VALUES(`issued_by`),
                    `revoked_reason` = NULL
            ]=]):format(LICENSE_TABLE),
            values = {
                data.citizenId,
                data.type,
                data.class,
                data.serial,
                data.issuedAt,
                data.expiresAt,
                data.issuedBy,
            },
        }
    end

    local ok, result = pcall(function() return MySQL.transaction.await(queries) end)
    if not ok or result ~= true then
        databaseError('license issuance', ok and 'transaction_failed' or result)
        return false, 'database_error'
    end
    return true
end

function storage.revokeLicense(citizenId, licenseType, reason)
    if not storage.ensureSchema() then return false end
    local ok, changed = pcall(function()
        return MySQL.update.await(([=[
            UPDATE `%s`
               SET `status` = 'revoked', `revoked_reason` = ?
             WHERE `citizenid` = ? AND `license_type` = ?
        ]=]):format(LICENSE_TABLE), { reason, citizenId, licenseType })
    end)
    if not ok then databaseError('license revocation', changed) return false end
    return tonumber(changed) == 1
end

return storage
