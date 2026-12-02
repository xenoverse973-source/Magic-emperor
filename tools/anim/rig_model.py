import bpy, sys, json, mathutils
src, rigjson, out_glb, out_blend = sys.argv[-4:]
bpy.ops.wm.open_mainfile(filepath=src)
for o in list(bpy.data.objects):
    if o.type in ('CAMERA', 'LIGHT'):
        bpy.data.objects.remove(o)
m = bpy.data.objects["Mesh_0"]
m.name = "ZhuoFan_Corps"
# Pieds au sol, transformations appliquées.
vs = [m.matrix_world @ v.co for v in m.data.vertices]
zmin = min(v.z for v in vs)
m.location.z -= zmin
bpy.context.view_layer.objects.active = m
m.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
tip = max(v.co.x for v in m.data.vertices)

bones = json.load(open(rigjson))
NODEFORM = set(sys.argv[-6].split(","))
NODEFORM_KEYS = [k for k in sys.argv[-7].split(",") if k]
FACE = ("Brow", "Lid", "Cheek", "LipCorner", "Nose", "UpperLip", "LowerLip", "Tongue", "Jaw", "Eye")
K = (tip - 0.125) / (1.0 - 0.125)   # étirement des bras (bout des doigts du squelette ≈ 1.0 m)
SHIFT_Y = -0.05                      # le corps du modèle est un peu en avant
def fit(p, name=""):
    x, y, z = p
    if "Foot" in name: y = max(y, 0.08)
    if "Toes" in name: y = max(y, 0.04)
    if abs(x) > 0.125 and y > 1.3:
        x = (1 if x > 0 else -1) * (0.125 + (abs(x) - 0.125) * K)
    return mathutils.Vector((x, -z + SHIFT_Y, y))  # Godot (x,y,z) -> Blender (x,-z,y)
def vec(v):
    return mathutils.Vector((v[0], -v[2], v[1]))

arm_data = bpy.data.armatures.new("Squelette")
arm = bpy.data.objects.new("Squelette", arm_data)
bpy.context.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.select_all(action='DESELECT')
arm.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
by = {b["name"]: b for b in bones}
children = {}
for b in bones:
    children.setdefault(b["parent"], []).append(b["name"])
eb = {}
for b in bones:
    e = arm_data.edit_bones.new(b["name"])
    h = fit(b["head"], b["name"])
    kids = [k for k in children.get(b["name"], []) if not any(f in k for f in FACE) and "Socket" not in k and "Twist" not in k]
    # Bout de l'os : premier enfant « dans l'axe », sinon le long de l'axe Y de l'os.
    yax = vec(b["y"]).normalized()
    tail = None
    for k in kids:
        d = fit(by[k]["head"], k) - h
        if d.length > 0.02 and d.normalized().dot(yax) > 0.7:
            # Longueur jusqu'à l'enfant, mais TOUJOURS dans l'axe du squelette commun :
            # l'orientation de repos doit être identique (sinon les animations, calculées
            # pour le squelette commun, tordent la tête, les poignets, les pieds).
            tail = h + yax * d.dot(yax); break
    if tail is None:
        L = 0.06 if any(f in b["name"] for f in FACE) or "Socket" in b["name"] else 0.1
        tail = h + yax * L
    e.head, e.tail = h, tail
    e.align_roll(vec(b["z"]))
    e.use_deform = not any(f in b["name"] for f in FACE) and "Socket" not in b["name"] and b["name"] not in NODEFORM and not any(k in b["name"] for k in NODEFORM_KEYS)
    eb[b["name"]] = e
for b in bones:
    if b["parent"]:
        eb[b["name"]].parent = eb[b["parent"]]
bpy.ops.object.mode_set(mode='OBJECT')
# Peau : poids automatiques (chaleur).
import bmesh
bm = bmesh.new(); bm.from_mesh(m.data)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0001)
bm.to_mesh(m.data); bm.free()
for poly in m.data.polygons: poly.use_smooth = True
print("verts soudés:", len(m.data.vertices))
bpy.ops.object.select_all(action='DESELECT')
m.select_set(True); arm.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.parent_set(type='ARMATURE_AUTO')
unweighted = sum(1 for v in m.data.vertices if not v.groups)
print("vertex groups:", len(m.vertex_groups), "sans poids:", unweighted, "/", len(m.data.vertices))
bpy.ops.wm.save_as_mainfile(filepath=out_blend)
bpy.ops.export_scene.gltf(filepath=out_glb, export_format='GLB', use_selection=False, export_skins=True,
    export_animations=False, export_yup=True, export_apply=False)
print("ok")
