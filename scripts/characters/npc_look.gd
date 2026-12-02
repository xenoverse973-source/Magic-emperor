extends RefCounted
## Apparence des PNJ : un seul modèle (et une seule texture) décliné en variantes
## de couleurs, sans texture supplémentaire en mémoire.
##   - Le shader remplace deux familles de teintes de la texture d'origine :
##     « accent » (rouges saturés : écharpes, galons) et « tenue » (bleu nuit :
##     robe, pantalon). Peau, cuir et métal ne bougent pas.
##   - Humidité (pluie) : la tenue fonce et brille, comme le joueur.
## Une variante = { "accent": [teinte 0..1, saturation ×, luminosité ×],
##                  "tenue":  [teinte, saturation ×, luminosité ×] }
## Teinte -1 : garder la teinte d'origine (seules saturation et luminosité changent).

const CODE := """
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic;
uniform bool has_normal = false;
uniform bool has_orm = false;
uniform vec3 accent = vec3(-1.0, 1.0, 1.0);
uniform vec3 outfit = vec3(-1.0, 1.0, 1.0);
uniform float wetness = 0.0;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}
vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}
vec3 swap(vec3 hsv, vec3 to) {
	return vec3(to.x < 0.0 ? hsv.x : to.x, clamp(hsv.y * to.y, 0.0, 1.0), clamp(hsv.z * to.z, 0.0, 1.0));
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	vec3 hsv = rgb2hsv(c);
	// Rouges saturés (pas la peau : plus claire et plus orangée).
	float dr = min(hsv.x, 1.0 - hsv.x);
	float w_acc = (1.0 - smoothstep(0.025, 0.05, dr)) * smoothstep(0.38, 0.5, hsv.y) * (1.0 - smoothstep(0.6, 0.75, hsv.z));
	// Bleu nuit de la tenue.
	float w_out = smoothstep(0.52, 0.57, hsv.x) * (1.0 - smoothstep(0.76, 0.81, hsv.x)) * smoothstep(0.06, 0.14, hsv.y);
	vec3 col = c;
	col = mix(col, hsv2rgb(swap(hsv, accent)), w_acc);
	col = mix(col, hsv2rgb(swap(hsv, outfit)), w_out);
	float rough = 0.85;
	float metal = 0.0;
	if (has_orm) {
		vec3 orm = texture(orm_tex, UV).rgb;
		rough = orm.g;
		metal = orm.b;
	}
	ALBEDO = col * mix(1.0, 0.7, wetness);
	ROUGHNESS = mix(rough, min(rough, 0.48), wetness);
	METALLIC = metal;
	SPECULAR = mix(0.5, 0.62, wetness);
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
}
"""

static var _shader: Shader

## Applique la variante `v` (Dictionary, voir plus haut) à tous les maillages de `root`.
static func apply(root: Node, v: Dictionary) -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var src = mi.get_active_material(si)
			if not (src is StandardMaterial3D) or src.albedo_texture == null:
				continue
			var m := ShaderMaterial.new()
			m.shader = _shader
			m.set_meta("npc_look", true)
			m.set_shader_parameter("albedo_tex", src.albedo_texture)
			if src.normal_enabled and src.normal_texture:
				m.set_shader_parameter("normal_tex", src.normal_texture)
				m.set_shader_parameter("has_normal", true)
			var orm = src.roughness_texture if src.roughness_texture else src.metallic_texture
			if orm:
				m.set_shader_parameter("orm_tex", orm)
				m.set_shader_parameter("has_orm", true)
			var a: Array = v.get("accent", [-1.0, 1.0, 1.0])
			var o: Array = v.get("tenue", [-1.0, 1.0, 1.0])
			m.set_shader_parameter("accent", Vector3(a[0], a[1], a[2]))
			m.set_shader_parameter("outfit", Vector3(o[0], o[1], o[2]))
			mi.set_surface_override_material(si, m)
