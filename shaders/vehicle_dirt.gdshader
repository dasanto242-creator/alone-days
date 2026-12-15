shader_type spatial;
// Sujeira acumulada na carroceria: lama sobe de baixo (rodas, para-lamas, saias) e respinga
// para cima conforme `dirt` cresce; poeira clara cobre por igual em chão seco. Passa por cima
// da pintura (next_pass), em coordenadas do próprio carro para a lama "andar" junto.
// (com teste de profundidade: antes estava desligado e a sujeira aparecia ATRAVÉS da lataria —
// a caminhonete parecia transparente/fantasma)
render_mode blend_mix, depth_draw_never, cull_back;

uniform float mud : hint_range(0.0, 1.0) = 0.0;
uniform float dust : hint_range(0.0, 1.0) = 0.0;
uniform float wet : hint_range(0.0, 1.0) = 0.0;
uniform vec3 mud_color : source_color = vec3(0.17, 0.12, 0.08);
uniform vec3 dust_color : source_color = vec3(0.55, 0.47, 0.36);
uniform float ground_y = 0.0;   // altura (mundo) do chão debaixo do carro

varying vec3 lp;
varying vec3 ln;
varying float wy;

float h3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float n3(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x), mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x), mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	// 2 mm para fora da superfície: a camada não "briga" com a pintura na profundidade
	VERTEX += NORMAL * 0.002;
}

void fragment() {
	float hgt = wy - ground_y;
	float big = n3(lp * 2.3);
	float fine = n3(lp * 11.0);
	// lama: até ~0.45 m com pouca, ~1.3 m com muita, borda recortada e respingos
	float reach = 0.25 + mud * 1.1;
	float m = smoothstep(reach + 0.15, reach - 0.25, hgt + (big - 0.5) * 0.5);
	float spl = step(0.86 - mud * 0.12, fine) * smoothstep(reach + 0.7, reach, hgt);
	m = clamp(max(m, spl) * smoothstep(0.0, 0.15, mud), 0.0, 1.0);
	// poeira: fina por igual, mais em superfícies viradas para cima e atrás
	float d = dust * (0.35 + 0.4 * clamp(ln.y, 0.0, 1.0) + 0.25 * big);
	vec3 col = mix(dust_color, mud_color * (1.0 - wet * 0.35), m);
	float a = clamp(max(m * 0.92, d * 0.55), 0.0, 0.95);
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.35, wet * m);
	SPECULAR = 0.3;
	ALPHA = a;
}
