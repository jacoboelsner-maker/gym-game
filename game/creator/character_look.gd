class_name CharacterLook
extends RefCounted
## Everything a player can pick in the character creator, as plain data.
##
## A "look" is a small Dictionary of ids, safe to save as JSON and send over
## co-op. Use CharacterLook.sanitize() on anything that came from the network
## or a save file: unknown ids fall back to defaults.
##
## Adding a new option: add an entry to the right table below, then teach
## LookDresser how to build it. Nothing else needs to change.

const VERSION := 1

## Single-choice categories, in creator order. Each entry: [id, shown name].
const HEADS := [
	["normal", "Regular Head"], ["bobble", "Bobblehead"], ["pea", "Pea Head"],
	["egg", "Egghead"], ["melon", "Wide Melon"], ["long", "Long Boi"], ["cube", "Cube Head"],
]
const HAIRS := [
	["buzz", "Buzz Cut"], ["bald", "Shiny Bald"], ["mohawk", "Mohawk"], ["mullet", "Mullet"],
	["afro", "Big Afro"], ["bun", "Man Bun"], ["spikes", "Frosted Spikes"],
	["combover", "Desperate Combover"], ["flattop", "Flat Top"], ["rattail", "Rat Tail"],
]
const STACHES := [
	["none", "Clean Shaven"], ["handlebar", "Handlebar"], ["walrus", "Walrus"],
	["pencil", "Pencil Thin"], ["beard", "Lumberjack Beard"], ["goatee", "Goatee"],
	["chops", "Mutton Chops"], ["soul", "Tiny Soul Patch"],
]
const BROWS := [["normal", "Normal Brows"], ["unibrow", "Unibrow"], ["bushy", "Bushy Caterpillars"], ["none", "No Brows"]]
const EYES := [["normal", "Normal Eyes"], ["googly", "Googly Eyes"], ["cyclops", "Cyclops"], ["laser", "Red Eye Lifter"]]
const NOSES := [["normal", "Normal Nose"], ["honker", "Big Honker"], ["clown", "Clown Nose"], ["button", "Button Nose"], ["pointy", "Pinocchio"]]
const TANS := [["none", "No Tan Lines"], ["farmer", "Farmer Tan"], ["tank", "Tank Top Tan"], ["goggle", "Goggle Tan"]]
const TOPS := [["none", "Shirtless"], ["stringer", "Stringer Vest"], ["crop", "Crop Top"], ["tank", "Tank Top"]]
const BUILDS := [["skinny", "Skinny Noodle"], ["dad_bod", "Dad Bod"]]
## Voice: pitch multiplier and volume for every grunt the player makes.
const VOICES := [
	["bro", "Gym Bro"], ["deep", "Deep Sea Diver"], ["caveman", "Caveman"],
	["squeaky", "Squeaky Toy"], ["opera", "Opera Star"], ["chipmunk", "Chipmunk"],
	["silent", "Silent Sufferer"],
]
const VOICE_FX := {
	"bro": {"pitch": 1.0, "db": 0.0}, "deep": {"pitch": 0.55, "db": 2.0},
	"caveman": {"pitch": 0.75, "db": 3.0}, "squeaky": {"pitch": 1.75, "db": 0.0},
	"opera": {"pitch": 1.35, "db": 2.0}, "chipmunk": {"pitch": 2.3, "db": -1.0},
	"silent": {"pitch": 1.0, "db": -18.0},
}

## Multi-choice categories. A player can stack up to MAX_STACK of each.
const TATTOOS := [
	["mom", "I <3 MOM (bicep)"], ["chest", "NO PAIN NO GAIN (chest)"], ["cardio", "CARDIO IS A LIE (forearm)"],
	["barcode", "Barcode (neck)"], ["eagle", "Budget Eagle (back)"], ["stamp", "GAINZ (lower back)"],
	["legday", "LEG DAY? (calf)"], ["swole", "SWOLE (cheek)"],
]
const ACCESSORIES := [
	["headband", "Headband"], ["chain", "Gold Chain"], ["sweatbands", "Wrist Sweatbands"],
	["fannypack", "Fanny Pack"], ["shades", "Aviator Shades"], ["belt", "Lifting Belt"],
	["socks", "Knee-High Socks"], ["partyhat", "Party Hat"], ["propeller", "Propeller Cap"],
]
const MAX_STACK := 9

## Colour palettes (index into these; keeps network data tiny).
const SKINS := [
	Color(0.99, 0.84, 0.72), Color(0.98, 0.74, 0.58), Color(0.87, 0.62, 0.45), Color(0.73, 0.5, 0.33),
	Color(0.55, 0.36, 0.23), Color(0.38, 0.24, 0.15), Color(0.25, 0.16, 0.1),
	Color(1.0, 0.55, 0.15),   # spray tan orange
	Color(0.97, 0.42, 0.38),  # forgot sunscreen
	Color(0.92, 0.95, 1.0),   # never been outside
	Color(0.45, 0.85, 0.35),  # too much pre-workout
	Color(0.62, 0.45, 0.95),  # way too much pre-workout
]
const SKIN_NAMES := ["Pale", "Peach", "Tan", "Golden", "Brown", "Deep", "Ebony",
	"Spray Tan", "Sunburnt", "Ghost", "Pre-Workout Green", "Overdosed Purple"]
const HAIR_COLORS := [
	Color(0.12, 0.08, 0.06), Color(0.35, 0.2, 0.1), Color(0.92, 0.78, 0.4), Color(0.75, 0.3, 0.12),
	Color(0.85, 0.85, 0.88), Color(1.0, 0.25, 0.6), Color(0.2, 0.6, 1.0), Color(0.4, 1.0, 0.3),
]
const GEAR_COLORS := [
	Color(0.16, 0.42, 0.95), Color(0.95, 0.2, 0.25), Color(1.0, 0.82, 0.25), Color(0.25, 0.85, 0.4),
	Color(1.0, 0.35, 0.75), Color(0.1, 0.1, 0.12), Color(0.97, 0.97, 1.0), Color(1.0, 0.55, 0.1),
]

const SINGLE := {
	"head": HEADS, "hair": HAIRS, "stache": STACHES, "brows": BROWS, "eyes": EYES,
	"nose": NOSES, "tan": TANS, "top": TOPS, "build": BUILDS, "voice": VOICES,
}
const MULTI := {"tattoos": TATTOOS, "acc": ACCESSORIES}
const COLORS := {"skin": SKINS, "hair_color": HAIR_COLORS, "shorts_color": GEAR_COLORS,
	"top_color": GEAR_COLORS, "gear_color": GEAR_COLORS}


static func default_look() -> Dictionary:
	return {
		"v": VERSION, "head": "normal", "hair": "buzz", "stache": "none", "brows": "normal",
		"eyes": "normal", "nose": "normal", "tan": "none", "top": "none", "build": "skinny",
		"voice": "bro", "tattoos": [], "acc": ["headband"],
		"skin": 1, "hair_color": 1, "shorts_color": 0, "top_color": 1, "gear_color": 1,
	}


## Returns a clean copy: every key present, every id known, lists de-duplicated.
static func sanitize(look: Variant) -> Dictionary:
	var out := default_look()
	if not (look is Dictionary):
		return out
	for key in SINGLE:
		var v := str(look.get(key, out[key]))
		if _ids(SINGLE[key]).has(v):
			out[key] = v
	for key in MULTI:
		var raw: Variant = look.get(key, out[key])
		if raw is Array:
			var ids := _ids(MULTI[key])
			var clean: Array = []
			for item in raw:
				var s := str(item)
				if ids.has(s) and not clean.has(s) and clean.size() < MAX_STACK:
					clean.append(s)
			out[key] = clean
	for key in COLORS:
		var n: int = COLORS[key].size()
		out[key] = clampi(int(look.get(key, out[key])), 0, n - 1)
	return out


## A fully random look. chaos=true stacks lots of stuff on.
static func random_look(rng := RandomNumberGenerator.new(), chaos := false) -> Dictionary:
	var look := default_look()
	for key in SINGLE:
		var opts: Array = SINGLE[key]
		look[key] = opts[rng.randi() % opts.size()][0]
	for key in MULTI:
		var ids := _ids(MULTI[key])
		var count := rng.randi_range(2, 5) if chaos else rng.randi_range(0, 2)
		var picked: Array = []
		for i in count:
			var id: String = ids[rng.randi() % ids.size()]
			if not picked.has(id):
				picked.append(id)
		look[key] = picked
	for key in COLORS:
		look[key] = rng.randi() % COLORS[key].size()
	if not chaos:
		# Mostly human skin unless we're going wild.
		if rng.randf() < 0.75:
			look["skin"] = rng.randi() % 7
	return look


static func display_name(key: String, id: String) -> String:
	var table: Array = SINGLE.get(key, MULTI.get(key, []))
	for e in table:
		if e[0] == id:
			return e[1]
	return id


static func color_of(key: String, index: int) -> Color:
	var pal: Array = COLORS[key]
	return pal[clampi(index, 0, pal.size() - 1)]


## A dumb wrestler-style title for a look, shown in the creator.
## e.g. "THE SUNBURNT WALRUS-MOUSTACHED BOBBLEHEAD".
static func title_for(look: Dictionary) -> String:
	var bits: Array[String] = []
	var adj := {
		"farmer": "Farmer-Tanned", "goggle": "Goggle-Tanned", "tank": "Tan-Lined",
	}
	if adj.has(look.get("tan", "")):
		bits.append(adj[look.tan])
	elif int(look.get("skin", 0)) >= 7:
		bits.append(SKIN_NAMES[int(look.skin)])
	if look.get("eyes", "") != "normal":
		bits.append(display_name("eyes", look.eyes).replace(" Eyes", "-Eyed"))
	if look.get("stache", "none") != "none":
		bits.append(display_name("stache", look.stache))
	var noun := {
		"bobble": "Bobblehead", "pea": "Pea Brain", "egg": "Egghead", "melon": "Melon",
		"long": "Long Boi", "cube": "Blockhead",
	}
	var hair_noun := {
		"mullet": "Mullet Lord", "mohawk": "Punk", "afro": "Afro King", "bun": "Bun Bro",
		"combover": "Combover Dad", "spikes": "Boy Band Reject", "rattail": "Rat Tail Menace",
		"bald": "Cue Ball", "flattop": "Flat Top",
	}
	var main := "Gym Bro"
	if noun.has(look.get("head", "")):
		main = noun[look.head]
	elif hair_noun.has(look.get("hair", "")):
		main = hair_noun[look.hair]
	elif look.get("build", "") == "dad_bod":
		main = "Dad"
	bits.append(main)
	return ("The " + " ".join(bits)).to_upper()


static func _ids(table: Array) -> Array:
	return table.map(func(e): return e[0])
