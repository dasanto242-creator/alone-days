// Tecido da capa (dos dois lados): trama leve, barra mais escura, molhado escurece e brilha um
// pouco, neve acumula na parte de cima voltada para o céu.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec4 color : source_color = vec4(0.24, 0.3, 0.22, 1.0);
uniform float wet = 0.0;
uniform float snow = 0.0;

void fragment() {
	vec2 uv = UV;
	float weave = 0.93 + 0.07 * sin(uv.x * 220.0) * sin(uv.y * 260.0);
	float hem = 1.0 - smoothstep(0.92, 0.97, uv.y) * 0.25;
	vec3 c = color.rgb * weave * hem;
	c *= mix(1.0, 0.6, wet);
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float sn = snow * smoothstep(0.25, 0.7, abs(wn.y)) * (1.0 - uv.y * 0.6);
	ALBEDO = mix(c, vec3(0.92, 0.94, 0.98), sn);
	ROUGHNESS = mix(0.95, 0.55, wet);
	SPECULAR = 0.3 + wet * 0.3;
	BACKLIGHT = c * 0.25;
}
