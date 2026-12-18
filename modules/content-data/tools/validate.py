#!/usr/bin/env python3
"""Sanity checks for content-data: valid JSON, unique ids, sorted thresholds,
and references to the shop and sim-core modules (when those folders exist)."""
import json, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
GYM = os.path.join(ROOT, "..")
D = lambda n: json.load(open(os.path.join(ROOT, "data", n)))
fails = []
def check(cond, msg):
    print(("ok   " if cond else "FAIL ") + msg)
    if not cond: fails.append(msg)

files = sorted(f for f in os.listdir(os.path.join(ROOT, "data")) if f.endswith(".json"))
for f in files:
    try: D(f); check(True, f"{f} parses")
    except Exception as e: check(False, f"{f} parses ({e})")

ex = D("exercises.json"); groups = {g["id"] for g in D("muscle_groups.json")["groups"]}
ids = [e["id"] for e in ex["exercises"] + ex["cardio"]]
check(len(ids) == len(set(ids)), "exercise ids unique")
for e in ex["exercises"]:
    check(set(e["muscles"]) <= groups, f"{e['id']} uses known muscle groups")
    check(e["elite_1rm"] > e["base_1rm"], f"{e['id']} elite > base")

st = D("body_stages.json")["stages"]
th = [s["min_avg_muscle"] for s in st]
check(th == sorted(th) and len(set(th)) == len(th), "body stage thresholds strictly increase")
check([s["target_day"] for s in st] == sorted(s["target_day"] for s in st), "body stage target days increase")

m = D("milestones.json")
mids = [c["id"] for sec in m if isinstance(m[sec], list) and sec != "notes" for c in m[sec]]
check(len(mids) == len(set(mids)), "milestone ids unique")
for c in m["plate_clubs"]:
    check(c["kg"] == 20 + 40 * c["plates"], f"{c['id']} plate math ({c['kg']} kg)")

foods = D("foods.json")["foods"]
check(len({f['id'] for f in foods}) == len(foods), "food ids unique")

shop = os.path.join(GYM, "shop-upgrades", "shop", "data", "items.json")
if os.path.exists(shop):
    items = {i["id"] for i in json.load(open(shop))["items"]}
    for e in ex["exercises"] + ex["cardio"]:
        check(e["equipment"] in items, f"{e['id']} equipment '{e['equipment']}' exists in shop items.json")
gs = os.path.join(GYM, "sim-core", "core", "gs_data.gd")
if os.path.exists(gs):
    src = open(gs).read()
    sim_foods = re.findall(r'^\t"(\w+)": \{\n\t\t"name"', src, re.M)
    for fid in ("boiled_chicken", "chicken_bucket", "rice_bowl", "protein_shake", "mass_gainer", "oats_pb", "salad", "burger"):
        check(fid in src, f"food '{fid}' exists in sim-core GSData")
    for lid in ("squat", "bench", "deadlift", "ohp", "row", "curl", "leg_press", "calf_raise"):
        check(f'"{lid}": {{' in src, f"lift '{lid}' exists in sim-core GSData")
print(f"\n{len(fails)} failed")
sys.exit(1 if fails else 0)
