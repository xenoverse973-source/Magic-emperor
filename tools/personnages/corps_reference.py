"""CORPS DE RÉFÉRENCE (P2, phase 1) : homme asiatique ~25 ans, 1,78 m, silhouette
athlétique fine, généré avec MPFB 2 (MakeHuman, CC0) et posé sur le SQUELETTE COMMUN
(tools/anim/rig.json : mêmes noms, mêmes ORIENTATIONS de repos).

Usage (module Python bpy, MPFB installé comme extension) :
    python3 tools/personnages/corps_reference.py [sortie.glb] [mesures.json]
    (défaut : assets/characters/corps_reference/homme.glb)

Étapes :
 1. Corps MPFB (curseurs « macro » + quelques cibles de détail), squelette MPFB
    « game_engine » avec ses POIDS, pose T du dossier game_engine_fk.
 2. Alignement : bras, avant-bras, mains, doigts, pouces, cuisses et jambes sont
    tournés (avec les poids MPFB) jusqu'aux directions exactes du squelette commun.
    Les articulations tombent ainsi pile dans l'axe de nos os.
 3. Squelette commun : positions des articulations = articulations MPFB après
    alignement ; orientations = rig.json (axe Y de l'os + roulis via l'axe Z).
    Colonne (Spine, Chest, UpperChest) aux mêmes proportions que le squelette commun
    entre le bassin et la base du cou MPFB (la flexion du haut du dos se fait à la
    base du cou, voir rig.gd SPINE_Y).
 4. Poids : poids MPFB renommés vers nos os (doigts compris) ; poids du tronc
    (pelvis, spine_01..03) redistribués par hauteur entre Hips/Spine/Chest/UpperChest ;
    avant-bras réparti entre LowerArm et LowerArmTwist (torsion du poignet).
    Os du visage et des chaînes (cheveux, vêtements) : aucun poids.
 5. Yeux, sourcils, cils : proxys MakeHuman (CC0) ajustés sur le maillage.
 6. Zones (matériaux distincts) pour l'équipement + sous-vêtement (short sombre).
 7. Cibles de morph de corpulence (0 par défaut) : plus_mince, plus_muscle, plus_lourd.
"""
import importlib
import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SRC = os.path.join(HERE, "sources")
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
OUT = argv[0] if argv else os.path.join(ROOT, "assets/characters/corps_reference/homme.glb")
MEASURES = argv[1] if len(argv) > 1 else os.path.join(HERE, "mesures_homme.json")
RIG = json.load(open(os.path.join(ROOT, "tools/anim/rig.json")))
BY = {b["name"]: b for b in RIG}

# --- Réglages du corps -----------------------------------------------------------------
# MakeHuman : age 0,5 = 25 ans ; proportions 1 = « idéalisées » (épaules de culturiste),
# 0,7 = athlétique fin.
MACROS = {"gender": 1.0, "age": 0.5, "muscle": 0.66, "weight": 0.40, "height": 0.612,
          "proportions": 0.7, "asian": 1.0, "african": 0.0, "caucasian": 0.0}
# Cibles de détail : léger V (épaules un peu plus larges que la taille), buste un peu
# moins épais ; bras (épaule -> coude) allongé et mains un peu réduites pour se
# rapprocher des canons (Drillis et Contini : bras 0,186 H, main 0,108 H) ; doigts un
# peu plus écartés (jamais soudés).
DETAILS = {"torso/torso-vshape-incr": 0.1, "torso/torso-scale-depth-decr": 0.15,
           "arms/measure-upperarm-length-incr": 0.7,
           "hands/l-hand-scale-decr": 0.35, "hands/r-hand-scale-decr": 0.35,
           "hands/l-hand-fingers-distance-incr": 0.4, "hands/r-hand-fingers-distance-incr": 0.4}
# Morphs de corpulence : différences avec le corps de base.
VARIANTS = {
    "plus_mince": {"weight": 0.15, "muscle": 0.55},
    "plus_muscle": {"muscle": 1.0},
    "plus_lourd": {"weight": 0.85},
}

bpy.ops.wm.read_userpref()
import addon_utils  # noqa: E402

addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)


def imp(p, k):
    for m in list(sys.modules):
        if m.endswith(p):
            return getattr(importlib.import_module(m), k)
    raise ImportError(p)


HS = imp("mpfb.services.humanservice", "HumanService")
HOP = imp("mpfb.entities.objectproperties", "HumanObjectProperties")
TS = imp("mpfb.services.targetservice", "TargetService")
RS = imp("mpfb.services.rigservice", "RigService")
LS = imp("mpfb.services.locationservice", "LocationService")


def vec(v):
    """Godot (x, y haut, z avant) -> Blender (x, -z, y)."""
    return Vector((v[0], -v[2], v[1]))


# Correspondance os commun -> os MPFB game_engine.
MAP = {"Hips": "pelvis", "Neck": "neck_01", "Head": "head"}
FING = {"Thumb": ("thumb", ["Metacarpal", "Proximal", "Distal"]),
        "Index": ("index", ["Proximal", "Intermediate", "Distal"]),
        "Middle": ("middle", ["Proximal", "Intermediate", "Distal"]),
        "Ring": ("ring", ["Proximal", "Intermediate", "Distal"]),
        "Little": ("pinky", ["Proximal", "Intermediate", "Distal"])}
for side, s in (("Left", "l"), ("Right", "r")):
    MAP.update({side + "Shoulder": "clavicle_" + s, side + "UpperArm": "upperarm_" + s,
                side + "LowerArm": "lowerarm_" + s, side + "Hand": "hand_" + s,
                side + "UpperLeg": "thigh_" + s, side + "LowerLeg": "calf_" + s,
                side + "Foot": "foot_" + s, side + "Toes": "ball_" + s})
    for f, (mf, segs) in FING.items():
        for i, sg in enumerate(segs):
            MAP[side + f + sg] = "%s_%02d_%s" % (mf, i + 1, s)
INV = {v: k for k, v in MAP.items()}
TORSO = ("pelvis", "spine_01", "spine_02", "spine_03")


for _o in list(bpy.data.objects):
    bpy.data.objects.remove(_o)


def build_human(macros, details):
    h = HS.create_human()
    for k, v in macros.items():
        HOP.set_value(k, v, entity_reference=h)
    TS.reapply_macro_details(h)
    tdir = LS.get_mpfb_data("targets")
    for t, w in details.items():
        TS.load_target(h, os.path.join(tdir, t + ".target.gz"), weight=w)
    rig = HS.add_builtin_rig(h, "game_engine", import_weights=True)
    pose = json.load(open(LS.get_mpfb_data("poses") + "/game_engine_fk/t-pose.json"))
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    RS.set_pose_from_dict(rig, pose)
    bpy.context.view_layer.update()
    # Alignement des membres sur les directions du squelette commun.
    inv3 = rig.matrix_world.inverted().to_3x3()
    order = []
    for side, s in (("Left", "l"), ("Right", "r")):
        order += [side + "UpperArm", side + "LowerArm", side + "Hand"]
        for f, (mf, segs) in FING.items():
            order += [side + f + sg for sg in segs]
        order += [side + "UpperLeg", side + "LowerLeg"]
    for ours in order:
        pb = rig.pose.bones[MAP[ours]]
        cur = (pb.tail - pb.head).normalized()
        tgt = (inv3 @ vec(BY[ours]["y"])).normalized()
        R = cur.rotation_difference(tgt).to_matrix().to_4x4()
        hd = pb.head.copy()
        pb.matrix = Matrix.Translation(hd) @ R @ Matrix.Translation(-hd) @ pb.matrix
        bpy.context.view_layer.update()
    bpy.ops.object.mode_set(mode="OBJECT")
    for m in h.modifiers:
        if m.type == "MASK":
            m.show_viewport = False
            m.show_render = False
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    ev = h.evaluated_get(dg)
    me = ev.to_mesh()
    mw = h.matrix_world
    co = [mw @ v.co for v in me.vertices]
    ev.to_mesh_clear()
    assert len(co) == len(h.data.vertices), "topologie modifiée"
    joints = {pb.name: (rig.matrix_world @ pb.head, rig.matrix_world @ pb.tail) for pb in rig.pose.bones}
    return h, rig, co, joints


# --- 1. Corps de base ---------------------------------------------------------------------
h, mrig, CO, J = build_human(MACROS, DETAILS)
NV = len(CO)
gname = {g.index: g.name for g in h.vertex_groups}
VW = [[(gname[g.group], g.weight) for g in v.groups] for v in h.data.vertices]
in_group = lambda vi, n: any(g == n for g, _ in VW[vi])
body_idx = [i for i in range(NV) if in_group(i, "body")]
eye_c = {}
for s in ("l", "r"):
    pts = [CO[i] for i in range(NV) if in_group(i, "helper-%s-eye" % s)]
    eye_c[s] = sum(pts, Vector()) / len(pts)
jaw_pts = [CO[i] for i in range(NV) if in_group(i, "joint-jaw")]
jaw_c = sum(jaw_pts, Vector()) / len(jaw_pts)

# Copie du maillage de base (topologie + UV), coordonnées posées, sans les aides.
body = h.copy()
body.data = h.data.copy()
bpy.context.collection.objects.link(body)
body.name = body.data.name = "Corps"
for m in list(body.modifiers):
    body.modifiers.remove(m)
body.parent = None
body.matrix_world = Matrix.Identity(4)
if body.data.shape_keys:
    body.shape_key_clear()
for i, v in enumerate(body.data.vertices):
    v.co = CO[i]
oi = body.data.attributes.new("orig_index", "INT", "POINT")
oi.data.foreach_set("value", list(range(NV)))
for g in list(body.vertex_groups):
    body.vertex_groups.remove(g)
keep = set(body_idx)
bm = bmesh.new()
bm.from_mesh(body.data)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in keep], context="VERTS")
bm.to_mesh(body.data)
bm.free()
ORIG = [0] * len(body.data.vertices)
body.data.attributes["orig_index"].data.foreach_get("value", ORIG)
print("corps : %d sommets (sur %d)" % (len(ORIG), NV))

# Variantes de corpulence (mêmes étapes, autre réglage) : coordonnées posées.
VAR_CO = {}
for name, ch in VARIANTS.items():
    mm = dict(MACROS)
    mm.update(ch)
    hv, rv, cov, _ = build_human(mm, DETAILS)
    VAR_CO[name] = cov
    bpy.data.objects.remove(rv)
    bpy.data.objects.remove(hv)
bpy.data.objects.remove(mrig)
bpy.data.objects.remove(h)
for _o in list(bpy.data.objects):
    if _o != body:
        bpy.data.objects.remove(_o)

# --- 2. Positions des articulations -------------------------------------------------------
P = {}
for ours, theirs in MAP.items():
    P[ours] = J[theirs][0].copy()
P["Root"] = Vector((0, 0, 0))
# Colonne : proportions du squelette commun entre Hips et Neck, sur la courbe MPFB.
spine_line = [J[n][0] for n in ("pelvis", "spine_01", "spine_02", "spine_03", "neck_01")]


def on_spine(z):
    for a, b in zip(spine_line, spine_line[1:]):
        if a.z <= z <= b.z:
            return a.lerp(b, (z - a.z) / max(b.z - a.z, 1e-6))
    return spine_line[-1].copy()


ry = lambda n: BY[n]["head"][1]
for n in ("Spine", "Chest", "UpperChest"):
    r = (ry(n) - ry("Hips")) / (ry("Neck") - ry("Hips"))
    P[n] = on_spine(P["Hips"].z + r * (P["Neck"].z - P["Hips"].z))
    P[n].x = 0.0
for n in ("Hips", "Neck", "Head"):
    P[n].x = 0.0
P["LeftEye"], P["RightEye"] = eye_c["l"], eye_c["r"]
P["Jaw"] = Vector((0.0, jaw_c.y, jaw_c.z))
for side in ("Left", "Right"):
    for a, b in (("UpperArm", "LowerArm"), ("LowerArm", "Hand"), ("UpperLeg", "LowerLeg"), ("LowerLeg", "Foot")):
        P[side + a + "Twist"] = (P[side + a] + P[side + b]) * 0.5
# Os sans équivalent MPFB (visage, chaînes, points d'attache) : même décalage que dans
# le squelette commun par rapport à l'ancêtre placé le plus proche.
for b in RIG:
    if b["name"] in P:
        continue
    a = b["parent"]
    while a not in P:
        a = BY[a]["parent"]
    P[b["name"]] = P[a] + vec([b["head"][k] - BY[a]["head"][k] for k in range(3)])

# --- 3. Squelette commun ----------------------------------------------------------------------
FACE = ("Brow", "Lid", "Cheek", "LipCorner", "Nose", "UpperLip", "LowerLip", "Tongue", "Jaw", "Eye")
arm_data = bpy.data.armatures.new("Squelette")
arm = bpy.data.objects.new("Squelette", arm_data)
bpy.context.collection.objects.link(arm)
bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = arm
arm.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
children = {}
for b in RIG:
    children.setdefault(b["parent"], []).append(b["name"])
eb = {}
for b in RIG:
    n = b["name"]
    e = arm_data.edit_bones.new(n)
    hd = P[n]
    yax = vec(b["y"]).normalized()
    tail = None
    for k in children.get(n, []):
        if any(f in k for f in FACE) or "Socket" in k or "Twist" in k:
            continue
        d = P[k] - hd
        if d.length > 0.015 and d.normalized().dot(yax) > 0.7:
            tail = hd + yax * d.dot(yax)       # queue dans l'axe du squelette commun
            break
    if tail is None:
        tail = hd + yax * (0.03 if any(f in n for f in FACE) or "Socket" in n or "Distal" in n else 0.08)
    e.head, e.tail = hd, tail
    e.align_roll(vec(b["z"]))
    e.use_deform = True
    eb[n] = e
for b in RIG:
    if b["parent"]:
        eb[b["name"]].parent = eb[b["parent"]]
bpy.ops.object.mode_set(mode="OBJECT")

# --- 4. Poids ---------------------------------------------------------------------------------
zS, zC, zU = P["Spine"].z, P["Chest"].z, P["UpperChest"].z
BW = 0.05  # demi-largeur des fondus de colonne (m)


def ss(z, j):
    x = min(max((z - (j - BW)) / (2 * BW), 0.0), 1.0)
    return x * x * (3 - 2 * x)


groups = {}


def add_w(vi_new, bone, w):
    if w <= 1e-4:
        return
    if bone not in groups:
        groups[bone] = body.vertex_groups.new(name=bone)
    groups[bone].add([vi_new], w, "ADD")


for vn, vo in enumerate(ORIG):
    p = CO[vo]
    tw = 0.0
    for g, w in VW[vo]:
        if g in TORSO:
            tw += w
        elif g in INV:
            ours = INV[g]
            if ours.endswith("LowerArm"):
                side = ours[:-8]
                a, b = P[side + "LowerArm"], P[side + "Hand"]
                t = min(max((p - a).dot(b - a) / (b - a).length_squared, 0.0), 1.0)
                add_w(vn, ours, w * (1 - t))
                add_w(vn, side + "LowerArmTwist", w * t)
            else:
                add_w(vn, ours, w)
    if tw > 0:
        z = p.z
        s1, s2, s3 = ss(z, zS), ss(z, zC), ss(z, zU)
        for bone, f in (("Hips", 1 - s1), ("Spine", s1 - s2), ("Chest", s2 - s3), ("UpperChest", s3)):
            add_w(vn, bone, tw * f)


def smooth_weights(centers, radius, iters, strength):
    """Lissage laplacien des poids autour des articulations (épaules) : les poids MPFB
    y sont « durs » et l'épaule prenait un angle vif bras baissés."""
    me = body.data
    nb = [[] for _ in me.vertices]
    for e in me.edges:
        a, b = e.vertices
        nb[a].append(b)
        nb[b].append(a)
    names = [g.name for g in body.vertex_groups]
    W = [dict() for _ in me.vertices]
    for v in me.vertices:
        for g in v.groups:
            W[v.index][g.group] = g.weight
    fac = {}
    for v in me.vertices:
        d = min((v.co - c).length for c in centers)
        if d < radius:
            x = 1 - d / radius
            fac[v.index] = strength * x * x * (3 - 2 * x)
    for _ in range(iters):
        new = {}
        for i, f in fac.items():
            acc = {}
            for j in nb[i]:
                for g, w in W[j].items():
                    acc[g] = acc.get(g, 0.0) + w / len(nb[i])
            keys = set(acc) | set(W[i])
            new[i] = {g: (1 - f) * W[i].get(g, 0.0) + f * acc.get(g, 0.0) for g in keys}
        for i, d in new.items():
            tot = sum(d.values()) or 1.0
            W[i] = {g: w / tot for g, w in d.items() if w / tot > 1e-3}
    for i in fac:
        for g in range(len(names)):
            body.vertex_groups[g].remove([i])
        for g, w in W[i].items():
            body.vertex_groups[g].add([i], w, "REPLACE")
    print("poids lissés sur %d sommets" % len(fac))


smooth_weights([P["LeftUpperArm"], P["RightUpperArm"]], 0.15, 30, 0.8)
sans = [i for i, v in enumerate(body.data.vertices) if not v.groups]
print("sommets sans poids :", len(sans))

# --- 5. Zones (matériaux) et sous-vêtement ------------------------------------------------------
TEX_SKIN = os.path.join(SRC, "young_lightskinned_male_diffuse3.png")


def load_img(path, name=None):
    im = bpy.data.images.load(path, check_existing=True)
    if name:
        im.name = name
    return im


def mat_tex(name, img, rough=0.55, alpha=False, color=None, spec=0.3):
    m = bpy.data.materials.new(name)
    m.use_backface_culling = not alpha     # corps fermé : faces arrière inutiles
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Specular IOR Level"].default_value = spec
    if img is not None:
        tx = nt.nodes.new("ShaderNodeTexImage")
        tx.image = img
        if color is not None:
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            nt.links.new(tx.outputs["Color"], mix.inputs[6])
            mix.inputs[7].default_value = (*color, 1)
            nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
        else:
            nt.links.new(tx.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha:
            nt.links.new(tx.outputs["Alpha"], bsdf.inputs["Alpha"])
            m.surface_render_method = "BLENDED"
    elif color is not None:
        bsdf.inputs["Base Color"].default_value = (*color, 1)
    return m


skin_img = load_img(os.path.join(HERE, "build", "peau_homme.png"), "peau_homme")
ZONES = ["peau_tete", "peau_torse", "peau_bras", "peau_mains", "peau_jambes", "peau_pieds"]
body.data.materials.clear()
for z in ZONES:
    body.data.materials.append(mat_tex(z, skin_img, 0.6))
body.data.materials.append(mat_tex("sous_vetement", None, 0.85, color=(0.045, 0.045, 0.055), spec=0.2))
ZI = {z: i for i, z in enumerate(ZONES)}
ZI["sous_vetement"] = len(ZONES)
ZONE_OF = {}
for b in RIG:
    n = b["name"]
    if n in ("Head", "Neck", "Jaw") or "Eye" in n:
        ZONE_OF[n] = "peau_tete"
    elif any(k in n for k in ("Thumb", "Index", "Middle", "Ring", "Little")) or n.endswith("Hand"):
        ZONE_OF[n] = "peau_mains"
    elif "Arm" in n:
        ZONE_OF[n] = "peau_bras"
    elif "Leg" in n:
        ZONE_OF[n] = "peau_jambes"
    elif n.endswith("Foot") or n.endswith("Toes"):
        ZONE_OF[n] = "peau_pieds"
    else:
        ZONE_OF[n] = "peau_torse"
# --- 6. Proxys MakeHuman (yeux, sourcils, cils) --------------------------------------------------


def parse_three(d):
    """Faces du format JSON three.js 3.x (exporté par makehuman-data)."""
    f = d["faces"]
    nl = len(d.get("uvs", [[]]))
    faces, fuvs = [], []
    i = 0
    while i < len(f):
        t = f[i]
        i += 1
        nv = 4 if t & 1 else 3
        vs = f[i:i + nv]
        i += nv
        if t & 2:
            i += 1
        if t & 4:
            i += nl
        uv = None
        if t & 8:
            uv = f[i:i + nv]
            i += nv * nl
        if t & 16:
            i += 1
        if t & 32:
            i += nv
        if t & 64:
            i += 1
        if t & 128:
            i += nv
        faces.append(vs)
        fuvs.append(uv)
    return faces, fuvs


def fit_points(d, coords):
    out = []
    for (a, b, c), (wa, wb, wc), o in zip(d["ref_vIdxs"], d["weights"], d["offsets"]):
        p = coords[a] * wa + coords[b] * wb + coords[c] * wc
        out.append(p + Vector((o[0], -o[2], o[1])) * 0.1)
    return out


def proxy(name, jfile, mat, drop_transparent=None):
    d = json.load(open(os.path.join(SRC, jfile)))
    pts = fit_points(d, CO)
    faces, fuvs = parse_three(d)
    if drop_transparent:
        # Cornée MakeHuman : faces dont la texture est transparente (rendue noire
        # sans transparence). On la retire, l'œil reste opaque.
        from PIL import Image
        im = Image.open(drop_transparent).convert("RGBA")
        W, Hh = im.size
        uvs0 = d["uvs"][0]
        keepf = []
        for f, fu in zip(faces, fuvs):
            al = [im.getpixel((min(int(uvs0[2 * u] * W), W - 1), min(int((1 - uvs0[2 * u + 1]) * Hh), Hh - 1)))[3] for u in fu]
            keepf.append(sum(al) / len(al) > 128)
        faces = [f for f, k in zip(faces, keepf) if k]
        fuvs = [u for u, k in zip(fuvs, keepf) if k]
        print("%s : %d faces transparentes retirées" % (name, keepf.count(False)))
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in pts], [], [tuple(f) for f in faces])
    uvl = me.uv_layers.new(name="UVMap")
    uvs = d["uvs"][0]
    li = 0
    for poly, fu in zip(me.polygons, fuvs):
        for k in range(poly.loop_total):
            if fu is not None:
                u = fu[k]
                uvl.data[poly.loop_start + k].uv = (uvs[2 * u], uvs[2 * u + 1])
    for poly in me.polygons:
        poly.use_smooth = True
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    vg = ob.vertex_groups.new(name="Head")
    vg.add(list(range(len(pts))), 1.0, "REPLACE")
    ob["_json"] = jfile
    return ob, d


eye_m = mat_tex("yeux", load_img(os.path.join(SRC, "brown_eye.png")), 0.2, spec=0.5)
brow_m = mat_tex("sourcils", load_img(os.path.join(SRC, "eyebrow009.png")), 0.8, alpha=True, color=(0.12, 0.1, 0.09))
lash_m = mat_tex("cils", load_img(os.path.join(SRC, "eyelashes02.png")), 0.8, alpha=True, color=(0.15, 0.13, 0.12))
PROX = [proxy("Yeux", "HighPolyEyes.json", eye_m, os.path.join(SRC, "brown_eye.png")), proxy("Sourcils", "eyebrow009.json", brow_m),
        proxy("Cils", "eyelashes02.json", lash_m)]

# --- 7. Cibles de morph de corpulence ------------------------------------------------------------
body.shape_key_add(name="Basis", from_mix=False)
for name, cov in VAR_CO.items():
    sk = body.shape_key_add(name=name, from_mix=False)
    for vn, vo in enumerate(ORIG):
        sk.data[vn].co = cov[vo]
    sk.value = 0.0
for ob, d in PROX:
    ob.shape_key_add(name="Basis", from_mix=False)
    for name, cov in VAR_CO.items():
        sk = ob.shape_key_add(name=name, from_mix=False)
        for k, p in enumerate(fit_points(d, cov)):
            sk.data[k].co = p
        sk.value = 0.0

# Assemblage : un seul maillage (normales continues aux limites de zones).
bpy.ops.object.select_all(action="DESELECT")
for ob, _ in PROX:
    ob.select_set(True)
body.select_set(True)
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()
body.parent = arm
mod = body.modifiers.new("Squelette", "ARMATURE")
mod.object = arm
# Short : découpe horizontale nette du maillage à la ceinture et à l'ourlet, puis zones.
crotch = min(CO[vo].z for vn, vo in enumerate(ORIG) if abs(CO[vo].x) < 0.01 and abs(CO[vo].y - P["Hips"].y) < 0.05
             and CO[vo].z < P["Hips"].z)
WAIST = P["Hips"].z + 0.085
HEM = crotch - 0.085
bm = bmesh.new()
bm.from_mesh(body.data)
for zc in (WAIST, HEM):
    reg = [f for f in bm.faces if f.material_index <= ZI["sous_vetement"]
           and all(abs(v.co.x) < 0.35 and 0.45 < v.co.z < 1.25 for v in f.verts)]
    geom = list({e for f in reg for e in f.edges}) + reg + list({v for f in reg for v in f.verts})
    bmesh.ops.bisect_plane(bm, geom=geom, dist=0.0005, plane_co=(0, 0, zc), plane_no=(0, 0, 1))
bm.to_mesh(body.data)
bm.free()
gi = {g.index: g.name for g in body.vertex_groups}
dom = []
for v in body.data.vertices:
    best = max(v.groups, key=lambda g: g.weight) if v.groups else None
    dom.append(gi[best.group] if best else "Hips")
# Short : de la ceinture (au-dessus des hanches) jusqu'à mi-cuisse haute.
UNDER = {"Hips", "Spine", "LeftUpperLeg", "RightUpperLeg", "LeftUpperLegTwist", "RightUpperLegTwist"}
counts = {}
for poly in body.data.polygons:
    if poly.material_index > ZI["sous_vetement"]:
        continue          # yeux, sourcils, cils
    vs = list(poly.vertices)
    zs = [body.data.vertices[i].co.z for i in vs]
    ds = [dom[i] for i in vs]
    zc = sum(zs) / len(zs)
    if HEM < zc < WAIST and all(d in UNDER for d in ds) and all(abs(body.data.vertices[i].co.x) < 0.35 for i in vs):
        z = "sous_vetement"
    else:
        tally = {}
        for d in ds:
            zz = ZONE_OF.get(d, "peau_torse")
            tally[zz] = tally.get(zz, 0) + 1
        z = max(tally, key=tally.get)
    poly.material_index = ZI[z]
    poly.use_smooth = True
    counts[z] = counts.get(z, 0) + 1
print("faces par zone :", counts)

if "orig_index" in body.data.attributes:
    body.data.attributes.remove(body.data.attributes["orig_index"])

# --- 8. Mesures (rapport) --------------------------------------------------------------------------
bv = [CO[vo] for vo in ORIG]
H = max(v.z for v in bv) - min(v.z for v in bv)
top = max(v.z for v in bv)
# Menton : point le plus bas de la face avant de la tête (dominante Head, devant les yeux - 3 cm).
chin = min(bv[i].z for i in range(len(bv)) if dom[i] == "Head" and bv[i].y < eye_c["l"].y + 0.03 and abs(bv[i].x) < 0.02)
head_h = top - chin
hip_level = [v for v in bv if abs(v.z - (crotch + 0.07)) < 0.04]
hip_w = max(v.x for v in hip_level) - min(v.x for v in hip_level)
waist_band = [v for v in bv if abs(v.z - P["Spine"].z) < 0.02 and abs(v.x) < 0.25]
waist_w = max(v.x for v in waist_band) - min(v.x for v in waist_band)
L = lambda a, b: (P[a] - P[b]).length
tips = max(v.x for v in bv)
M = {
    "taille_m": H, "tete_m": head_h, "taille_en_tetes": H / head_h,
    # Largeur bideltoïde : voir mesures_bras_baisses.py (bras baissés).
    "entre_articulations_epaules_m": L("LeftUpperArm", "RightUpperArm"),
    "largeur_hanches_m": hip_w, "largeur_taille_m": waist_w,
    "entrejambe_m": crotch, "hauteur_hanche_m": P["LeftUpperLeg"].z, "hauteur_genou_m": P["LeftLowerLeg"].z,
    "hauteur_cheville_m": P["LeftFoot"].z,
    "cuisse_m": L("LeftUpperLeg", "LeftLowerLeg"), "jambe_m": L("LeftLowerLeg", "LeftFoot"),
    "bras_m": L("LeftUpperArm", "LeftLowerArm"), "avant_bras_m": L("LeftLowerArm", "LeftHand"),
    "main_m": tips - P["LeftHand"].x, "envergure_m": 2 * tips,
    "epaule_hauteur_m": P["LeftUpperArm"].z,
    # Coude bras le long du corps : épaule - longueur du bras.
    "coude_bras_baisses_m": P["LeftUpperArm"].z - L("LeftUpperArm", "LeftLowerArm"),
    "poignet_bras_baisses_m": P["LeftUpperArm"].z - L("LeftUpperArm", "LeftLowerArm") - L("LeftLowerArm", "LeftHand"),
    "vertebre_spine_m": P["Spine"].z,
    "macros": MACROS, "details": DETAILS, "variantes": VARIANTS,
    "articulations": {k: [round(c, 4) for c in P[k]] for k in MAP},
}
os.makedirs(os.path.dirname(MEASURES), exist_ok=True)
json.dump(M, open(MEASURES, "w"), indent=1, default=float)
print("taille %.3f m, tête %.3f m, %.2f têtes" % (H, head_h, H / head_h))

# --- 9. Export ----------------------------------------------------------------------------------------
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=False, export_skins=True,
                          export_animations=False, export_yup=True, export_apply=False,
                          export_morph=True, export_morph_normal=True, export_image_format="AUTO")
print("ok", OUT)
