extends RefCounted
## Noms des animations du jeu (voir tools/anim/plan.py) et leur comportement.
## Utilisé par l'import des clips (import_anims) et par character.gd.

## Animations qui bouclent. Toutes les autres se jouent une fois (attaques, coups,
## transitions, gestes…).
const LOOPING := [
	"idle", "walk", "walk_back", "strafe_left", "strafe_right", "run", "sprint",
	"jump_air", "fall", "crouch", "crouch_walk", "climb", "hang", "ladder", "swim", "swim_idle",
	"combat_stance", "charge_hold", "guard", "ground_idle", "stunned", "injured_walk", "injured_idle",
	"unconscious", "lotus_sit", "meditate", "absorb_qi", "palm_charge", "levitate", "fly",
	"sword_idle", "carry", "push", "sit_idle", "sleep", "campfire", "warm_hands", "eat",
	"read_book", "read_scroll", "alchemy_refine", "alchemy_furnace", "engrave_formation", "forge", "heal",
	"talk_idle", "talk", "listen", "arms_crossed", "hands_behind", "look_around", "laugh",
	"arrogant_walk", "demon_aura", "remote_control", "puppet", "contempt", "hand_seals",
]

## Postures « posées » : le personnage y reste jusqu'à ce qu'on les quitte (stop_action).
const POSTURES := [
	"meditate", "lotus_sit", "levitate", "sit_idle", "sleep", "campfire", "warm_hands", "eat",
	"read_book", "read_scroll", "alchemy_refine", "alchemy_furnace", "engrave_formation", "forge",
	"arms_crossed", "hands_behind", "talk_idle", "listen", "contempt", "absorb_qi",
	"ground_idle", "unconscious", "injured_idle", "combat_stance", "sword_idle", "guard", "charge_hold",
	"hand_seals", "palm_charge", "demon_aura", "remote_control", "puppet", "heal", "talk", "look_around", "laugh",
]

static func loops(name: String) -> bool:
	return name in LOOPING
