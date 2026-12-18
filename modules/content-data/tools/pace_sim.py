#!/usr/bin/env python3
"""Pacing simulation for the gym game's progression numbers.

A Python port of the growth and strength maths in sim-core (core/gym_sim.gd),
plus the day clock from content-data/data/day_clock.json. It plays a simulated
player day by day, inside the daily time and energy limits, and reports when
body stages and plate clubs land, compared with the targets in the data files.

Usage:
  python3 tools/pace_sim.py                 # proposed tuning (progression.json)
  python3 tools/pace_sim.py --current       # sim-core's current constants
  python3 tools/pace_sim.py --days 200 --player casual|decent|tryhard --csv out.csv

No dependencies beyond the Python standard library.
"""
import argparse
import csv
import json
import math
import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "data")

MUSCLES = ["chest", "back", "shoulders", "arms", "core", "glutes", "quads", "hamstrings", "calves"]

# sim-core's constants as of 2026-12-18 (core/gym_sim.gd), for --current.
CURRENT = {
    "growth_rate": 0.004, "newbie_bonus": 0.0, "newbie_days": 1,
    "neural_rate": 0.006, "muscle_share": 0.7, "neural_share": 0.3,
    "muscle_exponent": 1.3, "technique_per_star": 0.025, "technique_rate": 0.04,
    "ceiling_exponent": 1.5,
}


def load(name):
    with open(os.path.join(DATA, name)) as f:
        return json.load(f)


class Player:
    """Plays like a person: form depends on skill and how hard the rep is."""
    PROFILES = {
        # skill: mean form at easy reps; sets: working sets per exercise;
        # reps: target reps; rest_every: rest day cadence; eat: share of protein target hit
        "casual":  {"skill": 0.60, "sets": 3, "reps": 10, "rest_every": 3, "eat": 0.80, "sleep": 7.0},
        "decent":  {"skill": 0.75, "sets": 3, "reps": 8,  "rest_every": 4, "eat": 1.00, "sleep": 8.0},
        "tryhard": {"skill": 0.90, "sets": 4, "reps": 6,  "rest_every": 7, "eat": 1.05, "sleep": 8.5},
    }

    def __init__(self, profile):
        self.p = self.PROFILES[profile]


class Sim:
    def __init__(self, tuning, exercises, clock, rng):
        self.t = tuning
        self.ex = {e["id"]: e for e in exercises["exercises"]}
        self.clock = clock
        self.rng = rng
        self.day = 1
        self.mass = {g: 0.05 for g in MUSCLES}
        self.peak = dict(self.mass)
        self.fatigue = {g: 0.0 for g in MUSCLES}
        self.stim = {g: 0.0 for g in MUSCLES}
        self.lifts = {i: {"neural": 0.0, "technique": 1.0, "best_weight": 0.0,
                          "stale": 0.0, "last_bracket": ""} for i in self.ex}
        self.energy = 100.0
        self.minutes_used = 0
        self.body_fat_pct = 22.0
        lean = self.lean()
        self.fat_kg = lean * self.body_fat_pct / (100 - self.body_fat_pct)
        self.sets_today = 0

    # --- body -------------------------------------------------------------
    def avg_mass(self):
        return sum(self.mass.values()) / len(self.mass)

    def lean(self):
        return 52.0 + 30.0 * self.avg_mass()

    def bodyweight(self):
        return self.lean() + self.fat_kg

    # --- strength (same shape as sim-core base_1rm) -------------------------
    def muscle_factor(self, lid):
        sh = self.ex[lid]["muscles"]
        return sum(self.mass[g] * s for g, s in sh.items()) / sum(sh.values())

    def base_1rm(self, lid):
        e, L, t = self.ex[lid], self.lifts[lid], self.t
        strength = t["muscle_share"] * self.muscle_factor(lid) ** t["muscle_exponent"] + t["neural_share"] * L["neural"]
        tech = 1.0 + t["technique_per_star"] * (L["technique"] - 1.0)
        return (e["base_1rm"] + (e["elite_1rm"] - e["base_1rm"]) * strength) * tech

    def prime(self, lid):
        sh = self.ex[lid]["muscles"]
        return max(sh, key=sh.get)

    def current_1rm(self, lid):
        f = self.fatigue[self.prime(lid)]
        return self.base_1rm(lid) * (1 - 0.25 * f / 100) * (0.88 + 0.12 * self.energy / 100)

    # --- a set -------------------------------------------------------------
    def do_set(self, lid, weight, target_reps, skill):
        e = self.ex[lid]
        cost = e["minutes_per_set"]
        if self.minutes_used + cost > self.clock["day"]["minutes_per_day"] or self.energy < 5:
            return None
        rel = weight / max(0.1, self.current_1rm(lid))
        max_reps = 30.0 * (1.0 / rel - 1.0) + 1.0 if rel > 0 else 99
        sh = e["muscles"]
        reps, forms = 0, []
        for _ in range(target_reps):
            rir = max_reps - reps - 1.0
            diff = min(1.0, max(0.0, 1.0 - rir / 6.0))
            # Form: skill minus a bit at hard reps, with noise (approximates GSRepMinigame).
            form = max(0.0, min(1.0, self.rng.gauss(skill - 0.15 * diff, 0.08)))
            success = rir >= -1.0 and not (diff >= 0.75 and self.rng.random() > 0.55 + 0.4 * skill)
            for g, s in sh.items():
                self.fatigue[g] = min(100.0, self.fatigue[g] + 2.4 * rel * s * (1.5 - 0.5 * form))
            if not success:
                break
            reps += 1
            forms.append(form)
            prox = 1.0 if rir <= 4.0 else max(0.2, 1.0 - (rir - 4.0) * 0.15)
            gate = 1.0 if rel >= 0.3 else 0.3
            st = form * prox * gate
            for g, s in sh.items():
                self.stim[g] += st * s * (1.0 - self.fatigue[g] / 130.0)
            L = self.lifts[lid]
            L["technique"] = min(5.0, max(1.0, L["technique"] + self.t["technique_rate"] * (form - 0.5) / (0.5 + L["technique"] * 0.3)))
        L = self.lifts[lid]
        avg_form = sum(forms) / max(1, len(forms))
        bracket = "strength" if reps <= 5 else ("hypertrophy" if reps <= 12 else "endurance")
        if reps > 0 and rel >= 0.7:
            L["neural"] = min(1.0, L["neural"] + self.t["neural_rate"] * reps * avg_form * (1 - L["neural"]) * (1 - L["stale"]) * (rel - 0.5) * 2.0)
        if reps > 0:
            if rel < 0.6 and avg_form > 0.6:
                L["stale"] = max(0.0, L["stale"] - 0.06)
            elif bracket == L["last_bracket"]:
                L["stale"] = min(1.0, L["stale"] + 0.025)
            else:
                L["stale"] = max(0.0, L["stale"] - 0.05)
            L["last_bracket"] = bracket
            L["best_weight"] = max(L["best_weight"], weight)
        self.energy = max(0.0, self.energy - e["energy_per_set"])
        self.minutes_used += cost
        self.sets_today += 1
        return reps

    # --- overnight ----------------------------------------------------------
    def sleep(self, hours, quality, protein_factor, kcal_balance):
        t = self.t
        pf = max(0.3, min(1.1, protein_factor))
        cf = max(0.5, min(1.25, 1.0 + kcal_balance / 2000.0))
        sf = max(0.4, min(1.1, hours / 8.0)) * (0.7 + 0.3 * quality)
        newbie = 1.0 + t["newbie_bonus"] * max(0.0, 1.0 - (self.day - 1) / max(1, t["newbie_days"]))
        lean_before = self.lean()
        for g in MUSCLES:
            if self.stim[g] > 0:
                m = self.mass[g]
                ceil = max(0.0, 1.0 - m) ** t["ceiling_exponent"]
                memory = 2.0 if m < self.peak[g] - 0.01 else 1.0
                self.mass[g] = min(1.0, m + self.stim[g] * t["growth_rate"] * pf * sf * cf * ceil * memory * newbie)
                self.peak[g] = max(self.peak[g], self.mass[g])
            self.stim[g] = 0.0
            self.fatigue[g] = max(0.0, self.fatigue[g] - 7.0 * hours * (0.5 + 0.5 * quality) * (0.7 + 0.3 * pf))
        lean_gain_kcal = max(0.0, self.lean() - lean_before) * 3000
        self.fat_kg = max(1.0, self.fat_kg + (kcal_balance - lean_gain_kcal) / 7700.0 * 2.0)
        self.body_fat_pct = 100 * self.fat_kg / self.bodyweight()
        self.day += 1
        self.energy = 100.0
        self.minutes_used = 0
        self.sets_today = 0


# A push / pull / legs split, with equipment unlocking as the crew buys it
# (guess at a normal purchase order: dumbbells ~day 5, pull-up bar ~day 8,
# lat pulldown ~day 20, leg press ~day 25).
PLAN = [
    [("bench", 1.0), ("ohp", 1.0), ("dumbbell_fly", 0.7), ("lateral_raise", 0.7), ("dip", 0.0)],
    [("deadlift", 0.7), ("row", 1.0), ("pull_up", 0.0), ("lat_pulldown", 0.7), ("curl", 0.7)],
    [("squat", 1.0), ("leg_press", 0.7), ("calf_raise", 0.7)],
]
UNLOCK_DAY = {"curl": 5, "lateral_raise": 5, "dumbbell_fly": 5, "pull_up": 8, "dip": 8,
              "lat_pulldown": 20, "leg_press": 25}


def run(tuning, profile="decent", days=150, seed=7, verbose=False):
    rng = random.Random(seed)
    ex = load("exercises.json")
    clock = load("day_clock.json")
    stages = load("body_stages.json")["stages"]
    clubs = load("milestones.json")["plate_clubs"]
    s = Sim(tuning, ex, clock, rng)
    pl = Player(profile).p
    rows, stage_hit, club_hit = [], {}, {}
    train_day = 0
    real_min_per_day = clock["day"]["real_minutes_per_day_target"]
    for d in range(days):
        # Fixed daily chores eat clock first: job shift on 5 of 7 days, travel, meals, shower.
        if d % 7 < 5:
            s.minutes_used += 240 + 30
            s.energy -= 15
        s.minutes_used += 4 * 20 + 10  # meals + shower
        rest = (d + 1) % pl["rest_every"] == 0
        if not rest:
            s.minutes_used += clock["actions"][1]["minutes"]  # warm-up
            # Players love testing maxes: a fresh top single on the day's main lift
            # every session for the first 20, then every other one (after warm-up).
            main = ["bench", "deadlift", "squat"][train_day % 3]
            if train_day % 2 == 0 or train_day < 20:
                e = s.ex[main]
                w = max(e["bar"], math.floor(s.current_1rm(main) * 0.97 / 2.5) * 2.5)
                s.do_set(main, w, 1, pl["skill"])
            for lid, w in PLAN[train_day % 3]:
                if UNLOCK_DAY.get(lid, 0) > s.day or lid in ("pull_up", "dip"):
                    continue  # bodyweight lifts need sim-core support; skipped here
                sets = pl["sets"] if w >= 1.0 else max(2, pl["sets"] - 1)
                for _ in range(sets):
                    e = s.ex[lid]
                    one = s.current_1rm(lid)
                    pct = {6: 0.80, 8: 0.75, 10: 0.70}[pl["reps"]]
                    step = 2.5 if e["bar"] > 0 else 1.0
                    weight = max(e["bar"], round(one * pct / step) * step)
                    if s.do_set(lid, weight, pl["reps"], pl["skill"]) is None:
                        break
            train_day += 1
        bw = s.bodyweight()
        protein_factor = pl["eat"]
        kcal_balance = 500 * pl["eat"] - 200 * (1 - pl["eat"])  # bulking
        s.sleep(pl["sleep"], 0.8, protein_factor, kcal_balance)
        am = s.avg_mass()
        hours = s.day * real_min_per_day / 60.0
        for st in stages:
            if am >= st["min_avg_muscle"] and st["id"] not in stage_hit:
                stage_hit[st["id"]] = s.day - 1
        for c in clubs:
            if s.lifts[c["lift"]]["best_weight"] >= c["kg"] and c["id"] not in club_hit:
                club_hit[c["id"]] = s.day - 1
        rows.append({
            "day": s.day, "real_hours": round(hours, 1), "avg_muscle": round(am, 3),
            "chest": round(s.mass["chest"], 3), "quads": round(s.mass["quads"], 3),
            "body_fat_pct": round(s.body_fat_pct, 1), "bodyweight_kg": round(bw, 1),
            "bench_1rm": round(s.base_1rm("bench"), 1), "squat_1rm": round(s.base_1rm("squat"), 1),
            "deadlift_1rm": round(s.base_1rm("deadlift"), 1),
            "bench_best": s.lifts["bench"]["best_weight"], "squat_best": s.lifts["squat"]["best_weight"],
            "deadlift_best": s.lifts["deadlift"]["best_weight"],
        })
    return rows, stage_hit, club_hit, stages, clubs


def report(tuning, label, profile, days, seed=7):
    rows, stage_hit, club_hit, stages, clubs = run(tuning, profile, days, seed)
    print(f"\n=== {label} | player: {profile} | {days} days ===")
    for d in (4, 10, 30, 60, 90, 120, 150, 200):
        if d <= len(rows):
            r = rows[d - 1]
            print(f"  day {r['day']:3d} ({r['real_hours']:5.1f} h)  muscle {r['avg_muscle']:.2f}  bf {r['body_fat_pct']:4.1f}%  "
                  f"bw {r['bodyweight_kg']:5.1f}  bench {r['bench_1rm']:5.1f}  squat {r['squat_1rm']:5.1f}  dead {r['deadlift_1rm']:5.1f}")
    print("  body stages (target day -> sim day):")
    for st in stages:
        print(f"    {st['name']:<24} target {st['target_day']:>3}  sim {stage_hit.get(st['id'], '-')}")
    print("  plate clubs (target day -> sim day):")
    for c in clubs:
        print(f"    {c['name']:<30} target {c['target_day']:>3}  sim {club_hit.get(c['id'], '-')}")
    return rows, stage_hit, club_hit


def score(tuning, days=200):
    """Sum of squared log errors between target and simulated days (decent player)."""
    _, stage_hit, club_hit, stages, clubs = run(tuning, "decent", days)
    err = 0.0
    for st in stages[1:]:
        if st["target_day"] <= days:
            got = stage_hit.get(st["id"], days * 1.5)
            err += math.log(got / st["target_day"]) ** 2
    for c in clubs:
        if c["target_day"] <= days and c["target_day"] > 2:
            got = club_hit.get(c["id"], days * 1.5)
            err += math.log(got / c["target_day"]) ** 2
    return err


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--current", action="store_true", help="use sim-core's current constants")
    ap.add_argument("--player", default="decent", choices=list(Player.PROFILES))
    ap.add_argument("--days", type=int, default=150)
    ap.add_argument("--csv", help="write the daily curve to this CSV")
    a = ap.parse_args()
    if a.current:
        tuning, label = CURRENT, "sim-core current constants"
    else:
        tuning, label = load("progression.json")["sim_tuning_proposal"]["values"], "proposed tuning"
    rows, _, _ = report(tuning, label, a.player, a.days)
    if a.csv:
        with open(a.csv, "w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=list(rows[0]))
            w.writeheader()
            w.writerows(rows)
        print("  wrote", a.csv)
