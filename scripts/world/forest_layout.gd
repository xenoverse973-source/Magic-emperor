extends RefCounted
## Plan de la FORÊT au sud-ouest de la ville : données partagées entre le relief
## (world.gd) et la végétation / le décor (forest.gd). Coordonnées (x, z) en mètres,
## nord = -Z. La porte sud de la ville est en (0, 240).
##
##   - Forêt d'environ 2 km de large, centrée au sud-ouest ; sa lisière la plus
##     proche est à ~200 m de la porte sud. Le lac et la fin de la rivière en
##     forment la lisière nord.
##   - FALAISE DU PANORAMA : plateau boisé de ~85 m, face abrupte tournée vers la
##     ville ; on y monte par sa pente arrière (sentier en lacets) ou en escaladant.
##     Belvédère au bord, d'où l'on voit la ville, la rivière et le lac.
##   - Un ruisseau naît sur le plateau, tombe en cascade du haut de la falaise puis
##     serpente jusqu'au lac.
##   - Pitons rocheux, clairières (bûcheron, autel, étang), sentiers.

const C := Vector2(-850, 1080)        # centre de la forêt
const R := 1000.0                     # rayon moyen

# --- Falaise / plateau ------------------------------------------------------------
const CLIFF_P := Vector2(-760, 860)   # milieu du rebord de la falaise
const CLIFF_H := 85.0                 # hauteur du plateau au-dessus du sol de la forêt
const TOP_DEPTH := 180.0              # profondeur du plateau sommital (derrière le rebord)
const RAMP_END := 760.0               # la pente arrière rejoint le sol à cette distance du rebord
const FACE := 12.0                    # largeur de la face abrupte
const HALF_W_TOP := 230.0             # demi-largeur du plateau
const HALF_W_RAMP := 150.0            # demi-largeur au pied de la pente arrière
const SIDE := 45.0                    # largeur des flancs rocheux

## Direction vers laquelle regarde la falaise (vers la ville) et direction latérale.
static func cliff_dir() -> Vector2:
	return (-CLIFF_P).normalized()

static func cliff_side() -> Vector2:
	var d := cliff_dir()
	return Vector2(-d.y, d.x)

## Point exprimé dans le repère de la falaise : u = vers la ville (0 = rebord),
## v = latéral.
static func cliff_point(u: float, v: float) -> Vector2:
	return CLIFF_P + cliff_dir() * u + cliff_side() * v

## Hauteur ajoutée par le plateau (0..CLIFF_H). jitter : bruit qui rend le rebord organique.
static func plateau(x: float, z: float, jitter := 0.0) -> float:
	var q := Vector2(x, z) - CLIFF_P
	var vs := q.dot(cliff_side())
	var v := absf(vs)
	# Rebord ondulé (avancées et criques rocheuses) plutôt qu'une ligne droite.
	var u := q.dot(cliff_dir()) + jitter - edge_u(vs)
	if v > HALF_W_TOP - 60.0:
		u += (v - HALF_W_TOP + 60.0) * 0.45      # coins arrondis
	var hu := 0.0
	if u > 0.0:
		hu = 1.0 - clampf(u / FACE, 0.0, 1.0)   # face droite (pas de pied en pente douce)
	elif u > -TOP_DEPTH:
		hu = 1.0
	else:
		hu = clampf((u + RAMP_END) / (RAMP_END - TOP_DEPTH), 0.0, 1.0)
		hu = hu * hu * (3.0 - 2.0 * hu) * 0.25 + hu * 0.75
	if hu <= 0.0:
		return 0.0
	var w := lerpf(HALF_W_RAMP, HALF_W_TOP, clampf((u + RAMP_END) / (RAMP_END - TOP_DEPTH), 0.0, 1.0))
	w += 30.0 * sin(u * 0.013 + (1.0 if vs > 0.0 else 4.0)) + 14.0 * sin(u * 0.037)
	var lat := 1.0 - clampf((v + jitter * 0.6 - w) / SIDE, 0.0, 1.0)
	return CLIFF_H * hu * lat

## Avancée du rebord (u) à la position latérale v : le rebord n'est pas droit.
static func edge_u(v: float) -> float:
	return 16.0 * sin(v * 0.021 + 0.7) + 8.0 * sin(v * 0.057 + 2.0)

## Belvédère au bord de la falaise.
static func viewpoint() -> Vector2:
	return cliff_point(edge_u(0.0) - 14.0, 0.0)

# --- Pitons rocheux : [centre, rayon, hauteur] -------------------------------------
const PILLARS := [
	[Vector2(-1350, 700), 28.0, 110.0],
	[Vector2(-1460, 1160), 34.0, 135.0],
	[Vector2(-1650, 1460), 40.0, 160.0],
	[Vector2(-1150, 1760), 30.0, 120.0],
	[Vector2(-560, 1860), 26.0, 95.0],
	[Vector2(-300, 1380), 22.0, 70.0],
	[Vector2(-1250, 380), 24.0, 80.0],
]

static func pillars(x: float, z: float) -> float:
	var h := 0.0
	for p in PILLARS:
		var d := Vector2(x, z).distance_to(p[0])
		var r: float = p[1]
		if d < r * 1.6:
			r *= 1.0 + 0.18 * sin(atan2(z - p[0].y, x - p[0].x) * 3.0 + p[2])
			h = maxf(h, p[2] * (1.0 - clampf((d - r * 0.78) / (r * 0.22), 0.0, 1.0)) + p[2] * 0.12 * (1.0 - smoothstep(r, r * 1.6, d)))
	return h

# --- Ruisseau ---------------------------------------------------------------------
## Sur le plateau : de la source au rebord (la cascade tombe ensuite dans le bassin).
static func brook_top() -> Array:
	var e := edge_u(60.0)
	return [cliff_point(-165.0, 95.0), cliff_point(-120.0, 70.0), cliff_point(-60.0, 66.0), cliff_point(e - 1.5, 60.0)]

const POOL_U := 30.0
const POOL_R := 16.0
static func pool() -> Vector2:
	return cliff_point(edge_u(60.0) + POOL_U, 60.0)

## Du bassin au pied de la cascade jusqu'au lac.
static func creek() -> Array:
	return [pool(), Vector2(-630, 845), Vector2(-565, 790), Vector2(-520, 722), Vector2(-468, 652),
		Vector2(-418, 592), Vector2(-372, 528)]

const CREEK_HW := 3.5
const BROOK_HW := 2.2

# --- Clairières : [id, centre, rayon] ------------------------------------------------
const CLEARINGS := [
	["clairiere_bucheron", Vector2(-430, 770), 30.0],
	["clairiere_autel", Vector2(-1400, 1060), 36.0],
	["clairiere_etang", Vector2(-820, 1770), 34.0],
]
const ETANG_R := 14.0   # petit étang au milieu de la clairière de l'étang

# --- Sentiers : [points de contrôle, largeur] -----------------------------------------
static func trails() -> Array:
	var main := [
		Vector2(-275, 425), Vector2(-248, 500), Vector2(-282, 590), Vector2(-360, 690), Vector2(-430, 770),
		Vector2(-520, 860), Vector2(-605, 925),
		cliff_point(40.0, 300.0), cliff_point(-150.0, 345.0), cliff_point(-330.0, 345.0), cliff_point(-520.0, 330.0),
		cliff_point(-690.0, 250.0), cliff_point(-800.0, 120.0),
		cliff_point(-640.0, 20.0), cliff_point(-480.0, -30.0), cliff_point(-330.0, 25.0),
		cliff_point(-200.0, 0.0), cliff_point(-90.0, -10.0), viewpoint(),
	]
	var west := [cliff_point(-800.0, 120.0), cliff_point(-850.0, -40.0), Vector2(-1330, 1340), Vector2(-1395, 1200), Vector2(-1400, 1060)]
	var south := [cliff_point(-520.0, 330.0), Vector2(-890, 1640), Vector2(-850, 1710), Vector2(-820, 1770)]
	var lake := [Vector2(-282, 590), Vector2(-330, 575)]
	return [[main, 3.2], [west, 2.6], [south, 2.6], [lake, 2.2]]

# --- Masque de la forêt -----------------------------------------------------------------
## 1 au cœur de la forêt, 0 hors forêt. jitter : bruit (~-1..1) qui découpe la lisière.
static func mask(x: float, z: float, jitter := 0.0) -> float:
	var q := Vector2(x, z) - C
	var a := q.angle()
	# Lisière irrégulière : grands lobes + bruit.
	var rr := R * (1.0 + 0.10 * sin(3.0 * a + 1.3) + 0.06 * sin(5.0 * a + 0.4) + 0.04 * sin(9.0 * a + 2.0))
	var d := q.length() + jitter * 110.0
	var m := 1.0 - smoothstep(rr - 160.0, rr + 60.0, d)
	# Pas d'arbres à moins de ~200 m de la porte sud.
	return m * smoothstep(195.0, 260.0, Vector2(x, z).distance_to(GATE))

const GATE := Vector2(0, 240)

## Masque élargi pour le relief : les montagnes autour de la forêt montent
## progressivement au lieu de former un rempart.
static func relief_mask(x: float, z: float, jitter := 0.0) -> float:
	var q := Vector2(x, z) - C
	var a := q.angle()
	var rr := R * (1.0 + 0.10 * sin(3.0 * a + 1.3) + 0.06 * sin(5.0 * a + 0.4) + 0.04 * sin(9.0 * a + 2.0))
	var d := q.length() + jitter * 110.0
	return 1.0 - smoothstep(rr - 80.0, rr + 520.0, d)
