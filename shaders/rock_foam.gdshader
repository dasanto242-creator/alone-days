shader_type spatial;
// Espuma em volta das pedras dentro do rio: anel colado na pedra e um rastro que a correnteza
// arrasta rio abaixo (eixo +X do quadrado = rio abaixo). Bolhas que andam e somem.
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;

uniform sampler2D foam_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 foam_color : source_color = vec3(0.86, 0.9, 0.9);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;           // -1..1 (x = rio abaixo)
	vec2 q = vec2((p.x + 0.35) * 1.4, p.y);
	float r = length(vec2(q.x * (q.x < 0.0 ? 1.0 : 0.45), q.y));
	float ring = smoothstep(0.55, 0.32, r) * smoothstep(0.08, 0.26, r);
	float tail = smoothstep(-0.1, 0.4, q.x) * smoothstep(0.5, 0.05, abs(q.y) - q.x * 0.15) * smoothstep(1.0, 0.4, p.x);
	float f = texture(foam_tex, wpos.xz * 0.6 + vec2(-TIME * 0.5, 0.0)).r;
	float f2 = texture(foam_tex, wpos.xz * 1.3 + vec2(-TIME * 0.8, 0.2)).r;
	float m = max(ring * (0.5 + 0.5 * f), tail * f * f2 * 1.6);
	float edge = smoothstep(1.0, 0.75, max(abs(p.x), abs(p.y)));
	ALBEDO = foam_color;
	ALPHA = clamp(m * edge, 0.0, 0.9);
	ROUGHNESS = 0.7;
}
