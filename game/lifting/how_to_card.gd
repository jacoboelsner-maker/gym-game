class_name HowToCard
extends Control
## A big "HOW TO PLAY" card shown before a minigame the first few times you
## play it. Steps are drawn with the real buttons for the device in use
## (Xbox buttons on a pad, keys on a keyboard), so it reads right either way.
##
##   var card := HowToCard.make("deadlift")     # null if not needed
##   if card: add_child(card)
##   ... on A / SPACE / ENTER: card.dismiss()  (emits closed, frees itself)
##
## Each kind shows SHOW_TIMES times, counted in user://howto_seen.json.
## Off in headless runs so robot tests aren't blocked by it.

signal closed

const SEEN_PATH := "user://howto_seen.json"
const SHOW_TIMES := 2
const INK := Color(0.08, 0.05, 0.12)
const PAPER := Color(0.13, 0.08, 0.22, 0.94)
const GOLD := Color(1, 0.84, 0.4)

## Tests and screenshot scripts can force it on or off.
static var enabled := DisplayServer.get_name() != "headless"

## Lift id -> what the card says. "mash" lifts share one card, "alternate" another.
const LIFT_NAMES := {"bench": "BENCH PRESS", "squat": "SQUAT", "deadlift": "DEADLIFT",
	"press": "OVERHEAD PRESS", "curl": "CURLS", "row": "ROWS", "pullup": "PULL-UPS"}

var title := ""
var steps: Array = []        # [{keys = ["@lift_push"], verb = "MASH", text = "..."}]
var footer := ""
var start_key := "@lift_push"
var start_label := "GOT IT"
var _t := 0.0


## The card for a lift, or null if this lift's card has been seen enough.
static func for_lift(lift_id: String) -> HowToCard:
	var kind := "alternate" if TapLift.style_for(lift_id) == TapLift.Style.ALTERNATE else "mash"
	if not should_show("lift_" + kind):
		return null
	mark_seen("lift_" + kind)
	return lift_card(lift_id)


## Always builds the lift card (used by the "how to" reminder and tests).
static func lift_card(lift_id: String) -> HowToCard:
	var c := HowToCard.new()
	c.title = "HOW TO LIFT: " + str(LIFT_NAMES.get(lift_id, lift_id.to_upper()))
	if TapLift.style_for(lift_id) == TapLift.Style.ALTERNATE:
		c.steps.append({keys = ["@lift_left", "@lift_right"], verb = "LEFT, RIGHT, LEFT...",
			text = "Tap the two buttons one after the other to lift.\nSame one twice = fumble."})
	else:
		c.steps.append({keys = ["@lift_push"], verb = "MASH IT",
			text = "Tap fast to push the bar up to the green TOP line.\nHeavy reps get stuck halfway: tap faster."})
	c.steps.append({keys = ["@lift_push"], verb = "HOLD IT",
		text = "At the top, hold the button and the bar comes down slowly.\nLet go and it crashes (ugly rep)."})
	c.steps.append({keys = ["@lift_rack"], verb = "DONE",
		text = "After each rep you choose: go again, or finish the set.\nThe last hard reps grow you the most."})
	c.footer = "The BREATH bar empties while you push. Run out and the rep fails."
	return c


## The mirror flex-off card, or null if seen enough.
static func for_flex_off() -> HowToCard:
	if not should_show("flex_off"):
		return null
	mark_seen("flex_off")
	return flex_card()


static func flex_card() -> HowToCard:
	var c := HowToCard.new()
	c.title = "HOW TO FLEX  (25 seconds)"
	c.steps.append({keys = ["@solo_pose_0", "@solo_pose_1", "@solo_pose_2", "@solo_pose_3"], verb = "HOLD A POSE",
		text = "Each button is a pose. Hold it and you swell up."})
	c.steps.append({keys = [], verb = "LET GO IN THE GOLD",
		text = "Watch the FLEX bar on the right. Let go in the gold for HUGE.\nHold too long and something embarrassing happens."})
	c.steps.append({keys = [], verb = "SWITCH POSES",
		text = "A different pose each time builds a CHAIN bonus.\nWhen HYPE MOMENT flashes, mash the button it shows."})
	c.footer = ""
	c.start_key = "@solo_pose_1"
	c.start_label = "START"
	return c


# ------------------------------------------------------------------ seen counter

static func should_show(kind: String) -> bool:
	return enabled and int(_load().get(kind, 0)) < SHOW_TIMES


static func mark_seen(kind: String) -> void:
	var d := _load()
	d[kind] = int(d.get(kind, 0)) + 1
	var f := FileAccess.open(SEEN_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))


static func _load() -> Dictionary:
	if not FileAccess.file_exists(SEEN_PATH):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(SEEN_PATH))
	return d if d is Dictionary else {}


# ------------------------------------------------------------------ the card

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 20


## Short beat so a mash that's still going doesn't skip the card by accident.
func can_dismiss() -> bool:
	return _t > 0.35


func dismiss() -> void:
	if is_queued_for_deletion():
		return
	closed.emit()
	queue_free()


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var f := get_theme_default_font()
	var w := minf(1040.0, size.x - 80.0)
	var row_h := 132.0
	var h := 150.0 + row_h * steps.size() + (44.0 if footer != "" else 0.0) + 90.0
	var pop := minf(1.0, _t / 0.15)
	var r := Rect2((size.x - w) * 0.5, (size.y - h) * 0.5 + (1.0 - pop) * 30.0, w, h)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35 * pop))
	draw_rect(Rect2(r.position + Vector2(8, 10), r.size), Color(0, 0, 0, 0.5))
	draw_rect(r, PAPER)
	draw_rect(r, INK, false, 6.0)
	draw_rect(r.grow(-6), GOLD, false, 2.0)
	_text(f, Vector2(r.position.x + 44, r.position.y + 74), title, 44, GOLD)
	var y := r.position.y + 120.0
	for i in steps.size():
		var s: Dictionary = steps[i]
		var x := r.position.x + 44
		# Step number
		draw_circle(Vector2(x + 24, y + 40), 24, GOLD)
		draw_string(f, Vector2(x + 15, y + 52), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 32, INK)
		x += 70
		for k in s.keys:
			x += Pad.draw_glyph(self, k, Vector2(x, y + 12), 56.0, false, true) + 10
		if s.keys.is_empty():
			x += 4
		_text(f, Vector2(x + 10, y + 56), s.verb, 34, Color.WHITE)
		var ty := y + 92
		for line in str(s.text).split("\n"):
			draw_string(f, Vector2(r.position.x + 114, ty), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.9, 0.88, 0.95))
			ty += 26
		y += row_h
	if footer != "":
		_text(f, Vector2(r.position.x + 44, y + 22), footer, 22, Color(1, 0.6, 0.45))
		y += 44
	# Start button, pulsing a little.
	var pulse := 1.0 + 0.06 * sin(_t * 6.0)
	var gh := 58.0 * pulse
	var label := "PRESS  "
	var lw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	var sw := f.get_string_size(start_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	var gx := r.position.x + (w - (lw + gh + 16 + sw)) * 0.5
	var by := r.end.y - 84
	_text(f, Vector2(gx, by + 40), label, 30, Color.WHITE)
	var gw := Pad.draw_glyph(self, start_key, Vector2(gx + lw, by), gh, false, true)
	_text(f, Vector2(gx + lw + gw + 16, by + 40), start_label, 30, GOLD)


func _text(f: Font, pos: Vector2, text: String, fs: int, c: Color) -> void:
	draw_string_outline(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, INK)
	draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
