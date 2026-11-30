shader_type spatial;
// Vidro/escuro das janelas: de dia quase preto; de noite acende com luz quente de vela
// (cada janela com um brilho um pouco diferente, algumas apagadas).
render_mode specular_schlick_ggx;

uniform vec3 day_color : source_color = vec3(0.07, 0.065, 0.06);
uniform vec3 glow_color : source_color = vec3(1.0, 0.62, 0.28);
global uniform float night;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 cell = floor(wpos * 0.9);
	float h = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float on = step(0.3, h) * smoothstep(0.3, 0.8, night);
	float flicker = 0.85 + 0.15 * sin(TIME * (2.0 + h * 3.0) + h * 20.0);
	ALBEDO = day_color;
	ROUGHNESS = 0.35;
	EMISSION = glow_color * on * (0.8 + h * 0.8) * flicker * 1.6;
}
