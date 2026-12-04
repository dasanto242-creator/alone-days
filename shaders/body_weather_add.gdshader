// Segunda camada do clima no corpo (next_pass do body_weather): brilho de molhado e de suor,
// gotas escorrendo pela roupa quando encharcado, gotinhas de suor no rosto e neve acumulando
// em cima dos ombros, da cabeça e da capa. Soma luz (só onde a máscara manda).
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, specular_schlick_ggx, fog_disabled;

uniform float wet = 0.0;
uniform float sweat = 0.0;
uniform float snow = 0.0;
uniform float water_line = -1.0;
instance uniform float cloth = 1.0;

varying vec3 mpos;
varying vec3 mnrm;

void vertex() {
	mpos = VERTEX;
	mnrm = NORMAL;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float h = mpos.y;
	float top = clamp(mnrm.y, 0.0, 1.0);
	float wm = clamp(wet * (1.25 + 0.6 * top) - (1.0 - clamp(h / 1.7, 0.0, 1.0)) * 0.35 * (1.0 - wet), 0.0, 1.0);
	wm = max(wm, 1.0 - smoothstep(water_line - 0.04, water_line + 0.04, h));
	// gotas escorrendo: trilhas verticais com pingos que descem
	vec2 cell = floor(vec2(mpos.x * 55.0, mpos.z * 55.0));
	float lane = hash(cell);
	float drop = smoothstep(0.9, 1.0, fract(h * 3.2 + TIME * (0.35 + 0.5 * lane) + lane * 9.0)) * step(0.82, lane);
	float drips = drop * smoothstep(0.45, 0.9, wet);
	// suor no rosto (testa e têmporas) e brilho na pele
	float face = smoothstep(1.52, 1.6, h) * smoothstep(0.0, 0.06, mpos.z) * (1.0 - cloth);
	float beads = step(0.9, hash(floor(mpos.xy * 95.0))) * face;
	float sweat_shine = sweat * ((1.0 - cloth) * 0.55 + beads * 1.4);
	float shine = clamp(wm * mix(0.9, 0.45, cloth) + sweat_shine + drips * 1.5, 0.0, 1.0);
	// neve: superfícies viradas para cima no mundo
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float sn = snow * smoothstep(0.3, 0.75, wn.y) * (0.75 + 0.25 * hash(floor(mpos.xz * 70.0)));
	ALBEDO = vec3(0.92, 0.95, 1.0) * sn;
	ROUGHNESS = mix(0.85, 0.08, shine);
	SPECULAR = 0.5 + 0.5 * shine;
	METALLIC = 0.0;
	ALPHA = clamp(shine + sn, 0.0, 1.0);
}
