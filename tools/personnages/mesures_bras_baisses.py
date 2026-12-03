"""Mesures du corps de référence bras baissés (impossibles en pose T) :
largeur d'épaules bideltoïde et hauteur du bout des doigts.
Usage : python3 tools/personnages/mesures_bras_baisses.py -- assets/characters/corps_reference/homme.glb"""
import math
import sys

import bpy
from mathutils import Matrix, Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=sys.argv[-1])
arm = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"][0]
me_o = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="POSE")
# Bras abaissés de 85° (pose T -> bras le long du corps, sans contact avec les hanches).
for side, s in (("Left", 1), ("Right", -1)):
    pb = arm.pose.bones[side + "UpperArm"]
    hd = pb.head.copy()
    pb.matrix = Matrix.Translation(hd) @ Matrix.Rotation(-s * math.radians(85), 4, Vector((0, -1, 0))) @ Matrix.Translation(-hd) @ pb.matrix
    bpy.context.view_layer.update()
bpy.ops.object.mode_set(mode="OBJECT")
ev = me_o.evaluated_get(bpy.context.evaluated_depsgraph_get())
m = ev.to_mesh()
vs = [me_o.matrix_world @ v.co for v in m.vertices]
H = max(v.z for v in vs)
band = [v for v in vs if 1.25 < v.z < 1.5]
w = max(v.x for v in band) - min(v.x for v in band)
print("bideltoide %.3f m (%.3f H)" % (w, w / H))
low = min(v.z for v in vs if abs(v.x) > 0.2 and v.z > 0.4)
print("bout des doigts bras baissés %.3f m (%.3f H)" % (low, low / H))
