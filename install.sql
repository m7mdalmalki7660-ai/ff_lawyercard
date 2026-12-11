-- ff_lawyercard - license registry
-- The resource also creates this table automatically on start when a
-- supported database resource (oxmysql / mysql-async) is running.

CREATE TABLE IF NOT EXISTS `ff_lawyer_cards` (
    `identifier` VARCHAR(96) NOT NULL,
    `license_no` VARCHAR(32) NOT NULL,
    `issued_at` BIGINT UNSIGNED NOT NULL,
    `updated_at` BIGINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`identifier`),
    UNIQUE KEY `license_no` (`license_no`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
