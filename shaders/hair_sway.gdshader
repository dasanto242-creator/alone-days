// Cabelo comprido que balança: vento (direção/força do WorldTime) e um leve balanço contínuo.
// Só a parte abaixo da altura das orelhas mexe (a raiz fica presa na cabeça).
shader_type spatial;
render_mode cull_back;

uniform vec4 albedo_color : source_color = vec4(0.3, 0.2, 0.12, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform bool use_tex = false;
uniform float roughness = 0.65;
uniform float crown_y = 1.68;
uniform float phase = 0.0;
global uniform vec3 wind_dir;
global uniform float wind_strength;

void vertex() {
	float w = clamp((crown_y - 0.14 - VERTEX.y) / 0.45, 0.0, 1.0);
	w *= w;
	vec3 wind_m = (inverse(MODEL_MATRIX) * vec4(wind_dir, 0.0)).xyz;
	float t = TIME * (1.6 + wind_strength * 2.5) + phase;
	float gust = 0.55 + 0.45 * sin(t) * sin(t * 0.37 + 1.3);
	vec3 push = normalize(wind_m + vec3(0.0001)) * wind_strength * 0.09 * gust;
	vec3 idle = vec3(sin(t * 1.3 + VERTEX.y * 7.0), 0.0, cos(t * 0.9 + VERTEX.x * 5.0)) * 0.006;
	VERTEX += (push + idle) * w;
}

void fragment() {
	vec3 c = albedo_color.rgb;
	if (use_tex) {
		c *= texture(albedo_tex, UV).rgb;
	}
	ALBEDO = c;
	ROUGHNESS = roughness;
}
