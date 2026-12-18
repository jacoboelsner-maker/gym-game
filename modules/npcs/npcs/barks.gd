extends RefCounted
## Every line an NPC can say, grouped by archetype then by situation ("kind").
## Edit freely: add lines, add archetypes. If an archetype has no lines for a
## kind, the "generic" lines are used. Lists marked ORDERED are played in order
## (for escalation); everything else is picked at random.

const LINES := {
	"generic": {
		"arrive": ["Alright. Let's get it.", "Time to work.", "Nobody talk to me."],
		"idle": ["*sips pre-workout*", "*checks phone for 4 minutes*", "Where'd I put my water...", "*adjusts lifting belt for no reason*"],
		"waiting": ["You got many sets left?", "*stands uncomfortably close*", "I'll just... wait here.", "*sighs loudly*"],
		"knocked_down": ["OOF!", "MY GAINS!", "Not the face!", "Ow, my everything!", "Call my mom!"],
		"got_up": ["I'm good. I'm good.", "That was on purpose.", "Totally meant to do that.", "*pretends to stretch*"],
		"hit_again": ["AGAIN?!", "Bro, seriously?!", "That's it, I'm calling the manager!"],
		"angry": ["COME HERE!", "You wanna go, bro?!", "Say it to my traps!", "I bench 225, buddy!"],
		"cool_off": ["...not worth it.", "You're lucky I'm cutting.", "I'm too pumped to fight."],
		"witness": ["Yikes.", "Bro...", "Somebody film that!", "LMAO", "That's gonna leave a mark."],
		"found_mess": ["WHO LEFT THESE PLATES?!", "Again with the plates...", "Re-rack your weights, animals!"],
		"annoyed_by_noise": ["Can you NOT?", "*glares*", "We get it, it's heavy.", "*turns music up*"],
	},
	"mirror_hog": {
		"arrive": ["Hello, gorgeous.", "Mirror, mirror...", "Let's check the pump."],
		"flex": ["*flexes left bicep*", "*flexes right bicep*", "*kisses bicep*", "Look at this separation.", "Shredded. Simply shredded.", "*most muscular pose*", "*whispers* you're a god."],
		"blocked": ["You're in my LIGHT.", "MOVE, I'm posing!", "Bro, you're blocking the gains.", "Excuse me, this is MY reflection."],
		"leave": ["Ok one more look.", "*one last flex over the shoulder*", "See you in 5 minutes, beautiful."],
	},
	"grunter": {
		"arrive": ["*cracks neck*", "*slaps own face*", "LIGHT WEIGHT!"],
		# ORDERED: louder every rep.
		"grunt": ["Hnn.", "Hnngh.", "UGH.", "UGHHH!", "HRAAAGH!", "AAAAAARGH!!", "YEAAAAAAAAH BUDDY!!!", "*primal scream*", "*sound of a dying walrus*", "*windows rattle*"],
		"rest": ["*breathes like a steam train*", "*slams water bottle*", "That was a warmup.", "*paces in a circle*"],
	},
	"plate_hoarder": {
		"arrive": ["Plates. Need more plates.", "Gonna need every 45 in this gym."],
		"loading": ["*clank*", "Another one.", "*loads a 45*", "*loads a 45 and a 2.5 for flavor*", "Gotta put the whole gym on."],
		"rep": ["*does half a rep*", "Yep, that's enough.", "*one quarter squat*"],
		"leaving": ["Good session.", "*walks away whistling*", "The plates? Someone else's problem.", "*leaves every plate on the bar*"],
	},
	"advice_guy": {
		"approach": ["Hey bro, quick tip.", "Mind if I give you some advice?", "Woah woah woah, stop."],
		"advice": [
			"Your form's all wrong, bro.",
			"You gotta eat 400 grams of protein. Minimum.",
			"Have you tried... going heavier?",
			"I read on a forum that cardio kills gains.",
			"Squeeze at the top. No, the OTHER top.",
			"Bro you're breathing wrong.",
			"You should do my program. It's only $199.",
			"Back when I competed... (he did not compete)",
			"Ever heard of mind-muscle connection? Me neither. Anyway.",
		],
		"sign_off": ["You're welcome.", "No need to thank me.", "Follow me for more tips."],
	},
	"squat_rack_curler": {
		"arrive": ["Squat rack's perfect for curls.", "*claims rack for bicep day*"],
		"curl": ["*curls in the squat rack*", "*curl* ...two...", "Feel that peak.", "*curls the empty bar*"],
		"defend_rack": ["I'm using this.", "I've got like 12 more sets.", "Just go squat somewhere else."],
	},
	"influencer": {
		"arrive": ["Okay guys, gym vlog day 412.", "*sets up ring light*"],
		"filming": ["Smash that like button!", "*films self tying shoelace*", "Today's workout is sponsored by...", "Use code GAINZ for 10% off!", "*does one push-up, checks footage*", "Guys, this is SO raw."],
		"in_my_shot": ["You're in my SHOT!", "Can you NOT walk there?", "Bro, I'm FILMING!", "Ugh, now I have to cut that."],
		"wrap": ["Peace out, fam!", "Don't forget to subscribe!", "*packs up tripod, did not work out*"],
	},
}

## Kinds that play in order instead of randomly.
const ORDERED := ["grunt"]


static func lines_for(archetype: String, kind: String) -> Array:
	var set: Dictionary = LINES.get(archetype, {})
	if set.has(kind):
		return set[kind]
	return LINES["generic"].get(kind, [])
