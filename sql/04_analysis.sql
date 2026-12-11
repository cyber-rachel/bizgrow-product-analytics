-- =============================================================
-- BizGrow Product Analytics | 04 Analysis
-- Funnel, onboarding redesign, cohort retention, channel retention,
-- feature adoption (mentor booking), courses and funding.
-- Data period: 1 Jan 2025 - 30 Jun 2026 (signups up to 31 May 2026).
-- =============================================================
USE bizgrow;

-- -------------------------------------------------------------
-- A) One row per user with the milestones they reached
--    (used by several queries below and by Power BI)
-- -------------------------------------------------------------
DROP TABLE IF EXISTS user_milestones;
CREATE TABLE user_milestones AS
SELECT u.user_id, u.signup_date, u.state, u.gender, u.age_group,
       u.business_stage, u.acquisition_channel, u.device,
       MAX(e.event_name = 'profile_completed')             AS did_profile,
       MAX(e.event_name = 'course_enrolled')               AS did_enrol,
       MAX(e.event_name = 'course_completed')              AS did_complete_course,
       MAX(e.event_name = 'funding_application_started')   AS did_start_funding,
       MAX(e.event_name = 'funding_application_submitted') AS did_submit_funding,
       MAX(e.event_name = 'mentor_session_booked')         AS did_book_mentor,
       MIN(CASE WHEN e.event_name = 'mentor_session_booked' THEN e.event_date END) AS first_mentor_date,
       MAX(e.event_date)                                   AS last_active_date
FROM users u
LEFT JOIN events e ON e.user_id = u.user_id
GROUP BY u.user_id, u.signup_date, u.state, u.gender, u.age_group,
         u.business_stage, u.acquisition_channel, u.device;

-- -------------------------------------------------------------
-- B) Conversion funnel (strict: each step needs the step before it)
-- -------------------------------------------------------------
WITH steps AS (
    SELECT 1 AS step_no, 'Signed up' AS step, COUNT(*) AS users FROM user_milestones
    UNION ALL SELECT 2, 'Completed profile', SUM(did_profile) FROM user_milestones
    UNION ALL SELECT 3, 'Enrolled in a course', SUM(did_profile AND did_enrol) FROM user_milestones
    UNION ALL SELECT 4, 'Completed a course', SUM(did_profile AND did_enrol AND did_complete_course) FROM user_milestones
    UNION ALL SELECT 5, 'Submitted funding application',
              SUM(did_profile AND did_enrol AND did_complete_course AND did_submit_funding) FROM user_milestones
)
SELECT step_no, step, users,
       ROUND(100 * users / FIRST_VALUE(users) OVER (ORDER BY step_no), 1) AS pct_of_signups,
       ROUND(100 * users / LAG(users) OVER (ORDER BY step_no), 1)         AS pct_of_previous_step
FROM steps
ORDER BY step_no;

-- -------------------------------------------------------------
-- C) Onboarding redesign (launched 15 Jan 2026):
--    profile completion rate by signup month
-- -------------------------------------------------------------
SELECT DATE_FORMAT(signup_date, '%Y-%m') AS signup_month,
       COUNT(*) AS signups,
       ROUND(100 * AVG(did_profile), 1) AS profile_completion_pct
FROM user_milestones
GROUP BY 1
ORDER BY 1;

SELECT CASE WHEN signup_date >= '2026-01-15' THEN 'After redesign' ELSE 'Before redesign' END AS period,
       COUNT(*) AS signups,
       ROUND(100 * AVG(did_profile), 1) AS profile_completion_pct
FROM user_milestones
GROUP BY 1;

-- -------------------------------------------------------------
-- D) Monthly cohort retention
--    Cohort = signup month. Period n = days (30*n) to (30*n + 29) after signup.
--    A user is retained in a period if they did anything other than sign up.
--    Cells are only shown once every user in the cohort has had the full
--    period (otherwise recent cohorts would look worse than they are).
-- -------------------------------------------------------------
DROP TABLE IF EXISTS cohort_retention;
CREATE TABLE cohort_retention AS
WITH activity AS (
    SELECT DISTINCT e.user_id,
           FLOOR(DATEDIFF(e.event_date, u.signup_date) / 30) AS period_no
    FROM events e
    JOIN users u ON u.user_id = e.user_id
    WHERE e.event_name <> 'signup'
),
cohorts AS (
    SELECT user_id,
           DATE_FORMAT(signup_date, '%Y-%m-01') AS cohort_month
    FROM users
),
sizes AS (
    SELECT cohort_month, COUNT(*) AS cohort_users FROM cohorts GROUP BY cohort_month
),
periods AS (
    SELECT 0 AS period_no UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3
    UNION ALL SELECT 4 UNION ALL SELECT 5 UNION ALL SELECT 6
),
cells AS (   -- every cohort x period that is complete in the data
    SELECT s.cohort_month, s.cohort_users, p.period_no
    FROM sizes s CROSS JOIN periods p
    WHERE DATE_ADD(LAST_DAY(s.cohort_month), INTERVAL 30 * (p.period_no + 1) DAY) <= '2026-06-30'
)
SELECT x.cohort_month, x.cohort_users, x.period_no,
       COUNT(DISTINCT a.user_id) AS retained_users,
       ROUND(100 * COUNT(DISTINCT a.user_id) / x.cohort_users, 1) AS retention_pct
FROM cells x
LEFT JOIN cohorts c  ON c.cohort_month = x.cohort_month
LEFT JOIN activity a ON a.user_id = c.user_id AND a.period_no = x.period_no
GROUP BY x.cohort_month, x.cohort_users, x.period_no;

-- Retention grid: one row per cohort, one column per period
SELECT cohort_month, cohort_users,
       MAX(CASE WHEN period_no = 0 THEN retention_pct END) AS m0,
       MAX(CASE WHEN period_no = 1 THEN retention_pct END) AS m1,
       MAX(CASE WHEN period_no = 2 THEN retention_pct END) AS m2,
       MAX(CASE WHEN period_no = 3 THEN retention_pct END) AS m3,
       MAX(CASE WHEN period_no = 4 THEN retention_pct END) AS m4,
       MAX(CASE WHEN period_no = 5 THEN retention_pct END) AS m5,
       MAX(CASE WHEN period_no = 6 THEN retention_pct END) AS m6
FROM cohort_retention
GROUP BY cohort_month, cohort_users
ORDER BY cohort_month;

-- -------------------------------------------------------------
-- E) Week-4 retention (active 28-34 days after signup)
--    by acquisition channel and by device
--    Only users who signed up by 27 May 2026 (so day 34 is in the data).
-- -------------------------------------------------------------
WITH wk4 AS (
    SELECT DISTINCT e.user_id
    FROM events e JOIN users u ON u.user_id = e.user_id
    WHERE e.event_name <> 'signup'
      AND DATEDIFF(e.event_date, u.signup_date) BETWEEN 28 AND 34
)
SELECT m.acquisition_channel,
       COUNT(*) AS users,
       ROUND(100 * AVG(w.user_id IS NOT NULL), 1) AS week4_retention_pct
FROM user_milestones m
LEFT JOIN wk4 w ON w.user_id = m.user_id
WHERE m.signup_date <= '2026-05-27'
GROUP BY m.acquisition_channel
ORDER BY week4_retention_pct DESC;

WITH wk4 AS (
    SELECT DISTINCT e.user_id
    FROM events e JOIN users u ON u.user_id = e.user_id
    WHERE e.event_name <> 'signup'
      AND DATEDIFF(e.event_date, u.signup_date) BETWEEN 28 AND 34
)
SELECT m.device,
       COUNT(*) AS users,
       ROUND(100 * AVG(w.user_id IS NOT NULL), 1) AS week4_retention_pct
FROM user_milestones m
LEFT JOIN wk4 w ON w.user_id = m.user_id
WHERE m.signup_date <= '2026-05-27'
GROUP BY m.device
ORDER BY week4_retention_pct DESC;

-- -------------------------------------------------------------
-- F) Feature adoption: mentor booking (launched 1 Sep 2025)
-- -------------------------------------------------------------
-- F1) Each month: share of active users who booked a mentor session
SELECT DATE_FORMAT(event_date, '%Y-%m') AS month,
       COUNT(DISTINCT user_id) AS active_users,
       COUNT(DISTINCT CASE WHEN event_name = 'mentor_session_booked' THEN user_id END) AS mentor_users,
       ROUND(100 * COUNT(DISTINCT CASE WHEN event_name = 'mentor_session_booked' THEN user_id END)
                 / COUNT(DISTINCT user_id), 1) AS adoption_pct
FROM events
WHERE event_date >= '2025-09-01'
GROUP BY 1
ORDER BY 1;

-- F2) Are mentor users still active 90+ days after signup?
--     Users who signed up 1 Sep 2025 - 31 Mar 2026 (so 90 days fit in the data).
--     Note: this shows an association, not proof that mentoring causes retention;
--     more engaged users may simply be more likely to book a mentor.
SELECT CASE WHEN did_book_mentor = 1 THEN 'Booked a mentor' ELSE 'Never booked' END AS user_group,
       COUNT(*) AS users,
       ROUND(100 * AVG(DATEDIFF(last_active_date, signup_date) >= 90), 1) AS still_active_after_90_days_pct
FROM user_milestones
WHERE signup_date BETWEEN '2025-09-01' AND '2026-03-31'
  AND did_profile = 1
GROUP BY 1;

-- -------------------------------------------------------------
-- G) Courses: enrolments and completion rate
-- -------------------------------------------------------------
SELECT c.course_name, c.category, c.module_count,
       COUNT(DISTINCT CASE WHEN e.event_name = 'course_enrolled'  THEN e.user_id END) AS enrolled,
       COUNT(DISTINCT CASE WHEN e.event_name = 'course_completed' THEN e.user_id END) AS completed,
       ROUND(100 * COUNT(DISTINCT CASE WHEN e.event_name = 'course_completed' THEN e.user_id END)
                 / COUNT(DISTINCT CASE WHEN e.event_name = 'course_enrolled'  THEN e.user_id END), 1) AS completion_pct
FROM courses c
JOIN events e ON e.course_id = c.course_id
GROUP BY c.course_name, c.category, c.module_count
ORDER BY completion_pct DESC;

-- -------------------------------------------------------------
-- H) Funding applications by business stage
-- -------------------------------------------------------------
SELECT business_stage,
       COUNT(*) AS users,
       SUM(did_start_funding)  AS started,
       SUM(did_submit_funding) AS submitted,
       ROUND(100 * SUM(did_submit_funding) / NULLIF(SUM(did_start_funding), 0), 1) AS submit_rate_pct,
       ROUND(100 * AVG(did_submit_funding), 1) AS submitted_pct_of_users
FROM user_milestones
GROUP BY business_stage
ORDER BY submitted_pct_of_users DESC;
