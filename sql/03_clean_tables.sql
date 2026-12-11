-- =============================================================
-- BizGrow Product Analytics | 03 Build clean tables
-- Applies every fix from the data quality checks.
-- All analysis and Power BI use these tables, never the raw ones.
-- =============================================================
USE bizgrow;

-- ---------- users ----------
DROP TABLE IF EXISTS users;
CREATE TABLE users AS
SELECT user_id,
       STR_TO_DATE(signup_ts, '%Y-%m-%d %H:%i:%s') AS signup_ts,
       DATE(STR_TO_DATE(signup_ts, '%Y-%m-%d %H:%i:%s')) AS signup_date,
       CASE WHEN LOWER(TRIM(state)) = 'fct abuja' THEN 'FCT Abuja'
            ELSE CONCAT(UPPER(LEFT(TRIM(state), 1)), LOWER(SUBSTRING(TRIM(state), 2)))
       END AS state,
       gender,
       COALESCE(age_group, 'Unknown') AS age_group,
       business_stage,
       acquisition_channel,
       device
FROM raw_users
WHERE email_domain NOT LIKE '%.test';          -- drop internal test accounts

ALTER TABLE users ADD PRIMARY KEY (user_id);

-- ---------- events ----------
DROP TABLE IF EXISTS events;
CREATE TABLE events AS
SELECT DISTINCT                                 -- drop exact duplicate rows
       e.event_id,
       e.user_id,
       e.event_name,
       STR_TO_DATE(e.event_ts, '%Y-%m-%d %H:%i:%s') AS event_ts,
       DATE(STR_TO_DATE(e.event_ts, '%Y-%m-%d %H:%i:%s')) AS event_date,
       e.course_id,
       e.module_id,
       CASE LOWER(TRIM(e.device)) WHEN 'android' THEN 'Android'
                                  WHEN 'ios'     THEN 'iOS'
                                  ELSE 'Web' END AS device
FROM raw_events e
JOIN users u ON e.user_id = u.user_id           -- drops missing user_id + test accounts
WHERE STR_TO_DATE(e.event_ts, '%Y-%m-%d %H:%i:%s') <= '2026-06-30 23:59:59'   -- no future dates
  AND STR_TO_DATE(e.event_ts, '%Y-%m-%d %H:%i:%s') >= u.signup_ts;            -- no events before signup

ALTER TABLE events ADD PRIMARY KEY (event_id);
CREATE INDEX idx_events_user ON events (user_id, event_name);

-- ---------- before vs after ----------
SELECT 'raw_users' AS table_name, COUNT(*) AS row_count FROM raw_users
UNION ALL SELECT 'users (clean)', COUNT(*) FROM users
UNION ALL SELECT 'raw_events', COUNT(*) FROM raw_events
UNION ALL SELECT 'events (clean)', COUNT(*) FROM events;
