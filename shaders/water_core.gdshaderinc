// Água (rio, lago, mar, pântano) — v1.3
// - Ondas: mapa de ONDAS DE VERDADE (espectro com vento dominante, sem emenda) em 2–3 camadas de
//   tamanhos e direções diferentes. Rio: descem com a correnteza (duas fases, não estica); lago:
//   andam com o vento. O detalhe fino some com a distância (longe a água vira espelho, sem
//   "granulado").
// - Manchas de vento: rajadas passando (faixas onde a água arrepia) e trechos de calmaria lisa —
//   quebra a repetição, como num lago de verdade.
// - Reflexo: o CÉU de verdade (cores do céu da hora/clima) pelo ângulo (Fresnel); rente ao
//   horizonte, o reflexo escuro das margens e morros. Brilho do sol nas cristas (luz do jogo).
// - Cor do corpo d'água pela profundidade (vem da malha): raso transparente mostrando o leito,
//   fundo verde-escuro. Cristas um pouco mais claras (luz atravessando a onda).
// - Margem: espuma que vai e volta; correnteza forte com espuma; anéis de impacto (passos,
//   isca, peixe pulando) e ANÉIS DE CHUVA com pingos estourando na superfície.
// Sem ler a tela (leve no celular), exceto no Ultra (refração e profundidade real).
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx, ambient_light_disabled;
#ifdef WATER_HQ
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
#endif
global uniform float rain_amount;
global uniform float gfx_detail;
global uniform float weather_wind;
global uniform vec3 sky_zenith_col;
global uniform vec3 sky_horizon_col;
// quem está andando na água (o jogador): x, z, velocidade (m/s), ativo 0..1 / direção x, z
global uniform vec4 wader;
global uniform vec4 wader_dir;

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

varying vec3 wpos;
varying vec3 along;
varying float depth;
varying float speed;

float h21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

// ruído suave barato (só conta, sem textura)
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Chuva: em cada célula um pingo cai num ponto sorteado, abre um anel que some; no instante do
// impacto aparece o "estouro" (ponto claro). Duas grades de tamanhos diferentes.
vec3 rain_drops(vec2 p, float amount) {
	vec2 g = vec2(0.0);
	float dots = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		float sc = layer == 0 ? 1.25 : 2.0;
		vec2 q = p * sc + float(layer) * 7.3;
		vec2 id = floor(q);
		vec2 f = fract(q) - 0.5;
		float rnd = h21(id + float(layer) * 13.1);
		if (rnd > amount * 1.2) {
			continue;
		}
		vec2 c = (vec2(h21(id + 3.7), h21(id + 9.1)) - 0.5) * 0.5;
		float t = fract(TIME * (1.1 + rnd * 0.7) + rnd * 7.0);
		vec2 d = f - c;
		float r = length(d);
		float ring = t * 0.26;
		float x = r - ring;
		float fade = (1.0 - t) * (1.0 - t);
		// anel principal + um segundo anel menor atrás (pingo de verdade faz dois)
		float w = exp(-x * x * 1500.0) * fade;
		float x2 = r - ring * 0.55;
		float w2 = exp(-x2 * x2 * 2200.0) * fade * 0.5;
		g += d / max(r, 0.001) * (sin(x * 120.0) * w + sin(x2 * 160.0) * w2) * 2.2;
		dots += smoothstep(0.05, 0.0, r) * smoothstep(0.1, 0.0, t);
	}
	return vec3(g, dots);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	along = normalize((MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz);
	depth = COLOR.r * 1.5;
	speed = COLOR.g * 2.0;
	// marola larga bem leve (só onde é fundo; na margem a água fica parada no lugar)
	float k = smoothstep(0.1, 0.6, depth);
	VERTEX.y += (sin(dot(wpos.xz, vec2(0.45, 0.2)) - TIME * 1.3) * 0.024
		+ sin(dot(wpos.xz, vec2(-0.25, 0.6)) - TIME * 1.7) * 0.016) * k * swell;
	if (swell > 1.5) {
		// ondulação longa do mar aberto
		VERTEX.y += (sin(dot(wpos.xz, vec2(0.045, 0.018)) - TIME * 0.55) * 0.1
			+ sin(dot(wpos.xz, vec2(0.02, -0.05)) - TIME * 0.4) * 0.07) * k;
	}
}

vec4 nsample(vec2 uv) {
	vec4 t = texture(normal_tex, uv);
	return vec4(t.rgb * 2.0 - 1.0, t.a);
}

void fragment() {
	vec3 acr = vec3(-along.z, 0.0, along.x);
	float dist = length(VERTEX);
	float detail = gfx_detail;
	vec3 V = normalize(CAMERA_POSITION_WORLD - wpos);
	// ---- manchas de vento (rajadas arrepiando e calmarias lisas que andam devagar)
	vec2 wp2 = wpos.xz;
	float g1 = vnoise(wp2 * 0.035 + TIME * vec2(0.045, 0.02));
	float g2 = vnoise(wp2 * 0.09 + vec2(3.1, 7.7) - TIME * vec2(0.02, 0.05));
	float gust = g1 * 0.65 + g2 * 0.35;
	float wind_k = mix(0.3, 1.25, smoothstep(0.28, 0.72, gust)) * (0.75 + weather_wind * 0.9);
	// ---- ondas
	vec2 base = UV * 0.085;
	vec4 a;
	if (speed > 0.06) {
		// rio: duas fases que se revezam descendo com a correnteza (não estica)
		float cyc = TIME * 0.16;
		float f0 = fract(cyc);
		float f1 = fract(cyc + 0.5);
		float w0 = 1.0 - abs(1.0 - 2.0 * f0);
		vec2 fl = vec2(0.0, -speed * 6.25 * 0.085);
		a = mix(nsample(base + vec2(0.47, 0.31) + fl * f1), nsample(base + fl * f0), w0);
	} else {
		// lago: as ondas andam com o vento
		a = nsample(base + TIME * vec2(0.026, 0.015));
	}
	vec2 nxy = a.xy;
	float crest = a.w;
	if (detail > 0.5) {
		// ondas maiores, viradas 63° (o desenho de uma camada não alinha com o da outra)
		vec2 ub = mat2(vec2(0.454, 0.891), vec2(-0.891, 0.454)) * (UV * 0.033) + TIME * vec2(-0.011, 0.017);
		vec4 b = nsample(ub);
		vec2 bxy = mat2(vec2(0.454, -0.891), vec2(0.891, 0.454)) * b.xy;
		nxy = nxy * 0.75 + bxy * 0.85;
		crest = crest * 0.5 + b.w * 0.5;
	}
	if (detail > 1.5) {
		// marola fina de perto
		float near = 1.0 - smoothstep(6.0, 28.0, dist);
		if (near > 0.0) {
			vec4 c = nsample(UV * 0.31 + vec2(0.71, 0.13) + TIME * vec2(0.03, -0.02));
			nxy += c.xy * 0.5 * near;
		}
	}
	float calm = mix(0.6, 1.0, smoothstep(0.15, 0.9, speed));
	// longe a água fica mais lisa (espelho) e sem "chiado"
	float far = mix(1.0, 0.28, smoothstep(18.0, 150.0, dist));
	float ns = normal_strength * 1.35 * calm * far * wind_k;
	// ---- ondas de vento que ANDAM (cristas viajando, não só a textura deslizando): três trens de
	// onda em direções próximas, com velocidades de onda de verdade (as longas correm mais)
	vec2 grad = vec2(0.0);
	{
		float wa = 0.05 * wind_k * far * (1.0 - smoothstep(0.0, 0.6, speed));
		vec2 k1 = vec2(0.86, 0.5);
		vec2 k2 = vec2(0.6, 0.8);
		vec2 k3 = vec2(0.97, -0.25);
		grad += k1 * cos(dot(wp2, k1) * 2.1 - TIME * 3.1) * wa;
		grad += k2 * cos(dot(wp2, k2) * 3.3 - TIME * 3.9 + 1.7) * wa * 0.7;
		grad += k3 * cos(dot(wp2, k3) * 1.3 - TIME * 2.4 + 4.1) * wa * 0.9;
	}
	// ---- anéis de impacto (passos, isca, peixe, mergulho)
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
		float slope = cos(x * 15.0) * amp * env * 1.3;
		grad += d / max(rd, 0.001) * slope;
		if (st > 1.0) {
			ring_foam += smoothstep(0.22, 0.0, abs(x + 0.06)) * exp(-age * 2.6) * (st - 1.0);
			ring_foam += exp(-rd * rd * 3.0) * exp(-age * 1.8) * (st - 1.0) * 0.8;
		}
	}
	// ---- chuva: anéis e estouros (até ~45 m; longe vira só a água arrepiada)
	float rain_dots = 0.0;
	if (rain_amount > 0.02) {
		float rk = 1.0 - smoothstep(28.0, 55.0, dist);
		if (rk > 0.0) {
			vec3 rr = rain_drops(wpos.xz, rain_amount);
			grad += rr.xy * rk;
			rain_dots = rr.z * rk;
		}
		ns *= 1.0 + rain_amount * 0.35;
	}
	// ---- o personagem na água: anéis saindo das pernas (parado), esteira em "V" e água branca
	// atrás (andando/correndo) e espuma em volta das pernas
	float wade_foam = 0.0;
	if (wader.w > 0.01) {
		vec2 d = wpos.xz - wader.xy;
		float r = length(d);
		if (r < 10.0) {
			float mv = clamp(wader.z / 3.0, 0.0, 1.0);
			vec2 fw = wader_dir.xy;
			vec2 side = vec2(-fw.y, fw.x);
			float sb = -dot(d, fw);          // + atrás, - na frente
			float l = dot(d, side);
			// anéis: na frente ficam juntos (proa), atrás se espalham
			float rr = length(vec2(l, sb * (sb > 0.0 ? mix(1.0, 0.5, mv) : mix(1.0, 1.7, mv))));
			float ph = rr * 12.0 - TIME * (4.5 + wader.z * 2.5);
			float env = exp(-rr * mix(1.5, 0.5, mv)) * smoothstep(0.18, 0.4, rr);
			float amp = (0.28 + mv * 1.3) * wader.w;
			grad += d / max(r, 0.001) * cos(ph) * env * amp;
			if (sb > 0.0 && mv > 0.05) {
				// braços do "V" (ângulo de Kelvin ~19°) que abrem atrás
				float arm = abs(l) - sb * 0.36;
				float aw = exp(-arm * arm * 22.0) * exp(-sb * 0.28) * mv * wader.w;
				grad += side * sign(l) * sin(arm * 26.0 - TIME * 7.0) * aw * 2.0;
				wade_foam += exp(-l * l * 5.0) * exp(-sb * 0.7) * mv * 0.9 * wader.w;
				wade_foam += exp(-arm * arm * 40.0) * exp(-sb * 0.45) * mv * 0.45 * wader.w;
			}
			// espuma onde as pernas cortam a água
			wade_foam += smoothstep(0.6, 0.22, r) * (0.45 + mv * 0.6) * wader.w;
			// anel claro bem rente às pernas (a água subindo na canela)
			wade_foam += smoothstep(0.06, 0.0, abs(r - 0.3 - 0.03 * sin(TIME * 6.0))) * 0.6 * wader.w;
		}
	}
	vec3 N = normalize(vec3(0.0, 1.0, 0.0) + (acr * nxy.x + along * nxy.y) * ns - vec3(grad.x, 0.0, grad.y));
	// água mexida (anéis, esteira, chuva) aparece mesmo no raso transparente: brilha e "engrossa"
	float stir = clamp(length(grad) * 1.6, 0.0, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(N, 0.0)).xyz);
	// ---- reflexo do céu (e das margens rente ao horizonte)
	float ndv = clamp(dot(N, V), 0.0, 1.0);
	float fres = 0.02 + 0.98 * pow(1.0 - ndv, 5.0);
	vec3 R = reflect(-V, N);
	float ry = clamp(R.y, 0.0, 1.0);
	vec3 sky = mix(sky_horizon_col, sky_zenith_col, pow(ry, 0.55));
	float land = (1.0 - smoothstep(0.0, 0.13, ry)) * (swell > 1.5 ? 0.2 : 0.7);
	sky = mix(sky, sky_horizon_col * vec3(0.3, 0.38, 0.31), land);
	// ---- cor do corpo d'água pela profundidade
	float sh = exp(-depth * 2.2);
	vec3 body = mix(deep_color, mid_color, exp(-depth * 1.1));
	body = mix(body, shallow_color, sh * 0.7);
	// luz atravessando a crista da onda (verde-claro), mais forte contra o sol baixo
	body += mid_color * smoothstep(0.55, 0.95, crest) * 0.35 * (1.0 - sh);
	float alpha = mix(0.92, 0.18, sh);
	alpha = max(alpha, stir * 0.55);
	alpha = mix(alpha, 0.98, fres);
	// ---- espuma: margem (marolas indo e voltando), correnteza rápida e impactos
	float foam = 0.0;
	float shore = 1.0 - smoothstep(0.0, 0.11, depth);
	if (shore > 0.001 || speed > 1.0 || ring_foam > 0.0 || surf > 0.0 || wade_foam > 0.0) {
		vec2 ffl = vec2(0.0, -speed * 6.25 * 0.3);
		float ft = texture(foam_tex, UV * 0.6 + ffl * 2.0 * fract(TIME * 0.16)).r;
		float lap = 0.5 + 0.5 * sin(depth * 34.0 - TIME * 1.9 + ft * 2.5 + wpos.x * 0.15);
		foam = shore * (0.2 + 0.8 * lap) * smoothstep(0.2, 0.7, ft + shore * 0.25) * 0.75;
		foam += smoothstep(0.62, 0.95, crest) * ft * smoothstep(1.0, 1.8, speed) * 0.45;
		if (surf > 0.0) {
			// ondas quebrando: faixas de espuma correndo para a praia
			float band = sin(depth * 5.5 - TIME * 1.05 + ft * 1.5 + sin(wpos.z * 0.05) * 1.5);
			foam += surf * smoothstep(0.7, 1.0, band) * smoothstep(1.35, 0.25, depth) * (0.4 + 0.6 * ft);
		}
		foam += ring_foam * (0.4 + 0.6 * ft);
		foam += wade_foam * smoothstep(0.25, 0.75, ft + wade_foam * 0.3);
	}
	foam = clamp(foam + rain_dots * 0.8, 0.0, 1.0);
	// a linha d'água não tem quina: some suavemente no último centímetro
	float edge = smoothstep(0.0, 0.04, depth);
	// luz ambiente do corpo d'água (a água espalha a luz do céu) — o sol entra pelo ALBEDO
	vec3 amb = body * (sky_horizon_col * 0.55 + sky_zenith_col * 0.25);
#ifdef WATER_HQ
	// profundidade de verdade entre a superfície e o que está atrás (pedra, peixe, barranco)
	float zd = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, zd, 1.0);
	float scene_z = -vp.z / vp.w;
	float thick = max(scene_z - (-VERTEX.z), 0.0);
	vec2 refr_uv = SCREEN_UV + N.xz * 0.04 * clamp(thick, 0.0, 1.0) / (1.0 + dist * 0.05);
	vec3 behind = textureLod(screen_tex, refr_uv, 0.0).rgb;
	float murk = 1.0 - exp(-thick * mix(0.9, 0.45, sh));
	vec3 seen = mix(behind * mix(vec3(1.0), shallow_color * 1.6, 0.3), amb, clamp(murk * 1.05, 0.0, 1.0));
	ALBEDO = mix(body * murk * (1.0 - fres), foam_color, foam);
	EMISSION = mix(seen * (1.0 - fres) + sky * fres, vec3(0.0), foam);
	ALPHA = clamp(smoothstep(0.0, 0.06, thick) * max(edge, 0.3) + foam * 0.2, 0.0, 1.0);
#else
	ALBEDO = mix(body * (1.0 - fres), foam_color, foam);
	EMISSION = mix(amb * (1.0 - fres) + sky * fres + sky_horizon_col * stir * 0.35, foam_color * sky_horizon_col * 0.5, foam);
	ALPHA = clamp(max(alpha, foam * 0.92) * edge, 0.0, 1.0);
#endif
	ROUGHNESS = mix(0.04, 0.6, foam);
	SPECULAR = 0.5;
	METALLIC = 0.0;
}
