class_name GymCharacterPoses
extends RefCounted
## Pose library for the Blender-made character (GymCharacterAnimator).
##
## Angles are Euler degrees (x, y, z) in the character's own space:
##   +X = character's left, +Y = up, +Z = the way the character faces.
## Each angle is a turn of that bone relative to its parent, starting from a
## relaxed "arms down" stance (not the T-pose the model is saved in).
##   x < 0 on a limb swings it forward, x > 0 swings it back.
##   z > 0 on the left arm raises it out to the side.
## Keys without _l/_r are written for the LEFT side and mirrored to the right.
##
## Bone keys: hips, spine, chest, upper_chest, neck, head, clav, shoulder,
##            elbow, wrist, hip, knee, ankle, toes
## Other keys (all optional, all blend smoothly):
##   hips_pos   Vector3  move the hips (metres, character space)
##   body_rot   Vector3  turn the whole body around the hips (lying down etc.)
##   body_pos   Vector3  move the whole body (metres)
##   leg_ik     0..1     1 = feet stay planted on the floor (knees bend to fit)
##   foot       Vector3  where the left foot is planted, offset from standing
##   arm_ik     0..1     1 = hands reach for "hand" targets
##   hand       Vector3  left hand target (character space, or chest space)
##   hand_space 0..1     0 = hand target is in character space, 1 = it rides with the chest
##   elbow_pole Vector3  which way the left elbow points when reaching
##   angry, flex, tremble, eyes_closed  0..1 face and muscle extras

const POSES := {
	"stand": {
		"shoulder": Vector3(0, 0, 7), "elbow": Vector3(-10, 0, 0), "leg_ik": 1.0,
	},
	# ---------------------------------------------------------------- moving
	"jump_up": {
		"shoulder": Vector3(-20, 0, 60), "elbow": Vector3(-30, 0, 20),
		"hip": Vector3(-30, 0, 0), "knee": Vector3(55, 0, 0), "ankle": Vector3(20, 0, 0),
		"spine": Vector3(-6, 0, 0), "head": Vector3(-10, 0, 0),
	},
	"fall": {
		"shoulder": Vector3(-10, 0, 115), "elbow": Vector3(0, 0, 30),
		"hip": Vector3(-20, 0, 6), "knee": Vector3(25, 0, 0), "ankle": Vector3(15, 0, 0),
		"head": Vector3(-15, 0, 0), "angry": 0.3,
	},
	"carry": {
		"arm_ik": 1.0, "hand_space": 1.0, "hand": Vector3(0.24, -0.08, 0.42),
		"elbow_pole": Vector3(1, -1, 0), "spine": Vector3(-8, 0, 0), "angry": 0.4,
	},
	# ---------------------------------------------------------------- mirror flexes
	"double_biceps": {
		"shoulder": Vector3(0, 0, 92), "elbow": Vector3(0, 0, 130), "wrist": Vector3(0, 0, 25),
		"chest": Vector3(-6, 0, 0), "head": Vector3(-8, 0, 6),
		"hips_pos": Vector3(0, -0.03, 0), "leg_ik": 1.0, "foot": Vector3(0.08, 0, 0),
		"angry": 1.0, "flex": 1.0, "tremble": 1.0,
	},
	"front_lat_spread": {
		"shoulder": Vector3(-12, 0, 40), "elbow": Vector3(-25, 0, -95), "wrist": Vector3(0, 0, -20),
		"clav": Vector3(0, 0, 8), "chest": Vector3(-8, 0, 0), "head": Vector3(-5, 0, 0),
		"hips_pos": Vector3(0, -0.02, 0), "leg_ik": 1.0, "foot": Vector3(0.1, 0, 0),
		"angry": 0.7, "flex": 1.0, "tremble": 0.6,
	},
	"most_muscular": {
		"shoulder": Vector3(-38, 0, 42), "elbow": Vector3(-55, 0, -70), "wrist": Vector3(0, 0, 0),
		"clav": Vector3(-10, 0, 10),
		"spine": Vector3(16, 0, 0), "chest": Vector3(8, 0, 0), "head": Vector3(-22, 0, 0),
		"hips_pos": Vector3(0, -0.1, -0.03), "leg_ik": 1.0, "foot": Vector3(0.12, 0, 0),
		"angry": 1.0, "flex": 1.0, "tremble": 1.0,
	},
	"side_chest": {
		"hips": Vector3(0, 50, 0),
		"shoulder_l": Vector3(-35, 0, 12), "elbow_l": Vector3(-95, 0, -10),
		"shoulder_r": Vector3(-40, 0, -22), "elbow_r": Vector3(-80, 0, 35),
		"spine": Vector3(0, -12, 0), "chest": Vector3(-6, -10, 0), "head": Vector3(0, -30, 0),
		"hips_pos": Vector3(0, -0.04, 0), "leg_ik": 1.0,
		"angry": 0.8, "flex": 0.8, "tremble": 0.7,
	},
	"victory": {
		"shoulder": Vector3(0, 0, 150), "elbow": Vector3(0, 0, 20),
		"chest": Vector3(-10, 0, 0), "head": Vector3(-20, 0, 0), "leg_ik": 1.0,
		"flex": 0.3,
	},
	# ---------------------------------------------------------------- squat (bar on the back)
	"squat_top": {
		"arm_ik": 1.0, "hand_space": 1.0, "hand": Vector3(0.40, 0.10, -0.13),
		"elbow_pole": Vector3(0.6, -1, -0.6), "leg_ik": 1.0, "foot": Vector3(0.07, 0, 0),
		"chest": Vector3(-4, 0, 0), "angry": 0.4,
	},
	"squat_bottom": {
		"arm_ik": 1.0, "hand_space": 1.0, "hand": Vector3(0.40, 0.10, -0.13),
		"elbow_pole": Vector3(0.6, -1, -0.6), "leg_ik": 1.0, "foot": Vector3(0.07, 0, 0),
		"hips_pos": Vector3(0, -0.42, -0.22), "spine": Vector3(28, 0, 0), "chest": Vector3(6, 0, 0),
		"head": Vector3(-30, 0, 0), "angry": 1.0, "tremble": 0.5,
	},
	# ---------------------------------------------------------------- deadlift (bar 0.3 m ahead)
	"deadlift_bottom": {
		"body_pos": Vector3(0, 0, 0.12), "hips_pos": Vector3(0, -0.36, -0.2),
		"spine": Vector3(38, 0, 0), "chest": Vector3(10, 0, 0), "head": Vector3(-38, 0, 0),
		"leg_ik": 1.0, "foot": Vector3(0.04, 0, 0.12),
		"arm_ik": 1.0, "hand": Vector3(0.24, 0.26, 0.30), "elbow_pole": Vector3(1, 0, -0.3),
		"angry": 0.8,
	},
	"deadlift_top": {
		"body_pos": Vector3(0, 0, 0.12), "spine": Vector3(-6, 0, 0), "chest": Vector3(-6, 0, 0),
		"leg_ik": 1.0, "foot": Vector3(0.04, 0, 0.12),
		"arm_ik": 1.0, "hand": Vector3(0.25, 0.86, 0.22), "elbow_pole": Vector3(1, 0, -0.3),
		"angry": 1.0, "tremble": 0.6,
	},
	# ---------------------------------------------------------------- bench press (lying on the bench)
	"bench_top": {
		"body_rot": Vector3(-90, 0, 0), "body_pos": Vector3(0, -0.36, 0.25),
		"leg_ik": 1.0, "foot": Vector3(0.2, 0, 0.45),
		"arm_ik": 1.0, "hand": Vector3(0.30, 1.13, -0.17), "elbow_pole": Vector3(1, -0.6, 0),
		"head": Vector3(10, 0, 0), "angry": 0.5,
	},
	"bench_bottom": {
		"body_rot": Vector3(-90, 0, 0), "body_pos": Vector3(0, -0.36, 0.25),
		"leg_ik": 1.0, "foot": Vector3(0.2, 0, 0.45),
		"arm_ik": 1.0, "hand": Vector3(0.30, 0.80, -0.09), "elbow_pole": Vector3(1, -0.6, 0),
		"head": Vector3(10, 0, 0), "angry": 1.0, "tremble": 0.7,
	},
	# ---------------------------------------------------------------- dumbbell curl
	"curl_bottom": {
		"shoulder": Vector3(4, 0, 9), "elbow": Vector3(-12, 0, 0), "leg_ik": 1.0,
		"foot": Vector3(0.04, 0, 0), "angry": 0.3,
	},
	"curl_top": {
		"shoulder": Vector3(-12, 0, 9), "elbow": Vector3(-140, 0, 0), "wrist": Vector3(-25, 0, 0),
		"spine": Vector3(-7, 0, 0), "head": Vector3(-6, 0, 0), "leg_ik": 1.0,
		"foot": Vector3(0.04, 0, 0), "angry": 1.0, "flex": 0.6, "tremble": 0.4,
	},
	# ---------------------------------------------------------------- pull-up (bar 0.35 m ahead, 2.25 m up)
	"pullup_bottom": {
		"body_pos": Vector3(0, 0.40, 0.30),
		"arm_ik": 1.0, "hand": Vector3(0.34, 2.24, 0.35), "elbow_pole": Vector3(1, -0.3, 0),
		"hip": Vector3(-8, 0, 0), "knee": Vector3(70, 0, 0), "ankle": Vector3(25, 0, 0),
		"head": Vector3(-10, 0, 0), "angry": 0.4,
	},
	"pullup_top": {
		"body_pos": Vector3(0, 0.82, 0.30),
		"arm_ik": 1.0, "hand": Vector3(0.34, 2.24, 0.35), "elbow_pole": Vector3(1, -1, -0.2),
		"hip": Vector3(-20, 0, 0), "knee": Vector3(80, 0, 0), "ankle": Vector3(25, 0, 0),
		"head": Vector3(-25, 0, 0), "angry": 1.0, "flex": 0.5, "tremble": 0.8,
	},
	# ---------------------------------------------------------------- overhead press (spare)
	"press_bottom": {
		"shoulder": Vector3(0, 0, 80), "elbow": Vector3(0, 0, 95), "leg_ik": 1.0, "angry": 0.5,
	},
	"press_top": {
		"shoulder": Vector3(0, 0, 165), "elbow": Vector3(0, 0, 8), "head": Vector3(-8, 0, 0),
		"leg_ik": 1.0, "angry": 1.0, "tremble": 0.5,
	},
	# ---------------------------------------------------------------- eating
	"eat_bite": {
		"arm_ik_r": 1.0, "hand_space": 1.0, "hand_r": Vector3(-0.06, 0.26, 0.24),
		"elbow_pole_r": Vector3(-1, -1, 0),
		"shoulder_l": Vector3(-20, 0, 8), "elbow_l": Vector3(-70, 0, 0),
		"head": Vector3(12, 0, 0), "leg_ik": 1.0,
	},
	"eat_chew": {
		"arm_ik_r": 1.0, "hand_space": 1.0, "hand_r": Vector3(-0.12, 0.0, 0.30),
		"elbow_pole_r": Vector3(-1, -1, 0),
		"shoulder_l": Vector3(-20, 0, 8), "elbow_l": Vector3(-70, 0, 0),
		"head": Vector3(-6, 0, 0), "leg_ik": 1.0,
	},
	# ---------------------------------------------------------------- sleeping / getting up
	"sleep": {
		"body_rot": Vector3(-90, 0, 0), "body_pos": Vector3(0, -0.78, 0.0),
		"shoulder": Vector3(0, 0, 70), "elbow": Vector3(0, 0, 60),
		"hip_l": Vector3(-35, 0, 10), "knee_l": Vector3(70, 0, 0),
		"hip_r": Vector3(0, 0, -12), "knee_r": Vector3(6, 0, 0),
		"head": Vector3(0, 25, 0), "eyes_closed": 1.0,
	},
	"sprawl": {
		"body_rot": Vector3(-88, 0, 0), "body_pos": Vector3(0, -0.78, 0.0),
		"shoulder": Vector3(0, 0, 100), "elbow": Vector3(0, 0, 10),
		"hip": Vector3(0, 0, 20), "knee": Vector3(10, 0, 0), "eyes_closed": 0.7,
	},
	"get_up_kneel": {
		"hips_pos": Vector3(0, -0.5, -0.1), "spine": Vector3(30, 0, 0),
		"hip_l": Vector3(-80, 0, 0), "knee_l": Vector3(85, 0, 0),
		"hip_r": Vector3(-10, 0, 0), "knee_r": Vector3(110, 0, 0), "ankle_r": Vector3(-20, 0, 0),
		"shoulder": Vector3(-30, 0, 20), "elbow": Vector3(-20, 0, 0), "head": Vector3(-20, 0, 0),
	},
	"yawn": {
		"shoulder": Vector3(0, 0, 160), "elbow": Vector3(0, 0, 30), "spine": Vector3(-10, 0, 0),
		"chest": Vector3(-8, 0, 0), "head": Vector3(-25, 0, 0), "leg_ik": 1.0, "eyes_closed": 0.8,
		"hips_pos": Vector3(0, 0.02, 0),
	},
}

## Poses a player can strike at the mirror (same names as the cartoon body's).
const SHOWCASE := ["double_biceps", "front_lat_spread", "most_muscular", "side_chest", "victory"]

## Station / lift name -> [rest pose, other end of the rep, held prop, rep starts at rest?].
## "down_first" means the rep goes rest -> other -> rest with the hard part on the way back.
const EXERCISES := {
	"squat": {"rest": "squat_top", "other": "squat_bottom", "prop": "barbell_back", "len": 1.25},
	"bench": {"rest": "bench_top", "other": "bench_bottom", "prop": "barbell", "len": 1.2},
	"deadlift": {"rest": "deadlift_bottom", "other": "deadlift_top", "prop": "barbell", "len": 1.3},
	"curl": {"rest": "curl_bottom", "other": "curl_top", "prop": "dumbbells", "len": 1.0},
	"pullup": {"rest": "pullup_bottom", "other": "pullup_top", "prop": "", "len": 1.25},
	"press": {"rest": "press_bottom", "other": "press_top", "prop": "dumbbells", "len": 1.0},
}

## Names the game uses for the same thing.
const ALIASES := {
	"dumbbell": "curl", "row": "pullup", "bench_press": "bench", "squat_rack": "squat",
}

const BONE_KEYS := ["hips", "spine", "chest", "upper_chest", "neck", "head", "clav", "shoulder",
	"elbow", "wrist", "hip", "knee", "ankle", "toes"]
const SIDED_EXTRAS := ["arm_ik", "hand", "elbow_pole", "foot"]


static func exercise_for(name: String) -> String:
	var n: String = ALIASES.get(name, name)
	return n if EXERCISES.has(n) else ""


## A pose with every sided key split into _l and _r (right side mirrored).
static func resolve(pose_name: String) -> Dictionary:
	return expand(POSES.get(pose_name, POSES["stand"]))


static func expand(p: Dictionary) -> Dictionary:
	var out := {}
	for k in p:
		out[k] = p[k]
	for k in ["clav", "shoulder", "elbow", "wrist", "hip", "knee", "ankle", "toes"]:
		if p.has(k):
			var v: Vector3 = p[k]
			if not p.has(k + "_l"):
				out[k + "_l"] = v
			if not p.has(k + "_r"):
				out[k + "_r"] = Vector3(v.x, -v.y, -v.z)
			out.erase(k)
	for k in SIDED_EXTRAS:
		if p.has(k):
			var v = p[k]
			if not p.has(k + "_l"):
				out[k + "_l"] = v
			if not p.has(k + "_r"):
				out[k + "_r"] = Vector3(-v.x, v.y, v.z) if v is Vector3 else v
			out.erase(k)
	if not out.has("hand_space"):
		out["hand_space"] = 0.0
	return out


## Blend two expanded poses. A key missing on one side takes the other's value,
## except weights and angles, which fade from zero.
static func mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	if t <= 0.0:
		return a.duplicate()
	if t >= 1.0:
		return b.duplicate()
	var out := {}
	for k in a:
		if b.has(k):
			out[k] = lerp(a[k], b[k], t)
		else:
			out[k] = lerp(a[k], _zero_like(k, a[k]), t)
	for k in b:
		if not a.has(k):
			out[k] = lerp(_zero_like(k, b[k]), b[k], t)
	return out


static func _zero_like(k: String, v: Variant) -> Variant:
	# Targets (hand, foot, pole, hand_space) keep their value so nothing flies around;
	# their weight key fades instead.
	if k == "hand_space":
		return 0.0
	if k.begins_with("hand") or k.begins_with("elbow_pole") or k.begins_with("foot"):
		return v
	if v is Vector3:
		return Vector3.ZERO
	return 0.0


static func ease_io(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
