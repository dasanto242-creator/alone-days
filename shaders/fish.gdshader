shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Peixe (malha feita em código: scripts/fishing/fish_model.gd). Cor por vértice (dorso, flancos,
// barriga e desenho de cada espécie). Comprimento 1 no eixo z: cabeça em -0,5, ponta do rabo em +0,5.
// swim: nadando/debatendo (o corpo ondula mais para o rabo); spoil: peixe passando (cor apagada, fosco).
uniform float swim = 0.0;
uniform float freq = 7.0;
uniform float phase = 0.0;
uniform float spoil = 0.0;
uniform float wet = 1.0;
varying float along;

void vertex() {
	along = clamp(VERTEX.z + 0.5, 0.0, 1.0);
	float a = swim * pow(along, 1.7) * 0.16;
	float w = sin(TIME * freq + phase - along * 4.2);
	VERTEX.x += w * a;
	// a cabeça balança um pouco ao contrário (o peixe não é um pêndulo rígido)
	VERTEX.x -= sin(TIME * freq + phase) * swim * 0.015 * (1.0 - along);
}

void fragment() {
	vec3 c = COLOR.rgb;
	float g = dot(c, vec3(0.3, 0.55, 0.15));
	c = mix(c, vec3(g * 0.82, g * 0.78, g * 0.66), spoil * 0.75);
	ALBEDO = c;
	float fin = COLOR.a < 0.5 ? 1.0 : 0.0;
	ROUGHNESS = mix(mix(0.22, 0.55, fin), 0.8, spoil) + (1.0 - wet) * 0.3;
	SPECULAR = mix(0.75, 0.3, spoil);
	METALLIC = 0.18 * (1.0 - fin) * (1.0 - spoil) * wet;
	RIM = 0.25 * wet;
	RIM_TINT = 0.4;
}
