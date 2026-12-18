#!/usr/bin/env python3
"""Write spreadsheet views of the content data to sheets/*.csv.

The JSON files in data/ are the source of truth; edit those, then re-run this
to refresh the CSVs (open them in Google Sheets, Excel or Numbers to eyeball numbers).
"""
import csv, json, os
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
D = lambda n: json.load(open(os.path.join(ROOT, "data", n)))
OUT = os.path.join(ROOT, "sheets")
os.makedirs(OUT, exist_ok=True)


def write(name, header, rows):
    with open(os.path.join(OUT, name), "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(header)
        w.writerows(rows)


ex = D("exercises.json")
groups = [g["id"] for g in D("muscle_groups.json")["groups"]]
write("exercises.csv",
      ["id", "name", "gym_name", "category", "equipment", "base_1rm", "elite_1rm", "bar", "minutes_per_set", "energy_per_set", "rhythm", "start"] + groups,
      [[e["id"], e["name"], e["gym_name"], e["category"], e["equipment"], e["base_1rm"], e["elite_1rm"], e["bar"],
        e["minutes_per_set"], e["energy_per_set"], e["rhythm"], e["unlocked_at_start"]] + [e["muscles"].get(g, "") for g in groups]
       for e in ex["exercises"]])

st = D("body_stages.json")
write("body_stages.csv", ["id", "name", "min_avg_muscle", "target_day", "target_hours", "blurb"],
      [[s["id"], s["name"], s["min_avg_muscle"], s["target_day"], s["target_hours"], s["blurb"]] for s in st["stages"]])

m = D("milestones.json")
rows = []
for sec in ("plate_clubs", "total_clubs", "bodyweight_goals"):
    for c in m[sec]:
        rows.append([sec, c["id"], c["name"], c.get("lift", ""), c.get("kg", c.get("x_bodyweight", c.get("reps", ""))),
                     c.get("target_day", ""), c.get("target_hours", ""), c["rewards"].get("money", ""), c["rewards"].get("title", "")])
write("milestones.csv", ["section", "id", "name", "lift", "kg_or_x_bw_or_reps", "target_day", "target_hours", "money", "title"], rows)

fd = D("foods.json")
write("foods.csv", ["id", "name", "kcal", "protein", "volume", "price", "mood", "minutes", "source", "tags"],
      [[x["id"], x["name"], x["kcal"], x["protein"], x["volume"], x["price"], x["mood"], x["minutes"], x["source"], " ".join(x["tags"])] for x in fd["foods"]])

dc = D("day_clock.json")
write("day_clock_actions.csv", ["id", "name", "minutes", "energy", "note"],
      [[a["id"], a["name"], a["minutes"], a["energy"], a.get("note", "")] for a in dc["actions"]])

pr = D("progression.json")
t = pr["sim_tuning_proposal"]
write("sim_tuning.csv", ["key", "proposed", "current_sim_core"],
      [[k, v, t["current_sim_core"].get(k, "")] for k, v in t["values"].items()])
tc = pr["target_curves"]
write("target_curves.csv", tc["columns"], tc["rows"])
print("wrote", sorted(os.listdir(OUT)))
