extends Node3D
## Personnage animé, construit sur le SQUELETTE COMMUN (rig.gd).
##
##  - Modèle : si un modèle importé existe pour ce personnage (registry.gd), il est
##    utilisé ; sinon un CORPS PROVISOIRE original, fait de segments attachés aux os.
##  - Animations : clips reciblés (assets/animations, voir tools/anim/clips/LISEZMOI.md)
##    et, à défaut, animations procédurales générées à partir du repos réel du
##    squelette (locomotion ici, méditation/vol/sceaux/épée/gestes dans poses.gd).
##  - Locomotion : set_locomotion() choisit marche/course/sprint, pas chassés,
##    marche arrière, saut/chute/atterrissage, nage, escalade, accroupi.
##  - Actions : play_action("light_1"), play_action("meditate")… (stop_action()).
##  - Ressorts : cheveux et vêtements suivent les mouvements avec inertie.
##  - Démembrement : detach("bras_gauche"…) détache un morceau en objet physique.
## Le personnage regarde vers +Z local.

const Rig := preload("res://scripts/characters/rig.gd")
const Registry := preload("res://scripts/characters/registry.gd")
const NpcLook := preload("res://scripts/characters/npc_look.gd")
const Gait := preload("res://scripts/characters/gait.gd")
const Poses := preload("res://scripts/characters/poses.gd")
const AnimNames := preload("res://scripts/characters/anim_names.gd")
const Weather := preload("res://scripts/world/weather.gd")

@export var character_id := "heros_provisoire"
## Variante de couleurs (PNJ : index dans "variantes" du registre ; -1 = aucune).
@export var variant := -1

var skeleton: Skeleton3D
var anim: AnimationPlayer
var state := "idle"
var _vel := Vector3.ZERO            # vitesse du personnage (repère monde)
var _springs := {}                  # chaîne -> [angle_x, vitesse_x, angle_z, vitesse_z]
var _attachments := {}              # os -> BoneAttachment3D (corps provisoire)
var _cut := {}                      # os détachés
var _time := 0.0

## Humidité des vêtements et des cheveux (0 = sec, 1 = trempé). Monte sous la
## pluie (pas à l'abri), d'un coup en nageant ; sèche en quelques minutes.
var wetness := 0.0
var _sheltered := false
var _shelter_check := 0.0
var _wet_mats: Array = []     # [matériau dupliqué, couleur d'origine, rugosité d'origine]
var _wet_applied := -1.0
var _wet_mesh_count := -1
var _rest_global := {}              # os -> Basis globale au repos
var _blink := 0.0

func _ready() -> void:
	var def: Dictionary = Registry.get_def(character_id)
	var model_path: String = def.get("modele", "")
	if model_path != "" and ResourceLoader.exists(model_path):
		_use_imported_model(model_path)
		var vs: Array = def.get("variantes", [])
		if variant >= 0 and vs.size() > 0:
			NpcLook.apply(self, vs[variant % vs.size()])
	else:
		skeleton = Rig.build()
		add_child(skeleton)
		_build_placeholder_body(def)
	_cache_rest()
	_build_animations()
	for c in Rig.CHAINS:
		_springs[c] = [0.0, 0.0, 0.0, 0.0]
	play("idle")

## Modèle importé (glTF/FBX retargeté sur le profil humanoïde à l'import).
func _use_imported_model(path: String) -> void:
	var scene: Node3D = load(path).instantiate()
	add_child(scene)
	skeleton = scene.find_children("*", "Skeleton3D", true, false)[0]

# --- Utilitaires de pose ------------------------------------------------------------

func _cache_rest() -> void:
	for i in skeleton.get_bone_count():
		var b := skeleton.get_bone_rest(i).basis
		var p := skeleton.get_bone_parent(i)
		_rest_global[i] = (_rest_global[p] * b) if p >= 0 else b

## Rotation RELATIVE (ressorts) : fait tourner l'os de `angle` autour d'un axe du
## repère du personnage (X = gauche, Y = haut, Z = avant), par rapport à son parent.
func rot(bone: String, axis: Vector3, angle: float, extra := Quaternion.IDENTITY) -> Quaternion:
	var i := skeleton.find_bone(bone)
	if i < 0:
		return Quaternion.IDENTITY
	var p := skeleton.get_bone_parent(i)
	var P: Basis = _rest_global[p] if p >= 0 else Basis.IDENTITY
	var B := skeleton.get_bone_rest(i).basis
	var R := Basis(extra) * Basis(axis.normalized(), angle)
	return (P.inverse() * R * P * B).get_rotation_quaternion()

## Rotation ABSOLUE (animations) dans le repère du personnage : un seul axe…
func R(axis: Vector3, angle: float) -> Basis:
	return Basis(axis.normalized(), angle)

## … ou plusieurs, appliqués dans l'ordre.
func Rs(list: Array) -> Basis:
	var out := Basis.IDENTITY
	for r in list:
		out = Basis(r[0].normalized(), r[1]) * out
	return out

## Convertit une pose absolue {os: Basis} en rotations locales {os: Quaternion} :
## local = P⁻¹ · (R_parent⁻¹ · R_os) · P · B, où R_parent est la rotation absolue
## de l'ancêtre posé le plus proche.
func _to_local(pose: Dictionary) -> Dictionary:
	var out := {}
	for bone in pose:
		if bone.begins_with("_"):
			continue
		var i := skeleton.find_bone(bone)
		if i < 0:
			continue
		var p := skeleton.get_bone_parent(i)
		var Rp := Basis.IDENTITY
		var a := p
		while a >= 0:
			var an := skeleton.get_bone_name(a)
			if pose.has(an):
				Rp = pose[an]
				break
			a = skeleton.get_bone_parent(a)
		var P: Basis = _rest_global[p] if p >= 0 else Basis.IDENTITY
		var B := skeleton.get_bone_rest(i).basis
		out[bone] = (P.inverse() * (Rp.inverse() * pose[bone]) * P * B).get_rotation_quaternion()
	return out

# --- Animations procédurales ------------------------------------------------------

const X := Vector3(1, 0, 0)
const Y := Vector3(0, 1, 0)
const Z := Vector3(0, 0, 1)

func _arms_down(t_l: float, t_r: float, swing_l := 0.0, swing_r := 0.0, elbow_l := -0.2, elbow_r := -0.2) -> Dictionary:
	return {
		"LeftUpperArm": Rs([[Z, -1.35 + t_l], [X, swing_l]]),
		"RightUpperArm": Rs([[Z, 1.35 - t_r], [X, swing_r]]),
		"LeftLowerArm": Rs([[Z, -1.35 + t_l], [X, swing_l + elbow_l]]),
		"RightLowerArm": Rs([[Z, 1.35 - t_r], [X, swing_r + elbow_r]]),
		"LeftHand": Rs([[Z, -1.35 + t_l], [X, swing_l + elbow_l]]),
		"RightHand": Rs([[Z, 1.35 - t_r], [X, swing_r + elbow_r]]),
	}

func _legs(thigh_l: float, thigh_r: float, knee_l: float, knee_r: float) -> Dictionary:
	return {
		"LeftUpperLeg": R(X, thigh_l),
		"RightUpperLeg": R(X, thigh_r),
		"LeftLowerLeg": R(X, thigh_l + knee_l),
		"RightLowerLeg": R(X, thigh_r + knee_r),
		"LeftFoot": R(X, thigh_l + knee_l - knee_l * 0.6),
		"RightFoot": R(X, thigh_r + knee_r - knee_r * 0.6),
	}

## Pose au temps t (cycle normalisé 0..1) pour chaque animation.
func _pose(name: String, t: float) -> Dictionary:
	if not ANIMS.has(name):
		return Poses.pose(name, t)
	var s := sin(t * TAU)
	var c := cos(t * TAU)
	var p := {}
	var hips_y := 0.0
	match name:
		"idle":
			p.merge(_arms_down(0.05, 0.05, 0.05, 0.05, -0.15, -0.15))
			p["Chest"] = R(X, s * 0.02)
			p["Head"] = R(X, -s * 0.02)
			hips_y = s * 0.004
		"walk":
			p.merge(_legs(-s * 0.45, s * 0.45, maxf(0.0, c) * 0.6, maxf(0.0, -c) * 0.6))
			p.merge(_arms_down(0.08, 0.08, s * 0.35, -s * 0.35, -0.25, -0.25))
			p["Spine"] = R(Y, s * 0.06)
			p["Chest"] = R(Y, -s * 0.08)
			hips_y = -absf(s) * 0.03
		"run":
			p.merge(_legs(-s * 0.8, s * 0.8, maxf(0.0, c) * 1.3 + 0.2, maxf(0.0, -c) * 1.3 + 0.2))
			p.merge(_arms_down(0.15, 0.15, s * 0.8, -s * 0.8, -1.2, -1.2))
			p["Spine"] = R(X, 0.18)
			p["Chest"] = R(Y, -s * 0.12)
			hips_y = -absf(s) * 0.06
		"jump":
			p.merge(_legs(-0.6, -0.2, 1.1, 0.5))
			p.merge(_arms_down(0.6, 0.6, -0.6, -0.6, -0.6, -0.6))
			p["Spine"] = R(X, 0.1)
		"fall":
			p.merge(_legs(-0.3 + s * 0.05, -0.1 - s * 0.05, 0.5, 0.3))
			p.merge(_arms_down(0.9 + s * 0.1, 0.9 - s * 0.1, 0.0, 0.0, -0.3, -0.3))
		"climb":
			# Bras levés en alternance, genoux qui remontent : main droite / pied gauche.
			p.merge(_legs(-0.5 - s * 0.45, -0.5 + s * 0.45, 0.9 + s * 0.4, 0.9 - s * 0.4))
			p["LeftUpperArm"] = Rs([[Z, 1.2 + s * 0.35], [X, -0.3]])
			p["RightUpperArm"] = Rs([[Z, -1.2 + s * 0.35], [X, -0.3]])
			p["LeftLowerArm"] = Rs([[Z, 1.2 + s * 0.35], [X, -0.3 - (0.6 - s * 0.4)]])
			p["RightLowerArm"] = Rs([[Z, -1.2 + s * 0.35], [X, -0.3 - (0.6 + s * 0.4)]])
			p["Head"] = R(X, -0.35)
		"swim":
			# Corps penché en avant, brasse.
			p["Hips"] = R(X, 1.2)
			p["Head"] = R(X, -0.9)
			p.merge(_legs(0.3 + s * 0.4, 0.3 - s * 0.4, 0.4, 0.4))
			p["LeftUpperArm"] = Rs([[Z, -0.2], [Y, -0.8 + c * 0.9]])
			p["RightUpperArm"] = Rs([[Z, 0.2], [Y, 0.8 - c * 0.9]])
			hips_y = -0.6
		"crouch":
			p.merge(_legs(-1.2, -1.2, 2.0, 2.0))
			p.merge(_arms_down(0.2, 0.2, -0.4, -0.4, -0.8, -0.8))
			p["Spine"] = R(X, 0.3)
			hips_y = -0.4
	p["_hips_y"] = hips_y
	return p

## Complète une pose : chaque animation procédurale pilote le tronc, les bras, les
## jambes, la mâchoire et les doigts. Sinon, un os non animé garderait la pose de
## l'animation précédente (dos resté penché, doigts restés serrés…).
const _TORSO := [["Spine", "Hips"], ["Chest", "Spine"], ["UpperChest", "Chest"], ["Neck", "UpperChest"], ["Head", "Neck"], ["Jaw", "Head"]]
func _complete_pose(p: Dictionary) -> Dictionary:
	if not p.has("Hips"):
		p["Hips"] = Basis.IDENTITY
	for pair in _TORSO:
		if not p.has(pair[0]):
			p[pair[0]] = p[pair[1]]
	var down := _arms_down(0.05, 0.05, 0.05, 0.05, -0.15, -0.15)
	for side in ["Left", "Right"]:
		if not p.has(side + "UpperArm"):
			for b in ["UpperArm", "LowerArm", "Hand"]:
				p[side + b] = down[side + b]
		if not p.has(side + "LowerArm"):
			p[side + "LowerArm"] = p[side + "UpperArm"]
		if not p.has(side + "Hand"):
			p[side + "Hand"] = p[side + "LowerArm"]
		for f in ["Thumb", "Index", "Middle", "Ring", "Little"]:
			for part in (["Metacarpal", "Proximal", "Distal"] if f == "Thumb" else ["Proximal", "Intermediate", "Distal"]):
				if not p.has(side + f + part):
					p[side + f + part] = p[side + "Hand"]
		if not p.has(side + "UpperLeg"):
			p[side + "UpperLeg"] = Basis.IDENTITY
		if not p.has(side + "LowerLeg"):
			p[side + "LowerLeg"] = p[side + "UpperLeg"]
		if not p.has(side + "Foot"):
			p[side + "Foot"] = p[side + "LowerLeg"]
	return p

const ANIMS := {"idle": 3.2, "walk": 1.05, "run": 0.68, "jump": 0.6, "fall": 1.0, "climb": 1.1, "swim": 1.4, "crouch": 1.0}

func _build_animations() -> void:
	anim = AnimationPlayer.new()
	anim.name = "AnimationPlayer"
	add_child(anim)
	anim.root_node = anim.get_path_to(skeleton.get_parent())
	var lib := AnimationLibrary.new()
	var skel_path := String(skeleton.get_parent().get_path_to(skeleton))
	var hips_rest := skeleton.get_bone_rest(skeleton.find_bone("Hips")).origin
	var lengths := ANIMS.duplicate()
	lengths.merge(Poses.LENGTHS)
	var gd := Gait.measure(skeleton)
	for g in Gait.STYLES:
		lengths[g] = Gait.cycle(g)
	for name in lengths:
		var a := Animation.new()
		a.length = lengths[name]
		a.loop_mode = Animation.LOOP_LINEAR if AnimNames.loops(name) else Animation.LOOP_NONE
		var frames := maxi(16, int(a.length * (30.0 if Gait.has(name) else 12.0)))
		var tracks := {}
		var pos_track := a.add_track(Animation.TYPE_POSITION_3D)
		a.track_set_path(pos_track, "%s:Hips" % skel_path)
		for f in frames + 1:
			var t := float(f) / frames
			var raw := _complete_pose(Gait.pose(name, t, gd) if Gait.has(name) else _pose(name, t))
			var pose := _to_local(raw)
			for bone in pose:
				if not tracks.has(bone):
					var tr := a.add_track(Animation.TYPE_ROTATION_3D)
					a.track_set_path(tr, "%s:%s" % [skel_path, bone])
					tracks[bone] = tr
				a.rotation_track_insert_key(tracks[bone], t * a.length, pose[bone])
			a.position_track_insert_key(pos_track, t * a.length, hips_rest + raw.get("_hips_off", Vector3(0, raw.get("_hips_y", 0.0), 0)))
		lib.add_animation(name, a)
	_load_mocap(lib, skel_path)
	anim.add_animation_library("", lib)
	anim.animation_finished.connect(_on_animation_finished)

## Animations reciblées (Higgsfield/Meshy…) : remplacent les procédurales du même nom.
## Voir tools/anim/clips/LISEZMOI.md.
const MOCAP_DIR := "res://assets/animations"
var mocap := []

func _load_mocap(lib: AnimationLibrary, skel_path: String) -> void:
	var dir := DirAccess.open(MOCAP_DIR)
	if dir == null:
		return
	for f in dir.get_files():
		f = f.trim_suffix(".remap")
		if not f.ends_with(".res"):
			continue
		var a: Animation = load(MOCAP_DIR + "/" + f)
		if a == null:
			continue
		a = a.duplicate()
		for tr in a.get_track_count():
			var path := String(a.track_get_path(tr))
			a.track_set_path(tr, skel_path + ":" + path.get_slice(":", 1))
			# Os absents du modèle (modèle importé incomplet) : piste ignorée.
			if skeleton.find_bone(path.get_slice(":", 1)) < 0:
				a.track_set_enabled(tr, false)
		var nm := f.get_basename()
		if nm in Gait.REPLACES:
			continue
		if lib.has_animation(nm):
			lib.remove_animation(nm)
		lib.add_animation(nm, a)
		mocap.append(nm)

func play(name: String, blend := 0.2) -> void:
	if anim and anim.current_animation != name:
		anim.play(name, blend)
	state = name

func has_anim(name: String) -> bool:
	return anim != null and anim.has_animation(name)

## Durée d'une animation (procédurale ou importée), 0 si absente.
func anim_length(name: String) -> float:
	return anim.get_animation(name).length if has_anim(name) else 0.0

## Première animation disponible de la liste.
func _pick(names: Array) -> String:
	for n in names:
		if has_anim(n):
			return n
	return names[-1]

# --- Actions (attaques, gestes, postures…) -----------------------------------------

signal action_finished(name: String)

var action := ""                 ## action en cours ("" = locomotion)
var _action_interruptible := true
var crouching := false           ## posé par le contrôleur (accroupi)

## Joue une action du plan (tools/anim/plan.py) : attaque, coup reçu, geste,
## posture (méditation, lecture…). Les postures bouclent jusqu'à stop_action()
## ou jusqu'à ce que le personnage se déplace (si interruptible).
## Renvoie false si l'animation n'existe pas (clip pas encore importé).
func play_action(name: String, interruptible := true, blend := 0.15) -> bool:
	if not has_anim(name):
		return false
	action = name
	_action_interruptible = interruptible
	anim.speed_scale = 1.0
	if anim.current_animation == name:
		anim.seek(0.0, true)
	anim.play(name, blend)
	state = name
	return true

func stop_action() -> void:
	if action != "":
		var n := action
		action = ""
		action_finished.emit(n)

func _on_animation_finished(name: String) -> void:
	if name == action and name not in AnimNames.POSTURES:
		stop_action()

# --- Locomotion -------------------------------------------------------------------

## Vitesse (m/s) à laquelle chaque allure est jouée à vitesse normale. Les clips
## importés sont « sur place » : ces valeurs règlent le glissement des pieds.
## walk : vitesse réelle du clip de capture (bassin : 1,497 m en 1,225 s), sortie de
## tools/anim/bvh_vers_glb.py ; toute autre valeur ferait glisser les pieds.
const GAIT_SPEED := {"walk": 1.2221, "walk_back": 1.4, "strafe_left": 2.0, "strafe_right": 2.0,
	"crouch_walk": 1.2, "run": 4.8, "sprint": 8.0, "injured_walk": 1.2}
const PROC_GAIT_SPEED := {"walk": 4.5, "run": 9.0, "strafe_left": 3.0, "strafe_right": 3.0}

var _was_on_floor := true
var _air_min_vy := 0.0
var _gait := "idle"

func _gait_speed(name: String) -> float:
	# La démarche procédurale ne prend la main que pour les noms qu'elle remplace.
	if name in Gait.REPLACES and Gait.has(name):
		return Gait.speed(name)
	if name in mocap:
		return GAIT_SPEED.get(name, 4.0)
	return PROC_GAIT_SPEED.get(name, GAIT_SPEED.get(name, 4.0))

## Appelé par le contrôleur du joueur (ou d'un PNJ) à chaque image.
func set_locomotion(velocity: Vector3, on_floor: bool, climbing: bool, swimming: bool) -> void:
	_vel = velocity
	var hs := Vector2(velocity.x, velocity.z).length()
	var grounded := on_floor and not climbing and not swimming
	# Atterrissage.
	var landed := grounded and not _was_on_floor
	var fall_speed := -_air_min_vy
	if not on_floor and not climbing and not swimming:
		_air_min_vy = minf(_air_min_vy, velocity.y)
	else:
		_air_min_vy = 0.0
	var took_off := _was_on_floor and not on_floor and not climbing and not swimming and velocity.y > 0.5
	_was_on_floor = on_floor or climbing or swimming
	if landed and action == "":
		if fall_speed > 12.0 and play_action(_pick(["land_hard", "land"]), false, 0.05):
			return
		if fall_speed > 5.0 and hs < 3.0 and play_action("land", true, 0.05):
			return
	# Action en cours : un déplacement interrompt les actions interruptibles.
	if action != "":
		var moving := hs > 0.6 or climbing or swimming or (not on_floor and velocity.y < -3.0)
		if _action_interruptible and moving:
			stop_action()
		else:
			anim.speed_scale = 1.0
			return
	var prev := _gait
	if climbing:
		_gait = "climb" if velocity.length() > 0.2 or not has_anim("hang") else "hang"
		play(_gait)
		anim.speed_scale = clampf(velocity.length() / 2.6, 0.0, 1.6) if _gait == "climb" else 1.0
	elif swimming:
		_gait = "swim" if hs > 0.4 or not has_anim("swim_idle") else "swim_idle"
		play(_gait)
		anim.speed_scale = (0.6 + hs / 4.0) if _gait == "swim" else 1.0
	elif not on_floor:
		anim.speed_scale = 1.0
		if took_off:
			_gait = "jump"
		elif velocity.y > 0.5:
			# Après l'impulsion (jump, non bouclée) : phase aérienne montante.
			var jumping := anim.current_animation == "jump" and anim.current_animation_position < anim_length("jump") - 0.05
			_gait = "jump" if jumping or not has_anim("jump_air") else "jump_air"
		else:
			_gait = "fall"
		play(_gait, 0.12)
	elif crouching:
		_gait = _pick(["crouch_walk", "crouch"]) if hs > 0.3 else "crouch"
		play(_gait)
		anim.speed_scale = clampf(hs / _gait_speed(_gait), 0.5, 2.0) if hs > 0.3 else 1.0
	elif hs > 0.3:
		_gait = _ground_gait(velocity, hs)
		# Départ arrêté vers la course : impulsion (run_start), interruptible.
		# (seulement avec un vrai clip : l'élan procédural détonne entre deux clips importés)
		if prev in ["idle", "land"] and _gait in ["run", "sprint"] and ("run_start" in mocap or not "run" in mocap) and play_action("run_start", false, 0.1):
			return
		play(_gait, 0.25)
		anim.speed_scale = clampf(hs / _gait_speed(_gait), 0.5, 2.2)
	else:
		_gait = "idle"
		# Arrêt après une course : run_stop (s'il existe), sinon repos.
		if prev in ["run", "sprint"] and play_action("run_stop", true, 0.1):
			return
		play("idle", 0.3)
		anim.speed_scale = 1.0

## Allure au sol selon la vitesse et la direction (repère du personnage, +Z = avant).
func _ground_gait(velocity: Vector3, hs: float) -> String:
	var local_v := global_transform.basis.inverse() * velocity
	var fwd := local_v.z
	var side := local_v.x
	if fwd < -0.5 * hs:
		return _pick(["walk_back", "walk"])
	if absf(side) > 0.7 * hs and hs < 6.0:
		return _pick(["strafe_left" if side > 0.0 else "strafe_right", "walk"])
	if "run" in mocap:
		# Clips importés : vraies allures marche / course / sprint.
		if hs > 7.0:
			return _pick(["sprint", "run"])
		return "run" if hs > 2.8 else "walk"
	return "run" if hs > 6.0 else "walk"

# --- Météo : vêtements mouillés --------------------------------------------------------

## Trempe d'un coup (baignade).
func soak() -> void:
	wetness = 1.0

func _update_wetness(delta: float) -> void:
	var w = Weather.current
	if w == null:
		return
	_shelter_check -= delta
	if _shelter_check <= 0.0:
		_shelter_check = 0.5 + randf() * 0.2
		_sheltered = w.is_sheltered(global_position + Vector3(0, 2.1, 0))
	var r: float = 0.0 if _sheltered else w.rain_at(Vector2(global_position.x, global_position.z))
	if r > 0.02:
		wetness = minf(1.0, wetness + r * delta / 20.0)    # trempé en ~20 s de forte pluie
	else:
		wetness = maxf(0.0, wetness - delta / 240.0)       # sec en ~4 min
	if absf(wetness - _wet_applied) > 0.01:
		_apply_wetness()

func _apply_wetness() -> void:
	var meshes := find_children("*", "MeshInstance3D", true, false)
	if meshes.size() != _wet_mesh_count:
		_wet_mesh_count = meshes.size()
		_wet_mats.clear()
		for mi in meshes:
			if mi.mesh == null:
				continue
			for si in mi.mesh.get_surface_count():
				var m = mi.get_active_material(si)
				if m is StandardMaterial3D and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
					var d: StandardMaterial3D
					if m.has_meta("wet_base"):
						d = m
					else:
						d = m.duplicate()
						d.set_meta("wet_base", [m.albedo_color, m.roughness])
						mi.set_surface_override_material(si, d)
					_wet_mats.append(d)
	_wet_applied = wetness
	for mi in meshes:
		for si in (mi.mesh.get_surface_count() if mi.mesh else 0):
			var sm = mi.get_surface_override_material(si)
			if sm is ShaderMaterial and sm.has_meta("npc_look"):
				sm.set_shader_parameter("wetness", wetness)
	for d in _wet_mats:
		var base: Array = d.get_meta("wet_base")
		d.albedo_color = (base[0] as Color) * lerpf(1.0, 0.7, wetness)
		d.roughness = lerpf(base[1], 0.48, wetness)
		d.metallic_specular = lerpf(0.5, 0.62, wetness)

# --- Ressorts : cheveux et vêtements ------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	if skeleton == null:
		return
	_update_wetness(delta)
	# Vitesse dans le repère du personnage : les chaînes traînent derrière le mouvement.
	var local_v := global_transform.basis.inverse() * _vel
	# Vent (météo) : pousse vêtements et cheveux, avec des battements en rafale.
	# Mouillés, ils sont plus lourds : ils bougent moins et pendent.
	var wv := Vector3.ZERO
	if Weather.current:
		wv = Weather.current.wind_at(Vector2(global_position.x, global_position.z))
	var local_w := global_transform.basis.inverse() * wv
	var wind_s := clampf(wv.length() / 14.0, 0.0, 1.0)
	var free := 1.0 - wetness * 0.6
	for chain in Rig.CHAINS:
		var st: Array = _springs[chain]
		var target_x := clampf(local_v.z * 0.07, -0.25, 1.1)          # avancer -> vers l'arrière
		var target_z := clampf(-local_v.x * 0.05, -0.5, 0.5)
		target_x += sin(_time * 1.7 + chain.length()) * 0.03            # brise légère
		target_x += clampf(-local_w.z * 0.065, -0.9, 0.9) * free
		target_z += clampf(local_w.x * 0.05, -0.6, 0.6) * free
		var flutter: float = _time * (7.0 + (chain.length() % 4) * 1.3) + chain.length()
		target_x += sin(flutter) * 0.07 * wind_s * free
		target_z += cos(flutter * 1.3) * 0.05 * wind_s * free
		if local_v.y < -1.0:
			target_x -= 0.3                                             # en chute : se soulève
		for k in [[0, 1, target_x], [2, 3, target_z]]:
			var acc: float = (k[2] - st[k[0]]) * 60.0 - st[k[1]] * 9.0
			st[k[1]] += acc * delta
			st[k[0]] += st[k[1]] * delta
		var i := 1
		while true:
			var bone := "%s_%d" % [chain, i]
			var bi := skeleton.find_bone(bone)
			if bi < 0 or _cut.has(bi):
				break
			var w := 0.35 + 0.2 * i
			# Tous les pans traînent dans le même sens (vers l'arrière quand on avance).
			skeleton.set_bone_pose_rotation(bi, rot(bone, X, st[0] * w * 0.6, Quaternion(Z, st[2] * w * 0.5)))
			i += 1
	# Clignement des yeux.
	_blink -= delta
	var lid := 0.0
	if _blink < 0.12:
		lid = 0.6
	if _blink < 0.0:
		_blink = randf_range(2.5, 5.0)
	for side in ["Left", "Right"]:
		var li := skeleton.find_bone(side + "UpperLid")
		if li >= 0:
			skeleton.set_bone_pose_position(li, skeleton.get_bone_rest(li).origin + Vector3(0, -lid * 0.012, 0))

# --- Démembrement ----------------------------------------------------------------

func _subtree(bi: int) -> Array:
	var out := [bi]
	for c in skeleton.get_bone_children(bi):
		out.append_array(_subtree(c))
	return out

## Détache un morceau du corps (voir Rig.CUTS) : il devient un objet physique.
## Renvoie le RigidBody3D créé (ou null).
func detach(cut: String, impulse := Vector3(0, 2, 0)) -> RigidBody3D:
	if not Rig.CUTS.has(cut):
		return null
	var root_bone: String = Rig.CUTS[cut]
	var bi := skeleton.find_bone(root_bone)
	if bi < 0 or _cut.has(bi):
		return null
	var bones := _subtree(bi)
	var rb := RigidBody3D.new()
	rb.name = "Morceau_" + cut
	get_tree().current_scene.add_child(rb)
	rb.global_transform = skeleton.global_transform * skeleton.get_bone_global_pose(bi)
	var count := 0
	for b in bones:
		_cut[b] = true
		if _attachments.has(b):
			var att: BoneAttachment3D = _attachments[b]
			for ch in att.get_children():
				ch.reparent(rb, true)
				count += 1
			att.queue_free()
			_attachments.erase(b)
	count += _split_skinned(bones, rb)
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.09 if root_bone != "Head" else 0.13
	cap.height = 0.5 if root_bone != "Head" else 0.3
	shape.shape = cap
	shape.position = Vector3(0, cap.height * 0.4, 0)
	rb.add_child(shape)
	rb.mass = 3.0
	rb.apply_central_impulse(impulse)
	# Coupe nette côté corps (pastille rouge sombre).
	var parent := skeleton.get_bone_parent(bi)
	if _attachments.has(parent):
		var m := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.07
		cyl.bottom_radius = 0.07
		cyl.height = 0.02
		m.mesh = cyl
		m.material_override = _mat(Color(0.45, 0.05, 0.05))
		_attachments[parent].add_child(m)
		m.global_position = skeleton.global_transform * skeleton.get_bone_global_pose(bi).origin
	return rb

## Modèle importé (maillage à peau) : les triangles dont l'os dominant appartient au
## morceau coupé sont retirés du corps et recopiés, figés dans la pose actuelle,
## dans le morceau physique.
func _split_skinned(bones: Array, rb: RigidBody3D) -> int:
	var cut := {}
	for b in bones:
		cut[b] = true
	var n := 0
	for mi in find_children("*", "MeshInstance3D", true, false):
		var skin: Skin = mi.skin
		if skin == null or mi.mesh == null or not (mi.mesh is ArrayMesh):
			continue
		var bind_bone := PackedInt32Array()
		var bind_mat := []
		for k in skin.get_bind_count():
			var bi := skin.get_bind_bone(k)
			if bi < 0:
				bi = skeleton.find_bone(skin.get_bind_name(k))
			bind_bone.append(bi)
			bind_mat.append(skeleton.get_bone_global_pose(maxi(bi, 0)) * skin.get_bind_pose(k))
		var to_rb: Transform3D = rb.global_transform.affine_inverse() * skeleton.global_transform
		var body := ArrayMesh.new()
		var piece := ArrayMesh.new()
		var src: ArrayMesh = mi.mesh
		for si in src.get_surface_count():
			var arr := src.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bw: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var ww: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var mat := src.surface_get_material(si)
			if verts.is_empty() or bw.is_empty():
				body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				body.surface_set_material(body.get_surface_count() - 1, mat)
				continue
			var per := bw.size() / verts.size()
			# Os dominant de chaque sommet.
			var in_cut := PackedByteArray()
			in_cut.resize(verts.size())
			for v in verts.size():
				var best := 0
				for j in range(1, per):
					if ww[v * per + j] > ww[v * per + best]:
						best = j
				var b := bind_bone[bw[v * per + best]] if bw[v * per + best] < bind_bone.size() else -1
				in_cut[v] = 1 if cut.has(b) else 0
			var keep := PackedInt32Array()
			var take := PackedInt32Array()
			if idx.is_empty():
				idx = PackedInt32Array(range(verts.size()))
			for t in range(0, idx.size(), 3):
				var c: int = in_cut[idx[t]] + in_cut[idx[t + 1]] + in_cut[idx[t + 2]]
				if c >= 2:
					take.append_array([idx[t], idx[t + 1], idx[t + 2]])
				else:
					keep.append_array([idx[t], idx[t + 1], idx[t + 2]])
			var a_body := arr.duplicate()
			a_body[Mesh.ARRAY_INDEX] = keep
			var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0
			body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a_body, [], {}, flags)
			body.surface_set_material(body.get_surface_count() - 1, mat)
			if take.is_empty():
				continue
			# Morceau : sommets figés dans la pose actuelle (skinning sur le CPU).
			var pv := PackedVector3Array()
			pv.resize(verts.size())
			for v in verts.size():
				var acc := Vector3.ZERO
				for j in per:
					var w := ww[v * per + j]
					if w > 0.0:
						acc += (bind_mat[bw[v * per + j]] * verts[v]) * w
				pv[v] = to_rb * acc
			var a_piece := []
			a_piece.resize(Mesh.ARRAY_MAX)
			a_piece[Mesh.ARRAY_VERTEX] = pv
			if arr[Mesh.ARRAY_TEX_UV] != null:
				a_piece[Mesh.ARRAY_TEX_UV] = arr[Mesh.ARRAY_TEX_UV]
			a_piece[Mesh.ARRAY_INDEX] = take
			var st := SurfaceTool.new()
			st.create_from_arrays(a_piece)
			st.generate_normals()
			piece.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
			piece.surface_set_material(piece.get_surface_count() - 1, mat)
		mi.mesh = body
		if piece.get_surface_count() > 0:
			var pm := MeshInstance3D.new()
			pm.mesh = piece
			rb.add_child(pm)
			n += 1
	return n

# --- Corps provisoire original ---------------------------------------------------

var _mcache := {}
func _mat(c: Color) -> StandardMaterial3D:
	if not _mcache.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.85
		_mcache[c] = m
	return _mcache[c]

func _att(bone: String) -> BoneAttachment3D:
	var bi := skeleton.find_bone(bone)
	if _attachments.has(bi):
		return _attachments[bi]
	var a := BoneAttachment3D.new()
	a.bone_name = bone
	skeleton.add_child(a)
	_attachments[bi] = a
	return a

## Segment entre l'os et `to` (os enfant) ou de longueur donnée, le long du Y local.
func _seg(bone: String, to: String, r0: float, r1: float, color: Color, length := -1.0, offset := Vector3.ZERO) -> void:
	var bi := skeleton.find_bone(bone)
	if bi < 0:
		return
	var L := length
	if L < 0:
		L = skeleton.get_bone_rest(skeleton.find_bone(to)).origin.length()
	var m := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = r1
	cyl.bottom_radius = r0
	cyl.height = L
	cyl.radial_segments = 10
	cyl.rings = 1
	m.mesh = cyl
	m.material_override = _mat(color)
	m.position = Vector3(0, L * 0.5, 0) + offset
	_att(bone).add_child(m)
	var j := MeshInstance3D.new()             # articulation arrondie
	var sp := SphereMesh.new()
	sp.radius = r0
	sp.height = r0 * 2.0
	sp.radial_segments = 10
	sp.rings = 5
	j.mesh = sp
	j.material_override = _mat(color)
	j.position = offset
	_att(bone).add_child(j)

func _blob(bone: String, size: Vector3, pos: Vector3, color: Color, sphere := false) -> void:
	if skeleton.find_bone(bone) < 0:
		return
	var m := MeshInstance3D.new()
	if sphere:
		var sp := SphereMesh.new()
		sp.radius = size.x
		sp.height = size.y
		sp.radial_segments = 14
		sp.rings = 8
		m.mesh = sp
	else:
		var bm := BoxMesh.new()
		bm.size = size
		m.mesh = bm
	m.material_override = _mat(color)
	m.position = pos
	_att(bone).add_child(m)

func _build_placeholder_body(def: Dictionary) -> void:
	var skin: Color = def.get("peau", Color(0.92, 0.78, 0.66))
	var hair: Color = def.get("cheveux", Color(0.18, 0.15, 0.13))
	var robe: Color = def.get("tenue", Color(0.26, 0.32, 0.42))
	var trim: Color = def.get("liseré", Color(0.86, 0.82, 0.72))
	var pants: Color = def.get("pantalon", Color(0.20, 0.20, 0.24))
	var belt: Color = def.get("ceinture", Color(0.55, 0.44, 0.24))
	# Tronc (vêtu).
	_seg("Hips", "Spine", 0.15, 0.14, robe)
	_seg("Spine", "Chest", 0.14, 0.15, robe)
	_seg("Chest", "UpperChest", 0.15, 0.17, robe)
	_seg("UpperChest", "Neck", 0.17, 0.08, robe)
	_blob("UpperChest", Vector3(0.05, 0.16, 0.02), Vector3(0, 0.05, 0.155), trim)            # col croisé
	_blob("Hips", Vector3(0.32, 0.07, 0.30), Vector3(0, 0.12, 0), belt)                       # ceinture
	_seg("Neck", "Head", 0.055, 0.05, skin)
	# Tête et visage (sur les os du visage : expressions possibles).
	_blob("Head", Vector3(0.12, 0.27, 0), Vector3(0, 0.15, 0.01), skin, true)
	_blob("Head", Vector3(0.126, 0.2, 0), Vector3(0, 0.205, -0.03), hair, true)             # calotte (dessus/arrière)
	_blob("Head", Vector3(0.11, 0.2, 0), Vector3(0, 0.15, -0.045), hair, true)
	for side in ["Left", "Right"]:
		_blob(side + "Eye", Vector3(0.017, 0.03, 0), Vector3(0, 0, 0.108), Color(0.08, 0.06, 0.06), true)
		_blob(side + "BrowInner", Vector3(0.03, 0.008, 0.01), Vector3.ZERO, hair)
		_blob(side + "BrowOuter", Vector3(0.03, 0.008, 0.01), Vector3.ZERO, hair)
		_blob(side + "UpperLid", Vector3(0.03, 0.006, 0.01), Vector3.ZERO, skin.darkened(0.08))
	_blob("Nose", Vector3(0.016, 0.03, 0.016), Vector3.ZERO, skin.darkened(0.05))
	_blob("UpperLip", Vector3(0.04, 0.008, 0.01), Vector3.ZERO, Color(0.70, 0.42, 0.40))
	_blob("LowerLip", Vector3(0.036, 0.008, 0.01), Vector3.ZERO, Color(0.70, 0.42, 0.40))
	# Cheveux (chaînes à ressorts).
	for i in 5:
		_seg("HairBack_%d" % (i + 1), "", 0.035 - i * 0.004, 0.03 - i * 0.004, hair, 0.065)
	for side in ["L", "R"]:
		for i in 3:
			_seg("HairSide%s_%d" % [side, i + 1], "", 0.018, 0.014, hair, 0.055)
	for i in 3:
		_seg("HairFront_%d" % (i + 1), "", 0.03, 0.02, hair, 0.04)
	for i in 2:
		_seg("HairTop_%d" % (i + 1), "", 0.012, 0.006, hair, 0.04)
	# Bras, mains, doigts.
	for side in ["Left", "Right"]:
		_seg(side + "Shoulder", side + "UpperArm", 0.06, 0.06, robe)
		_seg(side + "UpperArm", side + "LowerArm", 0.06, 0.05, robe)
		_seg(side + "LowerArm", side + "Hand", 0.05, 0.04, robe)
		_blob(side + "Hand", Vector3(0.08, 0.09, 0.03), Vector3(0, 0.045, 0), skin)
		for f in ["Thumb", "Index", "Middle", "Ring", "Little"]:
			var parts := ["Metacarpal", "Proximal", "Distal"] if f == "Thumb" else ["Proximal", "Intermediate", "Distal"]
			for pi in parts.size():
				var bn: String = side + f + parts[pi]
				var nxt: String = (side + f + parts[pi + 1]) if pi < parts.size() - 1 else ""
				_seg(bn, nxt, 0.009, 0.008, skin, 0.022 if nxt == "" else -1.0)
		for i in 3:
			_seg("Sleeve%s_%d" % [side, i + 1], "", 0.07 + i * 0.01, 0.08 + i * 0.01, robe.darkened(0.05), 0.055)
		# Jambes.
		_seg(side + "UpperLeg", side + "LowerLeg", 0.085, 0.065, pants)
		_seg(side + "LowerLeg", side + "Foot", 0.065, 0.05, pants)
		_blob(side + "Foot", Vector3(0.09, 0.2, 0.08), Vector3(0, 0.07, 0.01), Color(0.12, 0.10, 0.09))
	# Robe : pans avant/arrière/côtés, ceinture, cape, foulard.
	for chain in ["SkirtFront", "SkirtBack", "SkirtLeft", "SkirtRight"]:
		for i in 4:
			var w := 0.24 if chain in ["SkirtFront", "SkirtBack"] else 0.17
			_blob("%s_%d" % [chain, i + 1], Vector3(w + i * 0.02, 0.135, 0.018), Vector3(0, 0.065, 0), robe if i < 3 else trim)
	for i in 4:
		_blob("Sash_%d" % (i + 1), Vector3(0.05, 0.075, 0.012), Vector3(0, 0.035, 0), belt)
	for i in 5:
		_blob("Cape_%d" % (i + 1), Vector3(0.34 + i * 0.02, 0.125, 0.02), Vector3(0, 0.06, 0), robe.darkened(0.2))
	for i in 3:
		_blob("Scarf_%d" % (i + 1), Vector3(0.08, 0.065, 0.02), Vector3(0, 0.03, 0), trim)
