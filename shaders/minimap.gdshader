shader_type canvas_item;
// Minimapa redondo: recorta o mapa do mundo em volta do jogador, girado com a câmera.
uniform sampler2D map_tex : source_color, filter_linear_mipmap;
uniform vec2 center_uv = vec2(0.5);
uniform float radius_uv = 0.06;
uniform float rot = 0.0;
uniform float dark = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float c = cos(rot);
	float s = sin(rot);
	vec2 q = vec2(c * p.x - s * p.y, s * p.x + c * p.y);
	vec3 col = texture(map_tex, center_uv + q * radius_uv).rgb;
	// noite: mais escuro e azulado
	col = mix(col, col * vec3(0.55, 0.62, 0.85), dark);
	// borda escura e anel claro
	col *= mix(1.0, 0.55, smoothstep(0.8, 1.0, r));
	float ring = smoothstep(0.9, 0.94, r) * (1.0 - smoothstep(0.97, 1.0, r));
	col = mix(col, vec3(0.86, 0.8, 0.62), ring * 0.85);
	COLOR = vec4(col, 1.0 - smoothstep(0.985, 1.0, r));
}
