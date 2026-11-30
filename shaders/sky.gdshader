shader_type sky;
// Céu com ciclo do dia: degradê que muda com a hora (azul de dia, laranja/rosa no nascer e no
// pôr do sol, azul-escuro de noite), sol ou lua (a luz principal vira a lua à noite), estrelas
// e a faixa da Via Láctea, nuvens num plano alto (mais densas e escuras com chuva/tempestade)
// e o clarão dos raios. Os valores vêm do WorldTime (atualizados de tempos em tempos).

uniform vec3 zenith : source_color = vec3(0.24, 0.39, 0.62);
uniform vec3 horizon : source_color = vec3(0.68, 0.74, 0.8);
uniform vec3 ground_color : source_color = vec3(0.3, 0.31, 0.29);
uniform sampler2D cloud_noise : filter_linear_mipmap, repeat_enable;
uniform float cloud_cover = 0.52;
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.97, 0.92);
uniform vec3 cloud_dark : source_color = vec3(0.52, 0.56, 0.62);
uniform float night = 0.0;          // 0 dia, 1 noite fechada
uniform float sunset = 0.0;         // brilho alaranjado perto do sol baixo
uniform vec3 sunset_color : source_color = vec3(1.0, 0.5, 0.25);
uniform float storm = 0.0;          // nuvens pesadas e escuras
uniform float flash = 0.0;          // relâmpago
uniform float cloud_shift = 0.0;    // nuvens andando (vento)

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	vec3 col = mix(horizon, zenith, pow(clamp(y, 0.0, 1.0), 0.5));
	if (y < 0.0) {
		col = mix(horizon, ground_color, clamp(-y * 5.0, 0.0, 1.0));
	}
	float sd = max(dot(d, LIGHT0_DIRECTION), 0.0);
	vec3 sun = LIGHT0_COLOR * min(LIGHT0_ENERGY, 2.0);
	// nascer/pôr do sol: o horizonte do lado do sol fica laranja
	float hz = pow(1.0 - clamp(abs(y), 0.0, 1.0), 4.0);
	col += sunset_color * sunset * hz * (0.35 + 0.65 * pow(sd, 3.0));
	if (night < 0.5) {
		col += sun * (pow(sd, 9.0) * 0.18 + pow(sd, 90.0) * 0.35) * (1.0 - storm * 0.8);
		col += sun * smoothstep(0.9993, 0.9997, sd) * 14.0 * (1.0 - storm);
	} else {
		// lua: disco com manchas
		float md = smoothstep(0.99955, 0.99975, sd);
		vec2 muv = (d - LIGHT0_DIRECTION).xz * 60.0;
		float spots = texture(cloud_noise, muv * 0.5 + 0.3).r;
		col += vec3(0.85, 0.88, 0.95) * md * (1.6 - spots * 0.7) * (1.0 - storm);
		col += vec3(0.25, 0.3, 0.42) * pow(sd, 40.0) * 0.5 * (1.0 - storm);
	}
	// estrelas e Via Láctea (só de noite, somem atrás das nuvens)
	float star_k = smoothstep(0.35, 0.9, night) * (1.0 - storm) * smoothstep(0.0, 0.15, y);
	if (star_k > 0.0 && !AT_CUBEMAP_PASS) {
		vec3 q = d * 260.0;
		vec3 cell = floor(q);
		float h = hash(cell);
		if (h > 0.985) {
			vec3 c = cell + 0.5 + (vec3(hash(cell + 1.3), hash(cell + 2.7), hash(cell + 4.1)) - 0.5) * 0.6;
			float s = smoothstep(0.42, 0.0, length(q - c));
			float tw = 0.6 + 0.4 * fract(h * 97.0);
			col += vec3(0.9, 0.93, 1.0) * s * tw * (h - 0.985) * 80.0 * star_k;
		}
		float band = exp(-pow(dot(d, normalize(vec3(0.3, 0.55, 0.78))) * 4.0, 2.0));
		float mw = texture(cloud_noise, d.xz / (y + 0.3) * 0.8).r;
		col += vec3(0.35, 0.38, 0.5) * band * mw * 0.12 * star_k;
	}
	// nuvens
	if (y > 0.0) {
		vec2 uv = d.xz / (y + 0.1) * 0.18 + vec2(cloud_shift, cloud_shift * 0.4);
		float n = texture(cloud_noise, uv).r * 0.62 + texture(cloud_noise, uv * 2.9 + vec2(0.31, 0.53)).r * 0.38;
		float cover = clamp(cloud_cover + storm * 0.35, 0.0, 0.98);
		float c = smoothstep(1.0 - cover, 1.0 - cover + 0.22, n);
		float thick = smoothstep(1.0 - cover + 0.05, 1.0, n);
		vec3 cc = mix(cloud_lit, cloud_dark, clamp(thick * 0.85 + storm * 0.5, 0.0, 1.0));
		cc += sun * pow(sd, 6.0) * 0.35 * (1.0 - thick) * (1.0 - night);
		cc += sunset_color * sunset * hz * 0.6 * (1.0 - thick * 0.5);
		cc += vec3(0.8, 0.85, 1.0) * flash * 1.5;
		float fade = smoothstep(0.0, 0.25, y);
		col = mix(col, cc, c * fade * 0.94);
	}
	col += vec3(0.6, 0.65, 0.8) * flash * 0.5;
	COLOR = col;
}
