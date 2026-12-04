// Sfondo intero in un passaggio solo (niente cicli in GDScript): cielo a gradiente, nebulosa, stelle, sole
// synthwave a righe, raggi sul drop, montagne al neon, equalizzatore sulla musica vera, città con le finestre che
// si accendono, foschia sull'orizzonte. Parallasse da `cam` (pixel di mondo), tempo e battito dagli uniform globali.
shader_type canvas_item;

global uniform float beat;   // 1 sulla cassa, scende a 0 nel battito
global uniform float drop;   // 0..1 quanto la sezione è un drop
global uniform float mtime;  // secondi (musica)

uniform vec4 top_col : source_color;
uniform vec4 bot_col : source_color;
uniform vec4 neon : source_color;
uniform vec4 accent : source_color;
uniform vec2 cam = vec2(0.0);
uniform float rays_turn = 0.0;
uniform float spec[16];

float h1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * vec2(960.0, 540.0);
	float pulse = beat;
	vec3 col = mix(top_col.rgb, bot_col.rgb, smoothstep(0.0, 0.85, UV.y));
	col *= 1.0 + 0.35 * pulse * drop;

	// nebulosa che scorre piano
	vec2 np = p * 0.0035 + vec2(cam.x * 0.00004 + mtime * 0.012, mtime * 0.004);
	float n = vnoise(np) * 0.55 + vnoise(np * 2.2 + 7.0) * 0.3 + vnoise(np * 4.7 + 3.0) * 0.15;
	n = smoothstep(0.42, 0.9, n);
	vec3 neb = mix(neon.rgb, accent.rgb, vnoise(np * 0.6 + 11.0));
	col += neb * n * (0.22 + 0.1 * pulse) * (1.0 - UV.y * 0.7);

	// stelle (una per cella al massimo), brillano a tempo
	vec2 sp = p + vec2(cam.x * 0.02, 0.0);
	vec2 cell = floor(sp / 26.0);
	float hs = h2(cell);
	if (hs > 0.8) {
		vec2 c = (cell + 0.2 + 0.6 * vec2(h2(cell + 1.3), h2(cell + 2.7))) * 26.0;
		float d = length(sp - c);
		float tw = 0.45 + 0.55 * sin(mtime * (1.3 + hs * 3.0) + hs * 40.0);
		float big = step(0.97, hs);
		float s = mix(1.3, 2.4 + 1.5 * pulse, big);
		float star = smoothstep(s, 0.0, d) + big * 0.5 * smoothstep(9.0, 0.0, d) * (smoothstep(1.2, 0.0, abs(sp.x - c.x)) + smoothstep(1.2, 0.0, abs(sp.y - c.y)));
		col += vec3(1.0) * star * tw * (1.0 - UV.y * 0.8);
	}

	// sole synthwave
	vec2 sc = vec2(700.0, 205.0 + cam.y * 0.05);
	float r = 112.0 + 7.0 * pulse;
	vec2 d = p - sc;
	float dl = length(d);
	// raggi che girano a scatti sul drop
	float ang = atan(d.y, d.x) - rays_turn;
	float ray = smoothstep(0.42, 0.5, fract(ang / (6.28318 / 10.0))) - smoothstep(0.92, 1.0, fract(ang / (6.28318 / 10.0)));
	col += vec3(1.0) * ray * (0.06 + 0.08 * pulse) * drop * smoothstep(950.0, 120.0, dl);
	col += neon.rgb * exp(-max(dl - r, 0.0) / 80.0) * (0.32 + 0.25 * pulse) * step(r, dl);
	if (dl < r + 1.5) {
		float k = (d.y + r) / (2.0 * r);
		vec3 sun = mix(vec3(1.0, 0.93, 0.4), vec3(1.0, 0.22, 0.55), smoothstep(0.1, 0.95, k));
		sun += vec3(0.25) * pulse;
		float stripe = mod(d.y - mtime * 16.0, 22.0);
		float cut = step(0.45, k) * step(stripe, (k - 0.42) * 34.0);
		col = mix(col, sun, smoothstep(r + 1.5, r - 1.0, dl) * (1.0 - cut));
	}

	// montagne lontane: creste a punta, filo al neon, righe orizzontali
	float mx = p.x + cam.x * 0.08;
	float gy2 = 395.0 + cam.y * 0.08;
	float tri = abs(fract(mx / 210.0) - 0.5) * 2.0;
	float seg = floor(mx / 210.0);
	float mh = (95.0 + 80.0 * h1(seg)) * (1.0 - tri) + 18.0 * vnoise(vec2(mx * 0.03, seg));
	float ridge = gy2 - mh;
	if (p.y > ridge) {
		vec3 mc = mix(top_col.rgb, bot_col.rgb, 0.55) * 0.55;
		float lines = smoothstep(1.2, 0.0, abs(mod(p.y - gy2, 14.0) - 7.0) - 5.5) * 0.12;
		mc += neon.rgb * lines * smoothstep(gy2 + 60.0, ridge, p.y);
		col = mc + neon.rgb * smoothstep(3.5, 0.0, p.y - ridge) * (0.8 + 0.4 * pulse);
	}

	// equalizzatore gigante sull'orizzonte, dietro la città
	float gy = 410.0 + cam.y * 0.12;
	float bx = p.x / 30.0;
	float bi = floor(bx);
	float fb = fract(bx);
	int band = int(abs(mod(bi, 32.0) - 15.5));
	float lev = clamp(spec[clamp(band, 0, 15)], 0.0, 1.0);
	float eqh = 40.0 + lev * 250.0;
	if (p.y > gy - eqh && p.y < gy && fb > 0.12 && fb < 0.88) {
		float led = step(0.3, fract((gy - p.y) / 9.0));
		vec3 ec = mix(accent.rgb, neon.rgb, clamp((gy - p.y) / 220.0, 0.0, 1.0));
		col = mix(col, ec, 0.5 * led);
	}

	// città: palazzi a parallasse, filo al neon sul tetto, finestre che si accendono e spengono
	float cx = p.x + cam.x * 0.15;
	float bw = 52.0;
	float ci = floor(cx / bw);
	float bxx = cx - ci * bw;
	float bh = 40.0 + pow(h1(ci * 7.13), 1.6) * 190.0;
	float top = gy - bh;
	if (h1(ci * 1.7 + 0.3) < 0.22) top = 1e4;   // qualche buco: si vede l'equalizzatore
	if (bxx < bw - 6.0 && p.y > top) {
		vec3 far = mix(top_col.rgb, bot_col.rgb, 0.45) * 0.42;
		col = far;
		col += neon.rgb * smoothstep(3.0, 0.0, p.y - top) * (0.7 + 0.5 * pulse);
		vec2 w = vec2(bxx - 8.0, p.y - top - 12.0);
		vec2 wc = floor(w / 18.0);
		vec2 wf = w - wc * 18.0;
		if (w.x > 0.0 && w.y > 0.0 && wc.x < 2.0 && wf.x < 9.0 && wf.y < 7.0) {
			float hw = h2(vec2(ci, wc.y * 3.0 + wc.x));
			float on = step(0.55, fract(hw * 7.0 + floor(mtime * 0.4 + hw * 9.0) * 0.37));
			vec3 wcol = mix(accent.rgb, neon.rgb, step(0.5, hw));
			col += wcol * on * (0.35 + 0.45 * pulse);
		}
		// antenna con la luce rossa
		if (h1(ci * 3.1) > 0.75 && abs(bxx - 23.0) < 1.5 && p.y > top - 18.0) col = far * 1.5;
	}
	if (h1(ci * 3.1) > 0.75 && length(vec2(bxx - 23.0, p.y - (top - 20.0))) < 3.0) col = vec3(1.0, 0.25, 0.35) * (0.5 + 0.5 * step(0.5, fract(mtime * 0.9 + h1(ci))));

	// foschia sull'orizzonte
	col += neon.rgb * exp(-abs(p.y - gy) / 30.0) * 0.18;
	COLOR = vec4(col, 1.0);
}
