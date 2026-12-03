extends RefCounted
## Marche : mesures biomécaniques (plan sagittal) comparées aux valeurs humaines.
const N := 48
func _ang_sag(v: Vector3) -> float:
	# angle avant (+) / arrière (-) par rapport à la verticale descendante, plan sagittal (y, z)
	return rad_to_deg(atan2(v.z, -v.y))

func run(t) -> void:
	await t.wait(20)
	var p = t.player()
	p.set_physics_process(false)
	var ch = p.character
	ch.set_process(false)
	var sk: Skeleton3D = ch.skeleton
	var nm := OS.get_environment("CLIP") if OS.get_environment("CLIP") != "" else "walk"
	var L: float = ch.anim_length(nm)
	var P := func(b): return sk.get_bone_global_pose(sk.find_bone(b)).origin
	var hip := []; var knee := []; var ank := []; var arm := []; var elb := []; var hy := []; var trunk := []; var pelv := []
	var rf := []
	for i in N:
		ch.anim.play(nm, 0.0); ch.anim.seek(L * i / N, true); ch.anim.pause()
		await t.wait(1)
		var th: Vector3 = P.call("LeftLowerLeg") - P.call("LeftUpperLeg")
		var sh: Vector3 = P.call("LeftFoot") - P.call("LeftLowerLeg")
		var ft: Vector3 = P.call("LeftToes") - P.call("LeftFoot")
		var ua: Vector3 = P.call("LeftLowerArm") - P.call("LeftUpperArm")
		var fa: Vector3 = P.call("LeftHand") - P.call("LeftLowerArm")
		hip.append(_ang_sag(th))
		knee.append(rad_to_deg(th.angle_to(sh)))
		ank.append(rad_to_deg(sh.angle_to(ft)) - 90.0)
		arm.append(_ang_sag(ua))
		elb.append(rad_to_deg(ua.angle_to(fa)))
		hy.append(P.call("Hips").y)
		var tr: Vector3 = P.call("Neck") - P.call("Hips")
		trunk.append(rad_to_deg(atan2(tr.z, tr.y)))
		var lr: Vector3 = P.call("LeftUpperLeg") - P.call("RightUpperLeg")
		pelv.append(rad_to_deg(atan2(lr.z, lr.x)))
		rf.append(P.call("LeftFoot"))
	var ser := ""
	for i in range(0, N, 4):
		ser += " %d%%:h%.0f/g%.0f/c%.0f" % [100 * i / N, hip[i], knee[i], ank[i]]
	t.log_line("série (hanche/genou/cheville) :" + ser)
	var mm := func(a): return "%.0f à %.0f" % [a.min(), a.max()]
	t.log_line("%s : cycle %.2f s -> cadence %.0f pas/min" % [nm, L, 120.0 / L])
	t.log_line("hanche (flexion+ / extension-) : %s°   | humain : +25..30 à -10..-15" % mm.call(hip))
	t.log_line("genou (flexion) : %s°               | humain : 0..5 en appui, ~15-20 à l'impact, ~60 en phase oscillante" % mm.call(knee))
	t.log_line("cheville (flexion dorsale+ / plantaire-) : %s° | humain : +10 à -15..-20" % mm.call(ank))
	t.log_line("bras (avant+/arrière-) : %s°             | humain : amplitude totale ~30-40°" % mm.call(arm))
	t.log_line("coude : %s°                              | humain : ~15-40°" % mm.call(elb))
	t.log_line("bassin, montée-descente : %.1f cm         | humain : ~4-5 cm" % ((hy.max() - hy.min()) * 100))
	t.log_line("buste penché avant : %s°                  | humain : ~0-5°" % mm.call(trunk))
	t.log_line("rotation du bassin : %s°                  | humain : ~±4-5°" % mm.call(pelv))
	var cross := 0
	for i in N:
		if (hip[i] - hip.reduce(func(a, b): return a + b) / N) * (hip[(i + 1) % N] - hip.reduce(func(a, b): return a + b) / N) < 0: cross += 1
	t.log_line("cycles de la jambe gauche dans le clip : %d" % (cross / 2))
	var ys := rf.map(func(v): return v.y)
	t.log_line("cheville gauche : hauteur %.3f à %.3f m (repos %.3f) ; bassin %.3f à %.3f (repos %.3f)" % [ys.min(), ys.max(), sk.get_bone_global_rest(sk.find_bone("LeftFoot")).origin.y, hy.min(), hy.max(), sk.get_bone_global_rest(sk.find_bone("Hips")).origin.y])
	var stance := 0
	for v in rf:
		if v.y < 0.11: stance += 1
	t.log_line("pied gauche au sol : %d %% du cycle       | humain : ~60 %%" % int(100.0 * stance / N))
