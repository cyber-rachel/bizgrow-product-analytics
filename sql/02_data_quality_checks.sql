-- =============================================================
-- BizGrow Product Analytics | 02 Data quality checks
-- Finds problems in the raw data BEFORE any analysis.
-- =============================================================
USE bizgrow;

-- 1) One summary table of every check (saved so Power BI can show it)
DROP TABLE IF EXISTS dq_summary;
CREATE TABLE dq_summary AS
SELECT 'Duplicate event rows' AS check_name,
       COUNT(*) - COUNT(DISTINCT event_id) AS issue_rows,
       'Remove: keep one copy' AS action_taken
FROM raw_events
UNION ALL
SELECT 'Events with missing user_id', COUNT(*), 'Remove: cannot link to a user'
FROM raw_events WHERE user_id IS NULL
UNION ALL
SELECT 'Internal test accounts', COUNT(*), 'Remove from users and events'
FROM raw_users WHERE email_domain LIKE '%.test'
UNION ALL
SELECT 'Events from test accounts', COUNT(*), 'Remove'
FROM raw_events e JOIN raw_users u ON e.user_id = u.user_id
WHERE u.email_domain LIKE '%.test'
UNION ALL
SELECT 'Events dated after the data period (future)', COUNT(*), 'Remove: device clock error'
FROM raw_events WHERE STR_TO_DATE(event_ts, '%Y-%m-%d %H:%i:%s') > '2026-06-30 23:59:59'
UNION ALL
SELECT 'Events dated before the user signed up', COUNT(*), 'Remove: device clock error'
FROM raw_events e JOIN raw_users u ON e.user_id = u.user_id
WHERE STR_TO_DATE(e.event_ts, '%Y-%m-%d %H:%i:%s') < STR_TO_DATE(u.signup_ts, '%Y-%m-%d %H:%i:%s')
UNION ALL
SELECT 'Events with inconsistent device text', COUNT(*), 'Standardise to Android / iOS / Web'
FROM raw_events WHERE BINARY device NOT IN ('Android', 'iOS', 'Web')
UNION ALL
SELECT 'Users with inconsistent state text', COUNT(*), 'Trim spaces and fix capitalisation'
FROM raw_users
WHERE BINARY state <> TRIM(state)
   OR BINARY state NOT IN ('Lagos','FCT Abuja','Oyo','Rivers','Kano','Enugu','Kaduna','Ogun','Anambra','Edo')
UNION ALL
SELECT 'Users with missing age group', COUNT(*), 'Keep user, label as Unknown'
FROM raw_users WHERE age_group IS NULL;

SELECT * FROM dq_summary;

-- 2) Look at a few examples of each problem
SELECT event_id, COUNT(*) AS copies
FROM raw_events GROUP BY event_id HAVING COUNT(*) > 1 LIMIT 10;

-- Text variants. Grouping by BINARY makes 'Android' and 'android' count separately,
-- and the brackets show hidden spaces.
SELECT CONCAT('[', device, ']') AS device_text, COUNT(*) AS events
FROM raw_events GROUP BY device, BINARY device ORDER BY 1;

SELECT CONCAT('[', state, ']') AS state_text, COUNT(*) AS users
FROM raw_users GROUP BY state, BINARY state ORDER BY 1;

-- 3) Tracking outage monitor
-- Daily event volume per device, compared with that device's
-- average over the previous 7 days. A day below 35% of normal
-- (on a device that normally has 40+ events a day) is flagged: that usually means tracking broke, not that users left.
DROP TABLE IF EXISTS dq_daily_volume;
CREATE TABLE dq_daily_volume AS
WITH daily AS (
    SELECT DATE(STR_TO_DATE(event_ts, '%Y-%m-%d %H:%i:%s')) AS event_date,
           CASE LOWER(TRIM(device)) WHEN 'android' THEN 'Android'
                                    WHEN 'ios'     THEN 'iOS'
                                    ELSE 'Web' END AS device,
           COUNT(DISTINCT event_id) AS events
    FROM raw_events
    WHERE STR_TO_DATE(event_ts, '%Y-%m-%d %H:%i:%s') <= '2026-06-30 23:59:59'
    GROUP BY 1, 2
)
SELECT event_date, device, events,
       ROUND(AVG(events) OVER (PARTITION BY device ORDER BY event_date
                               ROWS BETWEEN 7 PRECEDING AND 1 PRECEDING), 1) AS avg_prev_7_days
FROM daily;

ALTER TABLE dq_daily_volume ADD COLUMN alert VARCHAR(10);
SET SQL_SAFE_UPDATES = 0;
UPDATE dq_daily_volume
SET alert = CASE WHEN avg_prev_7_days >= 40 AND events < 0.35 * avg_prev_7_days
                 THEN 'ALERT' ELSE 'OK' END;
SET SQL_SAFE_UPDATES = 1;

SELECT * FROM dq_daily_volume WHERE alert = 'ALERT' ORDER BY event_date, device;
