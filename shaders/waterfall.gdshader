shader_type spatial;
// Cachoeira: lâmina d'água caindo rápido (espuma e listras que descem), mais branca embaixo,
// bordas que se desfazem e um brilho úmido. UV.y = 0 no alto, 1 no pé.
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;

uniform sampler2D foam_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 water_color : source_color = vec3(0.32, 0.45, 0.46);
uniform vec3 foam_color : source_color = vec3(0.92, 0.95, 0.96);
uniform float speed = 1.6;

void fragment() {
	vec2 uv = UV;
	float f1 = texture(foam_tex, vec2(uv.x * 1.2, uv.y * 2.0 - TIME * speed)).r;
	float f2 = texture(foam_tex, vec2(uv.x * 2.7 + 0.3, uv.y * 4.0 - TIME * speed * 1.4)).r;
	float streak = texture(foam_tex, vec2(uv.x * 3.5, uv.y * 0.35 - TIME * speed * 0.6)).r;
	float foam = clamp(f1 * 0.6 + f2 * 0.5 + streak * 0.3 + uv.y * 0.35, 0.0, 1.0);
	foam = smoothstep(0.25, 0.85, foam);
	float edge = smoothstep(0.0, 0.14, uv.x) * smoothstep(1.0, 0.86, uv.x);
	float rag = texture(foam_tex, vec2(uv.x * 3.0, uv.y * 1.5 - TIME * speed)).r;
	edge *= smoothstep(0.15, 0.5, rag + edge * 0.6);
	vec3 n = texture(normal_tex, vec2(uv.x * 2.0, uv.y * 3.0 - TIME * speed)).rgb * 2.0 - 1.0;
	NORMAL_MAP = n * 0.5 + 0.5;
	ALBEDO = mix(water_color, foam_color, foam);
	ALPHA = clamp((0.55 + foam * 0.45) * edge, 0.0, 0.95);
	ROUGHNESS = mix(0.1, 0.5, foam);
}
