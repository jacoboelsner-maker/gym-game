class_name GSData
extends RefCounted
## Static game data for the training sim: muscle groups, lifts, foods.
## All numbers are first-pass guesses meant to be tuned in playtests.

const MUSCLES: Array[String] = [
	"chest", "back", "shoulders", "arms", "core",
	"glutes", "quads", "hamstrings", "calves",
]

## Lifts. "muscles" maps muscle group -> share of the stimulus (0..1).
## "base_1rm" is the 1RM in kg of an untrained starting character.
## "elite_1rm" is roughly what a maxed-out character can lift.
const LIFTS := {
	"squat": {
		"name": "Back Squat", "base_1rm": 60.0, "elite_1rm": 260.0, "bar": 20.0,
		"muscles": {"quads": 1.0, "glutes": 0.8, "hamstrings": 0.3, "core": 0.4, "back": 0.2},
	},
	"bench": {
		"name": "Bench Press", "base_1rm": 45.0, "elite_1rm": 200.0, "bar": 20.0,
		"muscles": {"chest": 1.0, "shoulders": 0.5, "arms": 0.5},
	},
	"deadlift": {
		"name": "Deadlift", "base_1rm": 70.0, "elite_1rm": 300.0, "bar": 20.0,
		"muscles": {"back": 1.0, "hamstrings": 0.8, "glutes": 0.8, "quads": 0.3, "core": 0.5},
	},
	"ohp": {
		"name": "Overhead Press", "base_1rm": 30.0, "elite_1rm": 120.0, "bar": 20.0,
		"muscles": {"shoulders": 1.0, "arms": 0.5, "core": 0.3},
	},
	"row": {
		"name": "Barbell Row", "base_1rm": 40.0, "elite_1rm": 170.0, "bar": 20.0,
		"muscles": {"back": 1.0, "arms": 0.5, "shoulders": 0.3},
	},
	"curl": {
		"name": "Dumbbell Curl", "base_1rm": 10.0, "elite_1rm": 45.0, "bar": 0.0,
		"muscles": {"arms": 1.0},
	},
	"leg_press": {
		"name": "Leg Press", "base_1rm": 100.0, "elite_1rm": 450.0, "bar": 0.0,
		"muscles": {"quads": 1.0, "glutes": 0.5},
	},
	"calf_raise": {
		"name": "Calf Raise", "base_1rm": 40.0, "elite_1rm": 200.0, "bar": 0.0,
		"muscles": {"calves": 1.0},
	},
}

## Foods. kcal and protein (g) per serving. "volume" is stomach space (0..1 of an
## empty stomach). "price" is in-game money for the shop thread to use.
## "tags" are free-form hooks (e.g. "chicken" counts toward chicken jokes).
const FOODS := {
	"boiled_chicken": {
		"name": "Boiled Chicken Breast (plain, sad)", "kcal": 165.0, "protein": 31.0,
		"volume": 0.10, "price": 3, "mood": -2.0, "tags": ["chicken", "bulk"],
	},
	"chicken_bucket": {
		"name": "Bucket of Boiled Chicken (12 breasts)", "kcal": 1980.0, "protein": 372.0,
		"volume": 1.10, "price": 30, "mood": -10.0, "tags": ["chicken", "bulk", "comedy"],
	},
	"rice_bowl": {
		"name": "Rice Bowl", "kcal": 400.0, "protein": 8.0,
		"volume": 0.20, "price": 2, "mood": 1.0, "tags": ["bulk"],
	},
	"protein_shake": {
		"name": "Protein Shake", "kcal": 150.0, "protein": 25.0,
		"volume": 0.08, "price": 2, "mood": 0.0, "tags": ["supplement"],
	},
	"mass_gainer": {
		"name": "Mass Gainer (2 scoops of regret)", "kcal": 1250.0, "protein": 50.0,
		"volume": 0.35, "price": 6, "mood": -1.0, "tags": ["bulk", "supplement"],
	},
	"oats_pb": {
		"name": "Oats with Peanut Butter", "kcal": 550.0, "protein": 20.0,
		"volume": 0.18, "price": 2, "mood": 3.0, "tags": ["bulk"],
	},
	"salad": {
		"name": "Side Salad", "kcal": 80.0, "protein": 3.0,
		"volume": 0.15, "price": 3, "mood": 0.0, "tags": ["cut"],
	},
	"burger": {
		"name": "Double Cheeseburger", "kcal": 750.0, "protein": 40.0,
		"volume": 0.25, "price": 8, "mood": 8.0, "tags": ["cheat"],
	},
}

## Diet phases. calorie_target is added to maintenance (TDEE).
const DIET_PHASES := {
	"maintain": {"name": "Maintain", "kcal_offset": 0.0},
	"bulk": {"name": "Bulk", "kcal_offset": 500.0},
	"dirty_bulk": {"name": "Dirty Bulk (SEE FOOD, EAT FOOD)", "kcal_offset": 1200.0},
	"cut": {"name": "Cut", "kcal_offset": -500.0},
}


static func lift(id: String) -> Dictionary:
	return LIFTS.get(id, {})


## Extra foods from the content-data sheet (modules/content-data/data/foods.json).
## FOODS above wins when an id is in both. Loaded once, on first use.
const EXTRA_FOODS_PATH := "res://modules/content-data/data/foods.json"
static var _extra_foods: Dictionary = {}
static var _extra_loaded := false


static func food(id: String) -> Dictionary:
	var extra: Dictionary = extra_foods().get(id, {})
	if FOODS.has(id):
		if extra.has("minutes") and not FOODS[id].has("minutes"):
			var merged: Dictionary = FOODS[id].duplicate()
			merged["minutes"] = extra["minutes"]  # eating time from the content sheet
			return merged
		return FOODS[id]
	return extra


static func extra_foods() -> Dictionary:
	if not _extra_loaded:
		_extra_loaded = true
		if FileAccess.file_exists(EXTRA_FOODS_PATH):
			var d = JSON.parse_string(FileAccess.get_file_as_string(EXTRA_FOODS_PATH))
			if typeof(d) == TYPE_DICTIONARY:
				for f in d.get("foods", []):
					if typeof(f) == TYPE_DICTIONARY and f.has("id") and f.has("kcal"):
						f["tags"] = f.get("tags", [])
						_extra_foods[str(f["id"])] = f
	return _extra_foods
