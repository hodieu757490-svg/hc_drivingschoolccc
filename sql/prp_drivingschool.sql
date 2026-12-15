CREATE TABLE IF NOT EXISTS `prp_driver_licenses` (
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
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `prp_driver_license_attempts` (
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
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `prp_driver_theory_qualifications` (
    `citizenid` VARCHAR(64) NOT NULL,
    `license_type` VARCHAR(24) NOT NULL DEFAULT 'driver',
    `passed_at` DATETIME NOT NULL,
    `score` SMALLINT UNSIGNED NOT NULL,
    `total` SMALLINT UNSIGNED NOT NULL,
    `attempt_id` BIGINT UNSIGNED NULL,
    PRIMARY KEY (`citizenid`, `license_type`),
    KEY `idx_prp_driver_theory_passed` (`passed_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
