shader_type spatial;
// Folhagem em cartões (agulhas dos pinheiros, grama, pinheiros de longe): recorte por
// transparência, balanço com o vento, normais "arredondadas" e luz atravessando as folhas.
render_mode cull_disabled, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float alpha_cut = 0.42;
uniform float wind_strength = 0.12;
uniform float wind_speed = 1.3;
// 0 = grama (balança a ponta), 1 = árvore (balança mais longe do tronco e no alto)
uniform float mode = 0.0;
uniform float tree_height = 10.0;
uniform float translucency = 0.4;
uniform float base_shade = 0.55;
// rajada do dragão: árvores perto se curvam para longe dele (força pelo alto da árvore)
global uniform vec4 wind_gust;
global uniform float wind_gust_radius;

varying float vshade;
varying vec3 vcol;
// neve nas árvores: terra da neve (global snowland = x, z, raio) e acima da linha de neve
global uniform vec4 snowland;
global uniform float snow_cover;
varying float vsnow;

// vento do clima (WorldTime): tempestade/ventania sacode mais
global uniform float weather_wind;
// galhos baixos e folhas que o jogador toca ao passar se afastam do corpo (v0.9)
global uniform vec3 player_pos;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = TIME * wind_speed + dot(origin.xz, vec2(0.13, 0.07));
	float w;
	if (mode < 0.5) {
		w = (1.0 - UV.y);
		w *= w;
		vshade = mix(base_shade, 1.0, 1.0 - UV.y);
		NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.75));
	} else {
		float h = clamp(VERTEX.y / tree_height, 0.0, 1.0);
		float r = length(VERTEX.xz);
		w = h * 0.35 + r * 0.12;
		vshade = mix(base_shade, 1.0, clamp(h * 0.6 + r * 0.22, 0.0, 1.0));
		vec3 c = vec3(0.0, VERTEX.y * 0.85 + tree_height * 0.08, 0.0);
		NORMAL = normalize(mix(NORMAL, normalize(VERTEX - c), 0.8));
	}
	t *= 1.0 + weather_wind * 0.8;
	vec3 gust = vec3(sin(t) + 0.4 * sin(t * 2.3 + 1.7) + weather_wind * 1.2, 0.0, 0.6 * sin(t * 0.83 + 0.9)) * wind_strength * (1.0 + weather_wind * 1.8) * w;
	vec3 gd = origin - wind_gust.xyz;
	float gdist = length(gd.xz);
	float gk = wind_gust.w * smoothstep(wind_gust_radius * 1.4, 0.0, gdist);
	if (gk > 0.001) {
		float hk = mode < 0.5 ? w : clamp(VERTEX.y / tree_height, 0.0, 1.0);
		gust += vec3(gd.x, 0.0, gd.z) / max(gdist, 0.1) * gk * hk * hk * (mode < 0.5 ? 0.4 : 1.6)
			* (0.75 + 0.25 * sin(TIME * 9.0 + gdist));
	}
	vec3 tp = wp - (player_pos + vec3(0.0, 1.2, 0.0));
	float td = length(tp);
	if (td < 1.6) {
		// empurra para longe (mais nas pontas, que são finas) e dobra um pouco para baixo
		float flex = mode < 0.5 ? w : clamp(length(VERTEX.xz) * 0.35, 0.0, 1.0);
		gust += normalize(tp + vec3(0.0, 0.001, 0.0)) * smoothstep(1.6, 0.25, td) * 0.45 * flex;
		gust.y -= smoothstep(1.6, 0.25, td) * 0.12 * flex;
	}
	VERTEX += (inverse(MODEL_MATRIX) * vec4(gust, 0.0)).xyz;
	vcol = COLOR.rgb;
	float sd = length(origin.xz - snowland.xy);
	float region = snowland.z > 0.0 ? smoothstep(snowland.z, snowland.z * 0.6, sd) : 0.0;
	float high = smoothstep(112.0, 132.0, wp.y);
	// neve assenta no que está virado para cima (galhos de cima mais brancos)
	float up = smoothstep(-0.1, 0.7, NORMAL.y);
	vsnow = clamp(max(region, high) * (0.35 + 0.5 * up) + snow_cover * 0.25 * up, 0.0, 0.85) * (mode > 0.5 ? 1.0 : 0.6);
}

void fragment() {
	// mesmo lado iluminado na frente e no verso do cartão (o Godot inverte a normal no verso)
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = mix(c.rgb * tint.rgb * vcol, vec3(0.86, 0.9, 0.96), vsnow) * vshade;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
	BACKLIGHT = c.rgb * translucency;
}
