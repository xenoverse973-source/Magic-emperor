"""Capture de mouvement BVH (base CMU) -> clip GLB « propre » prêt pour retarget.gd.

Usage (depuis la racine du projet) :
    python3 tools/anim/bvh_vers_glb.py tools/anim/sources_mocap/cmu_104_19/104_19.bvh \
        tools/anim/clips/walk.glb --debut 360 --fin 504

Ce que fait le script (tout est fait ici, en Python, pour que la chaîne Godot
— scripts/characters/retarget.gd — n'ait plus qu'à recopier le mouvement) :

 1. Lecture du BVH, cinématique directe, unités CMU -> mètres (1 unité = 1/0,45 pouce).
 2. Rotation autour de la verticale : la direction de marche devient +Z (notre
    repère : X = gauche, Y = haut, Z = avant).
 3. Découpe sur UN cycle entier (attaque du talon gauche -> attaque suivante), bornes
    affinées pour que la dernière image ressemble le plus à la première, puis
    bouclage : l'écart restant est réparti progressivement sur le cycle.
 4. Lissage léger (la base CMU est un peu bruitée à 120 i/s).
 5. Reciblage sur NOTRE squelette, aux proportions des modèles du jeu (zhuo_fan,
    garde : cuisse 0,469 m, jambe 0,389 m, cheville à 8 cm du sol) :
      - chaque os prend l'orientation « vue du monde » de l'os CMU correspondant,
        les poses de repos étant alignées os par os (la jambe CMU est écartée de 20°
        au repos, l'épaule CMU monte de 16° : sans cet alignement, les jambes se
        croiseraient) ;
      - pied et orteils : la pose « neutre » est celle du pied À PLAT en milieu
        d'appui (et non le repos CMU), donc nos pieds sont posés à plat au sol ;
      - positions (bassin, chevilles) mises à l'échelle k = longueur de jambe cible /
        longueur de jambe source ; la vitesse de marche devient k × vitesse source.
 6. Pieds verrouillés au sol pendant l'appui (la capture CMU fait glisser le pied de
    plusieurs cm par appui et monter la cheville pied « à plat ») : pivot sur le talon
    à l'attaque, pied à plat, pivot sur l'avant du pied à la poussée ; corrections
    fondues pendant la phase oscillante, avec une garde au sol de 1,2 cm en vol.
    Ajustements liés à nos proportions : rotation du bassin corrigée (bassin plus
    large) ; bassin remonté à l'attaque du talon pour garder la flexion de genou de la
    capture ; talon levé plus tôt si la jambe arrière ne peut pas atteindre le sol ;
    écart latéral réel des mains conservé (épaules plus étroites) ; orteils pliés pour
    ne jamais passer sous le sol. Jambes résolues par cinématique inverse (genou dans
    le plan de la capture, jamais en hyperextension).
 7. Écriture d'un GLB minimal (squelette + un triangle lié, animation) dont la pose de
    repos a exactement les directions de notre squelette : retarget.gd n'a donc
    aucun alignement à faire (rotations de repos = identité).

Affiche la vitesse réelle du clip (distance parcourue par le bassin / durée) :
c'est la valeur à mettre dans GAIT_SPEED["walk"] (scripts/characters/character.gd).
"""
import argparse
import json
import struct
import sys

import numpy as np

UNITE = 2.54 / 0.45 / 100.0     # unité CMU -> m
FPS_SORTIE = 60.0

# --- Squelette cible (positions de repos globales, m, repère personnage) ------------
# Os principaux du squelette commun (scripts/characters/rig.gd) aux proportions des
# modèles riggés (zhuo_fan.glb ; garde.glb est le même à 97,8 %).
CIBLE = [
    ("Hips", None, (0.0, 0.9375, 0.0)),
    ("Spine", "Hips", (0.0, 1.12, 0.0)),
    ("Chest", "Spine", (0.0, 1.26, 0.0)),
    ("UpperChest", "Chest", (0.0, 1.39, 0.0)),
    ("Neck", "UpperChest", (0.0, 1.47, 0.0)),
    ("Head", "Neck", (0.0, 1.5625, 0.0)),
]
for _c, _s in (("Left", 1.0), ("Right", -1.0)):
    CIBLE += [
        (_c + "Shoulder", "UpperChest", (_s * 0.0625, 1.4375, 0.0)),
        (_c + "UpperArm", _c + "Shoulder", (_s * 0.125, 1.4375, 0.0)),
        (_c + "LowerArm", _c + "UpperArm", (_s * 0.377405, 1.4375, 0.0)),
        (_c + "Hand", _c + "LowerArm", (_s * 0.62981, 1.4375, 0.0)),
        (_c + "UpperLeg", "Hips", (_s * 0.125, 0.9375, 0.0)),
        (_c + "LowerLeg", _c + "UpperLeg", (_s * 0.125, 0.46875, 0.0)),
        (_c + "Foot", _c + "LowerLeg", (_s * 0.125, 0.08, 0.0)),
        (_c + "Toes", _c + "Foot", (_s * 0.125, 0.04, 0.1875)),
    ]
NOMS = [c[0] for c in CIBLE]
PARENT = {c[0]: c[1] for c in CIBLE}
REPOS = {c[0]: np.array(c[2]) for c in CIBLE}
# Os suivant (direction de l'os au repos) ; None = pas de direction (alignement identité).
SUIVANT = {"Hips": None, "Spine": "Chest", "Chest": "UpperChest", "UpperChest": None, "Neck": "Head", "Head": None}
for _c in ("Left", "Right"):
    SUIVANT.update({_c + "Shoulder": _c + "UpperArm", _c + "UpperArm": _c + "LowerArm", _c + "LowerArm": _c + "Hand",
                    _c + "Hand": None, _c + "UpperLeg": _c + "LowerLeg", _c + "LowerLeg": _c + "Foot",
                    _c + "Foot": _c + "Toes", _c + "Toes": None})
# Os CMU correspondant et os CMU qui porte le bout du segment (direction de repos).
SOURCE = {"Hips": ("Hips", None), "Spine": ("LowerBack", "Spine"), "Chest": ("Spine", "Spine1"),
          "UpperChest": ("Spine1", None), "Neck": ("Neck", "Neck1"), "Head": ("Head", None)}
for _c in ("Left", "Right"):
    SOURCE.update({_c + "Shoulder": (_c + "Shoulder", _c + "Arm"), _c + "UpperArm": (_c + "Arm", _c + "ForeArm"),
                   _c + "LowerArm": (_c + "ForeArm", _c + "Hand"), _c + "Hand": (_c + "Hand", None),
                   _c + "UpperLeg": (_c + "UpLeg", _c + "Leg"), _c + "LowerLeg": (_c + "Leg", _c + "Foot"),
                   _c + "Foot": (_c + "Foot", None), _c + "Toes": (_c + "ToeBase", None)})

CUISSE = np.linalg.norm(REPOS["LeftUpperLeg"] - REPOS["LeftLowerLeg"])
JAMBE = np.linalg.norm(REPOS["LeftLowerLeg"] - REPOS["LeftFoot"])
CHEVILLE_H = REPOS["LeftFoot"][1]
# Points de contact du pied (par rapport à la cheville, pied au repos = à plat).
TALON = np.array([0.0, -CHEVILLE_H, -0.05])
AVANT_PIED = np.array([0.0, -CHEVILLE_H, REPOS["LeftToes"][2]])
BOUT_ORTEILS = np.array([0.0, -REPOS["LeftToes"][1], 0.06])   # par rapport à l'os Toes


# --- Quaternions (w, x, y, z) et matrices --------------------------------------------
def q_mul(a, b):
    w1, x1, y1, z1 = np.moveaxis(a, -1, 0)
    w2, x2, y2, z2 = np.moveaxis(b, -1, 0)
    return np.stack([w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2, w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2,
                     w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2, w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2], -1)


def q_inv(q):
    return q * np.array([1, -1, -1, -1])


def q_from_mat(m):
    m = np.asarray(m)
    out = np.zeros(m.shape[:-2] + (4,))
    flat_m = m.reshape(-1, 3, 3)
    flat_o = out.reshape(-1, 4)
    for i, r in enumerate(flat_m):
        t = np.trace(r)
        if t > 0:
            s = np.sqrt(t + 1.0) * 2
            flat_o[i] = [0.25 * s, (r[2, 1] - r[1, 2]) / s, (r[0, 2] - r[2, 0]) / s, (r[1, 0] - r[0, 1]) / s]
        elif r[0, 0] > r[1, 1] and r[0, 0] > r[2, 2]:
            s = np.sqrt(1.0 + r[0, 0] - r[1, 1] - r[2, 2]) * 2
            flat_o[i] = [(r[2, 1] - r[1, 2]) / s, 0.25 * s, (r[0, 1] + r[1, 0]) / s, (r[0, 2] + r[2, 0]) / s]
        elif r[1, 1] > r[2, 2]:
            s = np.sqrt(1.0 + r[1, 1] - r[0, 0] - r[2, 2]) * 2
            flat_o[i] = [(r[0, 2] - r[2, 0]) / s, (r[0, 1] + r[1, 0]) / s, 0.25 * s, (r[1, 2] + r[2, 1]) / s]
        else:
            s = np.sqrt(1.0 + r[2, 2] - r[0, 0] - r[1, 1]) * 2
            flat_o[i] = [(r[1, 0] - r[0, 1]) / s, (r[0, 2] + r[2, 0]) / s, (r[1, 2] + r[2, 1]) / s, 0.25 * s]
    return out / np.linalg.norm(out, axis=-1, keepdims=True)


def q_rotate(q, v):
    qv = np.concatenate([np.zeros(np.broadcast_shapes(q.shape[:-1], v.shape[:-1]) + (1,)),
                         np.broadcast_to(v, np.broadcast_shapes(q.shape[:-1], v.shape[:-1]) + (3,))], -1)
    return q_mul(q_mul(q, qv), q_inv(q))[..., 1:]


def q_between(a, b):
    """Rotation minimale qui amène la direction a sur la direction b."""
    a = a / np.linalg.norm(a, axis=-1, keepdims=True)
    b = b / np.linalg.norm(b, axis=-1, keepdims=True)
    c = np.cross(a, b)
    d = np.sum(a * b, -1, keepdims=True)
    q = np.concatenate([1.0 + d, c], -1)
    n = np.linalg.norm(q, axis=-1, keepdims=True)
    return q / np.maximum(n, 1e-9)


def q_axis_angle(axis, ang):
    axis = np.asarray(axis, float)
    axis = axis / np.linalg.norm(axis)
    return np.concatenate([[np.cos(ang / 2)], np.sin(ang / 2) * axis])


def q_pow(q, t):
    """q^t (t scalaire ou tableau), chemin court."""
    q = np.where(q[..., :1] < 0, -q, q)
    ang = 2 * np.arccos(np.clip(q[..., 0], -1, 1))
    s = np.sin(ang / 2)
    axis = np.where(s[..., None] > 1e-9, q[..., 1:] / np.maximum(s[..., None], 1e-9), np.array([1.0, 0, 0]))
    a2 = ang * t / 2
    return np.concatenate([np.cos(a2)[..., None], np.sin(a2)[..., None] * axis], -1)


def q_continu(q):
    """Signes cohérents d'une image à l'autre (axe 0 = temps)."""
    q = q.copy()
    for i in range(1, len(q)):
        if np.dot(q[i], q[i - 1]) < 0:
            q[i] = -q[i]
    return q


# --- BVH ------------------------------------------------------------------------------
class BVH:
    def __init__(self, chemin):
        toks = open(chemin).read().split()
        self.names, self.parents, self.offsets, self.channels = [], [], [], []
        i, pile, cur = 0, [], -1
        while toks[i] != "MOTION":
            t = toks[i]
            if t in ("ROOT", "JOINT"):
                self.names.append(toks[i + 1])
                self.parents.append(pile[-1] if pile else -1)
                cur = len(self.names) - 1
                self.offsets.append(None)
                self.channels.append([])
                i += 2
            elif t == "End":
                cur = "fin"
                i += 2
            elif t == "{":
                pile.append(cur)
                i += 1
            elif t == "}":
                pile.pop()
                i += 1
            elif t == "OFFSET":
                if pile[-1] != "fin":
                    self.offsets[pile[-1]] = np.array([float(x) for x in toks[i + 1:i + 4]])
                i += 4
            elif t == "CHANNELS":
                n = int(toks[i + 1])
                self.channels[pile[-1]] = toks[i + 2:i + 2 + n]
                i += 2 + n
            else:
                i += 1
        i += 1
        self.nframes = int(toks[i + 1])
        self.dt = float(toks[i + 4])
        i += 5
        nch = sum(len(c) for c in self.channels)
        self.data = np.array([float(x) for x in toks[i:i + nch * self.nframes]]).reshape(self.nframes, nch)
        self.offsets = np.array(self.offsets) * UNITE

    def idx(self, n):
        return self.names.index(n)

    def fk(self):
        """Positions (F, J, 3) et rotations globales (F, J, 3, 3)."""
        F, J = self.nframes, len(self.names)
        pos = np.zeros((F, J, 3))
        rot = np.zeros((F, J, 3, 3))
        col = 0
        for j in range(J):
            R = np.broadcast_to(np.eye(3), (F, 3, 3)).copy()
            t = np.zeros((F, 3)) + self.offsets[j]
            for ch in self.channels[j]:
                v = self.data[:, col]
                col += 1
                if ch.endswith("position"):
                    t[:, "XYZ".index(ch[0])] = v * UNITE
                else:
                    a = np.radians(v)
                    c, s = np.cos(a), np.sin(a)
                    M = np.broadcast_to(np.eye(3), (F, 3, 3)).copy()
                    k = "XYZ".index(ch[0])
                    p, q = [(1, 2), (2, 0), (0, 1)][k]
                    M[:, p, p] = c
                    M[:, p, q] = -s
                    M[:, q, p] = s
                    M[:, q, q] = c
                    R = R @ M
            p = self.parents[j]
            if p < 0:
                rot[:, j] = R
                pos[:, j] = t
            else:
                rot[:, j] = rot[:, p] @ R
                pos[:, j] = pos[:, p] + np.einsum("fij,fj->fi", rot[:, p], t)
        return pos, rot


def seg_rot_local(rot, parents, j):
    """Rotation locale de l'articulation j (toutes images) depuis les rotations globales."""
    p = parents[j]
    if p < 0:
        return rot[:, j]
    return np.einsum("fji,fjk->fik", rot[:, p], rot[:, j])


def lisse_periodique(x, sigma):
    """Lissage gaussien circulaire le long de l'axe 0."""
    if sigma <= 0:
        return x
    r = int(3 * sigma)
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    out = np.zeros_like(x)
    for i, w in zip(range(-r, r + 1), k):
        out += w * np.roll(x, i, axis=0)
    return out


def q_lisse_periodique(q, sigma):
    """Lissage circulaire de quaternions (signes rendus cohérents, jonction comprise)."""
    q = q_continu(q)
    sgn = 1.0 if np.dot(q[0], q[-1]) >= 0 else -1.0
    r = int(3 * sigma)
    if r == 0:
        return q
    ext = np.concatenate([sgn * q[-r:], q, sgn * q[:r]])
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    out = np.zeros_like(q)
    for i, w in zip(range(-r, r + 1), k):
        out += w * ext[r + i:r + i + len(q)]
    return out / np.linalg.norm(out, axis=-1, keepdims=True)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


# --- Programme principal ------------------------------------------------------------
def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("bvh")
    ap.add_argument("glb")
    ap.add_argument("--debut", type=int, required=True, help="image ~ attaque du talon gauche")
    ap.add_argument("--fin", type=int, required=True, help="image ~ attaque suivante (1 cycle)")
    ap.add_argument("--marge", type=int, default=8, help="recherche des bornes : ± images")
    ap.add_argument("--lissage", type=float, default=2.0, help="sigma (images à 120 i/s)")
    ap.add_argument("--rapport", default="", help="fichier JSON de mesures (facultatif)")
    ap.add_argument("--poses", default="", help="fichier .npy des positions des os (contrôle visuel)")
    a = ap.parse_args()

    b = BVH(a.bvh)
    pos, rot = b.fk()
    fps = 1.0 / b.dt
    P = lambda n: pos[:, b.idx(n)]

    # 2. Direction de marche -> +Z (sur le segment demandé).
    d = P("Hips")[a.fin] - P("Hips")[a.debut]
    yaw = np.arctan2(d[0], d[2])
    Ry = np.array([[np.cos(-yaw), 0, np.sin(-yaw)], [0, 1, 0], [-np.sin(-yaw), 0, np.cos(-yaw)]])
    pos = pos @ Ry.T
    rot = np.einsum("ij,fkjl->fkil", Ry, rot)

    # Point milieu des hanches (centre articulaire) : c'est là qu'est notre os Hips.
    hanche = 0.5 * (P("LeftUpLeg") + P("RightUpLeg"))

    # 3. Bornes affinées : la pose de fin doit ressembler à la pose de début.
    def signature(f):
        rel = pos[f] - hanche[f]
        vel = (pos[f + 1] - pos[f - 1]) - (hanche[f + 1] - hanche[f - 1])
        return np.concatenate([rel.ravel(), 0.3 * vel.ravel() * fps / 10])
    best = None
    for i0 in range(a.debut - a.marge, a.debut + a.marge + 1):
        for i1 in range(a.fin - a.marge, a.fin + a.marge + 1):
            e = np.linalg.norm(signature(i0) - signature(i1))
            if best is None or e < best[0]:
                best = (e, i0, i1)
    _, f0, f1 = best
    N = f1 - f0
    T = N / fps
    print(f"cycle retenu : images {f0}-{f1} ({N} images, {T:.4f} s), écart de pose début/fin {best[0]:.3f}")

    # Vitesse source et repère « sur place » (le sol recule à la vitesse moyenne).
    Dsrc = hanche[f1, 2] - hanche[f0, 2]
    vsrc = Dsrc / T
    t = np.arange(N + 1)
    av = np.zeros((N + 1, 3))
    av[:, 2] = vsrc * t / fps

    # Rotations LOCALES des articulations (le bouclage et le lissage se font sur elles,
    # puis cinématique directe : la géométrie de la source reste cohérente).
    J = len(b.names)
    loc = np.zeros((N + 1, J, 4))
    for j in range(J):
        p = b.parents[j]
        Rl = seg_rot_local(rot, b.parents, j)[f0:f1 + 1]
        loc[:, j] = q_continu(q_from_mat(Rl))
    racine_src = pos[f0:f1 + 1, 0] - av                # racine BVH, sur place

    # Bouclage : écart fin -> début réparti linéairement.
    u = t / N
    for j in range(J):
        corr = q_mul(loc[0, j], q_inv(loc[N, j]))
        loc[:, j] = q_mul(q_pow(corr, u), loc[:, j])
    racine_src = racine_src + u[:, None] * (racine_src[0] - racine_src[N])
    loc, racine_src = loc[:N], racine_src[:N]          # périodique : image N = image 0

    # 4. Lissage léger (circulaire).
    for j in range(J):
        loc[:, j] = q_lisse_periodique(loc[:, j], a.lissage)
    racine_src = lisse_periodique(racine_src, a.lissage)

    # Cinématique directe (longueurs de la source).
    qg = np.zeros((N, J, 4))
    seg_pos = np.zeros((N, J, 3))
    for j in range(J):
        p = b.parents[j]
        if p < 0:
            qg[:, j] = loc[:, j]
            seg_pos[:, j] = racine_src
        else:
            qg[:, j] = q_mul(qg[:, p], loc[:, j])
            seg_pos[:, j] = seg_pos[:, p] + q_rotate(qg[:, p], b.offsets[j])
    seg_han = 0.5 * (seg_pos[:, b.idx("LeftUpLeg")] + seg_pos[:, b.idx("RightUpLeg")])

    # 5. Échelle : longueur de jambe cible / source.
    ls = np.linalg.norm(b.offsets[b.idx("LeftLeg")]) + np.linalg.norm(b.offsets[b.idx("LeftFoot")])
    ls_r = np.linalg.norm(b.offsets[b.idx("RightLeg")]) + np.linalg.norm(b.offsets[b.idx("RightFoot")])
    k = (CUISSE + JAMBE) / max(ls, ls_r)
    v_cible = k * vsrc
    print(f"échelle k = {k:.4f} (jambe source {max(ls, ls_r):.3f} m, cible {CUISSE + JAMBE:.4f} m) ; "
          f"vitesse source {vsrc:.4f} m/s -> clip {v_cible:.4f} m/s")

    # Repos source (rotations identité dans un BVH) : position des articulations.
    rest_src = np.zeros((J, 3))
    for j in range(J):
        p = b.parents[j]
        rest_src[j] = b.offsets[j] + (rest_src[p] if p >= 0 else 0)

    def src_dir(nom):
        s, s2 = SOURCE[nom]
        if s2 is None:
            return None
        return rest_src[b.idx(s2)] - rest_src[b.idx(s)]

    # Alignement de repos : A = rotation (minimale) direction source -> direction cible.
    A = {}
    for nom in NOMS:
        sd = src_dir(nom)
        if sd is None or SUIVANT[nom] is None or np.linalg.norm(sd) < 1e-6:
            A[nom] = np.array([1.0, 0, 0, 0])
        else:
            A[nom] = q_between(sd, REPOS[SUIVANT[nom]] - REPOS[nom])

    # D = rotation « vue du monde » de chaque os cible par rapport à son repos.
    D = {}
    for nom in NOMS:
        j = b.idx(SOURCE[nom][0])
        D[nom] = q_mul(qg[:, j], q_inv(A[nom])[None])

    # Positions mises à l'échelle (y : cheville à plat -> hauteur de notre cheville).
    def chev(c):
        return seg_pos[:, b.idx(c + "Foot")]

    # Pied « à plat » de la source : milieu d'appui = cheville au plus bas et lente.
    neutre = {}
    plat_h = {}
    for c in ("Left", "Right"):
        an = chev(c)
        v = np.linalg.norm((np.roll(an, -1, 0) - np.roll(an, 1, 0))[:, [0, 2]] + np.array([0, 2 * vsrc / fps]), axis=1) * fps / 2
        lo = an[:, 1] < np.percentile(an[:, 1], 25)
        m = lo & (v < np.percentile(v[lo], 50))
        plat_h[c] = np.median(an[m, 1])
        # orientation à plat (sans le lacet) des os pied et orteils, mesurée sur la source
        for os_, src in ((c + "Foot", c + "Foot"), (c + "Toes", c + "ToeBase")):
            qm = qg[m, b.idx(src)]
            qm = np.where((qm @ qm[0])[:, None] < 0, -qm, qm)
            qmean = qm.mean(0)
            qmean /= np.linalg.norm(qmean)
            # retire le lacet : on garde l'inclinaison (tangage/roulis) seulement
            fwd = q_rotate(qmean, np.array([0, 0, 1.0]))
            yaw_m = np.arctan2(fwd[0], fwd[2])
            qyaw = q_axis_angle([0, 1, 0], yaw_m)
            neutre[os_] = q_mul(q_inv(qyaw), qmean)
            # D = G · neutre⁻¹ : en milieu d'appui, notre pied est à plat (lacet seul)
            D[os_] = q_mul(qg[:, b.idx(src)], q_inv(neutre[os_])[None])
    h_plat = 0.5 * (plat_h["Left"] + plat_h["Right"])

    def M(p):
        out = p * k
        out[..., 1] = (p[..., 1] - h_plat) * k + CHEVILLE_H
        return out

    racine = M(seg_han)
    # Notre bassin est plus large (0,25 m entre hanches, contre ~0,20 m pour la source mise à
    # l'échelle) : à rotation égale, une bascule du bassin ferait monter la hanche d'appui
    # plus haut que dans la capture et la jambe ne pourrait plus atteindre le sol. On garde
    # donc les hauteurs et avancées des articulations de hanche de la source (seule la
    # largeur change) en corrigeant la rotation du bassin.
    vs = M(seg_pos[:, b.idx("LeftUpLeg")]) - M(seg_pos[:, b.idx("RightUpLeg")])
    larg = np.linalg.norm(REPOS["LeftUpperLeg"] - REPOS["RightUpperLeg"])
    vt = vs.copy()
    vt[:, 0] = np.sqrt(np.maximum(larg ** 2 - vs[:, 1] ** 2 - vs[:, 2] ** 2, 1e-6))
    cur = q_rotate(D["Hips"], np.array([1.0, 0, 0]))
    D["Hips"] = q_mul(q_between(cur, vt), D["Hips"])
    cible_chev = {c: M(chev(c)) for c in ("Left", "Right")}

    def hanche_art(c, i):
        return racine[i] + q_rotate(D["Hips"][i], REPOS[c + "UpperLeg"] - REPOS["Hips"])
    Lmax = CUISSE + JAMBE - 0.0004

    # 6. Verrouillage des pieds (repère « monde » : le sol est fixe ; périodique).
    adv = (np.arange(N) * v_cible / fps)[:, None] * np.array([0, 0, 1.0])
    Dc = v_cible * T          # avance par cycle
    rapport = {"k": k, "v_source": vsrc, "v_clip": v_cible, "cycle_s": T, "images": [int(f0), int(f1)]}
    cible_src = dict(cible_chev)

    def verrouiller(portee):
        """Cibles des chevilles (sur place) avec pieds verrouillés au sol pendant l'appui.
        portee : fait aussi pivoter le pied quand la jambe ne peut pas atteindre la cheville."""
        sortie, appuis = {}, {}
        for c in ("Left", "Right"):
            qf = D[c + "Foot"] if portee else D[c + "Foot"].copy()
            an_w = cible_src[c] + adv                        # cheville, monde
            talon_w = an_w + q_rotate(qf, TALON)
            avant_w = an_w + q_rotate(qf, AVANT_PIED)
            bas = np.minimum(talon_w[:, 1], avant_w[:, 1])
            vt = np.linalg.norm((np.roll(talon_w, -1, 0) - np.roll(talon_w, 1, 0))[:, [0, 2]], axis=1) * fps / 2
            va = np.linalg.norm((np.roll(avant_w, -1, 0) - np.roll(avant_w, 1, 0))[:, [0, 2]], axis=1) * fps / 2
            # vitesses périodiques : corrige les bords (le monde avance de Dc par cycle)
            for vv, pts in ((vt, talon_w), (va, avant_w)):
                vv[0] = np.linalg.norm((pts[1] - (pts[-1] - [0, 0, Dc]))[[0, 2]]) * fps / 2
                vv[-1] = np.linalg.norm(((pts[0] + [0, 0, Dc]) - pts[-2])[[0, 2]]) * fps / 2
            contact = (bas < 0.035) & (np.minimum(vt, va) < 0.5)
            # trous courts (≤ 8 images, la capture glisse un peu à l'attaque) : bouchés
            for _ in range(2):
                ext = np.concatenate([contact, contact, contact])
                for i_ in range(N, 2 * N):
                    if not ext[i_]:
                        av_ = ext[i_ - 8:i_].any()
                        ap_ = ext[i_ + 1:i_ + 9].any()
                        if av_ and ap_:
                            contact[i_ - N] = True
            # plus long intervalle de contact (circulaire)
            cc = np.concatenate([contact, contact])
            best_l, best_s, i = 0, 0, 0
            while i < 2 * N:
                if cc[i]:
                    j = i
                    while j < 2 * N and cc[j] and j - i < N:
                        j += 1
                    if j - i > best_l:
                        best_l, best_s = j - i, i
                    i = j
                else:
                    i += 1
            s0, s1 = best_s, best_s + best_l                 # appui : [s0, s1) (indices déroulés)
            idx = np.arange(s0, s1) % N
            wrap = (np.arange(s0, s1) >= N)
            # image de référence (pied le plus à plat)
            tang = np.array([np.arctan2(-q_rotate(qf[i_], np.array([0, 0, 1.0]))[1],
                                        np.linalg.norm(q_rotate(qf[i_], np.array([0, 0, 1.0]))[[0, 2]])) for i_ in idx])
            mref = int(np.argmin(np.abs(tang)))
            fr = idx[mref]
            A0 = an_w[fr] + (np.array([0, 0, Dc]) if wrap[mref] else 0)
            A0 = np.array([A0[0], CHEVILLE_H, A0[2]])
            fwd = q_rotate(qf[fr], np.array([0, 0, 1.0]))
            R0 = q_axis_angle([0, 1, 0], np.arctan2(fwd[0], fwd[2]))
            talon_fixe = A0 + q_rotate(R0, TALON)
            avant_fixe = A0 + q_rotate(R0, AVANT_PIED)
            verrou = np.zeros((best_l, 3))
            for n_, i_ in enumerate(idx):
                q = qf[i_]
                a_t = talon_fixe - q_rotate(q, TALON)
                a_a = avant_fixe - q_rotate(q, AVANT_PIED)
                # tangage relatif à la référence : pointe levée -> pivot talon ; talon levé -> pivot avant
                w = smooth(-0.02, 0.02, -(tang[n_] - tang[mref]))   # tang>0 : pointe vers le bas
                verrou[n_] = w * a_t + (1 - w) * a_a
                # Jambe trop courte pour atteindre la cheville verrouillée (la capture CMU fait
                # monter la cheville pied « à plat ») : le pied pivote (talon levé autour de
                # l'avant du pied, ou pointe levée autour du talon) jusqu'à ce qu'elle l'atteigne.
                H = hanche_art(c, i_) + adv[i_] + (np.array([0, 0, Dc]) if wrap[n_] else 0)
                if portee and np.linalg.norm(verrou[n_] - H) > Lmax:
                    pivot, loc_p = (talon_fixe, TALON) if w >= 0.5 else (avant_fixe, AVANT_PIED)
                    lat = q_rotate(R0, np.array([1.0, 0, 0]))
                    meilleur = None
                    for sg in (1.0, -1.0):
                        lo_, hi_ = 0.0, 1.2
                        f_ = lambda th: np.linalg.norm(pivot - q_rotate(q_mul(q_axis_angle(lat, sg * th), q), loc_p) - H) - Lmax
                        if f_(hi_) > 0:
                            continue
                        for _ in range(40):
                            mid = 0.5 * (lo_ + hi_)
                            lo_, hi_ = (mid, hi_) if f_(mid) > 0 else (lo_, mid)
                        if meilleur is None or hi_ < meilleur[0]:
                            meilleur = (hi_, sg)
                    if meilleur is not None:
                        qn = q_mul(q_axis_angle(lat, meilleur[1] * meilleur[0]), q)
                        qf[i_] = qn
                        verrou[n_] = pivot - q_rotate(qn, loc_p)
            # corrections (monde) au début et à la fin de l'appui
            src_w = np.array([an_w[i_] + (np.array([0, 0, Dc]) if wr else 0) for i_, wr in zip(idx, wrap)])
            corr_debut = verrou[0] - src_w[0]
            corr_fin = verrou[-1] - src_w[-1]
            # appui : position verrouillée ; vol : correction fondue de corr_fin (appui
            # précédent, décalé d'un cycle) vers corr_debut (appui suivant).
            res = np.zeros((N, 3))
            for n_, i_ in enumerate(idx):
                res[i_] = verrou[n_] - (np.array([0, 0, Dc]) if wrap[n_] else 0) - adv[i_]
            vol = [(s1 + m_) % N for m_ in range(N - best_l)]
            L = len(vol)
            for m_, i_ in enumerate(vol):
                x = (m_ + 1) / (L + 1)
                w = smooth(0.0, 1.0, x)
                res[i_] = cible_src[c][i_] + (1 - w) * corr_fin + w * corr_debut
                # Garde au sol en vol : talon et avant du pied au moins à 1,2 cm du sol (0 au
                # décollage et à l'attaque, en 30 ms) : la capture frôle le sol de quelques mm.
                ecart_t = min(m_ + 1, L - m_) / fps
                h_min = 0.012 * smooth(0.0, 0.03, ecart_t)
                q = qf[i_]
                h = min((res[i_] + q_rotate(q, TALON))[1], (res[i_] + q_rotate(q, AVANT_PIED))[1])
                if h < h_min:
                    res[i_][1] += h_min - h
            if portee:
                print(f"{c} : appui {best_l / N * 100:.0f} % du cycle (images {s0 % N}-{(s1 - 1) % N}) ; "
                      f"écart cheville verrouillée / capture : {np.linalg.norm(corr_debut) * 100:.1f} cm à l'attaque, "
                      f"{np.linalg.norm(corr_fin) * 100:.1f} cm au décollage (fondu pendant le vol)")
                rapport[c] = {"appui_pct": best_l / N * 100}
            sortie[c] = res
            appuis[c] = idx
        return sortie, appuis

    # Passe A : pieds verrouillés. Puis hauteur du bassin : pour la jambe d'appui, on
    # garde la flexion du genou de la capture (avec nos longueurs et nos pieds posés à
    # plat, la capture CMU donnerait sinon un genou trop plié à l'attaque du talon).
    cibles, appuis = verrouiller(False)
    def genou_src(c):
        u1 = seg_pos[:, b.idx(c + "Leg")] - seg_pos[:, b.idx(c + "UpLeg")]
        u2 = seg_pos[:, b.idx(c + "Foot")] - seg_pos[:, b.idx(c + "Leg")]
        return np.arccos(np.clip(np.sum(u1 * u2, 1) / np.linalg.norm(u1, axis=1) / np.linalg.norm(u2, axis=1), -1, 1))
    delta = np.full(N, np.nan)
    for c in ("Left", "Right"):
        flex = genou_src(c)
        # jambe d'appui « avant » seulement (début d'appui) : la jambe arrière, talon levé,
        # s'adapte en pivotant sur l'avant du pied (passe B).
        for i in appuis[c][: int(0.55 * len(appuis[c]))]:
            d_voulu = np.sqrt(CUISSE ** 2 + JAMBE ** 2 + 2 * CUISSE * JAMBE * np.cos(flex[i]))
            d_voulu = min(d_voulu, Lmax)
            H = hanche_art(c, i)
            A_ = cibles[c][i]
            hz = (H - A_)[[0, 2]]
            h_voulu = A_[1] + np.sqrt(max(d_voulu ** 2 - hz @ hz, 0.0))
            dlt = h_voulu - H[1]
            delta[i] = dlt if np.isnan(delta[i]) else min(delta[i], dlt)
    # images sans appui (rare) : interpolation ; puis lissage circulaire
    ok = ~np.isnan(delta)
    if ok.any():
        xs = np.arange(N)
        delta = np.interp(xs, xs[ok], delta[ok], period=N)
        # on ne fait que remonter le bassin (là où notre genou serait plus plié que celui de
        # la capture) : le redescendre recréerait le genou fléchi en milieu d'appui de la
        # capture CMU, que le verrouillage des pieds corrige justement.
        delta = lisse_periodique(np.maximum(delta, 0.0), 4.0)
        racine[:, 1] += delta
        print(f"hauteur du bassin ajustée (flexion du genou de la capture) : {delta.min() * 100:+.1f} à {delta.max() * 100:+.1f} cm")
    rapport["bassin_ajuste_cm"] = [float(delta.min() * 100), float(delta.max() * 100)]
    # Passe B : verrouillage définitif (avec pivot du pied si la jambe n'atteint pas).
    cible_chev, _ = verrouiller(True)


    # Cinématique inverse des jambes (sur place).
    # descente du bassin si une jambe ne peut pas atteindre (lissée)
    manque = np.zeros(N)
    for c in ("Left", "Right"):
        for i in range(N):
            dd = np.linalg.norm(cible_chev[c][i] - hanche_art(c, i))
            manque[i] = max(manque[i], dd - Lmax)
    if manque.max() > 0:
        manque = np.maximum(lisse_periodique(np.maximum(manque, 0) * 1.0, 6.0) * 1.5, np.maximum(manque, 0))
        racine[:, 1] -= manque
        print(f"bassin abaissé au plus de {manque.max() * 100:.2f} cm (jambe trop courte pour la cible)")
    rapport["bassin_abaisse_cm"] = float(manque.max() * 100)
    bas = np.array([0, -1.0, 0])
    for c in ("Left", "Right"):
        qth, qsh = D[c + "UpperLeg"].copy(), D[c + "LowerLeg"].copy()
        for i in range(N):
            H = hanche_art(c, i)
            Tg = cible_chev[c][i]
            genou_fk = H + q_rotate(qth[i], bas * CUISSE)
            dv = Tg - H
            dd = min(np.linalg.norm(dv), Lmax)
            dn = dv / np.linalg.norm(dv)
            # direction du pli (genou vers l'avant) : plan de la capture
            pole = genou_fk - H
            pole = pole - dn * np.dot(pole, dn)
            if np.linalg.norm(pole) < 1e-4:
                pole = q_rotate(qth[i], np.array([0, 0, 1.0]))
                pole = pole - dn * np.dot(pole, dn)
            pole /= np.linalg.norm(pole)
            ca = (CUISSE ** 2 + dd ** 2 - JAMBE ** 2) / (2 * CUISSE * dd)
            ang = np.arccos(np.clip(ca, -1, 1))
            genou = H + CUISSE * (np.cos(ang) * dn + np.sin(ang) * pole)
            chev_ = H + dd * dn
            d_th = q_rotate(qth[i], bas)
            qth[i] = q_mul(q_between(d_th, genou - H), qth[i])
            d_sh = q_rotate(qsh[i], bas)
            qsh[i] = q_mul(q_between(d_sh, chev_ - genou), qsh[i])
        D[c + "UpperLeg"], D[c + "LowerLeg"] = qth, qsh

    # Bras : nos épaules sont plus étroites que celles de la source (0,25 m entre les
    # articulations, contre ~0,40 m pour la source mise à l'échelle). À direction de bras
    # égale, nos mains passeraient devant le bassin. On garde l'écart latéral réel du
    # poignet par rapport au milieu des épaules (repère du buste) : le bras entier pivote
    # autour de l'épaule (coude et poignet inchangés).
    def pos_globales(i):
        g = {}
        for nom in NOMS:
            p = PARENT[nom]
            if p is None:
                g[nom] = racine[i]
            else:
                g[nom] = g[p] + q_rotate(D[p][i], REPOS[nom] - REPOS[p])
        return g
    sp_mid = 0.5 * (seg_pos[:, b.idx("LeftArm")] + seg_pos[:, b.idx("RightArm")])
    for c in ("Left", "Right"):
        w_src = k * (seg_pos[:, b.idx(c + "Hand")] - sp_mid)        # poignet / milieu des épaules
        for i in range(N):
            g = pos_globales(i)
            lat = q_rotate(D["UpperChest"][i], np.array([1.0, 0, 0]))
            mid = 0.5 * (g["LeftUpperArm"] + g["RightUpperArm"])
            epaule, poignet = g[c + "UpperArm"], g[c + "Hand"]
            ecart_src = np.dot(w_src[i], lat)
            voulu = poignet + lat * (ecart_src - np.dot(poignet - mid, lat))
            # même distance épaule-poignet (le coude ne bouge pas)
            voulu = epaule + (voulu - epaule) / np.linalg.norm(voulu - epaule) * np.linalg.norm(poignet - epaule)
            rq = q_between(poignet - epaule, voulu - epaule)
            for os_ in ("UpperArm", "LowerArm", "Hand"):
                D[c + os_][i] = q_mul(rq, D[c + os_][i])

    # Orteils : le bout ne passe jamais sous le sol (à la poussée, les orteils se plient).
    def pos_globales(i):
        g = {}
        for nom in NOMS:
            p = PARENT[nom]
            if p is None:
                g[nom] = racine[i]
            else:
                g[nom] = g[p] + q_rotate(D[p][i], REPOS[nom] - REPOS[p])
        return g
    for c in ("Left", "Right"):
        qt = D[c + "Toes"]
        for i in range(N):
            g = pos_globales(i)
            base = g[c + "Toes"]
            bout = base + q_rotate(qt[i], BOUT_ORTEILS)
            if bout[1] < 0.0:
                # rotation (la plus petite) autour de l'axe latéral du pied qui remonte le bout au sol
                lat = q_rotate(D[c + "Foot"][i], np.array([1.0, 0, 0]))
                r0 = bout - base
                meilleur = None
                for sg in (1.0, -1.0):
                    hy = lambda th: base[1] + q_rotate(q_axis_angle(lat, sg * th), r0)[1]
                    if hy(1.5) < 0:
                        continue
                    lo_, hi_ = 0.0, 1.5
                    for _ in range(40):
                        mid = 0.5 * (lo_ + hi_)
                        lo_, hi_ = (mid, hi_) if hy(mid) < 0 else (lo_, mid)
                    if meilleur is None or hi_ < meilleur[0]:
                        meilleur = (hi_, sg)
                if meilleur is not None:
                    qt[i] = q_mul(q_axis_angle(lat, meilleur[1] * meilleur[0]), qt[i])
        D[c + "Toes"] = qt

    # Contrôles : genou, contact au sol, garde des orteils.
    def pos_globales(i):
        g = {}
        for nom in NOMS:
            p = PARENT[nom]
            if p is None:
                g[nom] = racine[i]
            else:
                g[nom] = g[p] + q_rotate(D[p][i], REPOS[nom] - REPOS[p])
        return g
    mins = {"talon": 9.0, "avant": 9.0, "orteils": 9.0}
    genou_min = 180.0
    for i in range(N):
        g = pos_globales(i)
        for c in ("Left", "Right"):
            an = g[c + "Foot"]
            h_t = (an + q_rotate(D[c + "Foot"][i], TALON))[1]
            mins["talon"] = min(mins["talon"], h_t)
            mins["avant"] = min(mins["avant"], (an + q_rotate(D[c + "Foot"][i], AVANT_PIED))[1])
            mins["orteils"] = min(mins["orteils"], (g[c + "Toes"] + q_rotate(D[c + "Toes"][i], BOUT_ORTEILS))[1])
            u1 = g[c + "LowerLeg"] - g[c + "UpperLeg"]
            u2 = g[c + "Foot"] - g[c + "LowerLeg"]
            genou_min = min(genou_min, np.degrees(np.arccos(np.clip(np.dot(u1, u2) / np.linalg.norm(u1) / np.linalg.norm(u2), -1, 1))))
    # Contrôle du glissement (même mesure que tests/scenarios/gait_diag.gd) : un point du
    # pied à moins de 5 mm du sol ne doit pas bouger dans le repère du sol.
    glis = 0.0
    for c in ("Left", "Right"):
        for nom_pt, loc_p in (("talon", TALON), ("avant", AVANT_PIED)):
            pts = []
            for i in range(N):
                g = pos_globales(i)
                pt = g[c + "Foot"] + q_rotate(D[c + "Foot"][i], loc_p)
                pts.append(pt + adv[i])
            pts = np.array(pts)
            on = pts[:, 1] < 0.005
            if on.all() or not on.any():
                continue
            st = int(np.argmin(on))
            kk = 0
            while kk < N:
                i0 = (st + kk) % N
                if not on[i0]:
                    kk += 1
                    continue
                zs = []
                while kk < N and on[(st + kk) % N]:
                    ii = (st + kk) % N
                    zs.append(pts[ii, 2] + (Dc if ii < i0 else 0))
                    kk += 1
                if len(zs) >= 3:
                    dev = max(zs) - min(zs)
                    glis = max(glis, dev)
                    if dev > 0.01:
                        print(f"  glissement {c} {nom_pt} : {len(zs)} images, {dev * 100:.2f} cm (début {i0})")
    print(f"glissement max d'un point du pied au sol : {glis * 100:.2f} cm")
    # Mesures biomécaniques (mêmes définitions que gait_diag.gd, jambe et bras gauches).
    sag = lambda v: np.degrees(np.arctan2(v[2], -v[1]))
    m = {"hanche": [], "genou": [], "bras": [], "coude": [], "bassin": []}
    for i in range(N):
        g = pos_globales(i)
        th, sh = g["LeftLowerLeg"] - g["LeftUpperLeg"], g["LeftFoot"] - g["LeftLowerLeg"]
        ua, fa = g["LeftLowerArm"] - g["LeftUpperArm"], g["LeftHand"] - g["LeftLowerArm"]
        ang = lambda a_, b_: np.degrees(np.arccos(np.clip(np.dot(a_, b_) / np.linalg.norm(a_) / np.linalg.norm(b_), -1, 1)))
        m["hanche"].append(sag(th)); m["genou"].append(ang(th, sh)); m["bras"].append(sag(ua)); m["coude"].append(ang(ua, fa))
        m["bassin"].append(g["Hips"][1])
    print("mesures : hanche %.0f..%.0f°, genou %.0f..%.0f°, bras %.0f..%.0f°, coude %.0f..%.0f°, bassin %.1f cm"
          % (min(m["hanche"]), max(m["hanche"]), min(m["genou"]), max(m["genou"]), min(m["bras"]), max(m["bras"]),
             min(m["coude"]), max(m["coude"]), (max(m["bassin"]) - min(m["bassin"])) * 100))
    for kk in m:
        rapport[kk] = [float(min(m[kk])), float(max(m[kk]))]
    rapport["glissement_cm"] = glis * 100
    print("hauteur minimale (m) : talon %.3f, avant du pied %.3f, bout des orteils %.3f ; flexion du genou min %.1f°"
          % (mins["talon"], mins["avant"], mins["orteils"], genou_min))
    rapport.update({"min_talon": mins["talon"], "min_avant": mins["avant"], "min_orteils": mins["orteils"], "genou_min": genou_min})

    if a.poses:
        np.save(a.poses, np.array([[pos_globales(i)[n] + adv[i] for n in NOMS] for i in range(N)]))

    # 7. Rééchantillonnage à FPS_SORTIE (bouclé) et écriture du GLB.
    n_out = int(round(T * FPS_SORTIE))
    temps = np.arange(n_out + 1) * (T / n_out)
    src_i = temps * fps                                  # index fractionnaire dans [0, N]
    i0 = np.minimum(np.floor(src_i).astype(int), N - 1)
    i1 = (i0 + 1) % N
    fr = (src_i - i0)[:, None]

    def interp_q(q):
        a_, b_ = q[i0], q[i1]
        b_ = np.where(np.sum(a_ * b_, -1, keepdims=True) < 0, -b_, b_)
        r = a_ * (1 - fr) + b_ * fr
        return r / np.linalg.norm(r, axis=-1, keepdims=True)
    # bassin : sur place + avance (le clip avance réellement de v_cible)
    rac_w = racine + adv
    rac_w_ext = np.vstack([rac_w, rac_w[:1] + [0, 0, Dc]])
    rac_out = rac_w_ext[i0] * (1 - fr) + rac_w_ext[i0 + 1] * fr
    rot_out = {}
    for nom in NOMS:
        p = PARENT[nom]
        loc = D[nom] if p is None else q_mul(q_inv(D[p]), D[nom])
        rot_out[nom] = q_continu(interp_q(q_continu(loc)))
    ecrire_glb(a.glb, temps, rot_out, rac_out)
    dist = rac_out[-1, 2] - rac_out[0, 2]
    print(f"GLB écrit : {a.glb} — durée {temps[-1]:.4f} s, {n_out + 1} images ; le bassin avance de "
          f"{dist:.4f} m -> vitesse {dist / temps[-1]:.4f} m/s (GAIT_SPEED[\"walk\"])")
    rapport["duree"] = float(temps[-1])
    rapport["distance"] = float(dist)
    rapport["vitesse"] = float(dist / temps[-1])
    if a.rapport:
        json.dump(rapport, open(a.rapport, "w"), indent=1, default=float)


def ecrire_glb(chemin, temps, rot_out, rac_out):
    """GLB minimal : squelette (repos = nos directions, rotations identité), un triangle
    lié au bassin (Godot ne crée un Skeleton3D que pour un maillage « skinné »), animation."""
    buf = bytearray()
    vues, accs = [], []

    def ajoute(arr, comp, typ, cible=None, minmax=False):
        arr = np.ascontiguousarray(arr)
        while len(buf) % 4:
            buf.append(0)
        off = len(buf)
        buf.extend(arr.tobytes())
        vue = {"buffer": 0, "byteOffset": off, "byteLength": arr.nbytes}
        if cible:
            vue["target"] = cible
        vues.append(vue)
        acc = {"bufferView": len(vues) - 1, "componentType": comp, "count": int(arr.shape[0]), "type": typ}
        if minmax:
            acc["min"] = arr.min(0).tolist() if arr.ndim > 1 else [float(arr.min())]
            acc["max"] = arr.max(0).tolist() if arr.ndim > 1 else [float(arr.max())]
        accs.append(acc)
        return len(accs) - 1

    nodes = [{"name": "Armature", "children": [1]}]
    idx = {}
    for i, nom in enumerate(NOMS):
        idx[nom] = i + 1
    for nom in NOMS:
        p = PARENT[nom]
        tr = REPOS[nom] - (REPOS[p] if p else 0)
        n = {"name": nom, "translation": [float(x) for x in tr]}
        enf = [idx[e] for e in NOMS if PARENT[e] == nom]
        if enf:
            n["children"] = enf
        nodes.append(n)
    # maillage : un petit triangle lié au bassin
    pos = np.array([[0, 0.93, 0.0], [0.01, 0.93, 0.0], [0, 0.94, 0.0]], np.float32)
    a_pos = ajoute(pos, 5126, "VEC3", 34962, True)
    a_j = ajoute(np.zeros((3, 4), np.uint16), 5123, "VEC4", 34962)
    a_w = ajoute(np.tile(np.array([1, 0, 0, 0], np.float32), (3, 1)), 5126, "VEC4", 34962)
    a_i = ajoute(np.array([0, 1, 2], np.uint16), 5123, "SCALAR", 34963)
    ibm = np.zeros((len(NOMS), 16), np.float32)
    for i, nom in enumerate(NOMS):
        m = np.eye(4)
        m[:3, 3] = -REPOS[nom]
        ibm[i] = m.T.ravel()          # glTF : ordre colonne
    a_ibm = ajoute(ibm, 5126, "MAT4")
    nodes.append({"name": "Corps", "mesh": 0, "skin": 0})
    nodes[0]["children"].append(len(nodes) - 1)
    # animation
    a_t = ajoute(temps.astype(np.float32), 5126, "SCALAR", None, True)
    samplers, channels = [], []
    for nom in NOMS:
        q = rot_out[nom][:, [1, 2, 3, 0]].astype(np.float32)   # glTF : x, y, z, w
        samplers.append({"input": a_t, "output": ajoute(q, 5126, "VEC4"), "interpolation": "LINEAR"})
        channels.append({"sampler": len(samplers) - 1, "target": {"node": idx[nom], "path": "rotation"}})
    samplers.append({"input": a_t, "output": ajoute(rac_out.astype(np.float32), 5126, "VEC3"), "interpolation": "LINEAR"})
    channels.append({"sampler": len(samplers) - 1, "target": {"node": idx["Hips"], "path": "translation"}})
    gltf = {
        "asset": {"version": "2.0", "generator": "Magic Emperor tools/anim/bvh_vers_glb.py"},
        "scene": 0, "scenes": [{"nodes": [0]}], "nodes": nodes,
        "meshes": [{"primitives": [{"attributes": {"POSITION": a_pos, "JOINTS_0": a_j, "WEIGHTS_0": a_w}, "indices": a_i}]}],
        "skins": [{"joints": [idx[n] for n in NOMS], "inverseBindMatrices": a_ibm, "skeleton": idx["Hips"]}],
        "animations": [{"name": "marche_cmu", "samplers": samplers, "channels": channels}],
        "buffers": [{"byteLength": 0}], "bufferViews": vues, "accessors": accs,
    }
    while len(buf) % 4:
        buf.append(0)
    gltf["buffers"][0]["byteLength"] = len(buf)
    js = json.dumps(gltf, separators=(",", ":")).encode()
    while len(js) % 4:
        js += b" "
    total = 12 + 8 + len(js) + 8 + len(buf)
    with open(chemin, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A))
        f.write(js)
        f.write(struct.pack("<II", len(buf), 0x004E4942))
        f.write(buf)


if __name__ == "__main__":
    sys.exit(main())
