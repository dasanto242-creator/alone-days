// Água do rio.
// - Correnteza: ondulação fina (textura de normais) que desce o rio com a velocidade de cada
//   ponto (mais rápida no meio, mansa no remanso), em duas fases que se revezam (não estica).
// - Cor pela profundidade (vem da malha): rasa = transparente mostrando o leito; funda = verde-
//   escuro. Mais opaca e espelhada de lado (Fresnel), brilho do sol nas cristas.
// - Margem: a água encontra o terreno de verdade (a malha passa por baixo do barranco) e ali
//   aparece espuma que vai e volta (marolas lambendo a margem).
// - Ondas de impacto: até 16 círculos (passos, cavalo, flecha, mergulho, vento do dragão)
//   vindos do jogo; os fortes têm anel de espuma.
// Sem ler a tela nem a profundidade (leve no celular).
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;
#ifdef WATER_HQ
// Ultra: lê a tela atrás da água (refração: o fundo tremula) e a profundidade real da cena
// (a transparência acompanha o quanto de água há entre a superfície e o fundo de verdade)
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
#endif
global uniform float rain_amount;

uniform sampler2D normal_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D foam_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 deep_color : source_color = vec3(0.035, 0.11, 0.1);
uniform vec3 mid_color : source_color = vec3(0.1, 0.22, 0.18);
uniform vec3 shallow_color : source_color = vec3(0.36, 0.42, 0.33);
uniform vec3 foam_color : source_color = vec3(0.9, 0.93, 0.92);
uniform float normal_strength = 0.32;
// mar: marola maior (swell) e ondas quebrando na praia (surf)
uniform float swell = 1.0;
uniform float surf = 0.0;
uniform vec4 ripples[16];
uniform int ripple_count = 0;
global uniform float gfx_detail;

float h21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

// Chuva: anéis pequenos abrindo em pontos sorteados (grade de células, cada uma com seu tempo).
vec2 rain_ripples(vec2 p, float amount) {
	vec2 g = vec2(0.0);
	for (int layer = 0; layer < 2; layer++) {
		vec2 q = p * (layer == 0 ? 1.7 : 2.6) + float(layer) * 7.3;
		vec2 id = floor(q);
		vec2 f = fract(q) - 0.5;
		float rnd = h21(id + float(layer) * 13.1);
		vec2 c = (vec2(h21(id + 3.7), h21(id + 9.1)) - 0.5) * 0.6;
		float t = fract(TIME * (0.9 + rnd * 0.6) + rnd);
		if (rnd > amount * 1.15) {
			continue;
		}
		vec2 d = f - c;
		float r = length(d);
		float ring = t * 0.45;
		float x = r - ring;
		float w = exp(-x * x * 900.0) * (1.0 - t) * (1.0 - t);
		g += d / max(r, 0.001) * sin(x * 70.0) * w;
	}
	return g;
}

varying vec3 wpos;
varying vec3 along;
varying float depth;
varying float speed;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	along = normalize((MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz);
	depth = COLOR.r * 1.5;
	speed = COLOR.g * 2.0;
	// marola larga bem leve (só onde é fundo; na margem a água fica parada no lugar)
	float k = smoothstep(0.1, 0.6, depth);
	VERTEX.y += (sin(dot(wpos.xz, vec2(0.45, 0.2)) - TIME * 1.3) * 0.012
		+ sin(dot(wpos.xz, vec2(-0.25, 0.6)) - TIME * 1.7) * 0.008) * k * swell;
	if (swell > 1.5) {
		// ondulação longa do mar aberto
		VERTEX.y += (sin(dot(wpos.xz, vec2(0.045, 0.018)) - TIME * 0.55) * 0.1
			+ sin(dot(wpos.xz, vec2(0.02, -0.05)) - TIME * 0.4) * 0.07) * k;
	}
}

vec3 nsample(vec2 uv) {
	vec3 n = texture(normal_tex, uv).rgb * 2.0 - 1.0;
	return n;
}

void fragment() {
	vec3 acr = vec3(-along.z, 0.0, along.x);
	float dist = length(VERTEX);
	// ---- correnteza em duas fases
	float cyc = TIME * 0.16;
	float f0 = fract(cyc);
	float f1 = fract(cyc + 0.5);
	float w0 = 1.0 - abs(1.0 - 2.0 * f0);
	float period = 1.0 / 0.16;
	vec2 base = UV * 0.16;
	vec2 fl = vec2(0.0, -speed * period * 0.16);
	vec3 n0 = nsample(base + fl * f0);
	vec3 n1 = nsample(base + vec2(0.47, 0.31) + fl * f1);
	vec3 n = mix(n1, n0, w0);
	float detail = gfx_detail;
	if (detail > 1.5) {
		// segunda oitava (ondas maiores) e um pouco de vento por cima
		vec3 m0 = nsample(base * 0.43 + vec2(0.13, 0.71) + fl * 0.43 * f0);
		vec3 m1 = nsample(base * 0.43 + vec2(0.61, 0.07) + fl * 0.43 * f1);
		n += mix(m1, m0, w0) * 0.8;
		n += nsample(wpos.xz * 0.11 + TIME * vec2(0.021, 0.013)) * 0.35;
	} else if (detail > 0.5) {
		// Médio: só a ondulação larga do vento (1 leitura em vez de 3)
		n += nsample(wpos.xz * 0.11 + TIME * vec2(0.021, 0.013)) * 0.6;
	}
	float calm = mix(0.55, 1.0, smoothstep(0.15, 0.9, speed));
	float ns = normal_strength * calm * mix(1.0, 0.45, smoothstep(30.0, 140.0, dist));
	vec3 N = normalize(vec3(0.0, 1.0, 0.0) * max(n.z, 0.3) + (acr * n.x + along * n.y) * ns);
	// ---- ondas de impacto (círculos que abrem e somem)
	vec2 grad = vec2(0.0);
	float ring_foam = 0.0;
	int count = min(ripple_count, detail > 1.5 ? 16 : (detail > 0.5 ? 10 : 8));
	for (int i = 0; i < count; i++) {
		vec4 r = ripples[i];
		vec2 d = wpos.xz - r.xy;
		float rd = length(d);
		float age = r.z;
		float st = r.w;
		float front = age * (0.9 + 0.25 * st) + 0.04;
		float x = rd - front;
		if (x > 0.2 || x < -1.6) {
			continue;
		}
		float amp = min(st, 1.5) * exp(-age * 1.25) / (1.0 + rd * 0.9);
		float env = smoothstep(-1.5, -0.15, x) * (1.0 - smoothstep(-0.05, 0.15, x));
		float slope = cos(x * 15.0) * amp * env * 0.55;
		grad += d / max(rd, 0.001) * slope;
		if (st > 1.0) {
			ring_foam += smoothstep(0.22, 0.0, abs(x + 0.06)) * exp(-age * 2.6) * (st - 1.0);
			ring_foam += exp(-rd * rd * 3.0) * exp(-age * 1.8) * (st - 1.0) * 0.8;
		}
	}
	if (rain_amount > 0.02) {
		vec2 rg = rain_ripples(wpos.xz, rain_amount) * (1.0 - smoothstep(25.0, 60.0, dist));
		grad += rg * 0.6;
	}
	N = normalize(N - vec3(grad.x, 0.0, grad.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(N, 0.0)).xyz);
	// ---- cor pela profundidade + Fresnel
	vec3 V = normalize(CAMERA_POSITION_WORLD - wpos);
	float fres = pow(1.0 - clamp(dot(N, V), 0.0, 1.0), 4.0);
	float sh = exp(-depth * 2.2);
	vec3 col = mix(deep_color, mid_color, exp(-depth * 1.1));
	col = mix(col, shallow_color, sh * 0.7);
	float alpha = mix(0.9, 0.16, sh);
	alpha = mix(alpha, 0.97, fres * 0.85);
	// ---- espuma: margem (marolas indo e voltando), correnteza rápida e impactos
	// (as mesmas duas fases da correnteza: a espuma desce o rio sem esticar)
	vec2 ffl = vec2(0.0, -speed * period * 0.3);   // (x2 na escala 0,6)
	float ft = mix(texture(foam_tex, UV * 0.6 + vec2(0.21, 0.0) + ffl * 2.0 * f1).r,
		texture(foam_tex, UV * 0.6 + ffl * 2.0 * f0).r, w0);
	float shore = 1.0 - smoothstep(0.0, 0.11, depth);
	float lap = 0.5 + 0.5 * sin(depth * 34.0 - TIME * 1.9 + ft * 2.5 + wpos.x * 0.15);
	float foam = shore * (0.2 + 0.8 * lap) * smoothstep(0.2, 0.7, ft + shore * 0.25) * 0.75;
	if (detail > 0.5) {
		vec2 ffl2 = vec2(0.0, -speed * period * 0.13);
		float ft2 = mix(texture(foam_tex, UV * 0.13 + vec2(0.55, 0.3) + ffl2 * f1).r,
			texture(foam_tex, UV * 0.13 + vec2(0.3, 0.0) + ffl2 * f0).r, w0);
		foam += smoothstep(0.6, 1.0, ft2) * ft * smoothstep(1.0, 1.8, speed) * 0.25;
	}
	if (surf > 0.0) {
		// ondas quebrando: faixas de espuma correndo para a praia
		float band = sin(depth * 5.5 - TIME * 1.05 + ft * 1.5 + sin(wpos.z * 0.05) * 1.5);
		foam += surf * smoothstep(0.7, 1.0, band) * smoothstep(1.35, 0.25, depth) * (0.4 + 0.6 * ft);
	}
	foam += ring_foam * (0.4 + 0.6 * ft);
	foam = clamp(foam, 0.0, 1.0);
	// a linha d'água não tem quina: some suavemente no último centímetro
	float edge = smoothstep(0.0, 0.04, depth);
#ifdef WATER_HQ
	// profundidade de verdade entre a superfície e o que está atrás (pedra, peixe, barranco)
	float zd = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, zd, 1.0);
	float scene_z = -vp.z / vp.w;
	float thick = max(scene_z - (-VERTEX.z), 0.0);
	vec2 refr_uv = SCREEN_UV + (N.xz) * 0.035 * clamp(thick, 0.0, 1.0) / (1.0 + dist * 0.05);
	vec3 behind = textureLod(screen_tex, refr_uv, 0.0).rgb;
	float murk = 1.0 - exp(-thick * mix(0.9, 0.45, sh));
	vec3 body_col = mix(behind * mix(vec3(1.0), shallow_color * 1.6, 0.35), col, clamp(murk * 1.05, 0.0, 1.0));
	ALBEDO = mix(body_col, foam_color, foam);
	EMISSION = vec3(0.0);
	ALPHA = clamp(mix(1.0, 0.98, fres) * smoothstep(0.0, 0.08, thick) * max(edge, 0.3) + foam * 0.2, 0.0, 1.0);
#else
	ALBEDO = mix(col, foam_color, foam);
	ALPHA = clamp(max(alpha, foam * 0.92) * edge, 0.0, 1.0);
#endif
	ROUGHNESS = mix(0.035, 0.6, foam);
	SPECULAR = 0.5;
	METALLIC = 0.0;
}
