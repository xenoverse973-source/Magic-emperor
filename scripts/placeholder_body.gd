extends Node3D
## Personnage provisoire aux proportions trapues (style "peint à la main").
## Sera remplacé par le modèle glTF final : il suffira de mettre le modèle
## à la place de ce nœud "Visual".

func _ready() -> void:
	var robe := _mat(Color(0.22, 0.32, 0.55))
	var trim := _mat(Color(0.85, 0.72, 0.38))
	var skin := _mat(Color(0.93, 0.76, 0.62))
	var hair := _mat(Color(0.12, 0.1, 0.1))

	_add(_cyl(0.42, 0.62, 0.9), Vector3(0, 0.45, 0), robe)        # bas de robe
	_add(_cyl(0.42, 0.36, 0.6), Vector3(0, 1.15, 0), robe)        # buste
	_add(_cyl(0.44, 0.44, 0.12), Vector3(0, 0.9, 0), trim)        # ceinture
	_add(_sphere(0.34), Vector3(0, 1.72, 0), skin)                # tête
	_add(_sphere(0.36), Vector3(0, 1.8, 0.05), hair)              # cheveux
	_add(_sphere(0.14), Vector3(0, 2.1, 0.12), hair)              # chignon
	for s in [-1, 1]:
		var arm := _add(_cyl(0.13, 0.16, 0.7), Vector3(0.5 * s, 1.1, 0), robe)
		arm.rotation.z = 0.25 * s
		_add(_sphere(0.12), Vector3(0.6 * s, 0.72, 0), skin)
	# Petit repère "avant" (nez) pour vérifier l'orientation en test.
	_add(_sphere(0.06), Vector3(0, 1.7, -0.33), skin)

func _add(mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	add_child(mi)
	return mi

func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top; m.bottom_radius = bottom; m.height = h; m.radial_segments = 10
	return m

func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r; m.height = r * 2; m.radial_segments = 12; m.rings = 6
	return m

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m
