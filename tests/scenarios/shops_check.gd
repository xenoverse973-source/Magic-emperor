extends RefCounted
## Deuxième série de boutiques : chacune est placée, sa porte donne sur une rue,
## on y entre depuis la rue, et chaque métier est disponible deux fois.

func run(t) -> void:
	await t.wait(30)
	var city = t.get_tree().current_scene.get_node("City")
	var counts := {}
	for d in [city.shops, city.shops2]:
		for key in d:
			var k: String = d[key].get_meta("kind")
			counts[k] = counts.get(k, 0) + 1
	for k in ["forge", "alchimiste", "soigneur", "commerce", "taverne"]:
		t.check(counts.get(k, 0) >= 2, "%s : %d boutiques" % [k, counts.get(k, 0)])
	for id in city.SHOPS2:
		var sid: String = id[0]
		t.check(city.shops2.has(sid), "placée : %s" % sid)
		if not city.shops2.has(sid):
			continue
		var b: Node3D = city.shops2[sid]
		var door: Vector3 = b.to_global(Vector3(0, 0, 9.0))
		var sp: Vector2 = city._nearest_street_point(Vector2(door.x, door.z))
		t.check(sp.distance_to(Vector2(door.x, door.z)) < 6.0, "    porte à %.1f m de la rue" % sp.distance_to(Vector2(door.x, door.z)))
		t.player().global_position = Vector3(sp.x, 0.5, sp.y)
		await t.wait(15)
		var ok1: bool = await t.walk_to(door, true, -1, 0.5)
		await t.walk_to(b.to_global(Vector3(0, 0, 6.0)), true, -1, 0.4)
		var ok2: bool = await t.walk_to(b.to_global(Vector3(0, 0, 2.0)), true, -1, 0.4)
		t.check(ok1 and ok2 and t.state().zone == sid, "    entré depuis la rue (zone=%s)" % t.state().zone)
