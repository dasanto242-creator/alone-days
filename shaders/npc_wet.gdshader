// Moradores na chuva: roupa e cabelo escurecem conforme o chão molha (variável global wetness
// do WorldTime). Só a camada que escurece (barata); o brilho fica para o jogador.
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_back, fog_disabled;

global uniform float wetness;
instance uniform float cloth = 1.0;
varying vec3 mnrm;
varying float h;

void vertex() {
	mnrm = NORMAL;
	h = VERTEX.y;
}

void fragment() {
	float top = clamp(mnrm.y, 0.0, 1.0);
	float wm = clamp(wetness * (1.1 + 0.6 * top), 0.0, 1.0);
	ALBEDO = mix(vec3(1.0), vec3(mix(0.82, 0.6, cloth)), wm);
}
