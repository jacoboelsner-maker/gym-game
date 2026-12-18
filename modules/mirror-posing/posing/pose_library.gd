extends RefCounted
## All poses for the placeholder rig, as joint values.
##
## Arm angles are in degrees. Upper arm ("ua_*"): 0 = hanging down,
## 90 = straight out to the side, 180 = straight up. Forearm ("fa_*") is
## added on top of the upper arm, so +90 bends the hand up, negative bends
## it back toward the body. Other values:
##   stance  0..1  how wide the feet are
##   chest   -1..1 chest puffed out (negative = deflated slouch)
##   lats    0..1  how far the back is flared (lat spread)
##   twist   -1..1 turned to the side (side chest)
##   crunch  -1..1 shoulders hunched down and forward (most muscular)
##   lean    degrees the upper body tilts

## The four poses the beat can call, in lane order.
const LANE_POSES := ["double_biceps", "lat_spread", "side_chest", "most_muscular"]

const POSES := {
	"relax": {"name": "Relaxed", "ua_l": 12, "fa_l": 4, "ua_r": 12, "fa_r": 4, "stance": 0.3},
	"double_biceps": {"name": "Double Biceps", "ua_l": 95, "fa_l": 88, "ua_r": 95, "fa_r": 88,
		"stance": 0.8, "chest": 0.6},
	"lat_spread": {"name": "Lat Spread", "ua_l": 48, "fa_l": -110, "ua_r": 48, "fa_r": -110,
		"stance": 0.6, "lats": 1.0, "chest": 0.8},
	"side_chest": {"name": "Side Chest", "ua_l": -18, "fa_l": -55, "ua_r": 25, "fa_r": -100,
		"stance": 0.2, "twist": 0.8, "chest": 1.0, "lean": -4},
	"most_muscular": {"name": "Most Muscular", "ua_l": 38, "fa_l": -118, "ua_r": 38, "fa_r": -118,
		"stance": 0.9, "crunch": 1.0, "chest": 0.4, "lats": 0.5},
	"flop": {"name": "Oops", "ua_l": 4, "fa_l": -5, "ua_r": 10, "fa_r": 14, "stance": 0.1,
		"lean": 13, "chest": -0.6, "crunch": -0.5},
	"victory": {"name": "Victory", "ua_l": 160, "fa_l": 12, "ua_r": 160, "fa_r": 12,
		"stance": 1.0, "chest": 0.9},
}

const SHORT_NAMES := {
	"double_biceps": "DBL BI", "lat_spread": "LATS", "side_chest": "SIDE", "most_muscular": "CRAB",
}


static func get_pose(pose_id: String) -> Dictionary:
	return POSES.get(pose_id, POSES["relax"])


static func lane_pose_id(lane: int) -> String:
	return LANE_POSES[posmod(lane, LANE_POSES.size())]


static func pose_name(pose_id: String) -> String:
	return String(get_pose(pose_id)["name"])


static func short_name(pose_id: String) -> String:
	return String(SHORT_NAMES.get(pose_id, pose_name(pose_id)))
