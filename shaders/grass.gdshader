shader_type spatial;
// Grama, flores e arbustos em geometria (sem textura nem recorte por transparência: no celular
// isso é bem mais leve). Cor por vértice (base escura, ponta clara) x cor da instância.
// Vento em ondas que atravessam o campo, o corpo do jogador afasta a grama e a rajada do dragão
// deita tudo em volta. Longe, os tufos encolhem até sumir (sem "estalo" no limite).
render_mode cull_disabled, specular_schlick_ggx;

global uniform vec3 player_pos;
global uniform vec4 wind_gust;
global uniform float wind_gust_radius;
uniform float wind_strength = 0.09;
uniform float fade_start = 18.0;
uniform float fade_end = 30.0;

varying vec3 vcol;

// vento do clima (WorldTime): tempestade/ventania sacode mais
global uniform float weather_wind;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = UV.y;
	float bend = h * h;
	float dist = length(origin - CAMERA_POSITION_WORLD);
	float shrink = 1.0 - smoothstep(fade_start, fade_end, dist);
	VERTEX.y *= shrink;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// vento: ondas largas que correm pelo campo + tremor fino
	float wave = sin(dot(origin.xz, vec2(0.11, 0.07)) - TIME * 1.7) * 0.5 + 0.5;
	float ws = wind_strength * (1.0 + weather_wind * 2.6);
	vec3 push = vec3(0.7, 0.0, 0.35) * (wave * wave * 1.6 + 0.25) * ws;
	push.x += sin(TIME * (4.3 + weather_wind * 3.0) + origin.x * 3.1 + origin.z * 1.7) * ws * 0.25;
	// jogador passando por cima
	vec3 away = origin - player_pos;
	float pd = length(away.xz);
	push += vec3(away.x, 0.0, away.z) / max(pd, 0.05) * smoothstep(0.9, 0.15, pd) * 0.35;
	// rajada do dragão (decolando/pousando)
	vec3 g = origin - wind_gust.xyz;
	float gd = length(g.xz);
	float gk = wind_gust.w * smoothstep(wind_gust_radius, 0.0, gd);
	push += vec3(g.x, 0.0, g.z) / max(gd, 0.1) * gk * (0.6 + 0.4 * sin(TIME * 14.0 + gd * 2.0));
	wp += push * bend;
	wp.y -= length(push.xz) * bend * 0.35;   // deitando, a ponta desce
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.55));
	vcol = COLOR.rgb * COLOR.rgb;   // cores dos vértices estão em sRGB: aproxima para linear
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = vcol;
	ROUGHNESS = 0.88;
	SPECULAR = 0.22;
	BACKLIGHT = vcol * 0.3;
}
