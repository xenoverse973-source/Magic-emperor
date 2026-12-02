extends RefCounted
## Matériaux « météo » : toutes les surfaces opaques du monde (terrain, ville,
## forêt) utilisent ce shader.
##   - HUMIDITÉ : lue dans la carte d'humidité du monde (texture globale wet_map,
##     tenue à jour par weather.gd) : la surface fonce et devient brillante là où il
##     a plu, puis sèche peu à peu. Les parois verticales sont moins mouillées.
##   - FLAQUES : sur les surfaces planes, seulement après une forte pluie qui dure
##     (canal b de wet_map) ; elles reflètent le ciel et ondulent sous la pluie.
##   - VENT : balancement des arbres, buissons et herbes (sway, en mètres au sommet).
##   - ABRITÉ : les surfaces sous un toit (intérieurs) ne sont jamais mouillées.
##
## Uniformes globaux (project.godot, [shader_globals]) : weather_wind, weather_time,
## wet_map, wet_bounds.

static var _shaders := {}
static var _materials := {}

const CODE := """
shader_type spatial;
render_mode __MODES__;

global uniform vec4 weather_wind;      // xy : direction (x, z) ; z : force 0..1 ; w : rafale 0..1
global uniform float weather_time;
global uniform sampler2D wet_map : filter_linear, repeat_disable;   // r humidité, g pluie, b flaques
global uniform vec4 wet_bounds;        // x0, z0, 1 / largeur, 1 / profondeur
global uniform vec4 weather_sky;       // couleur du ciel (reflets dans les flaques)

uniform vec4 albedo : source_color = vec4(1.0);
uniform float base_roughness = 0.92;
uniform float sway = 0.0;              // amplitude au sommet (m) pour un vent fort
uniform float sway_height = 10.0;      // hauteur de référence du modèle (m)
uniform float sheltered = 0.0;

varying vec3 wpos;
varying vec3 wnorm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	if (sway > 0.0) {
		vec3 world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float h = clamp(VERTEX.y / sway_height, 0.0, 1.5);
		float strength = weather_wind.z;
		float phase = dot(world.xz, vec2(0.13, 0.17)) + VERTEX.y * 0.15;
		float wave = sin(weather_time * (1.1 + strength * 1.8) + phase) * 0.6 + sin(weather_time * 3.1 + phase * 1.7) * 0.4;
		float push = strength * (0.55 + 0.45 * weather_wind.w) + wave * (0.12 + strength * 0.35);
		vec2 off = weather_wind.xy * push * sway * h * h;
		// Décalage monde -> repère local (rotation + échelle uniforme des instances).
		vec3 w = vec3(off.x, 0.0, off.y);
		float s2 = max(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), 0.0001);
		VERTEX += (vec4(w, 0.0) * MODEL_MATRIX).xyz / s2;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec4 base = albedo;
	__VCOL__
	vec2 uv = (wpos.xz - wet_bounds.xy) * wet_bounds.zw;
	vec3 wm = texture(wet_map, uv).rgb * (1.0 - sheltered);
	float up = clamp(wnorm.y, 0.0, 1.0);
	float wet = wm.r * mix(0.55, 1.0, up);
	vec3 col = base.rgb * mix(1.0, 0.55, wet);
	float rough = mix(base_roughness, 0.25, wet);
	float spec = mix(0.5, 0.8, wet);
	vec3 n = NORMAL;
	__PUDDLES__
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	NORMAL = n;
}
"""

const PUDDLES := """
	if (up > 0.965 && wm.b > 0.001) {
		float nz = vnoise(wpos.xz * 0.23) * 0.6 + vnoise(wpos.xz * 0.71) * 0.4;   // flaques de 1 à 4 m
		float level = wm.b;
		float m = smoothstep(1.0 - level, 1.0 - level + 0.04, nz);
		if (m > 0.0) {
			// Ondes : un impact par cellule de 60 cm, à un instant aléatoire.
			vec2 g = wpos.xz * 1.6;
			vec2 cell = floor(g);
			vec2 fr = fract(g) - 0.5 - (vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5) * 0.5;
			float cyc = weather_time * (1.1 + hash(cell + 1.3) * 0.8) + hash(cell);
			float t = fract(cyc);
			float active = step(hash(cell + floor(cyc) * 0.37), wm.g * 0.6);   // impacts au hasard
			float d = length(fr);
			float ring = (1.0 - smoothstep(0.0, 0.05, abs(d - t * 0.4))) * (1.0 - t) * active;
			// Reflet du ciel, plus fort en vue rasante.
			float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
			vec3 pud = mix(col * 0.25 + vec3(0.03, 0.04, 0.05), weather_sky.rgb * 1.05, mix(0.35, 0.9, fres));
			col = mix(col, pud, m);
			rough = mix(rough, 0.02, m);
			spec = mix(spec, 1.0, m);
			vec3 rn = normalize(vec3(fr.x * ring * 0.9, 1.0, fr.y * ring * 0.9));
			n = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(rn, 0.0)).xyz, m));
		}
	}
"""

static func shader(vertex_color: bool, puddles: bool, cull_off: bool) -> Shader:
	var key := [vertex_color, puddles, cull_off]
	if _shaders.has(key):
		return _shaders[key]
	var code := CODE.replace("__MODES__", "cull_disabled" if cull_off else "cull_back")
	code = code.replace("__VCOL__", "base *= COLOR;" if vertex_color else "")
	code = code.replace("__PUDDLES__", PUDDLES if puddles else "")
	var sh := Shader.new()
	sh.code = code
	_shaders[key] = sh
	return sh

## Matériau météo. Options : vertex_color, puddles (défaut true), cull_off,
## roughness, sway (m), sway_height (m), sheltered.
static func material(color: Color, opts := {}) -> ShaderMaterial:
	var vc: bool = opts.get("vertex_color", false)
	var pd: bool = opts.get("puddles", true)
	var co: bool = opts.get("cull_off", false)
	var key := [color, vc, pd, co, opts.get("roughness", 0.92), opts.get("sway", 0.0), opts.get("sway_height", 10.0), opts.get("sheltered", false)]
	if _materials.has(key) and not opts.get("unique", false):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = shader(vc, pd, co)
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("base_roughness", opts.get("roughness", 0.92))
	m.set_shader_parameter("sway", opts.get("sway", 0.0))
	m.set_shader_parameter("sway_height", opts.get("sway_height", 10.0))
	m.set_shader_parameter("sheltered", 1.0 if opts.get("sheltered", false) else 0.0)
	_materials[key] = m
	return m

## Variante « abritée » (jamais mouillée) d'un matériau météo.
static func sheltered_twin(m: ShaderMaterial) -> ShaderMaterial:
	var key := ["abri", m.get_instance_id()]
	if _materials.has(key):
		return _materials[key]
	var t := m.duplicate() as ShaderMaterial
	t.set_shader_parameter("sheltered", 1.0)
	_materials[key] = t
	return t
