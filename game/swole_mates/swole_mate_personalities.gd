class_name SwoleMatePersonalities
extends RefCounted
## The AI swole mates: rule-based bot crew members (no paid AI, all code).
## Each one is a personality: what they like to train, how heavy they go,
## how much they eat, when they go to bed, how they vote at the posedown,
## and what they yell. All numbers are TUNING guesses.
##
## Keys:
##   name, skin, shorts, hair          look
##   start_muscle (0..1), start_fat    starting body (% body fat)
##   lifts {lift id: weight}           which lifts they pick (sim-core lift ids)
##   intensity                         weight as a share of their 1RM (0.95 = ego lifting)
##   reps                              how many reps they aim for
##   skill                             0..1 how well they "play" the rep minigame
##   eat, pose, nap                    how often they pick those (weights vs. lifting = 1.0)
##   diet                              sim-core diet phase
##   bedtime                           hour they head to bed (24.0 = midnight, 25.5 = 1:30 AM)
##   vote                              honest | loyal | hater | chaos  (see SwoleMateBrain.pick_vote)
##   barks {situation: [lines]}

const ALL := [
	{
		"id": "chad", "name": "Chad Thunderquads",
		"skin": Color(0.96, 0.72, 0.52), "shorts": Color(0.95, 0.25, 0.25), "hair": Color(0.95, 0.85, 0.35),
		"start_muscle": 0.18, "start_fat": 16.0,
		"lifts": {"squat": 3.0, "deadlift": 2.0, "bench": 2.0, "curl": 1.0},
		"intensity": 0.95, "reps": 6, "skill": 0.5,
		"eat": 0.35, "pose": 0.45, "nap": 0.05, "diet": "bulk", "bedtime": 25.0,
		"vote": "hater",
		"barks": {
			"start": ["LIGHT WEIGHT!", "Watch this. Nobody spot me.", "Adding a plate. For the ladies. And the gents."],
			"fail": ["The bar is broken.", "That one doesn't count, I sneezed.", "Gravity is cheating."],
			"done_set": ["Easy. EASY.", "Did anyone film that?"],
			"eat": ["Chicken number six. Let's go."],
			"pose": ["Mirror, mirror, I already know."],
			"bed": ["Going to bed. Not tired. Just bored of winning."],
			"squeeze": ["Move. I'm lifting.", "*shoulder-checks the equipment*"],
			"vote": ["I voted for %s. Only because I can't vote for me.", "%s, I guess. Ask me again when I'm not being humble."],
		},
	},
	{
		"id": "brenda", "name": "Big Brenda",
		"skin": Color(0.55, 0.36, 0.25), "shorts": Color(0.62, 0.3, 0.95), "hair": Color(0.12, 0.08, 0.06),
		"start_muscle": 0.22, "start_fat": 26.0,
		"lifts": {"bench": 2.0, "squat": 2.0, "deadlift": 1.5, "row": 1.0},
		"intensity": 0.78, "reps": 8, "skill": 0.75,
		"eat": 1.1, "pose": 0.2, "nap": 0.15, "diet": "dirty_bulk", "bedtime": 23.5,
		"vote": "honest",
		"barks": {
			"start": ["Fueled up. Let's move some iron.", "This one's for the chicken that died for me."],
			"fail": ["Ugh. Too full. Worth it.", "That rep owes me money."],
			"done_set": ["Good set. Snack time.", "Solid. Where's the fridge."],
			"eat": ["SEE FOOD. EAT FOOD.", "Just a little chicken. Seven of them.", "*unhinges jaw*"],
			"pose": ["Behold. A wall of a woman."],
			"bed": ["Bed. Then breakfast. Then second breakfast."],
			"vote": ["%s. Facts are facts.", "Honest vote: %s. The mirror doesn't lie."],
		},
	},
	{
		"id": "kevin", "name": "Kevin From Accounting",
		"skin": Color(0.99, 0.84, 0.72), "shorts": Color(0.55, 0.6, 0.65), "hair": Color(0.42, 0.28, 0.16),
		"start_muscle": 0.06, "start_fat": 21.0,
		"lifts": {"curl": 3.0, "bench": 1.0, "row": 1.0, "squat": 0.5},
		"intensity": 0.6, "reps": 10, "skill": 0.6,
		"eat": 0.4, "pose": 0.15, "nap": 0.3, "diet": "maintain", "bedtime": 22.0,
		"vote": "loyal",
		"barks": {
			"start": ["Okay. Okay okay okay. Curls.", "Is this the right way? Don't tell me."],
			"fail": ["I'm going to need a minute. Or a week.", "Please don't post that."],
			"done_set": ["I did it! I think I did it!", "That's 10 reps! Or 9. Accounting is my job, not lifting."],
			"eat": ["My mom packed this.", "Is chicken supposed to squeak?"],
			"pose": ["*flexes* ...is it showing yet?"],
			"bed": ["Early night. I have spreadsheets tomorrow."],
			"vote": ["%s! You're my hero, seriously.", "%s. Please be my friend."],
		},
	},
	{
		"id": "dolores", "name": "Coach Dolores",
		"skin": Color(0.86, 0.64, 0.48), "shorts": Color(0.15, 0.6, 0.35), "hair": Color(0.85, 0.85, 0.85),
		"start_muscle": 0.2, "start_fat": 18.0,
		"lifts": {"squat": 1.5, "deadlift": 1.5, "bench": 1.0, "row": 1.0, "curl": 0.5},
		"intensity": 0.75, "reps": 5, "skill": 0.92,
		"eat": 0.45, "pose": 0.15, "nap": 0.1, "diet": "maintain", "bedtime": 22.5,
		"vote": "honest",
		"barks": {
			"start": ["Brace. Breathe. Lift. Not complicated.", "Watch my form, children."],
			"fail": ["Hm. Again.", "Unacceptable. Mostly for the bar."],
			"done_set": ["Textbook.", "That's how you do it. Take notes."],
			"eat": ["Protein. Weighed to the gram."],
			"pose": ["Posing is just lifting with your face."],
			"bed": ["Lights out. Recovery is training."],
			"vote": ["%s. Best conditioning on stage.", "%s. Don't let it go to your head."],
		},
	},
	{
		"id": "tiny", "name": "Tiny",
		"skin": Color(0.72, 0.5, 0.34), "shorts": Color(0.98, 0.6, 0.15), "hair": Color(0.05, 0.05, 0.05),
		"start_muscle": 0.28, "start_fat": 20.0,
		"lifts": {"deadlift": 3.0, "squat": 2.0, "row": 1.0},
		"intensity": 0.85, "reps": 4, "skill": 0.7,
		"eat": 0.7, "pose": 0.3, "nap": 0.25, "diet": "bulk", "bedtime": 24.0,
		"vote": "chaos",
		"barks": {
			"start": ["Tiny lift heavy.", "Floor. Bar. Up. Simple."],
			"fail": ["Bar angry today.", "Tiny need nap."],
			"done_set": ["Good.", "More plate next time."],
			"eat": ["*eats chicken in one bite*"],
			"pose": ["Tiny is not tiny."],
			"bed": ["Tiny sleep now."],
			"vote": ["Tiny vote %s. Tiny not explain.", "%s. Tiny likes shoes."],
		},
	},
]


static func by_id(id: String) -> Dictionary:
	for p in ALL:
		if p["id"] == id:
			return p
	return {}


## The first `count` swole mates, in a stable order.
static func pick(count: int) -> Array:
	return ALL.slice(0, clampi(count, 0, ALL.size()))
