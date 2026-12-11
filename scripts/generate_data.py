"""Synthetic product-analytics data for a fictional entrepreneur learning app ("BizGrow").

Outputs: users.csv, events.csv, courses.csv
Analysis window: 1 Jan 2025 - 30 Jun 2026.
Includes realistic patterns plus deliberate data-quality problems to detect.
"""
import numpy as np
import pandas as pd
from datetime import datetime, timedelta

rng = np.random.default_rng(42)
START = datetime(2025, 1, 1)
END = datetime(2026, 6, 30, 23, 59, 59)
REDESIGN = datetime(2026, 1, 15)      # onboarding redesign -> higher profile completion
MENTOR_LAUNCH = datetime(2025, 9, 1)  # new feature: mentor booking
OUTAGE = (datetime(2025, 11, 18), datetime(2025, 11, 21))  # Android tracking outage

# ---------------- courses ----------------
courses = pd.DataFrame([
    ("C01", "Business Plan Basics", "Planning", 5),
    ("C02", "Bookkeeping for Small Businesses", "Finance", 6),
    ("C03", "Digital Marketing on a Budget", "Marketing", 5),
    ("C04", "Pitching to Investors", "Funding", 4),
    ("C05", "Pricing and Costing", "Finance", 4),
    ("C06", "Customer Service Essentials", "Operations", 3),
    ("C07", "Registering Your Business", "Legal", 3),
    ("C08", "Hiring Your First Employees", "Operations", 4),
], columns=["course_id", "course_name", "category", "module_count"])
course_w = np.array([22, 15, 18, 12, 10, 8, 9, 6], float); course_w /= course_w.sum()

# ---------------- users ----------------
N = 6000
days = (datetime(2026, 5, 31) - START).days
# signups grow over time
t = rng.beta(1.6, 1.1, N)
signup = [START + timedelta(days=float(x * days), seconds=int(rng.integers(0, 86400))) for x in t]
signup.sort()

states = ["Lagos", "FCT Abuja", "Oyo", "Rivers", "Kano", "Enugu", "Kaduna", "Ogun", "Anambra", "Edo"]
state_p = [.34, .15, .09, .08, .07, .06, .05, .06, .05, .05]
channels = ["Organic search", "Social media", "Referral", "Partner programme", "Paid ads"]
chan_p = [.22, .30, .14, .12, .22]
devices = ["Android", "iOS", "Web"]
users = pd.DataFrame({
    "user_id": [f"U{100000 + i}" for i in range(N)],
    "signup_ts": signup,
    "state": rng.choice(states, N, p=state_p),
    "gender": rng.choice(["Female", "Male"], N, p=[.52, .48]),
    "age_group": rng.choice(["18-24", "25-34", "35-44", "45+"], N, p=[.22, .43, .24, .11]),
    "business_stage": rng.choice(["Idea", "Early-stage", "Growth"], N, p=[.38, .44, .18]),
    "acquisition_channel": rng.choice(channels, N, p=chan_p),
    "device": rng.choice(devices, N, p=[.58, .15, .27]),
})
users["email_domain"] = rng.choice(["gmail.com", "yahoo.com", "outlook.com", "icloud.com"], N, p=[.7, .15, .1, .05])

chan_ret = {"Organic search": 1.0, "Social media": 0.8, "Referral": 1.35, "Partner programme": 1.25, "Paid ads": 0.65}
dev_ret = {"Android": 1.0, "iOS": 1.1, "Web": 0.8}
stage_ret = {"Idea": 0.85, "Early-stage": 1.0, "Growth": 1.15}

ev = []
def add(uid, name, ts, course=None, module=None, dev=None):
    if ts <= END:
        ev.append((uid, name, ts, course, module, dev))

for u in users.itertuples(index=False):
    s = u.signup_ts
    add(u.user_id, "signup", s, dev=u.device)
    mult = chan_ret[u.acquisition_channel] * dev_ret[u.device] * stage_ret[u.business_stage]
    p_profile = (0.72 if s >= REDESIGN else 0.55) * min(1.15, 0.85 + 0.15 * mult)
    if rng.random() > p_profile:
        # did not complete profile: maybe a couple of sessions then gone
        for _ in range(rng.integers(0, 3)):
            add(u.user_id, "session_start", s + timedelta(hours=float(rng.uniform(1, 240))), dev=u.device)
        continue
    t_prof = s + timedelta(minutes=float(rng.exponential(90)))
    add(u.user_id, "profile_completed", t_prof, dev=u.device)

    # lifetime in weeks (churn)
    weekly_churn = np.clip(0.16 / mult, 0.05, 0.4)
    uses_mentor = False
    lifetime = rng.geometric(weekly_churn)
    # learning journey
    enrolled = rng.random() < 0.72
    course_done = False
    if enrolled:
        cid = rng.choice(courses.course_id, p=course_w)
        nmod = int(courses.loc[courses.course_id == cid, "module_count"].iloc[0])
        t_enr = t_prof + timedelta(hours=float(rng.exponential(30)))
        add(u.user_id, "course_enrolled", t_enr, course=cid, dev=u.device)
        tt = t_enr
        done = 0
        for m in range(1, nmod + 1):
            if rng.random() > (0.78 if m == 1 else 0.86) * min(1.1, 0.9 + 0.1 * mult):
                break
            tt += timedelta(days=float(rng.exponential(3.5)))
            if (tt - s).days / 7 > lifetime + 1:
                break
            add(u.user_id, "module_completed", tt, course=cid, module=f"{cid}-M{m}", dev=u.device)
            done = m
        if done == nmod:
            course_done = True
            add(u.user_id, "course_completed", tt + timedelta(minutes=5), course=cid, dev=u.device)
    # funding application
    p_fund = 0.42 if course_done else (0.12 if enrolled else 0.04)
    if u.business_stage == "Idea":
        p_fund *= 0.6
    if rng.random() < p_fund:
        tf = s + timedelta(days=float(rng.uniform(3, max(4, lifetime * 7))))
        add(u.user_id, "funding_application_started", tf, dev=u.device)
        if rng.random() < 0.58:
            add(u.user_id, "funding_application_submitted", tf + timedelta(hours=float(rng.exponential(48))), dev=u.device)

    # weekly activity
    for w in range(lifetime):
        wk = s + timedelta(weeks=w)
        if wk > END:
            break
        if mult_active := (rng.random() < 0.62):
            for _ in range(rng.integers(1, 4)):
                ts = wk + timedelta(hours=float(rng.uniform(0, 168)))
                add(u.user_id, "session_start", ts, dev=u.device)
                r = rng.random()
                if r < 0.18:
                    add(u.user_id, "business_plan_tool_used", ts + timedelta(minutes=3), dev=u.device)
                elif r < 0.30:
                    add(u.user_id, "community_post", ts + timedelta(minutes=4), dev=u.device)
                if ts >= MENTOR_LAUNCH and rng.random() < 0.09:
                    add(u.user_id, "mentor_session_booked", ts + timedelta(minutes=6), dev=u.device)
                    if not uses_mentor:
                        uses_mentor = True
                        # mentor users stick around longer
                        lifetime = int(lifetime * 1.6) + 2

events = pd.DataFrame(ev, columns=["user_id", "event_name", "event_ts", "course_id", "module_id", "device"])

# ---------------- data-quality problems ----------------
# 1) Android tracking outage: drop 92% of Android non-signup events in the window
m = (events.device == "Android") & events.event_ts.between(*OUTAGE) & (events.event_name != "signup")
events = events.drop(events[m].sample(frac=0.92, random_state=1).index)

# 2) internal test accounts
test = pd.DataFrame({
    "user_id": [f"T{900 + i}" for i in range(35)],
    "signup_ts": [START + timedelta(days=int(d)) for d in rng.integers(0, 540, 35)],
    "state": "Lagos", "gender": rng.choice(["Female", "Male"], 35), "age_group": "25-34",
    "business_stage": "Growth", "acquisition_channel": "Organic search",
    "device": rng.choice(devices, 35), "email_domain": "bizgrow-staff.test",
})
tev = []
for u in test.itertuples(index=False):
    for name in ["signup", "profile_completed", "course_enrolled", "course_completed",
                 "funding_application_started", "funding_application_submitted"]:
        tev.append((u.user_id, name, u.signup_ts + timedelta(minutes=int(rng.integers(1, 60))), "C01", None, u.device))
    for _ in range(rng.integers(20, 60)):
        tev.append((u.user_id, "session_start", u.signup_ts + timedelta(hours=float(rng.uniform(0, 2000))), None, None, u.device))
users = pd.concat([users, test], ignore_index=True)
events = pd.concat([events, pd.DataFrame(tev, columns=events.columns)], ignore_index=True)

events = events.sort_values("event_ts").reset_index(drop=True)
events.insert(0, "event_id", [f"E{1000000 + i}" for i in range(len(events))])

# 3) exact duplicate rows (double-fired events)
dups = events.sample(frac=0.008, random_state=2)
events = pd.concat([events, dups], ignore_index=True)

# 4) missing user_id
idx = events.sample(n=140, random_state=3).index
events.loc[idx, "user_id"] = None

# 5) events timestamped before signup (device clock problems)
su = users.set_index("user_id").signup_ts
cand = events[events.event_name == "session_start"].sample(n=90, random_state=4).index
for i in cand:
    uid = events.at[i, "user_id"]
    if uid in su.index:
        events.at[i, "event_ts"] = su[uid] - timedelta(days=int(rng.integers(1, 30)))

# 6) future timestamps
fut = events.sample(n=12, random_state=5).index
events.loc[fut, "event_ts"] = [datetime(2027, 3, 1) + timedelta(days=int(d)) for d in rng.integers(0, 200, 12)]

# 7) messy text in device / state
messy = events.sample(frac=0.03, random_state=6).index
events.loc[messy, "device"] = events.loc[messy, "device"].map(
    lambda d: {"Android": "android", "iOS": "IOS", "Web": "web "}.get(d, d))
mu = users.sample(frac=0.04, random_state=7).index
users.loc[mu, "state"] = users.loc[mu, "state"].map(lambda s: rng.choice([s.upper(), s.lower(), f" {s} "]))
users.loc[users.sample(n=60, random_state=8).index, "age_group"] = None

events = events.sample(frac=1, random_state=9).reset_index(drop=True)  # raw logs arrive unordered
events["event_ts"] = pd.to_datetime(events["event_ts"]).dt.strftime("%Y-%m-%d %H:%M:%S")
users["signup_ts"] = pd.to_datetime(users["signup_ts"]).dt.strftime("%Y-%m-%d %H:%M:%S")

courses.to_csv("courses.csv", index=False)
users.to_csv("users.csv", index=False)
events.to_csv("events.csv", index=False)
print(len(users), "users;", len(events), "events")
print(events.event_name.value_counts())
