extends RefCounted
## Animations PROCÉDURALES complémentaires (celles marquées None dans tools/anim/plan.py) :
## méditation, vol, sceaux, épée, alchimie, gestes…
##
## Chaque pose est ABSOLUE, dans le repère du personnage au repos (en T) :
## X = gauche, Y = haut, Z = avant. character.gd la convertit en rotations locales.
## Bras : la rotation Z abaisse le bras, X le balance (négatif = vers l'avant),
## Y le ramène vers l'axe du corps. Jambes : X négatif = cuisse vers l'avant.
## Les gestes ponctuels sont décrits par des poses-clés interpolées (keys()).

const X := Vector3(1, 0, 0)
const Y := Vector3(0, 1, 0)
const Z := Vector3(0, 0, 1)
const SIDES := {"Left": 1.0, "Right": -1.0}
const FINGERS := ["Index", "Middle", "Ring", "Little"]

## Durée (s) de chaque animation procédurale de ce fichier.
const LENGTHS := {
	"strafe_left": 0.9, "strafe_right": 0.9, "run_start": 0.45,
	"meditate": 4.0, "hand_seals": 2.4, "levitate": 3.0, "fly": 1.6,
	"sword_draw": 0.9, "sword_sheath": 1.0, "storage_ring": 1.4,
	"eat": 2.6, "read_book": 4.0, "read_scroll": 4.0, "warm_hands": 2.0,
	"alchemy_refine": 3.0, "alchemy_furnace": 2.4, "engrave_formation": 2.4,
	"arms_crossed": 4.0, "hands_behind": 4.0, "head_shake": 1.2, "point": 1.6,
	"laugh": 1.6, "stop_sign": 1.4, "contempt": 3.0,
}

static func R(axis: Vector3, a: float) -> Basis:
	return Basis(axis, a)

static func Rs(list: Array) -> Basis:
	var out := Basis.IDENTITY
	for r in list:
		out = Basis(r[0].normalized(), r[1]) * out
	return out

# --- Briques de pose -----------------------------------------------------------

## Bras d'un côté. lift : écarte le bras du corps ; swing : balance (négatif = avant) ;
## elbow : plie le coude (négatif = avant-bras vers l'avant) ; yaw : ramène le bras
## vers l'axe du corps ; fore_yaw : idem pour l'avant-bras seul ;
## wrist : relève la main (dos de la main) ; roll : fait tourner l'avant-bras sur lui-même.
static func arm(p: Dictionary, side: String, lift := 0.05, swing := 0.0, elbow := -0.15, yaw := 0.0, fore_yaw := 0.0, wrist := 0.0, roll := 0.0) -> void:
	var s: float = SIDES[side]
	p[side + "UpperArm"] = Rs([[Z, s * (-1.35 + lift)], [X, swing], [Y, -s * yaw]])
	var lower := Rs([[Z, s * (-1.35 + lift)], [X, swing + elbow], [Y, -s * (yaw + fore_yaw)]])
	p[side + "LowerArm"] = lower
	p[side + "Hand"] = lower * R(X, s * roll) * R(Z, s * wrist)

## Doigts repliés (0 = main ouverte, 1 = poing). keep : doigts laissés tendus.
static func fingers(p: Dictionary, side: String, curl: float, thumb := -1.0, keep := []) -> void:
	var s: float = SIDES[side]
	var hand: Basis = p[side + "Hand"]
	for f in FINGERS:
		var c := 0.0 if f in keep else curl
		p[side + f + "Proximal"] = hand * R(Z, -s * c * 1.3)
		p[side + f + "Intermediate"] = hand * R(Z, -s * c * 2.8)
		p[side + f + "Distal"] = hand * R(Z, -s * c * 3.6)
	var th := curl * 0.6 if thumb < 0.0 else thumb
	p[side + "ThumbMetacarpal"] = hand * R(Y, s * th * 0.4)
	p[side + "ThumbProximal"] = hand * R(Y, s * th * 0.9)
	p[side + "ThumbDistal"] = hand * R(Y, s * th * 1.4)

## Jambe : cuisse (X, négatif = avant), genou (positif = plié), écart (Z), ouverture (Y).
static func leg(p: Dictionary, side: String, thigh := 0.0, knee := 0.0, spread := 0.0, turn := 0.0, foot := 0.0) -> void:
	var s: float = SIDES[side]
	p[side + "UpperLeg"] = Rs([[X, thigh], [Z, s * spread], [Y, s * turn]])
	p[side + "LowerLeg"] = Rs([[X, thigh + knee], [Z, s * spread], [Y, s * turn]])
	p[side + "Foot"] = Rs([[X, thigh + knee * 0.4 + foot], [Z, s * spread], [Y, s * turn]])

static func stand(breath := 0.0) -> Dictionary:
	var p := {}
	for side in SIDES:
		arm(p, side, 0.05, 0.05, -0.15)
		leg(p, side)
	p["Chest"] = R(X, breath * 0.02)
	p["Head"] = R(X, -breath * 0.02)
	p["_hips_y"] = breath * 0.004
	return p

## Assis en tailleur (lotus), bassin au sol.
static func lotus(p: Dictionary) -> void:
	for side in SIDES:
		var s: float = SIDES[side]
		p[side + "UpperLeg"] = Rs([[X, -1.45], [Y, s * 0.75]])
		p[side + "LowerLeg"] = Rs([[X, -1.5], [Y, -s * 1.95], [Z, s * 0.12]])
		p[side + "Foot"] = Rs([[X, -0.6], [Y, -s * 1.95]])
	p["_hips_y"] = -0.80

## Un genou à terre (genou droit au sol).
static func kneel(p: Dictionary) -> void:
	leg(p, "Left", -1.45, 1.45, 0.12)
	leg(p, "Right", 0.15, 1.45, 0.05)
	p["RightFoot"] = R(X, 1.6)
	p["_hips_y"] = -0.46

## Mains réunies à plat (paume contre paume) devant la poitrine.
static func palms_together(p: Dictionary, height := 0.0) -> void:
	for side in SIDES:
		arm(p, side, 0.12, -0.35 - height, -1.55, 0.35, 0.95, 0.0, -0.2)

# --- Interpolation de poses-clés ---------------------------------------------------

static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)

## keys : [[t0, pose0], [t1, pose1], …] (t croissants entre 0 et 1).
static func keys(t: float, ks: Array) -> Dictionary:
	if t <= ks[0][0]:
		return ks[0][1]
	for i in range(ks.size() - 1):
		var a: Array = ks[i]
		var b: Array = ks[i + 1]
		if t <= b[0]:
			var w := _ease((t - a[0]) / maxf(b[0] - a[0], 0.0001))
			return mix(a[1], b[1], w)
	return ks[-1][1]

static func mix(a: Dictionary, b: Dictionary, w: float) -> Dictionary:
	var out := {}
	for k in a:
		if not b.has(k):
			out[k] = a[k]
		elif k.begins_with("_"):
			out[k] = lerpf(a[k], b[k], w)
		else:
			out[k] = Basis(a[k].get_rotation_quaternion().slerp(b[k].get_rotation_quaternion(), w))
	for k in b:
		if not a.has(k):
			out[k] = b[k]
	return out

# --- Animations ------------------------------------------------------------------

static func has(name: String) -> bool:
	return LENGTHS.has(name)

static func pose(name: String, t: float) -> Dictionary:
	var s := sin(t * TAU)
	var c := cos(t * TAU)
	var p := stand(s)
	match name:
		"strafe_left", "strafe_right":
			# Pas chassés : la jambe du côté du déplacement s'ouvre, l'autre la rejoint.
			var lead := "Left" if name == "strafe_left" else "Right"
			var trail := "Right" if lead == "Left" else "Left"
			leg(p, lead, -0.1, maxf(0.0, s) * 0.5 + 0.1, 0.12 + s * 0.16)
			leg(p, trail, -0.1, maxf(0.0, -s) * 0.5 + 0.1, 0.06 - s * 0.10)
			arm(p, "Left", 0.12, -0.15, -0.6)
			arm(p, "Right", 0.12, -0.15, -0.6)
			p["Spine"] = R(Z, (0.05 if lead == "Left" else -0.05))
			p["_hips_y"] = -0.03 - absf(s) * 0.025
		"run_start":
			var lean := stand()
			leg(lean, "Left", -0.5, 0.9)
			leg(lean, "Right", 0.35, 0.4)
			arm(lean, "Left", 0.15, 0.6, -1.2)
			arm(lean, "Right", 0.15, -0.6, -1.2)
			lean["Spine"] = R(X, 0.32)
			lean["_hips_y"] = -0.07
			var stride := stand()
			leg(stride, "Left", 0.6, 0.6)
			leg(stride, "Right", -0.75, 1.1)
			arm(stride, "Left", 0.15, -0.8, -1.2)
			arm(stride, "Right", 0.15, 0.8, -1.2)
			stride["Spine"] = R(X, 0.2)
			stride["_hips_y"] = -0.04
			p = keys(t, [[0.0, stand()], [0.35, lean], [1.0, stride]])
		"meditate":
			# Lotus, dos droit, mains posées l'une dans l'autre devant le ventre ; respiration lente.
			lotus(p)
			arm(p, "Left", 0.18, -0.35, -0.75, 0.35, 0.65, 0.0, 1.2)
			arm(p, "Right", 0.18, -0.35, -0.75, 0.35, 0.6, 0.0, 1.2)
			fingers(p, "Left", 0.15)
			fingers(p, "Right", 0.15)
			p["Spine"] = R(X, -0.04)
			p["Chest"] = R(X, -0.04 + s * 0.035)
			p["Head"] = R(X, 0.12 - s * 0.03)
		"hand_seals":
			# Quatre sceaux enchaînés devant la poitrine.
			var k := []
			var a := stand()
			palms_together(a)
			var b := stand()
			palms_together(b, 0.15)
			fingers(b, "Left", 1.0, 0.3, ["Index", "Middle"])
			fingers(b, "Right", 1.0, 0.3, ["Index", "Middle"])
			var cc := stand()
			arm(cc, "Left", 0.15, -0.35, -1.5, 0.4, 1.1, 0.0, 0.6)
			arm(cc, "Right", 0.15, -0.55, -1.25, 0.4, 0.9, 0.0, -0.6)
			fingers(cc, "Left", 1.0)
			fingers(cc, "Right", 0.0)
			var d := stand()
			palms_together(d, 0.35)
			fingers(d, "Left", 0.7, 0.0, ["Index"])
			fingers(d, "Right", 0.7, 0.0, ["Index"])
			for seal in [a, b, cc, d]:
				seal["Head"] = R(X, 0.08)
				seal["Chest"] = R(X, -0.03)
				seal["_hips_y"] = -0.01
				leg(seal, "Left", -0.08, 0.16, 0.06)
				leg(seal, "Right", -0.08, 0.16, 0.06)
			k = [[0.0, a], [0.17, a], [0.25, b], [0.42, b], [0.5, cc], [0.67, cc], [0.75, d], [0.92, d], [1.0, a]]
			p = keys(t, k)
		"levitate":
			# Lévitation debout : pieds pendants, bras légèrement écartés, lente oscillation.
			arm(p, "Left", 0.45, -0.1, -0.35, 0.0, 0.0, 0.35)
			arm(p, "Right", 0.45, -0.1, -0.35, 0.0, 0.0, 0.35)
			leg(p, "Left", -0.08 + s * 0.04, 0.25, 0.04, 0.0, 0.7)
			leg(p, "Right", 0.02 - s * 0.04, 0.35, 0.04, 0.0, 0.7)
			p["Head"] = R(X, 0.1)
			p["_hips_y"] = 0.35 + s * 0.06
		"fly":
			# Vol de cultivateur : corps penché vers l'avant, bras tirés en arrière.
			var pitch := 1.15 + s * 0.03
			p["Hips"] = R(X, pitch)
			p["Spine"] = R(X, pitch - 0.05)
			p["Chest"] = R(X, pitch - 0.1)
			p["Neck"] = R(X, pitch - 0.6)
			p["Head"] = R(X, pitch - 1.1)
			for side in SIDES:
				var sd: float = SIDES[side]
				p[side + "UpperArm"] = Rs([[Z, sd * -1.1], [X, pitch + 0.25]])
				p[side + "LowerArm"] = Rs([[Z, sd * -1.1], [X, pitch + 0.3]])
				p[side + "Hand"] = Rs([[Z, sd * -1.1], [X, pitch + 0.3]])
			leg(p, "Left", pitch + 0.05 + s * 0.06, 0.12, 0.03, 0.0, 0.6)
			leg(p, "Right", pitch - 0.02 - s * 0.06, 0.35, 0.03, 0.0, 0.6)
			p["_hips_y"] = 0.15 + s * 0.04
		"sword_draw", "sword_sheath":
			# Épée au côté gauche (HipSocketL) : la main droite va la saisir, la tire en
			# avant puis se met en garde. Le rengainage refait le geste à l'envers.
			var rest := stand()
			var reach := stand()
			arm(reach, "Right", 0.0, 0.05, -0.55, 1.25, 0.75)
			fingers(reach, "Right", 0.5)
			arm(reach, "Left", 0.12, 0.05, -0.75, 0.55, 0.2)
			fingers(reach, "Left", 0.8)
			reach["Chest"] = R(Y, 0.35) * R(X, 0.12)
			reach["Head"] = R(Y, -0.2) * R(X, 0.25)
			reach["_hips_y"] = -0.04
			leg(reach, "Left", -0.15, 0.25)
			leg(reach, "Right", 0.1, 0.25)
			var pull := reach.duplicate()
			arm(pull, "Right", 0.55, -1.25, -0.05, -0.2)
			fingers(pull, "Right", 1.0)
			pull["Chest"] = R(Y, -0.15)
			pull["Head"] = R(Y, 0.05)
			var guard := stand()
			arm(guard, "Right", 0.2, -0.85, -0.65, 0.35, 0.1, -0.2)
			fingers(guard, "Right", 1.0)
			arm(guard, "Left", 0.12, 0.05, -0.75, 0.55, 0.2)
			fingers(guard, "Left", 0.8)
			guard["Chest"] = R(Y, -0.1)
			guard["_hips_y"] = -0.06
			leg(guard, "Left", -0.3, 0.35, 0.08)
			leg(guard, "Right", 0.2, 0.25, 0.08)
			var tt := t if name == "sword_draw" else 1.0 - t
			p = keys(tt, [[0.0, rest], [0.3, reach], [0.6, pull], [1.0, guard]])
		"storage_ring":
			# Anneau de stockage : la main droite effleure l'anneau de la main gauche,
			# puis la main gauche s'ouvre, paume vers le haut, en tendant l'objet.
			var touch := stand()
			arm(touch, "Left", 0.12, -0.55, -0.9, 0.3, 0.4, 0.0, 1.0)
			arm(touch, "Right", 0.12, -0.6, -1.05, 0.45, 0.6)
			fingers(touch, "Left", 0.4)
			fingers(touch, "Right", 0.6, 0.0, ["Index", "Middle"])
			touch["Head"] = R(X, 0.3)
			var show := stand()
			arm(show, "Left", 0.15, -1.1, -0.25, 0.1, 0.0, 0.0, 1.4)
			fingers(show, "Left", 0.2)
			show["Head"] = R(X, 0.15)
			p = keys(t, [[0.0, stand()], [0.3, touch], [0.5, touch], [0.75, show], [1.0, stand()]])
		"eat":
			# Bol tenu dans la main gauche, la main droite porte à la bouche.
			arm(p, "Left", 0.12, -0.5, -0.95, 0.3, 0.45, 0.0, 1.3)
			fingers(p, "Left", 0.35)
			var to_mouth := _ease(clampf(sin(t * PI) * 1.4, 0.0, 1.0))
			arm(p, "Right", 0.15, lerpf(-0.45, -0.2, to_mouth), lerpf(-0.95, -2.55, to_mouth), lerpf(0.35, 0.5, to_mouth), lerpf(0.4, 1.3, to_mouth))
			fingers(p, "Right", 0.7, 0.4, ["Index"])
			p["Head"] = R(X, 0.2 - to_mouth * 0.15 + sin(t * TAU * 4.0) * 0.02 * to_mouth)
		"read_book":
			# Livre ouvert tenu à deux mains, tête baissée ; tourne une page.
			arm(p, "Left", 0.15, -0.55, -0.9, 0.25, 0.35, 0.0, 0.9)
			arm(p, "Right", 0.15, -0.55, -0.9, 0.25, 0.35, 0.0, 0.9)
			fingers(p, "Left", 0.25)
			fingers(p, "Right", 0.25)
			var page := maxf(0.0, sin((t - 0.6) * TAU * 2.5)) if t > 0.6 and t < 0.8 else 0.0
			p["RightLowerArm"] = p["RightLowerArm"] * R(Y, page * 0.6)
			p["RightHand"] = p["RightLowerArm"] * R(X, -0.9)
			p["Head"] = R(X, 0.45) * R(Y, sin(t * TAU * 3.0) * 0.05)
			p["Chest"] = R(X, 0.06)
		"read_scroll":
			# Rouleau déroulé tenu par ses deux extrémités.
			arm(p, "Left", 0.25, -0.75, -0.65, 0.0, 0.25, 0.0, 0.3)
			arm(p, "Right", 0.25, -0.75, -0.65, 0.0, 0.25, 0.0, 0.3)
			fingers(p, "Left", 0.75)
			fingers(p, "Right", 0.75)
			p["Head"] = R(X, 0.3) * R(Y, lerpf(0.2, -0.2, fposmod(t * 2.0, 1.0)))
		"warm_hands":
			# Accroupi, mains tendues vers le feu, frottées.
			leg(p, "Left", -1.15, 1.9, 0.18)
			leg(p, "Right", -1.15, 1.9, 0.18)
			p["Spine"] = R(X, 0.35)
			p["Head"] = R(X, -0.2)
			p["_hips_y"] = -0.42
			arm(p, "Left", 0.15, -1.0 + s * 0.05, -0.35, 0.35, 0.15 + s * 0.12, 0.2, 0.5)
			arm(p, "Right", 0.15, -1.0 - s * 0.05, -0.35, 0.35, 0.15 - s * 0.12, 0.2, 0.5)
			fingers(p, "Left", 0.1)
			fingers(p, "Right", 0.1)
		"alchemy_refine":
			# Raffinage de pilule en lotus : les mains enveloppent une sphère qui tourne.
			lotus(p)
			arm(p, "Left", 0.25, -0.75 + s * 0.12, -0.75, 0.15, 0.35 + c * 0.1, 0.4, 0.4)
			arm(p, "Right", 0.25, -0.75 - s * 0.12, -0.75, 0.15, 0.35 - c * 0.1, 0.4, 0.4)
			fingers(p, "Left", 0.3)
			fingers(p, "Right", 0.3)
			p["Head"] = R(X, 0.2)
			p["Chest"] = R(X, -0.02 + s * 0.02)
		"alchemy_furnace":
			# Debout face au chaudron : paumes poussées vers lui, flux de qi pulsé.
			var push := 0.5 + 0.5 * s
			arm(p, "Left", 0.25, lerpf(-0.95, -1.2, push), lerpf(-0.8, -0.15, push), 0.2, 0.15, 1.1, 0.4)
			arm(p, "Right", 0.25, lerpf(-0.95, -1.2, push), lerpf(-0.8, -0.15, push), 0.2, 0.15, 1.1, 0.4)
			fingers(p, "Left", 0.05)
			fingers(p, "Right", 0.05)
			leg(p, "Left", -0.35, 0.45, 0.1)
			leg(p, "Right", 0.15, 0.3, 0.1)
			p["Chest"] = R(X, 0.05 + push * 0.05)
			p["Head"] = R(X, 0.15)
			p["_hips_y"] = -0.07
		"engrave_formation":
			# Un genou à terre, l'index droit trace un cercle de formation au sol.
			kneel(p)
			p["Spine"] = R(X, 0.75)
			p["Chest"] = R(X, 1.0)
			p["Head"] = R(X, 1.0)
			arm(p, "Right", 0.15 + c * 0.12, -0.2 + s * 0.15, -0.1, 0.15, 0.0, 0.5)
			fingers(p, "Right", 1.0, 0.5, ["Index"])
			arm(p, "Left", 0.1, -0.5, -0.9, 0.35, 0.1)
		"arms_crossed":
			arm(p, "Left", 0.2, -0.4, -1.65, 0.3, 1.2, 0.0, -0.8)
			arm(p, "Right", 0.24, -0.48, -1.55, 0.3, 1.15, 0.0, -0.8)
			fingers(p, "Left", 0.6)
			fingers(p, "Right", 0.6)
			leg(p, "Left", -0.05, 0.08, 0.07)
			leg(p, "Right", 0.0, 0.0, 0.07)
		"hands_behind", "contempt":
			# Mains jointes dans le dos. « contempt » : menton relevé, regard de biais.
			for side in SIDES:
				var sd: float = SIDES[side]
				p[side + "UpperArm"] = Rs([[Z, sd * -1.25], [X, 0.35], [Y, sd * 0.25]])
				p[side + "LowerArm"] = Rs([[Z, sd * -1.35], [X, 1.45], [Y, sd * 1.25]])
				p[side + "Hand"] = p[side + "LowerArm"]
				fingers(p, side, 0.45)
			p["Chest"] = R(X, -0.06 + s * 0.015)
			if name == "contempt":
				p["Head"] = R(X, -0.22) * R(Y, 0.4 + s * 0.04)
				p["Spine"] = R(Z, 0.04)
				leg(p, "Left", 0.0, 0.0, 0.1)
				leg(p, "Right", -0.12, 0.25, 0.02, 0.25)
				p["_hips_y"] = -0.01
		"head_shake":
			p["Head"] = R(Y, sin(t * TAU * 2.0) * 0.4 * (1.0 - t * 0.5))
			p["Neck"] = R(Y, sin(t * TAU * 2.0) * 0.12)
		"point":
			var aim := stand()
			arm(aim, "Right", 0.2, -1.45, -0.05, 0.05)
			fingers(aim, "Right", 1.0, 0.6, ["Index"])
			aim["Chest"] = R(Y, -0.12)
			aim["Head"] = R(Y, -0.1)
			p = keys(t, [[0.0, stand()], [0.25, aim], [0.8, aim], [1.0, stand()]])
		"laugh":
			var shake := sin(t * TAU * 4.0)
			p["Spine"] = R(X, -0.08 + shake * 0.03)
			p["Chest"] = R(X, -0.1 + shake * 0.04)
			p["Head"] = R(X, -0.35 + shake * 0.06)
			p["Jaw"] = R(X, 0.22 + shake * 0.06)
			arm(p, "Left", 0.08, -0.45, -1.2, 0.5, 0.5)
			arm(p, "Right", 0.1, 0.1 + shake * 0.06, -0.3)
			fingers(p, "Left", 0.3)
			p["_hips_y"] = shake * 0.01
		"stop_sign":
			var stop := stand()
			arm(stop, "Right", 0.15, -1.35, -0.25, 0.15, 0.0, 1.25, -1.5)
			fingers(stop, "Right", 0.0, 0.0)
			stop["Head"] = R(X, -0.05)
			stop["Chest"] = R(X, -0.04)
			p = keys(t, [[0.0, stand()], [0.25, stop], [0.8, stop], [1.0, stand()]])
	return p
