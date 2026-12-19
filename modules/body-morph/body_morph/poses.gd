## Pose library. Angles are Euler degrees (x, y, z) per joint.
## Arm/leg keys without a side ("shoulder", "elbow", "wrist") are written for the
## LEFT side and mirrored to the right automatically. Use "shoulder_r" etc. to
## override one side. Legs are driven by IK from "hips_offset" (metres), so feet stay planted.
## Extra keys: "flare" (lat puff 0..1), "brow" (0 calm .. 1 angry), "mouth" (0 grin .. 1 strain),
## "yaw" (whole-body turn, degrees), "tremble" (flex shake 0..1).
class_name CartoonBodyPoses
extends RefCounted

const POSES := {
	"relaxed": {
		"shoulder": Vector3(-3, 0, 7), "elbow": Vector3(-16, 0, 0), "wrist": Vector3(-6, 0, 0),
		"spine": Vector3.ZERO, "chest": Vector3.ZERO, "neck": Vector3.ZERO, "head": Vector3.ZERO,
		"hips_offset": Vector3.ZERO, "flare": 0.0, "brow": 0.0, "mouth": 0.0, "tremble": 0.0,
		"body_rot": Vector3.ZERO, "body_pos": Vector3.ZERO, "feet": Vector3.ZERO, "hang": 0.0, "prop": "",
	},
	# --- Mirror / pose-off poses ---
	"double_biceps": {
		"shoulder": Vector3(0, 0, 92), "elbow": Vector3(0, 0, 118), "wrist": Vector3(0, 0, 25),
		"chest": Vector3(-6, 0, 0), "head": Vector3(-8, 0, 6),
		"hips_offset": Vector3(0, -0.03, 0), "brow": 1.0, "mouth": 0.6, "tremble": 1.0,
	},
	"front_lat_spread": {
		"shoulder": Vector3(-12, 0, 48), "elbow": Vector3(-25, 0, -112), "wrist": Vector3(0, 0, -20),
		"chest": Vector3(-8, 0, 0), "head": Vector3(-5, 0, 0),
		"hips_offset": Vector3(0, -0.02, 0), "flare": 1.0, "brow": 0.7, "mouth": 0.3, "tremble": 0.6,
	},
	"most_muscular": {
		"shoulder": Vector3(-38, 0, 42), "elbow": Vector3(-55, 0, -70), "wrist": Vector3(0, 0, 0),
		"spine": Vector3(16, 0, 0), "chest": Vector3(8, 0, 0), "head": Vector3(-22, 0, 0),
		"hips_offset": Vector3(0, -0.1, -0.03), "flare": 0.6, "brow": 1.0, "mouth": 1.0, "tremble": 1.0,
	},
	"side_chest": {
		"yaw": 60.0,
		"shoulder_l": Vector3(-35, 0, 12), "elbow_l": Vector3(-95, 0, -10), "wrist_l": Vector3(0, 0, 0),
		"shoulder_r": Vector3(-40, 0, -22), "elbow_r": Vector3(-80, 0, 35), "wrist_r": Vector3(0, 0, 0),
		"spine": Vector3(0, -12, 0), "chest": Vector3(-6, -10, 0), "head": Vector3(0, -30, 0),
		"hips_offset": Vector3(0, -0.04, 0), "flare": 0.3, "brow": 0.8, "mouth": 0.5, "tremble": 0.7,
	},
	"victory": {
		"shoulder": Vector3(0, 0, 150), "elbow": Vector3(0, 0, 20), "wrist": Vector3(0, 0, 0),
		"chest": Vector3(-10, 0, 0), "head": Vector3(-20, 0, 0), "brow": 0.0, "mouth": 0.0,
	},
	"t_pose": {
		"shoulder": Vector3(0, 0, 90), "elbow": Vector3.ZERO, "wrist": Vector3.ZERO,
	},
	# --- Exercise key poses (used by do_rep) ---
	"curl_down": {"shoulder": Vector3(4, 0, 9), "elbow": Vector3(-14, 0, 0), "mouth": 0.4, "brow": 0.3, "prop": "dumbbell"},
	"curl_up": {"shoulder": Vector3(-10, 0, 9), "elbow": Vector3(-145, 0, 0), "wrist": Vector3(-20, 0, 0),
		"spine": Vector3(-6, 0, 0), "mouth": 1.0, "brow": 0.8, "tremble": 0.4, "prop": "dumbbell"},
	# --- Station lifts. Extra keys:
	#   "body_rot" (degrees) / "body_pos" (metres): move the whole body, e.g. lie on the bench.
	#   "feet": where the feet stand (character root space, planted on the floor).
	#   "feet_wide": extra metres each foot moves out sideways (straddle a bench).
	#   "hang": 1 = legs dangle instead (feet offset in body space), for the pull-up.
	#   "prop": "dumbbell" or "barbell" (the bar sits between the hands).
	"squat_up": {"shoulder": Vector3(0, 68, 50), "elbow": Vector3(0, 0, 135), "wrist": Vector3(0, 0, 10),
		"chest": Vector3(-4, 0, 0), "hips_offset": Vector3.ZERO, "mouth": 0.3, "brow": 0.3, "prop": "barbell"},
	"squat_down": {"shoulder": Vector3(0, 68, 50), "elbow": Vector3(0, 0, 135), "wrist": Vector3(0, 0, 10),
		"spine": Vector3(30, 0, 0), "chest": Vector3(4, 0, 0), "head": Vector3(-28, 0, 0),
		"hips_offset": Vector3(0, -0.4, -0.22), "mouth": 1.0, "brow": 1.0, "tremble": 0.5, "prop": "barbell"},
	"bench_up": {"body_rot": Vector3(-90, 0, 0), "body_pos": Vector3(0, 0.64, 1.22), "feet": Vector3(0, 0, 0.62), "feet_wide": 0.19,
		"shoulder": Vector3(-88, 0, 14), "elbow": Vector3(-4, 0, 0), "head": Vector3(6, 0, 0),
		"mouth": 0.4, "brow": 0.4, "prop": "barbell"},
	"bench_down": {"body_rot": Vector3(-90, 0, 0), "body_pos": Vector3(0, 0.64, 1.22), "feet": Vector3(0, 0, 0.62), "feet_wide": 0.19,
		"shoulder": Vector3(-18, 0, 74), "elbow": Vector3(-98, 0, 0), "head": Vector3(10, 0, 0),
		"chest": Vector3(-5, 0, 0), "mouth": 1.0, "brow": 1.0, "tremble": 0.8, "prop": "barbell"},
	"deadlift_down": {"body_pos": Vector3(0, 0, 0.1), "hips_offset": Vector3(0, -0.3, -0.2),
		"spine": Vector3(36, 0, 0), "chest": Vector3(10, 0, 0), "head": Vector3(-38, 0, 0),
		"shoulder": Vector3(-46, 0, 6), "elbow": Vector3(0, 0, 0), "mouth": 0.6, "brow": 0.8, "prop": "barbell"},
	"deadlift_up": {"body_pos": Vector3(0, 0, 0.1), "spine": Vector3(-5, 0, 0), "chest": Vector3(-6, 0, 0),
		"head": Vector3(-6, 0, 0), "shoulder": Vector3(14, 0, 8), "elbow": Vector3(0, 0, 0),
		"flare": 0.4, "mouth": 1.0, "brow": 1.0, "tremble": 0.8, "prop": "barbell"},
	"pullup_down": {"body_pos": Vector3(0, 0.2, 0.14), "hang": 1.0, "feet": Vector3(0, 0.2, -0.22),
		"shoulder": Vector3(-6, 0, 162), "elbow": Vector3(0, 0, 6), "head": Vector3(-12, 0, 0),
		"mouth": 0.4, "brow": 0.4},
	"pullup_up": {"body_pos": Vector3(0, 0.6, 0.14), "hang": 1.0, "feet": Vector3(0, 0.26, -0.26),
		"shoulder": Vector3(-14, 0, 104), "elbow": Vector3(0, 0, 76), "head": Vector3(-22, 0, 0),
		"spine": Vector3(-8, 0, 0), "flare": 1.0, "mouth": 1.0, "brow": 1.0, "tremble": 0.9},
	"press_down": {"shoulder": Vector3(0, 0, 80), "elbow": Vector3(0, 0, 95), "wrist": Vector3(0, 0, 0), "mouth": 0.5, "brow": 0.4, "prop": "dumbbell"},
	"press_up": {"shoulder": Vector3(0, 0, 168), "elbow": Vector3(0, 0, 8), "wrist": Vector3(0, 0, 0), "head": Vector3(-8, 0, 0),
		"mouth": 1.0, "brow": 1.0, "tremble": 0.5, "prop": "dumbbell"},
}

## Poses a player can pick at the mirror.
const SHOWCASE := ["double_biceps", "front_lat_spread", "most_muscular", "side_chest", "victory"]

## How each lift moves. A rep goes rest -> work -> rest.
##   go / hold / back: seconds for each part. lift: which part is the hard
##   (lifting) part, "go" or "back"; that part is slower, shakier and ends in a pop.
const LIFTS := {
	"curl": {"rest": "curl_down", "work": "curl_up", "go": 0.42, "hold": 0.18, "back": 0.45, "lift": "go"},
	"press": {"rest": "press_down", "work": "press_up", "go": 0.45, "hold": 0.15, "back": 0.42, "lift": "go"},
	"squat": {"rest": "squat_up", "work": "squat_down", "go": 0.55, "hold": 0.08, "back": 0.5, "lift": "back"},
	"bench": {"rest": "bench_up", "work": "bench_down", "go": 0.5, "hold": 0.08, "back": 0.5, "lift": "back"},
	"deadlift": {"rest": "deadlift_down", "work": "deadlift_up", "go": 0.6, "hold": 0.2, "back": 0.4, "lift": "go"},
	"pullup": {"rest": "pullup_down", "work": "pullup_up", "go": 0.55, "hold": 0.15, "back": 0.5, "lift": "go"},
}

## Gym station -> lift animation.
const STATION_LIFT := {"squat": "squat", "bench": "bench", "deadlift": "deadlift", "dumbbell": "curl", "pullup": "pullup"}

## Which stats an exercise trains and by how much per rep (fraction of 0..1 range).
const EXERCISES := {
	"curl": {"arms": 1.0, "forearms": 0.6},
	"squat": {"quads": 1.0, "glutes": 0.8, "calves": 0.4, "core": 0.3},
	"press": {"shoulders": 1.0, "chest": 0.4, "back": 0.4, "neck": 0.3, "arms": 0.2},
	"bench": {"chest": 1.0, "shoulders": 0.5, "arms": 0.4},
	"deadlift": {"back": 1.0, "glutes": 0.7, "forearms": 0.6, "quads": 0.4, "neck": 0.3},
	"pullup": {"back": 1.0, "arms": 0.6, "forearms": 0.5},
}


## Returns the full target map for a pose: every key from "relaxed" overlaid by the pose.
static func resolve(pose_name: String) -> Dictionary:
	var out: Dictionary = POSES["relaxed"].duplicate()
	out["yaw"] = 0.0
	var p: Dictionary = POSES.get(pose_name, {})
	for k in p:
		out[k] = p[k]
	for j in ["shoulder", "elbow", "wrist"]:
		var left: Vector3 = out.get(j + "_l", out[j])
		var right: Vector3 = out.get(j + "_r", Vector3(out[j].x, -out[j].y, -out[j].z))
		out[j + "_l"] = left
		out[j + "_r"] = right
	return out


## Blend two resolved poses (t = 0 gives a, 1 gives b). Non-numeric keys come from b.
static func mix(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := b.duplicate()
	for k in a:
		if not b.has(k):
			out[k] = a[k]
			continue
		var va: Variant = a[k]
		var vb: Variant = b[k]
		if va is Vector3 and vb is Vector3:
			out[k] = (va as Vector3).lerp(vb, t)
		elif (va is float or va is int) and (vb is float or vb is int):
			out[k] = lerpf(float(va), float(vb), t)
	return out
