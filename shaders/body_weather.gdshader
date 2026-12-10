// Camada por cima do personagem (material_overlay): escurece o que está MOLHADO (chuva de
// cima para baixo, rio até a linha d'água), as manchas de SUOR (costas, peito, axilas) e a
// POEIRA (mais nas pernas). Multiplica a cor de baixo: não troca o material original.
// O brilho molhado, as gotas escorrendo, o suor no rosto e a neve ficam no next_pass
// (body_weather_add.gdshader).
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_back, fog_disabled;

uniform float wet = 0.0;
uniform float sweat = 0.0;
uniform float dust = 0.0;
uniform float water_line = -1.0;
// lama (v0.9): sobe das botas para as pernas com o tempo na lama; "mud_seat" = caiu sentado
uniform float mud = 0.0;
uniform float mud_seat = 0.0;
// 1 = roupa (encharca e escurece muito), 0 = pele, 0.5 = cabelo
instance uniform float cloth = 1.0;

varying vec3 mpos;
varying vec3 mnrm;

void vertex() {
	mpos = VERTEX;
	mnrm = NORMAL;
}

float band(float h, float a, float b) {
	return smoothstep(a, a + 0.06, h) * (1.0 - smoothstep(b - 0.06, b, h));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float sweat_mask(vec3 p) {
	// frente do modelo = +Z (o modelo é girado 180° dentro do personagem)
	float back = smoothstep(0.0, -0.07, p.z) * band(p.y, 0.98, 1.5) * (1.0 - smoothstep(0.13, 0.2, abs(p.x)));
	float chest = smoothstep(0.03, 0.09, p.z) * band(p.y, 1.15, 1.42) * (1.0 - smoothstep(0.05, 0.1, abs(p.x)));
	float pits = (1.0 - smoothstep(0.03, 0.07, abs(abs(p.x) - 0.19))) * band(p.y, 1.2, 1.38);
	float n = 0.7 + 0.3 * hash(floor(p.xy * 40.0));
	return clamp(max(back, max(chest * 0.8, pits)) * n, 0.0, 1.0);
}

void fragment() {
	float h = mpos.y;
	// chuva molha primeiro o que fica para cima (ombros, cabeça), depois tudo
	float top = clamp(mnrm.y, 0.0, 1.0);
	float wm = clamp(wet * (1.25 + 0.6 * top) - (1.0 - clamp(h / 1.7, 0.0, 1.0)) * 0.35 * (1.0 - wet), 0.0, 1.0);
	wm = max(wm, 1.0 - smoothstep(water_line - 0.04, water_line + 0.04, h));
	float sm = sweat * sweat_mask(mpos);
	float soak = mix(0.82, 0.55, cloth);
	vec3 c = mix(vec3(1.0), vec3(soak), wm);
	c *= mix(vec3(1.0), vec3(mix(0.92, 0.7, cloth)), sm * (1.0 - wm * 0.6));
	float dm = dust * (0.3 + 0.7 * (1.0 - smoothstep(0.15, 0.95, h))) * (1.0 - wm);
	c *= mix(vec3(1.0), vec3(1.02, 0.93, 0.78), dm * cloth);
	// lama: manchas irregulares, cheias nas botas e respingando mais alto conforme acumula
	float blot = hash(floor(mpos.xz * 22.0 + mpos.y * 9.0)) * 0.6 + hash(floor(mpos.xy * 7.0)) * 0.4;
	float reach = 0.12 + mud * 0.55;
	float mm = mud * (1.0 - smoothstep(reach - 0.12, reach + 0.04, h + (blot - 0.5) * 0.18));
	mm = max(mm, mud * 0.6 * step(0.72, blot) * (1.0 - smoothstep(reach + 0.05, reach + 0.3, h)));
	float seat = mud_seat * smoothstep(0.02, -0.06, mpos.z) * band(h, 0.72, 1.12) * (0.6 + 0.4 * blot);
	mm = clamp(max(mm, seat), 0.0, 1.0);
	c *= mix(vec3(1.0), vec3(0.42, 0.33, 0.24), mm * mix(0.6, 1.0, cloth));
	ALBEDO = c;
}
