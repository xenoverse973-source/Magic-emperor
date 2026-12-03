extends RefCounted
## Démarches PROCÉDURALES, façon animation faite à la main (WoW) : quatre temps
## (talon, amorti, passage, poussée), pieds réellement plantés, jambes calculées
## par cinématique inverse pour chaque personnage (taille de jambe, de pied).
##
## Repère du personnage : X = gauche, Y = haut, Z = avant. Les poses produites sont
## ABSOLUES (comme poses.gd) ; "_hips_off" = décalage du bassin par rapport au repos.
##
## Pieds plantés : pendant l'appui, le point de contact (talon, pied à plat, puis
## avant du pied) recule exactement à la vitesse SPEED ; character.gd règle la
## vitesse de lecture sur la vitesse réelle (vitesse / SPEED), donc aucun glissement.

const Poses := preload("res://scripts/characters/poses.gd")
const X := Vector3(1, 0, 0)
const Y := Vector3(0, 1, 0)
const Z := Vector3(0, 0, 1)

## Démarches remplaçant les clips importés du même nom. La marche n'y est plus :
## le clip de capture de mouvement (CMU 104_19, tools/anim/sources_mocap) la remplace.
const REPLACES := []

## Réglages par démarche.
const STYLES := {
	"walk": {
		"speed": 1.15,         # m/s pour une lecture à vitesse 1
		"cycle": 1.0,          # s : deux pas (~120 pas/min)
		"stance": 0.6,         # part du cycle où le pied porte (humain ~60 %)
		"mid": 0.26,           # instant (dans l'appui) où la cheville passe sous la hanche
		"heel_up": 0.30,       # pointe relevée à l'attaque du talon (rad)
		"push": 0.85,          # pied cassé à la poussée (rad)
		"lift": 0.06,          # garde au sol du pied en phase oscillante (m)
		"crouch": 0.006,       # bassin un peu sous le repos : genoux jamais verrouillés
		"bob": 0.018,          # rebond du bassin (m)
		"sway": 0.018,         # bassin vers la jambe d'appui (m)
		"pelvis_yaw": 0.07,    # rotation du bassin (rad)
		"pelvis_roll": 0.035,  # bascule du bassin
		"chest_counter": 0.8,  # contre-rotation des épaules (fraction)
		"lean": 0.035,         # buste légèrement vers l'avant
		"arm_swing": 0.24,     # balancement des bras (rad)
		"arm_center": 0.07,    # bras un peu en arrière (le centre du balancement)
		"arm_lift": 0.09,
		"elbow": -0.22,
		"elbow_fwd": -0.12,    # coude plus plié quand le bras passe devant
		"curl": 0.35,
		"toe_out": 0.10,       # pointe des pieds légèrement ouverte
		"width": 0.82,         # écart des pieds / écart des hanches
	},
}

static func has(name: String) -> bool:
	return STYLES.has(name)

static func speed(name: String) -> float:
	return STYLES[name]["speed"]

static func cycle(name: String) -> float:
	return STYLES[name]["cycle"]

## Mesures utiles du squelette (repos global, repère personnage).
static func measure(sk: Skeleton3D) -> Dictionary:
	var g := func(n): return sk.get_bone_global_rest(sk.find_bone(n)).origin
	var d := {}
	d["hips"] = g.call("Hips")
	for side in ["Left", "Right"]:
		var hip: Vector3 = g.call(side + "UpperLeg")
		var knee: Vector3 = g.call(side + "LowerLeg")
		var ank: Vector3 = g.call(side + "Foot")
		var toe: Vector3 = g.call(side + "Toes")
		d[side + "hip"] = hip - d["hips"]
		d[side + "Lt"] = hip.distance_to(knee)
		d[side + "Ls"] = knee.distance_to(ank)
		d[side + "thigh_dir"] = (knee - hip).normalized()
		d[side + "shin_dir"] = (ank - knee).normalized()
		d[side + "ha"] = maxf(ank.y, 0.05)                    # hauteur de cheville
		d[side + "fb"] = clampf(toe.z - ank.z, 0.08, 0.2)      # cheville -> avant du pied
		d[side + "hb"] = 0.35 * d[side + "fb"]                 # cheville -> talon
	return d

static func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

## Vecteur (z, y) tourné d'un angle « pointe vers le bas » positif.
static func _rot(dz: float, dy: float, a: float) -> Vector2:
	return Vector2(dz * cos(a) + dy * sin(a), -dz * sin(a) + dy * cos(a))

## Pied d'une jambe à la phase u (0 = attaque du talon) : cheville (z, y) relative
## au sol sous la hanche, angle du pied, angle des orteils.
static func _foot(st: Dictionary, d: Dictionary, side: String, u: float) -> Dictionary:
	var v: float = st["speed"] * st["cycle"]
	var S: float = st["stance"]
	var ha: float = d[side + "ha"]
	var fb: float = d[side + "fb"]
	var hb: float = d[side + "hb"]
	var F0: float = v * st["mid"]
	var res := {}
	if u < S:
		var F := F0 - v * u                        # cheville « à plat », recule à la vitesse
		var phi := 0.0
		var a := Vector2(F, ha)
		if u < 0.08:                                # talon -> pied à plat
			phi = -st["heel_up"] * (1.0 - _ease(u / 0.08))
			var hp := Vector2(F - hb, 0.0)
			a = hp + _rot(hb, ha, phi)
		elif u > 0.36:                              # talon décollé -> poussée sur l'avant du pied
			phi = st["push"] * _ease((u - 0.36) / (S - 0.36))
			var bp := Vector2(F + fb, 0.0)
			a = bp + _rot(-fb, ha, phi)
		res["ankle"] = a
		res["phi"] = phi
		res["toe"] = 0.0                            # orteils à plat au sol
		res["stance"] = true
	else:
		var s := (u - S) / (1.0 - S)
		var a0: Vector2 = _foot(st, d, side, S - 0.0001)["ankle"]
		var a1: Vector2 = _foot(st, d, side, 0.0)["ankle"]
		var k := _ease(s) * 0.85 + s * 0.15
		var a := a0.lerp(a1, k)
		a.y += st["lift"] * sin(PI * clampf(s * 1.15, 0.0, 1.0)) + 0.03 * sin(PI * clampf(s * 2.2, 0.0, 1.0))
		res["ankle"] = a
		# Pied : cassé à la sortie, ramené à plat, pointe relevée avant le talon.
		var phi: float
		if s < 0.4:
			phi = lerpf(st["push"], 0.05, _ease(s / 0.4))
		else:
			phi = lerpf(0.05, -st["heel_up"], _ease((s - 0.4) / 0.6))
		res["phi"] = phi
		res["toe"] = phi * (0.6 if s < 0.3 else 1.0)
		res["stance"] = false
		res["s"] = s
	return res

## Jambe par cinématique inverse : hanche -> cheville, genou vers l'avant.
static func _leg_ik(p: Dictionary, d: Dictionary, side: String, hip: Vector3, ankle: Vector3) -> void:
	var Lt: float = d[side + "Lt"]
	var Ls: float = d[side + "Ls"]
	var dv := ankle - hip
	var dist := clampf(dv.length(), 0.05, (Lt + Ls) * 0.9995)
	var dn := dv.normalized()
	var ca := clampf((Lt * Lt + dist * dist - Ls * Ls) / (2.0 * Lt * dist), -1.0, 1.0)
	var al := acos(ca)
	var pole := (Z - dn * Z.dot(dn)).normalized()
	var thigh := dn * cos(al) + pole * sin(al)
	var knee := hip + thigh * Lt
	var shin := (hip + dn * dist - knee).normalized()
	p[side + "UpperLeg"] = Basis(Quaternion(d[side + "thigh_dir"], thigh))
	p[side + "LowerLeg"] = Basis(Quaternion(d[side + "shin_dir"], shin))

## Pose de la démarche `name` à la phase t (0..1).
static func pose(name: String, t: float, d: Dictionary) -> Dictionary:
	var st: Dictionary = STYLES[name]
	var p := {}
	var feet := {}
	for side in ["Left", "Right"]:
		var u := fposmod(t + (0.0 if side == "Left" else 0.5), 1.0)
		feet[side] = _foot(st, d, side, u)
	# Bassin : rebond (haut en milieu d'appui), balancement vers la jambe d'appui.
	var c2 := cos(TAU * 2.0 * (t - 0.25))
	var bob: float = -st["crouch"] + st["bob"] * c2
	var sway: float = st["sway"] * sin(TAU * (t + 0.05))
	var yaw: float = -st["pelvis_yaw"] * cos(TAU * t)
	var roll: float = st["pelvis_roll"] * sin(TAU * (t + 0.05))
	var pelvis := Basis(Y, yaw) * Basis(Z, roll)
	var hips: Vector3 = d["hips"]
	# Hanches assez basses pour que les jambes d'appui atteignent leur pied.
	var off := Vector3(sway, bob, 0.0)
	for i in 3:
		for side in ["Left", "Right"]:
			var f: Dictionary = feet[side]
			if not f["stance"]:
				continue
			var hipj: Vector3 = hips + off + pelvis * d[side + "hip"]
			var ax: float = (d[side + "hip"] as Vector3).x * st["width"]
			var tgt := Vector3(ax, f["ankle"].y, f["ankle"].x)
			var reach: float = (d[side + "Lt"] + d[side + "Ls"]) * 0.997
			var dz := tgt.z - hipj.z
			var dx := tgt.x - hipj.x
			var need := sqrt(maxf(reach * reach - dz * dz - dx * dx, 0.01))
			var ymax := tgt.y + need
			if hipj.y > ymax:
				off.y -= hipj.y - ymax
	p["Hips"] = pelvis
	p["_hips_off"] = off
	for side in ["Left", "Right"]:
		var f: Dictionary = feet[side]
		var sgn := 1.0 if side == "Left" else -1.0
		var hipj: Vector3 = hips + off + pelvis * d[side + "hip"]
		var ax: float = (d[side + "hip"] as Vector3).x * st["width"]
		var tgt := Vector3(ax, f["ankle"].y, f["ankle"].x)
		_leg_ik(p, d, side, hipj, tgt)
		var phi: float = f["phi"]
		var toe: float = f["toe"]
		if not f["stance"]:
			# En l'air, le pied suit le tibia (cheville neutre, pointe un peu relevée),
			# puis se prépare à l'attaque du talon.
			var shin: Vector3 = (p[side + "LowerLeg"] as Basis) * (d[side + "shin_dir"] as Vector3)
			var beta := atan2(-shin.z, -shin.y)
			var neutral := beta - 0.12
			var sw: float = f["s"]
			if sw < 0.35:
				phi = lerpf(st["push"], neutral, _ease(sw / 0.35))
			elif sw < 0.75:
				phi = neutral
			else:
				phi = lerpf(neutral, -st["heel_up"], _ease((sw - 0.75) / 0.25))
			toe = phi + (0.25 * (1.0 - _ease(sw / 0.3)))
		var out := Basis(Y, sgn * st["toe_out"])
		p[side + "Foot"] = out * Basis(X, phi)
		p[side + "Toes"] = out * Basis(X, toe)
	# Buste : contre-rotation des épaules, léger penché, tête stable.
	p["Spine"] = Basis(Y, -yaw * 0.3) * Basis(X, st["lean"])
	p["Chest"] = Basis(Y, -yaw * st["chest_counter"] * 0.6) * Basis(X, st["lean"])
	p["UpperChest"] = Basis(Y, -yaw * st["chest_counter"]) * Basis(X, st["lean"])
	p["Neck"] = Basis(Y, -yaw * 0.4) * Basis(X, st["lean"] * 0.5)
	p["Head"] = Basis(X, -0.02)
	# Bras : en opposition avec la jambe du même côté, léger retard.
	var B: float = st["arm_swing"]
	var sw := B * cos(TAU * (t - 0.05))
	for side in ["Left", "Right"]:
		var swing: float = (sw if side == "Left" else -sw) + st["arm_center"]
		var elbow: float = st["elbow"] + st["elbow_fwd"] * maxf(0.0, -swing / B)
		Poses.arm(p, side, st["arm_lift"], swing, elbow, 0.05)
		Poses.fingers(p, side, st["curl"])
	return p
