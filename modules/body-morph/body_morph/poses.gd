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
		"shoulder": Vector3(0, 0, 6), "elbow": Vector3(-12, 0, 0), "wrist": Vector3(0, 0, 0),
		"spine": Vector3.ZERO, "chest": Vector3.ZERO, "neck": Vector3.ZERO, "head": Vector3.ZERO,
		"hips_offset": Vector3.ZERO, "flare": 0.0, "brow": 0.0, "mouth": 0.0, "tremble": 0.0,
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
	"curl_down": {"shoulder": Vector3(4, 0, 9), "elbow": Vector3(-14, 0, 0), "mouth": 0.4, "brow": 0.3},
	"curl_up": {"shoulder": Vector3(4, 0, 9), "elbow": Vector3(-145, 0, 0), "wrist": Vector3(-20, 0, 0), "mouth": 1.0, "brow": 0.8},
	"squat_up": {"shoulder": Vector3(-85, 0, 8), "elbow": Vector3(-5, 0, 0), "hips_offset": Vector3.ZERO, "mouth": 0.3},
	"squat_down": {"shoulder": Vector3(-95, 0, 8), "elbow": Vector3(-5, 0, 0), "spine": Vector3(32, 0, 0), "head": Vector3(-25, 0, 0),
		"hips_offset": Vector3(0, -0.38, -0.2), "mouth": 1.0, "brow": 1.0},
	"press_down": {"shoulder": Vector3(0, 0, 80), "elbow": Vector3(0, 0, 95), "wrist": Vector3(0, 0, 0), "mouth": 0.5, "brow": 0.4},
	"press_up": {"shoulder": Vector3(0, 0, 168), "elbow": Vector3(0, 0, 8), "wrist": Vector3(0, 0, 0), "head": Vector3(-8, 0, 0), "mouth": 1.0, "brow": 1.0},
}

## Poses a player can pick at the mirror.
const SHOWCASE := ["double_biceps", "front_lat_spread", "most_muscular", "side_chest", "victory"]

## Which stats an exercise trains and by how much per rep (fraction of 0..1 range).
const EXERCISES := {
	"curl": {"arms": 1.0, "forearms": 0.6},
	"squat": {"quads": 1.0, "glutes": 0.8, "calves": 0.4, "core": 0.3},
	"press": {"shoulders": 1.0, "chest": 0.4, "back": 0.4, "neck": 0.3, "arms": 0.2},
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
