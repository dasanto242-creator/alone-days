// Pano pendurado (roupa no varal, bandeira): preso em cima, balança com o vento (direção e força
// do WorldTime) e ondula; molhado na chuva fica mais pesado e mexe menos.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec4 color : source_color = vec4(0.88, 0.85, 0.78, 1.0);
uniform float phase = 0.0;
global uniform vec3 wind_dir;
global uniform float wind_strength;
global uniform float wetness;

void vertex() {
	// y local: 0.375 em cima (preso) a -0.375 embaixo
	float hang = clamp((0.375 - VERTEX.y) / 0.75, 0.0, 1.0);
	vec3 wd = (inverse(MODEL_MATRIX) * vec4(wind_dir, 0.0)).xyz;
	float t = TIME * (1.4 + wind_strength * 3.0) + phase;
	float k = wind_strength * (1.0 - wetness * 0.6);
	float wave = sin(t + VERTEX.x * 4.0 + VERTEX.y * 3.0) * 0.5 + 0.5;
	VERTEX.z += (wd.z * 0.35 * k + sin(t * 1.3 + VERTEX.x * 5.0) * 0.04 * (0.3 + k)) * hang * (0.6 + wave * 0.6);
	VERTEX.x += wd.x * 0.12 * k * hang * hang;
	VERTEX.y += sin(t * 0.9) * 0.01 * hang;
}

void fragment() {
	ALBEDO = color.rgb * mix(1.0, 0.7, wetness);
	ROUGHNESS = 0.95;
	BACKLIGHT = color.rgb * 0.35;
}
