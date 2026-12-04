// Mechas do cabelo do protagonista: cartões com fios (recorte por transparência), dos dois
// lados, brilho "de cabelo" (anisotrópico, ao longo do fio) e luz atravessando as pontas.
// As pontas balançam com o vento e ficam para trás quando o personagem corre (motion).
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float alpha_cut = 0.38;
uniform float phase = 0.0;
// movimento do personagem no espaço do modelo (m/s): as pontas ficam para trás
uniform vec3 motion = vec3(0.0);
global uniform vec3 wind_dir;
global uniform float wind_strength;
// molhado (chuva): escurece e gruda (menos balanço) — o BodyCondition manda
uniform float wet = 0.0;

void vertex() {
	float tip = 1.0 - UV.y;            // 0 na raiz, 1 na ponta
	float w = tip * tip * (1.0 - wet * 0.7);
	vec3 wind_m = (inverse(MODEL_MATRIX) * vec4(wind_dir, 0.0)).xyz;
	float t = TIME * (1.8 + wind_strength * 3.0) + phase + VERTEX.x * 9.0 + VERTEX.z * 7.0;
	float gust = 0.55 + 0.45 * sin(t) * sin(t * 0.41 + 1.7);
	vec3 push = normalize(wind_m + vec3(0.0001)) * wind_strength * 0.03 * gust;
	vec3 idle = vec3(sin(t * 1.7), 0.0, cos(t * 1.3)) * 0.0025;
	vec3 drag = -clamp(motion, vec3(-6.0), vec3(6.0)) * 0.004;
	VERTEX += (push + idle + drag) * w;
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = c.rgb * tint.rgb * (1.0 - wet * 0.35);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = mix(0.62, 0.38, wet);
	SPECULAR = 0.28;
	BACKLIGHT = c.rgb * 0.3;
}
