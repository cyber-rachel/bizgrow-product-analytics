# 📱 BizGrow Product Analytics

An end-to-end product analytics project for a digital learning app for small businesses. It goes from raw app event logs to automated data quality checks, a cleaned SQL data model and a four-page Power BI dashboard. The dashboard tracks the **user journey funnel, cohort retention, feature adoption and data quality**, using **MySQL and Power BI (DAX)**.

> ⚠️ **Note:** The data in this project is **synthetic**. BizGrow is a fictional app, and all users, events and figures were generated with `scripts/generate_data.py` for a portfolio exercise. Data quality problems (duplicates, test accounts, clock errors, a tracking outage) were planted in the raw logs on purpose, to practise detecting and fixing them.

<p align="center">
  <img src="images/overview.png" alt="BizGrow Product Analytics – Overview page" width="100%">
</p>

---

# 📖 Project Overview

BizGrow is a mobile and web app that helps entrepreneurs grow their businesses. Users sign up, complete a business profile, take short courses (business planning, bookkeeping, pricing, pitching and more), book sessions with mentors and apply for funding. Most users are in Nigeria (Lagos, FCT Abuja, Oyo, Rivers, Kano and others).

The product team wants to know:
- Where do users drop out of the journey from signup to funding application?
- Did the **onboarding redesign** (15 January 2026) work?
- How many users come back, and which acquisition channels bring users who stay?
- Is the new **mentor booking feature** (launched 1 September 2025) being used, and does it relate to retention?
- Can we trust the data? The app's event tracking had known problems.

The project covers **6,000 users and 54,252 cleaned events** from January 2025 to June 2026.

---

# 🎯 Project Objectives

- Load the raw event logs into MySQL and **check data quality before any analysis**.
- Build an **automated tracking outage monitor** that flags days when event volume drops abnormally.
- Clean the data and document every fix.
- Measure the **conversion funnel**, **monthly cohort retention**, **week-4 retention** by channel and device, and **feature adoption**.
- Build an interactive four-page Power BI dashboard with clear, actionable insights.

---

# 🛠 Tools & Technologies

| Area | Tools & Techniques |
|---|---|
| Data generation | Python (pandas, NumPy) |
| Database | MySQL 8 (MySQL Workbench) |
| SQL | `LOAD DATA`, CTEs, window functions (`AVG() OVER`, `LAG`, `FIRST_VALUE`), conditional aggregation, `STR_TO_DATE`, `BINARY` comparisons |
| Data modelling | Power BI model with a Calendar table and a disconnected Funnel Steps table |
| DAX | `CALCULATE`, `DIVIDE`, `DISTINCTCOUNT`, `SWITCH`, `SELECTEDVALUE`, `TOPN`, `MAXX`, `LOOKUPVALUE`, `RELATED`, `DATEDIFF` |
| Visualisation | Power BI: funnel, cohort heatmap (conditional formatting), synced slicers, page navigator, custom JSON theme |

---

# 📂 Dataset

| File | Rows | Description |
|---|---|---|
| `data/users.csv` | 6,035 | One row per user: signup time, state, gender, age group, business stage, acquisition channel, device, email domain |
| `data/events.csv` | 56,522 | Raw app event log: signups, profile completions, course enrolments, module and course completions, sessions, mentor bookings, funding applications |
| `data/courses.csv` | 8 | Course name, category and number of modules |

---

# 🧹 Data Quality Checks (SQL)

Before any analysis, `02_data_quality_checks.sql` runs 9 checks and saves the results to a `dq_summary` table, which feeds the dashboard's Data Quality page.

| Check | Rows | Action |
|---|---|---|
| Events with inconsistent device text (`android`, `IOS`, `web `) | 1,696 | Standardised to Android / iOS / Web |
| Events from internal test accounts | 1,596 | Removed |
| Duplicate event rows (double-fired events) | 449 | Removed, keeping one copy |
| Users with inconsistent state text (`LAGOS`, ` Lagos `) | 241 | Trimmed and recapitalised |
| Events with a missing user_id | 140 | Removed |
| Events dated after the data period | 110 | Removed (device clock error) |
| Events dated before the user signed up | 90 | Removed (device clock error) |
| Users with a missing age group | 60 | Kept, labelled "Unknown" |
| Internal test accounts | 35 | Removed from users and events |

**Result:** 56,522 raw events → **54,252 clean events** (4.0% removed), and 6,035 → **6,000 real users**.

## 🚨 Tracking Outage Monitor

The script also counts events per device per day and compares each day with that device's **average over the previous 7 days**. A day below **35% of normal** is flagged as an alert:

```sql
AVG(events) OVER (PARTITION BY device ORDER BY event_date
                  ROWS BETWEEN 7 PRECEDING AND 1 PRECEDING) AS avg_prev_7_days
```

It flagged **3 days (18–20 November 2025)** when Android events fell by about 75% while iOS and Web stayed normal. Users don't all leave at once on one device type, so this points to **broken tracking in the Android app**, not lost users. A real team would fix the tracking and treat those days' Android numbers with caution.

<p align="center">
  <img src="images/data_quality.png" alt="Data Quality page" width="100%">
</p>

---

# 🔗 Data Model (Power BI)

<p align="center">
  <img src="images/data_model.png" alt="Power BI data model" width="100%">
</p>

- **user_milestones** (one row per user, with a 0/1 flag for each milestone they reached) is built in SQL and used as the user dimension.
- **events** is the fact table, linked to user_milestones, courses and a DAX **Calendar** table.
- **cohort_retention**, **dq_summary** and **dq_daily_volume** are pre-aggregated summary tables from SQL.
- A disconnected **Funnel Steps** table and a `SWITCH` measure keep the funnel stages in order and responsive to slicers.

---

# 🧮 Key DAX Measures

```DAX
Funnel Users =
SWITCH(SELECTEDVALUE('Funnel Steps'[Step No]),
    1, [Total Users], 2, [Profile Completed], 3, [Enrolled],
    4, [Course Completed], 5, [Funding Submitted])

Week 4 Retained =
CALCULATE(DISTINCTCOUNT(events[user_id]),
    events[event_name] <> "signup",
    events[Days Since Signup] >= 28, events[Days Since Signup] <= 34,
    user_milestones[signup_date] <= DATE(2026,5,27))

Best Channel =
MAXX(TOPN(1, VALUES(user_milestones[acquisition_channel]), [Week 4 Retention %]),
     user_milestones[acquisition_channel])
```

## 💡 Decisions Worth Explaining

- **A strict funnel.** Each step counts only users who also completed every earlier step, so the funnel can never go up.
- **Fair cohort retention.** A cohort's period only appears once every user in it has had the full 30 days. Otherwise recent cohorts would look worse than they are.
- **Week-4 retention only for users who signed up by 27 May 2026**, so day 34 falls inside the data.
- **"Active" means doing something, not just signing up.** This changes the numbers: May 2026 mentor adoption is 19.3% if sign-up-only users count as active, and **20.9%** if they don't. I chose the second definition and wrote it down.

---

# 📊 Dashboard Pages

| Page | What it shows |
|---|---|
| **Overview** | KPIs, the user journey funnel, and profile completion by signup month (before and after the redesign) |
| **Retention** | Monthly cohort heatmap (M0–M6), and week-4 retention by acquisition channel and device |
| **Engagement** | Mentor booking adoption trend, mentor users vs others after 90 days, course completion and funding applications by business stage |
| **Data Quality** | The 9 SQL checks, and the Android tracking outage monitor |

All pages share synced slicers (channel, device, business stage, state, signup month) and a page navigator.

<p align="center">
  <img src="images/retention.png" alt="Retention page" width="100%">
</p>

<p align="center">
  <img src="images/engagement.png" alt="Engagement page" width="100%">
</p>

---

# 📈 Key Metrics

| Metric | Value |
|---|---|
| Users | 6,000 |
| Profile completion | 58.5% (70.7% after the redesign) |
| Course completion (of users who enrolled) | 37.2% |
| Week-4 retention | 17.6% |
| Month-1 retention | 22.3% |
| Funding applications submitted | 165 (2.8% of users) |
| Users who booked a mentor | 987 |

---

# 📌 Key Insights & Recommendations

1. **The biggest leak is finishing courses.** 41% of users enrol, but only **37% of those finish**.
   → *Shorten courses or split them into smaller parts. Send reminders after a user stops mid-course.*
2. **Shorter courses get finished.** Registering Your Business (3 modules) has **60.6%** completion; Bookkeeping (6 modules) has **25.1%**.
   → *Split Bookkeeping into two shorter courses.*
3. **The onboarding redesign worked.** Profile completion rose from **52.5% to 70.7%** for users who signed up after 15 January 2026.
   → *Keep it, and apply the same approach to course enrolment.*
4. **Referral users stay twice as long as paid-ads users** (25.1% vs 11.9% week-4 retention). Partner programmes are close behind referrals (22.3%).
   → *Move budget from paid ads to referral rewards and partner programmes.*
5. **Most users who leave do so in the first month.** Month-1 retention is 22.3% and month-3 is 4.8%.
   → *Focus engagement efforts on the first 30 days.*
6. **Web users drop off fastest** (14.3% week-4 retention, against 20.9% on iOS).
   → *Review the web experience, and encourage web users to install the app.*
7. **Mentor booking is growing** (from 16% to about 21% of active users), and **17.7%** of mentor users were still active after 90 days, against **2.3%** of others. This is a link, not proof: engaged users may simply book mentors more.
   → *Test it properly. Offer a free mentor session to a random group of new users and compare their retention.*
8. **Data quality matters.** 4% of raw events were bad, and a 3-day Android tracking outage would have looked like a sudden drop in users.
   → *Keep the daily outage monitor running and alert the engineering team automatically.*

---

# 📁 Repository Structure

```
bizgrow-product-analytics
│
├── README.md
├── BizGrow_Product_Analytics.pbix     # Power BI dashboard (4 pages)
├── BizGrow_Theme.json                 # Custom Power BI theme
│
├── data
│   ├── users.csv
│   ├── events.csv                     # Raw synthetic event log (unchanged)
│   └── courses.csv
│
├── sql
│   ├── 01_setup_and_load.sql          # Create the database and load the raw CSVs
│   ├── 02_data_quality_checks.sql     # 9 checks + tracking outage monitor
│   ├── 03_clean_tables.sql            # Build clean users and events tables
│   └── 04_analysis.sql                # Funnel, cohorts, retention, adoption
│
├── scripts
│   └── generate_data.py               # Generates the synthetic data (seed 42)
│
└── images
    ├── overview.png
    ├── retention.png
    ├── engagement.png
    ├── data_quality.png
    └── data_model.png
```

---

# ▶️ How to Use

1. Download the repository.
2. In MySQL Workbench, run `SET GLOBAL local_infile = 1;`, and add `OPT_LOCAL_INFILE=1` under your connection's **Advanced → Others** settings.
3. In `sql/01_setup_and_load.sql`, change the three file paths to your `data` folder (use forward slashes), then run the four SQL scripts in order.
4. Open `BizGrow_Product_Analytics.pbix` in **Power BI Desktop**. If asked, point the MySQL connection to `localhost`, database `bizgrow`, then click **Refresh**.

---

# 👩🏽‍💻 Author

**Rachel Konadu Gyamfi**
Data Analyst · Power BI · SQL · Excel · Python

[LinkedIn](https://linkedin.com/in/rachel-konadu-gyamfi) · [GitHub](https://github.com/cyber-rachel) · [Portfolio](https://cyber-rachel.github.io)
