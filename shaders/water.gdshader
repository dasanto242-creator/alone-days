shader_type spatial;
// Água do rio: correnteza (ondas que descem o rio), reflexo do céu, cor que escurece no meio
// (mais fundo) e espuma nas margens. Sem ler a tela nem a profundidade (leve no celular).
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.05, 0.16, 0.17);
uniform vec3 shallow : source_color = vec3(0.22, 0.33, 0.27);
uniform float flow_speed = 0.35;
global uniform float gfx_detail;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(wpos.x * 0.7 + TIME * 1.3) * 0.015 + sin(wpos.z * 0.9 - TIME * 1.1) * 0.012;
}

float waves(vec2 p, float t) {
	return sin(p.x * 1.7 + t) * 0.5 + sin(p.y * 2.3 - t * 1.3 + p.x * 0.7) * 0.35
		+ sin((p.x + p.y) * 4.1 - t * 2.1) * 0.15;
}

void fragment() {
	float t = TIME * flow_speed * 6.0;
	vec2 p = vec2(UV.x * 6.0, UV.y * 3.0 - TIME * flow_speed);
	float e = 0.05;
	float h0 = waves(p * 3.0, t);
	float hx = waves((p + vec2(e, 0.0)) * 3.0, t);
	float hy = waves((p + vec2(0.0, e)) * 3.0, t);
	vec3 n = normalize(vec3((h0 - hx) * 0.9, 1.0, (h0 - hy) * 0.9));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float edge = abs(UV.x - 0.5) * 2.0;          // 0 no meio, 1 na margem
	vec3 col = mix(deep, shallow, smoothstep(0.35, 1.0, edge));
	float foam = smoothstep(0.8, 0.97, edge) * (0.55 + 0.45 * sin(UV.y * 40.0 - TIME * 3.0 + UV.x * 9.0));
	if (gfx_detail > 0.5) {
		foam += smoothstep(0.62, 0.95, h0 * 0.5 + 0.5) * 0.12;
	}
	ALBEDO = mix(col, vec3(0.86, 0.9, 0.88), clamp(foam, 0.0, 1.0) * 0.6);
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	METALLIC = 0.0;
	ALPHA = mix(0.88, 0.45, smoothstep(0.75, 1.0, edge));
}
