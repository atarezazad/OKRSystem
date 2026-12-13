-- MySQL 8.4 / InnoDB. Apply once to an empty database.
CREATE TABLE companies (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    parent_company_id BIGINT UNSIGNED NULL,
    name VARCHAR(150) NOT NULL,
    slug VARCHAR(80) NOT NULL UNIQUE,
    FOREIGN KEY (parent_company_id) REFERENCES companies (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE users (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    issuer VARBINARY(512) NOT NULL,
    subject VARBINARY(255) NOT NULL,
    email VARCHAR(254) NOT NULL,
    display_name VARCHAR(150) NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    is_group_admin BOOLEAN NOT NULL DEFAULT FALSE,
    UNIQUE (issuer, subject)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE company_memberships (
    company_id BIGINT UNSIGNED NOT NULL,
    user_id BIGINT UNSIGNED NOT NULL,
    role ENUM('member', 'company_admin') NOT NULL DEFAULT 'member',
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    PRIMARY KEY (company_id, user_id),
    FOREIGN KEY (company_id) REFERENCES companies (id),
    FOREIGN KEY (user_id) REFERENCES users (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE cycles (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL UNIQUE,
    starts_on DATE NOT NULL,
    ends_on DATE NOT NULL,
    status ENUM('planned', 'open', 'closed') NOT NULL DEFAULT 'planned',
    CHECK (starts_on <= ends_on)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE teams (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    company_id BIGINT UNSIGNED NOT NULL,
    name VARCHAR(150) NOT NULL,
    UNIQUE (company_id, name),
    UNIQUE (id, company_id),
    FOREIGN KEY (company_id) REFERENCES companies (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE team_memberships (
    team_id BIGINT UNSIGNED NOT NULL,
    company_id BIGINT UNSIGNED NOT NULL,
    user_id BIGINT UNSIGNED NOT NULL,
    role ENUM('member', 'team_lead') NOT NULL DEFAULT 'member',
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    PRIMARY KEY (team_id, user_id),
    FOREIGN KEY (team_id, company_id) REFERENCES teams (id, company_id),
    FOREIGN KEY (company_id, user_id) REFERENCES company_memberships (company_id, user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE objectives (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    company_id BIGINT UNSIGNED NOT NULL,
    cycle_id BIGINT UNSIGNED NOT NULL,
    owner_id BIGINT UNSIGNED NOT NULL,
    level ENUM('personal', 'company', 'team') NOT NULL DEFAULT 'personal',
    team_id BIGINT UNSIGNED NULL,
    parent_objective_id BIGINT UNSIGNED NULL,
    title VARCHAR(200) NOT NULL,
    description TEXT NULL,
    is_shared BOOLEAN NOT NULL DEFAULT FALSE,
    status ENUM('draft', 'published', 'archived') NOT NULL DEFAULT 'draft',
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE (id, cycle_id),
    UNIQUE (id, company_id, cycle_id, level),
    INDEX (company_id, cycle_id, status),
    FOREIGN KEY (company_id, owner_id) REFERENCES company_memberships (company_id, user_id),
    FOREIGN KEY (team_id, company_id) REFERENCES teams (id, company_id),
    FOREIGN KEY (cycle_id) REFERENCES cycles (id),
    FOREIGN KEY (parent_objective_id, cycle_id) REFERENCES objectives (id, cycle_id),
    CHECK ((level = 'team' AND team_id IS NOT NULL) OR (level <> 'team' AND team_id IS NULL))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Check objective visibility for the authenticated user before pinning or listing pins.
CREATE TABLE objective_pins (
    user_id BIGINT UNSIGNED NOT NULL,
    objective_id BIGINT UNSIGNED NOT NULL,
    pinned_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id, objective_id),
    FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    FOREIGN KEY (objective_id) REFERENCES objectives (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE key_results (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    objective_id BIGINT UNSIGNED NOT NULL,
    responsible_user_id BIGINT UNSIGNED NOT NULL,
    weight_percent DECIMAL(5, 2) NOT NULL,
    title VARCHAR(200) NOT NULL,
    unit VARCHAR(40) NOT NULL,
    direction ENUM('increasing', 'decreasing') NOT NULL,
    baseline_value DECIMAL(20, 6) NOT NULL,
    target_value DECIMAL(20, 6) NOT NULL,
    UNIQUE (id, objective_id),
    FOREIGN KEY (objective_id) REFERENCES objectives (id),
    FOREIGN KEY (responsible_user_id) REFERENCES users (id),
    CHECK (weight_percent > 0 AND weight_percent <= 100),
    CHECK (
        (direction = 'increasing' AND target_value > baseline_value)
        OR (direction = 'decreasing' AND target_value < baseline_value)
    )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- In the application transaction, lock the objective when writing key
-- results and validate that their weights total 100.00 before committing.

-- Save the team objective and its links in one application transaction.
-- The application must require at least one link and verify that each company
-- objective is published. Preserve published status while team links exist.
CREATE TABLE team_objective_alignments (
    team_objective_id BIGINT UNSIGNED NOT NULL,
    company_key_result_id BIGINT UNSIGNED NOT NULL,
    company_objective_id BIGINT UNSIGNED NOT NULL,
    company_id BIGINT UNSIGNED NOT NULL,
    cycle_id BIGINT UNSIGNED NOT NULL,
    team_level ENUM('personal', 'company', 'team') NOT NULL DEFAULT 'team',
    company_level ENUM('personal', 'company', 'team') NOT NULL DEFAULT 'company',
    PRIMARY KEY (team_objective_id, company_key_result_id),
    FOREIGN KEY (team_objective_id, company_id, cycle_id, team_level)
        REFERENCES objectives (id, company_id, cycle_id, level),
    FOREIGN KEY (company_objective_id, company_id, cycle_id, company_level)
        REFERENCES objectives (id, company_id, cycle_id, level),
    FOREIGN KEY (company_key_result_id, company_objective_id)
        REFERENCES key_results (id, objective_id),
    CHECK (team_level = 'team' AND company_level = 'company')
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE weekly_check_in_schedules (
    company_id BIGINT UNSIGNED PRIMARY KEY,
    weekday TINYINT UNSIGNED NOT NULL,
    time_zone VARCHAR(64) NOT NULL,
    FOREIGN KEY (company_id) REFERENCES companies (id),
    CHECK (weekday BETWEEN 0 AND 6) -- Sunday is 0.
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE check_in_meetings (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    company_id BIGINT UNSIGNED NOT NULL,
    meeting_date DATE NOT NULL,
    UNIQUE (company_id, meeting_date),
    FOREIGN KEY (company_id) REFERENCES companies (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- For scheduled updates, verify that the meeting and key result belong to the same company.
CREATE TABLE check_ins (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    key_result_id BIGINT UNSIGNED NOT NULL,
    author_id BIGINT UNSIGNED NOT NULL,
    meeting_id BIGINT UNSIGNED NULL,
    measured_value DECIMAL(20, 6) NOT NULL,
    note VARCHAR(1000) NULL,
    recorded_at TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    INDEX (key_result_id, recorded_at DESC, id DESC),
    UNIQUE (key_result_id, meeting_id),
    FOREIGN KEY (key_result_id) REFERENCES key_results (id),
    FOREIGN KEY (meeting_id) REFERENCES check_in_meetings (id),
    FOREIGN KEY (author_id) REFERENCES users (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
