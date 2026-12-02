"""Pose le SQUELETTE COMMUN (tools/anim/rig.json, le même que Zhuo Fan) sur un
modèle de PNJ généré (Higgsfield / Meshy, GLB sans squelette, en pose T).

Usage (Blender 4+/5, ou le module Python bpy) :
    blender -b -P tools/anim/rig_npc.py -- entree.glb sortie.glb [chaines]
    python3 tools/anim/rig_npc.py entree.glb sortie.glb [chaines]
    (ex. : tools/anim/sources/garde_source.glb assets/characters/garde/garde.glb)
Les modèles sources (non importés par Godot) sont rangés dans tools/anim/sources/.

[chaines] : chaînes secondaires qui déforment le maillage, séparées par des
virgules (défaut : Skirt — les pans de robe suivent les ressorts du jeu).
Les autres (cheveux, cape, écharpe, manches) restent dans le squelette sans
déformer : le jeu les ignore pour ce modèle.

Étapes : pieds au sol et centrage ; mesure de la hauteur des bras et de
l'envergure ; squelette mis à l'échelle (vertical : hauteur des bras ; bras
étirés jusqu'au bout des doigts) ; poids automatiques ; export GLB (textures
incluses). Les animations du jeu (75 clips + procédurales) s'appliquent ensuite
telles quelles.
"""
import json
import os
import sys

import bpy
import bmesh
import mathutils

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
src, out_glb = argv[0], argv[1]
deform_chains = (argv[2] if len(argv) > 2 else "Skirt").split(",")
here = os.path.dirname(os.path.abspath(__file__))
bones = json.load(open(os.path.join(here, "rig.json")))

FACE = ("Brow", "Lid", "Cheek", "LipCorner", "Nose", "UpperLip", "LowerLip", "Tongue", "Jaw", "Eye")
CHAINS = ("Hair", "Skirt", "Sash", "Cape", "Scarf", "Sleeve")

# --- Scène vide, import du modèle ------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in list(bpy.context.scene.objects):
    if o.type not in ("MESH",):
        bpy.data.objects.remove(o)
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
    bpy.ops.object.join()
m = bpy.context.view_layer.objects.active
m.name = "PNJ_Corps"
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# Pieds au sol, centré en X / Y (Blender : Z haut, -Y avant).
vs = [v.co for v in m.data.vertices]
zmin = min(v.z for v in vs)
cx = (min(v.x for v in vs) + max(v.x for v in vs)) * 0.5
low = [v for v in vs if v.z < zmin + 0.9 * (max(v.z for v in vs) - zmin) * 0.5]
cy = sum(v.y for v in low) / max(len(low), 1)
for v in m.data.vertices:
    v.co.x -= cx
    v.co.y -= cy
    v.co.z -= zmin
vs = [v.co for v in m.data.vertices]
height = max(v.z for v in vs)
tip = max(abs(v.x) for v in vs)
arm_pts = [v for v in vs if abs(v.x) > tip * 0.55]
arm_z = sum(v.z for v in arm_pts) / max(len(arm_pts), 1)
torso = [v for v in vs if abs(v.x) < 0.12 and arm_z - 0.3 < v.z < arm_z - 0.05]
torso_y = sum(v.y for v in torso) / max(len(torso), 1)
print("taille %.2f m, bras à %.2f m, envergure %.2f m" % (height, arm_z, tip * 2))

# --- Squelette ajusté ---------------------------------------------------------------
REF_ARM = 1.438          # hauteur des épaules / bras du squelette de référence
REF_TIP = 1.0            # bout des doigts du squelette de référence
SHOULDER = 0.125
s = arm_z / REF_ARM
K = (tip - SHOULDER * s) / ((REF_TIP - SHOULDER) * s)


def fit(p, name=""):
    x, y, z = p[0] * s, p[1] * s, p[2] * s          # Godot (x, y, z), mis à l'échelle
    if "Foot" in name:
        y = max(y, 0.08 * s)
    if "Toes" in name:
        y = max(y, 0.04 * s)
    if abs(x) > SHOULDER * s and y > 1.3 * s:          # bras étirés jusqu'au bout des doigts
        x = (1 if x > 0 else -1) * (SHOULDER * s + (abs(x) - SHOULDER * s) * K)
    return mathutils.Vector((x, -z + torso_y, y))      # Godot -> Blender (x, -z, y)


def vec(v):
    return mathutils.Vector((v[0], -v[2], v[1]))


arm_data = bpy.data.armatures.new("Squelette")
arm = bpy.data.objects.new("Squelette", arm_data)
bpy.context.collection.objects.link(arm)
bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = arm
arm.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
by = {b["name"]: b for b in bones}
children = {}
for b in bones:
    children.setdefault(b["parent"], []).append(b["name"])
eb = {}
for b in bones:
    e = arm_data.edit_bones.new(b["name"])
    h = fit(b["head"], b["name"])
    kids = [k for k in children.get(b["name"], []) if not any(f in k for f in FACE) and "Socket" not in k and "Twist" not in k]
    yax = vec(b["y"]).normalized()
    tail = None
    for k in kids:
        d = fit(by[k]["head"], k) - h
        if d.length > 0.02 and d.normalized().dot(yax) > 0.7:
            # Toujours dans l'axe du squelette commun (orientation de repos identique).
            tail = h + yax * d.dot(yax)
            break
    if tail is None:
        L = 0.06 if any(f in b["name"] for f in FACE) or "Socket" in b["name"] else 0.1
        tail = h + yax * L * s
    e.head, e.tail = h, tail
    e.align_roll(vec(b["z"]))
    chain = next((c for c in CHAINS if b["name"].startswith(c)), None)
    e.use_deform = (not any(f in b["name"] for f in FACE) and "Socket" not in b["name"]
                    and b["name"] != "Root" and (chain is None or chain in deform_chains))
    eb[b["name"]] = e
for b in bones:
    if b["parent"]:
        eb[b["name"]].parent = eb[b["parent"]]
bpy.ops.object.mode_set(mode="OBJECT")

# --- Peau ---------------------------------------------------------------------------
bm = bmesh.new()
bm.from_mesh(m.data)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0001)
bm.to_mesh(m.data)
bm.free()
for poly in m.data.polygons:
    poly.use_smooth = True
bpy.ops.object.select_all(action="DESELECT")
m.select_set(True)
arm.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.parent_set(type="ARMATURE_AUTO")
unweighted = [v for v in m.data.vertices if not v.groups]
print("sans poids : %d / %d" % (len(unweighted), len(m.data.vertices)))
if len(unweighted) > len(m.data.vertices) * 0.02:
    # Les poids « chaleur » échouent sur les maillages non étanches : enveloppes.
    print("poids automatiques incomplets -> poids par enveloppe")
    for g in list(m.vertex_groups):
        m.vertex_groups.remove(g)
    bpy.ops.object.parent_set(type="ARMATURE_ENVELOPE")
    unweighted = [v for v in m.data.vertices if not v.groups]
    print("sans poids (enveloppe) : %d" % len(unweighted))

bpy.ops.export_scene.gltf(filepath=out_glb, export_format="GLB", use_selection=False, export_skins=True,
                          export_animations=False, export_yup=True, export_apply=False)
print("ok", out_glb)
