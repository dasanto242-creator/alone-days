shader_type spatial;
// Terreno: grama, terra, rocha (nas encostas) e neve (no alto), misturados por inclinação,
// altura e ruído. Coordenadas do mundo (sem emendas entre os pedaços do terreno).
render_mode specular_schlick_ggx;

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D snow_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform float grass_scale = 0.22;
uniform float rock_scale = 0.07;
uniform float snow_line = 118.0;
// 0 = celular fraco (poucas leituras de textura, sem relevo), 1 = médio, 2 = completo
global uniform float gfx_detail;

varying vec3 wpos;
varying vec3 wnorm;
// margem do rio (cor de vértice): r = cascalho/lama, g = molhado, b = debaixo d'água
varying vec3 shore;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	shore = COLOR.rgb;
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

// Cascalho e lama da margem, molhado perto da água e esverdeado no leito.
vec3 apply_shore(vec3 col, inout float rough, inout vec3 nrm_map, bool full) {
	if (shore.r + shore.g + shore.b < 0.002) {
		return col;
	}
	vec3 grav = texture(rock_albedo, wpos.xz * 0.55).rgb * vec3(0.78, 0.74, 0.66);
	vec3 mud = texture(dirt_albedo, wpos.xz * 0.3).rgb * vec3(0.62, 0.52, 0.42);
	float pick = smoothstep(0.35, 0.65, texture(macro_noise, wpos.xz * 0.05).r);
	vec3 bank = mix(mud, grav, pick);
	col = mix(col, bank, shore.r * 0.85);
	// molhado: mais escuro e brilhante (o reflexo do céu aparece no barro)
	col *= mix(1.0, 0.64, shore.g);
	rough = mix(rough, 0.22, shore.g);
	nrm_map = mix(nrm_map, vec3(0.5, 0.5, 1.0), shore.g * 0.5);
	// leito: luz filtrada pela água (verde-azulado) e cáusticas
	col *= mix(vec3(1.0), vec3(0.5, 0.66, 0.62), shore.b);
	if (full && shore.b > 0.01) {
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
		vec3 lg = texture(grass_albedo, uv * 0.6).rgb * mix(0.8, 1.12, lm);
		float lslope = 1.0 - clamp(wnorm.y, 0.0, 1.0);
		vec3 lr = texture(rock_albedo, wpos.xz * rock_scale).rgb * 0.75;
		float lrock = clamp(smoothstep(0.3, 0.48, lslope) + smoothstep(70.0, 110.0, wpos.y) * 0.4, 0.0, 1.0);
		vec3 lc = mix(lg, lr, lrock);
		float lsnow = smoothstep(snow_line - 18.0 + lm * 30.0, snow_line + lm * 30.0, wpos.y) * smoothstep(0.75, 0.45, lslope);
		float lrough = 0.95;
		vec3 dummy = vec3(0.5, 0.5, 1.0);
		ALBEDO = apply_shore(mix(lc, vec3(0.92, 0.94, 0.97), lsnow), lrough, dummy, false);
		ROUGHNESS = lrough;
		SPECULAR = 0.2;
	} else {
	float m = texture(macro_noise, wpos.xz * 0.0035).r;
	float m2 = texture(macro_noise, wpos.xz * 0.019 + vec2(0.37, 0.11)).r;
	float dist = length(VERTEX);
	// dois tamanhos da mesma textura (esconde a repetição de longe)
	vec3 g = texture(grass_albedo, uv).rgb;
	if (gfx_detail > 1.5) {
		g = mix(g, texture(grass_albedo, uv * 0.29 + vec2(0.3, 0.7)).rgb, 0.35 + 0.4 * smoothstep(20.0, 120.0, dist));
	}
	g *= mix(0.78, 1.15, m) * mix(vec3(1.0), vec3(1.12, 1.05, 0.8), smoothstep(0.55, 0.85, m2) * 0.5);
	vec3 d = texture(dirt_albedo, uv * 1.25).rgb;
	vec3 gn = texture(grass_normal, uv).rgb;
	vec3 dn = texture(dirt_normal, uv * 1.25).rgb;
	float slope = 1.0 - clamp(wnorm.y, 0.0, 1.0);
	float dirt_k = clamp(smoothstep(0.68, 0.86, m2 * 0.75 + m * 0.35) * 0.55 + smoothstep(0.12, 0.3, slope), 0.0, 1.0);
	vec3 col = mix(g, d, dirt_k);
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
	if (snow_k > 0.001) {
		col = mix(col, texture(snow_albedo, uv * 0.5).rgb, snow_k);
		nrm = mix(nrm, vec3(0.5, 0.5, 1.0), snow_k * 0.8);
	}
	float rough = mix(0.95, 0.55, snow_k);
	col = apply_shore(col, rough, nrm, true);
	ALBEDO = col;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	}
}
