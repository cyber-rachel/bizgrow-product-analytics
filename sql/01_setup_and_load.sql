-- =============================================================
-- BizGrow Product Analytics | 01 Setup and load raw data
-- MySQL 8 (MySQL Workbench)
-- Raw tables keep every column as text, exactly as it arrived,
-- so that nothing is lost before the data quality checks.
-- =============================================================

CREATE DATABASE IF NOT EXISTS bizgrow;
USE bizgrow;

DROP TABLE IF EXISTS raw_users;
CREATE TABLE raw_users (
    user_id             VARCHAR(20),
    signup_ts           VARCHAR(30),
    state               VARCHAR(50),
    gender              VARCHAR(20),
    age_group           VARCHAR(20),
    business_stage      VARCHAR(30),
    acquisition_channel VARCHAR(40),
    device              VARCHAR(20),
    email_domain        VARCHAR(50)
);

DROP TABLE IF EXISTS raw_events;
CREATE TABLE raw_events (
    event_id   VARCHAR(20),
    user_id    VARCHAR(20),
    event_name VARCHAR(50),
    event_ts   VARCHAR(30),
    course_id  VARCHAR(10),
    module_id  VARCHAR(20),
    device     VARCHAR(20)
);

DROP TABLE IF EXISTS courses;
CREATE TABLE courses (
    course_id    VARCHAR(10) PRIMARY KEY,
    course_name  VARCHAR(100),
    category     VARCHAR(50),
    module_count INT
);

-- Change the folder below to where you saved the repo's data folder.
-- Use forward slashes, e.g. 'C:/Users/YourName/Downloads/bizgrow-product-analytics/data/users.csv'
LOAD DATA LOCAL INFILE 'C:/path/to/bizgrow-product-analytics/data/users.csv'
INTO TABLE raw_users
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES;

LOAD DATA LOCAL INFILE 'C:/path/to/bizgrow-product-analytics/data/events.csv'
INTO TABLE raw_events
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES;

LOAD DATA LOCAL INFILE 'C:/path/to/bizgrow-product-analytics/data/courses.csv'
INTO TABLE courses
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES;

-- Empty CSV cells load as '' (empty text). Turn them into real NULLs.
SET SQL_SAFE_UPDATES = 0;
UPDATE raw_users  SET age_group = NULL WHERE TRIM(age_group) = '';
UPDATE raw_events SET user_id   = NULL WHERE TRIM(user_id)   = '';
UPDATE raw_events SET course_id = NULL WHERE TRIM(course_id) = '';
UPDATE raw_events SET module_id = NULL WHERE TRIM(module_id) = '';
SET SQL_SAFE_UPDATES = 1;

-- Row counts should be: 6035 users, 56522 events, 8 courses
SELECT 'raw_users' AS table_name, COUNT(*) AS row_count FROM raw_users
UNION ALL SELECT 'raw_events', COUNT(*) FROM raw_events
UNION ALL SELECT 'courses', COUNT(*) FROM courses;
