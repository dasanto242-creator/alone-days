shader_type spatial;
// Terreno: grama, terra, rocha (nas encostas) e neve (no alto), misturados por inclinação,
// altura e ruído. Coordenadas do mundo (sem emendas entre os pedaços do terreno).
// v1.2: texturas PBR novas (alfa do albedo = aspereza, oclusão já na cor), margem com cascalho
// rolado, lama brilhante e areia (cada trecho do barranco do seu jeito), segunda amostra girada
// para não repetir o padrão.
render_mode specular_schlick_ggx;

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grass_scale = 0.22;
uniform float rock_scale = 0.07;
uniform float snow_line = 118.0;
// 0 = celular fraco (poucas leituras de textura, sem relevo), 1 = médio, 2 = completo
global uniform float gfx_detail;
// clima: chão molhado de chuva e neve que desce a montanha no tempo frio
global uniform float wetness;
global uniform float snow_cover;
// terra da neve (x, z, raio): chão sempre coberto de neve lá (menos nos paredões de rocha)
global uniform vec4 snowland;

float snowland_k(vec3 p, float n) {
	if (snowland.z <= 0.0) {
		return 0.0;
	}
	float d = length(p.xz - snowland.xy) + (n - 0.5) * 80.0;
	return smoothstep(snowland.z, snowland.z * 0.62, d);
}

varying vec3 wpos;
varying vec3 wnorm;
// margem do rio (cor de vértice): r = cascalho/lama, g = molhado, b = debaixo d'água
varying vec3 shore;
// biomas (UV2): x = areia (deserto/praia), y = pântano
varying vec2 biome;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	shore = COLOR.rgb;
	biome = UV2;
}

// Areia do deserto/praia e lama com musgo do pântano por cima da cor de campo.
vec3 apply_biome(vec3 col, inout vec3 nrm_map, inout float rough, float rock_k, bool full) {
	if (biome.x > 0.003) {
		vec3 sa = texture(sand_albedo, wpos.xz * 0.12).rgb;
		// tons da areia mudam devagar pelo campo (dourado, creme, avermelhado), sem repetição
		float tone = texture(macro_noise, wpos.xz * 0.0021 + vec2(0.61, 0.23)).r;
		float tone2 = texture(macro_noise, wpos.xz * 0.011 + vec2(0.13, 0.77)).r;
		sa *= mix(vec3(1.06, 0.97, 0.86), vec3(0.94, 0.86, 0.78), smoothstep(0.3, 0.7, tone));
		sa *= mix(0.92, 1.06, tone2);
		if (full) {
			sa = mix(sa, texture(sand_albedo, wpos.xz * 0.031 + vec2(0.4, 0.1)).rgb, 0.35);
			// ondinhas do vento em duas escalas (relevo só no visual, o chão é liso para andar)
			vec3 rip = mix(texture(sand_normal, wpos.xz * 0.12).rgb, texture(sand_normal, wpos.xz * 0.37 + vec2(0.2, 0.5)).rgb, 0.4);
			nrm_map = mix(nrm_map, rip, biome.x * (1.0 - rock_k));
		}
		// arenito em camadas (faixas pela altura, levemente onduladas): mesas e paredões
		float strata = sin(wpos.y * 1.7 + tone2 * 5.0 + sin(wpos.x * 0.05) * 1.5) * 0.5 + 0.5;
		float lum = dot(col, vec3(0.33));
		vec3 sandstone = mix(vec3(0.62, 0.38, 0.25), vec3(0.86, 0.64, 0.44), strata) * (0.55 + lum * 0.9);
		col = mix(col, mix(sa, sandstone, rock_k), biome.x);
	}
	if (biome.y > 0.003) {
		float m = texture(macro_noise, wpos.xz * 0.04).r;
		vec3 mud = texture(dirt_albedo, wpos.xz * 0.28).rgb * vec3(0.45, 0.42, 0.32);
		vec3 moss = col * vec3(0.62, 0.72, 0.5);
		col = mix(col, mix(mud, moss, smoothstep(0.35, 0.65, m)), biome.y * 0.85 * (1.0 - rock_k));
		rough = mix(rough, 0.6, biome.y * 0.6);
	}
	return col;
}

// Chuva: tudo mais escuro e brilhante (menos a areia, que bebe a água); neve fria desce.
vec3 apply_weather(vec3 col, inout float rough, float slope) {
	if (wetness > 0.01) {
		float k = wetness * (1.0 - biome.x * 0.7);
		col *= 1.0 - 0.32 * k;
		rough = mix(rough, 0.28, k * 0.8);
	}
	if (snow_cover > 0.01) {
		float sk = smoothstep(snow_line - 60.0 * snow_cover - 15.0, snow_line - 60.0 * snow_cover, wpos.y)
			* smoothstep(0.7, 0.4, slope) * (1.0 - biome.x);
		col = mix(col, vec3(0.88, 0.9, 0.94), sk * snow_cover);
		rough = mix(rough, 0.6, sk * snow_cover);
	}
	return col;
}

// Luz dançando no fundo do rio (cáusticas): duas redes de ondas que se cruzam.
float caustics(vec2 p, float t) {
	vec2 q = p * 1.6;
	float c = 0.0;
	for (int i = 0; i < 3; i++) {
		q = vec2(q.x + 0.55 * sin(q.y * 1.3 + t * (0.9 + float(i) * 0.3)),
			q.y + 0.55 * cos(q.x * 1.1 - t * (0.7 + float(i) * 0.25)));
		c += 1.0 / (1.0 + 7.0 * abs(sin(q.x * 1.7) * sin(q.y * 1.7)));
	}
	c /= 3.0;
	return pow(c, 3.0);
}

// Margem: cascalho rolado nos trechos planos, lama lisa e brilhante no barranco inclinado e
// areia nos remansos (manchas grandes de ruído decidem); molhado perto da água, leito esverdeado.
vec3 apply_shore(vec3 col, inout float rough, inout vec3 nrm_map, bool full, float slope) {
	if (shore.r + shore.g + shore.b < 0.002) {
		return col;
	}
	float pick = texture(macro_noise, wpos.xz * 0.045).r;
	vec4 gv = texture(gravel_albedo, wpos.xz * 0.42);
	vec4 md = texture(mud_albedo, wpos.xz * 0.21);
	float mud_k = clamp(smoothstep(0.15, 0.35, slope) + smoothstep(0.6, 0.75, pick), 0.0, 1.0);
	vec3 bank = mix(gv.rgb, md.rgb, mud_k);
	float brough = mix(gv.a, md.a, mud_k);
	if (full) {
		vec4 sd = texture(sand_albedo, wpos.xz * 0.12);
		float sand_k = smoothstep(0.62, 0.42, pick) * (1.0 - mud_k) * 0.7;
		bank = mix(bank, sd.rgb * 0.92, sand_k);
		vec3 bn = mix(texture(gravel_normal, wpos.xz * 0.42).rgb, texture(mud_normal, wpos.xz * 0.21).rgb, mud_k);
		nrm_map = mix(nrm_map, bn, shore.r);
	}
	col = mix(col, bank, shore.r * 0.9);
	rough = mix(rough, brough, shore.r);
	// molhado: mais escuro e brilhante (o reflexo do céu aparece no barro e nas pedras)
	col *= mix(1.0, 0.6, shore.g);
	rough = mix(rough, rough * 0.35, shore.g);
	nrm_map = mix(nrm_map, vec3(0.5, 0.5, 1.0), shore.g * 0.35);
	// leito: luz filtrada pela água (verde-azulado) e cáusticas
	col *= mix(vec3(1.0), vec3(0.5, 0.66, 0.62), shore.b);
	if (full && shore.b > 0.01 && gfx_detail > 1.5) {
		float c = caustics(wpos.xz, TIME * 1.4);
		col += vec3(0.85, 0.95, 0.8) * c * 0.55 * shore.b * (1.0 - shore.b * 0.55);
	}
	return col;
}

void fragment() {
	vec2 uv = wpos.xz * grass_scale;
	if (gfx_detail < 0.5) {
		// versão leve: 3 leituras de textura, sem mapa de relevo
		float lm = texture(macro_noise, wpos.xz * 0.0035).r;
		// a textura do capim tem manchas claras/escuras de metros: de cima viravam "sombras de
		// nuvem" num dia limpo. Puxa metade para a cor média (some a mancha, fica o detalhe).
		vec4 gt4 = texture(grass_albedo, uv * 0.6);
		vec3 gt = gt4.rgb;
		vec3 gavg = textureLod(grass_albedo, vec2(0.5), 12.0).rgb;
		vec3 lg = mix(gavg, gt, 0.5) * 1.12 * mix(0.92, 1.08, lm);
		float lslope = 1.0 - clamp(wnorm.y, 0.0, 1.0);
		float lrock = clamp(smoothstep(0.3, 0.48, lslope) + smoothstep(70.0, 110.0, wpos.y) * 0.4, 0.0, 1.0);
		// rocha só é lida onde aparece (no capim plano economiza a leitura)
		vec3 lr = vec3(0.4, 0.38, 0.35);
		if (lrock > 0.001) {
			if (lslope > 0.3) {
				// encosta íngreme: textura projetada de lado (não estica nos paredões)
				vec3 an = abs(wnorm);
				lr = (an.x > an.z ? texture(rock_albedo, wpos.zy * rock_scale).rgb : texture(rock_albedo, wpos.xy * rock_scale).rgb) * 0.75;
			} else {
				lr = texture(rock_albedo, wpos.xz * rock_scale).rgb * 0.75;
			}
		}
		vec3 lc = mix(lg, lr, lrock);
		float lsnow = smoothstep(snow_line - 18.0 + lm * 30.0, snow_line + lm * 30.0, wpos.y) * smoothstep(0.75, 0.45, lslope);
		lsnow = max(lsnow, snowland_k(wpos, lm) * smoothstep(0.8, 0.5, lslope));
		float lrough = mix(gt4.a, 0.85, lrock);
		vec3 dummy = vec3(0.5, 0.5, 1.0);
		lc = apply_biome(mix(lc, vec3(0.92, 0.94, 0.97), lsnow), dummy, lrough, lrock, false);
		lc = apply_weather(lc, lrough, lslope);
		ALBEDO = apply_shore(lc, lrough, dummy, false, lslope);
		ROUGHNESS = lrough;
		SPECULAR = 0.2;
	} else {
	float m = texture(macro_noise, wpos.xz * 0.0035).r;
	float m2 = texture(macro_noise, wpos.xz * 0.019 + vec2(0.37, 0.11)).r;
	float dist = length(VERTEX);
	// dois tamanhos da mesma textura (esconde a repetição de longe)
	vec4 g4 = texture(grass_albedo, uv);
	vec3 g = g4.rgb;
	vec3 gavg = textureLod(grass_albedo, vec2(0.5), 12.0).rgb;
	// segunda escala, girada (o padrão de uma não alinha com o da outra: some a repetição)
	// (só no Alto/Ultra: no Médio economiza uma leitura de textura por pixel)
	bool hi = gfx_detail > 1.5;
	if (hi) {
		vec2 ruv = mat2(vec2(0.799, 0.602), vec2(-0.602, 0.799)) * uv * 0.29 + vec2(0.3, 0.7);
		g = mix(g, texture(grass_albedo, ruv).rgb, 0.4 + 0.35 * smoothstep(20.0, 120.0, dist));
	}
	// manchas grandes mais suaves (pareciam sombras de nuvem num dia limpo) e capim um pouco mais
	// claro: ao abaixar a câmera o chão ocupa a tela e deixava tudo escuro (04/12)
	g = mix(gavg, g, 0.6);
	g *= 1.12 * mix(0.9, 1.1, m) * mix(vec3(1.0), vec3(1.1, 1.04, 0.84), smoothstep(0.55, 0.85, m2) * 0.5);
	vec4 d4 = texture(dirt_albedo, uv * 1.25);
	vec3 d = d4.rgb;
	vec3 gn = texture(grass_normal, uv).rgb;
	// relevo da terra só onde tem terra (no Médio, poupa a leitura no capim todo)
	vec3 dn = gn;
	float slope = 1.0 - clamp(wnorm.y, 0.0, 1.0);
	float dirt_k = clamp(smoothstep(0.68, 0.86, m2 * 0.75 + m * 0.35) * 0.55 + smoothstep(0.12, 0.3, slope), 0.0, 1.0);
	vec3 col = mix(g, d, dirt_k);
	if (dirt_k > 0.01 || hi) {
		dn = texture(dirt_normal, uv * 1.25).rgb;
	}
	vec3 nrm = mix(gn, dn, dirt_k);
	float rock_k = smoothstep(0.3, 0.48, slope + (m - 0.5) * 0.16) + smoothstep(70.0, 110.0, wpos.y) * 0.4;
	rock_k = clamp(rock_k, 0.0, 1.0);
	if (rock_k > 0.001) {
		// rocha projetada de dois lados (encostas não esticam a textura)
		vec3 an = abs(wnorm);
		vec2 w = an.xz / (an.x + an.z + 0.001);
		vec3 ra = texture(rock_albedo, wpos.zy * rock_scale).rgb * w.x + texture(rock_albedo, wpos.xy * rock_scale).rgb * w.y;
		vec3 rt = texture(rock_albedo, wpos.xz * rock_scale).rgb;
		ra = mix(ra, rt, clamp(wnorm.y * 1.4 - 0.2, 0.0, 1.0));
		col = mix(col, ra * mix(0.62, 0.85, m) * vec3(1.0, 0.97, 0.92), rock_k);
		nrm = mix(nrm, texture(rock_normal, wpos.xz * rock_scale).rgb, rock_k * 0.6);
	}
	float snow_k = smoothstep(snow_line - 18.0 + m * 30.0, snow_line + m * 30.0, wpos.y) * smoothstep(0.75, 0.45, slope);
	// terra da neve: neve no chão, com manchas mais finas (terra e capim seco aparecendo)
	float sl = snowland_k(wpos, m) * smoothstep(0.8, 0.5, slope);
	snow_k = max(snow_k, sl * mix(0.82, 1.0, smoothstep(0.35, 0.6, m2)));
	if (snow_k > 0.001) {
		col = mix(col, texture(snow_albedo, uv * 0.5).rgb, snow_k);
		nrm = mix(nrm, vec3(0.5, 0.5, 1.0), snow_k * 0.8);
	}
	float rough = mix(mix(g4.a, d4.a, dirt_k), 0.82, rock_k);
	rough = mix(rough, 0.55, snow_k);
	col = apply_biome(col, nrm, rough, rock_k, hi);
	col = apply_weather(col, rough, slope);
	col = apply_shore(col, rough, nrm, hi, slope);
	ALBEDO = col;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	}
}
