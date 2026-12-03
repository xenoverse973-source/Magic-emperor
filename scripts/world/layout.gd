extends RefCounted
## Plan de la ville et de ses abords : données PARTAGÉES entre le monde
## (terrain, eau) et la ville (bâtiments, PNJ). Coordonnées (x, z) en mètres.
## Nord = -Z. La porte principale est au sud (z = +240).
##
## Organisation (d'après la carte de référence) :
##   Ville basse (y = 0)  : quartier populaire — Place de la Fontaine au centre,
##     marché le long de l'avenue et autour de la place, boutiques (forgeron,
##     alchimiste, soigneur, commerce général), auberges et taverne, artisans à
##     l'ouest (forges, moulin à eau), champs au nord-ouest, maisons à l'est.
##     Un canal traverse la ville (ponts rouges), alimenté par une cascade au
##     nord-ouest et rejoignant la rivière à l'est.
##   Partie haute (y = 10) : nobles, jardins, belvédères ; à l'est le
##     PAVILLON DU DRAGON de la famille Long (Long Jiu), la plus puissante.
##   Sommet (y = 24)       : DOMAINE DES CAI, qui domine la ville.

const LOWER_Y := 0.0
const UPPER_Y := 10.0
const SUMMIT_Y := 24.0
const CITY_RADIUS := 262.0     # aplanissement du terrain (rayon approximatif)
const GATE_Z := 240.0
const FOUNTAIN := Vector3(0, 0, 40)
const PLAZA_R := 30.0

const WALL := [
	Vector2(10, 240), Vector2(120, 232), Vector2(205, 190), Vector2(238, 110), Vector2(242, 0),
	Vector2(236, -110), Vector2(200, -200), Vector2(110, -240), Vector2(-110, -240), Vector2(-200, -200),
	Vector2(-236, -110), Vector2(-242, 0), Vector2(-238, 110), Vector2(-205, 190), Vector2(-120, 232),
	Vector2(-10, 240),
]

## Partie haute : les 12 premiers sommets forment le rebord avant (côté ville basse).
const UPPER := [
	Vector2(-240, -40), Vector2(-180, -46), Vector2(-120, -38), Vector2(-60, -48), Vector2(-20, -54),
	Vector2(20, -54), Vector2(60, -44), Vector2(110, -36), Vector2(150, -28), Vector2(175, -20),
	Vector2(205, -34), Vector2(240, -42),
	Vector2(236, -110), Vector2(200, -200), Vector2(110, -240), Vector2(-110, -240), Vector2(-200, -200),
	Vector2(-236, -110),
]
const UPPER_FRONT_EDGES := 11

const SUMMIT := [
	Vector2(-70, -168), Vector2(-30, -170), Vector2(0, -166), Vector2(30, -170), Vector2(70, -168),
	Vector2(90, -200), Vector2(70, -234), Vector2(-70, -234), Vector2(-90, -200),
]

## Grands escaliers : [base (x, y, z), largeur, longueur, hauteur]. Montent vers -Z.
const STAIRS_UP := [Vector3(0, 0, -30), 14.0, 24.0, 10.0]
const STAIRS_SUMMIT := [Vector3(0, 10, -138), 12.0, 28.0, 14.0]

## Canal : de la cascade (nord-ouest, hors les murs) à la rivière (est).
const CANAL := [
	Vector2(-296, -68), Vector2(-265, -40), Vector2(-235, -20), Vector2(-190, -5), Vector2(-140, 15),
	Vector2(-105, 45), Vector2(-95, 90), Vector2(-80, 135), Vector2(-40, 160), Vector2(10, 165),
	Vector2(60, 155), Vector2(95, 125), Vector2(105, 80), Vector2(110, 40), Vector2(140, 20),
	Vector2(190, 15), Vector2(245, 10), Vector2(290, 6), Vector2(316, 4),
]
const CANAL_HW := 5.0
const CANAL_LEVEL := -0.8
const POOL := Vector2(-296, -68)      # bassin au pied de la cascade
const CLIFF := Vector2(-338, -110)    # falaise de la cascade

## Rivière : du nord (montagnes) vers le lac au sud-ouest, à l'est de la ville.
const RIVER := [
	Vector2(280, -820), Vector2(300, -620), Vector2(312, -420), Vector2(318, -220), Vector2(316, -20),
	Vector2(306, 150), Vector2(270, 262), Vector2(180, 322), Vector2(60, 346), Vector2(-60, 352),
	Vector2(-180, 372), Vector2(-280, 410),
]
const LAKE := Vector2(-345, 455)
const LAKE_R := 85.0

## Rues de la ville basse : [points de contrôle, largeur]. Les rues
## principales rayonnent depuis la place tous les 45°.
const STREETS := [
	[[Vector2(0, 242), Vector2(0, 200), Vector2(0, 150), Vector2(0, 100), Vector2(0, 68)], 9.0],     # 0 avenue sud
	[[Vector2(0, 12), Vector2(0, -12), Vector2(0, -29)], 9.0],                                         # 1 vers le grand escalier
	[[Vector2(28, 40), Vector2(70, 36), Vector2(120, 46), Vector2(170, 40), Vector2(232, 32)], 7.0],  # 2 grande rue est
	[[Vector2(-28, 40), Vector2(-70, 44), Vector2(-120, 36), Vector2(-170, 44), Vector2(-232, 40)], 7.0],  # 3 grande rue ouest
	[[Vector2(20, 20), Vector2(50, -6), Vector2(90, -18), Vector2(140, -16), Vector2(200, -18)], 6.0],     # 4 nord-est
	[[Vector2(-20, 20), Vector2(-50, -6), Vector2(-90, -18), Vector2(-150, -24)], 6.0],                    # 5 nord-ouest
	[[Vector2(20, 60), Vector2(50, 90), Vector2(90, 130), Vector2(130, 170), Vector2(158, 196)], 6.0],     # 6 sud-est
	[[Vector2(-20, 60), Vector2(-50, 90), Vector2(-90, 130), Vector2(-130, 170), Vector2(-158, 196)], 6.0],  # 7 sud-ouest
	[[Vector2(-196, 168), Vector2(-120, 188), Vector2(-40, 198), Vector2(0, 200), Vector2(40, 198), Vector2(120, 188), Vector2(196, 168)], 6.0],  # 8 rue des remparts
	[[Vector2(0, 118), Vector2(50, 124), Vector2(110, 110), Vector2(170, 100), Vector2(230, 106)], 5.0],   # 9
	# 10 : s'arrête sur la rue sud-ouest (7) AVANT le canal : elle le franchissait 11 m à
	# côté du pont de la rue 7 et les deux ponts s'imbriquaient. Suite à l'ouest : rue 21.
	[[Vector2(0, 118), Vector2(-50, 124), Vector2(-77.6, 117.6)], 5.0],  # 10
	[[Vector2(66, 36), Vector2(66, 80), Vector2(60, 122)], 4.0],
	[[Vector2(-66, 44), Vector2(-64, 80), Vector2(-58, 122)], 4.0],
	[[Vector2(140, -16), Vector2(150, 10), Vector2(170, 40)], 4.0],
	[[Vector2(-150, -24), Vector2(-190, -24), Vector2(-226, -30)], 4.0],
	[[Vector2(170, 100), Vector2(166, 118), Vector2(162, 136)], 4.0],                                 # ruelle de la caserne
	[[Vector2(-170, 100), Vector2(-178, 150), Vector2(-196, 168)], 4.0],
	[[Vector2(110, 110), Vector2(118, 150), Vector2(120, 188)], 4.0],
	[[Vector2(-110, 110), Vector2(-118, 150), Vector2(-120, 188)], 4.0],
	[[Vector2(90, -18), Vector2(94, 10), Vector2(98, 40)], 4.0],
	[[Vector2(-90, -18), Vector2(-94, 10), Vector2(-96, 40)], 4.0],
	# 21 : suite de la rue 10 à l'ouest du canal ; part de la rue 7 juste après son pont.
	[[Vector2(-100, 140), Vector2(-110, 110), Vector2(-170, 100), Vector2(-230, 106)], 5.0],
]

## Allées de la partie haute (y = 10).
const UPPER_LANES := [
	[[Vector2(0, -56), Vector2(0, -100), Vector2(0, -136)], 8.0],
	[[Vector2(0, -84), Vector2(-60, -86), Vector2(-120, -82), Vector2(-190, -90)], 5.0],
	[[Vector2(0, -84), Vector2(40, -86), Vector2(66, -90)], 6.0],
	[[Vector2(-10, -62), Vector2(-60, -60), Vector2(-120, -54), Vector2(-185, -58)], 4.5],
]

## Points d'accès extérieurs.
const DOCKS := Vector2(300, 90)       # quais sur la rivière, à l'est

static func smooth(ctrl: Array, spacing := 3.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in ctrl.size() - 1:
		var p0: Vector2 = ctrl[maxi(i - 1, 0)]
		var p1: Vector2 = ctrl[i]
		var p2: Vector2 = ctrl[i + 1]
		var p3: Vector2 = ctrl[mini(i + 2, ctrl.size() - 1)]
		var steps := int(p1.distance_to(p2) / spacing) + 1
		for s in steps:
			var t := float(s) / steps
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(ctrl[ctrl.size() - 1])
	return out
