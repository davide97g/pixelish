// Pavimento (o soffitto, con flip): griglia synthwave in prospettiva che scorre con la camera. Sul bordo dove
// corre il pixel le righe stanno ferme col mondo, verso lo spettatore scorrono più veloci (parallasse).
// Ogni rettangolo è alto `height` pixel; la x viene dal mondo (VERTEX), quindi i pezzi di soffitto combaciano.
shader_type canvas_item;

global uniform float beat;
global uniform float drop;

uniform vec4 base : source_color;
uniform vec4 line : source_color;
uniform float cam_px = 0.0;    // x della camera in pixel di mondo
uniform float height = 800.0;
uniform float flip = 0.0;

varying vec2 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	float d = (flip > 0.5 ? 1.0 - UV.y : UV.y) * height;
	float k = 260.0;
	float sc = (d + k) / k;
	float sx = lp.x - cam_px - 300.0;                 // punto di fuga sopra il pixel
	float gx = sx / sc + 300.0 + cam_px;
	float fx = abs(fract(gx / 64.0) - 0.5) * 64.0 * sc;
	float z = k / (d + k);
	float fz = abs(fract(z * 9.0) - 0.5) / 9.0;
	float wz = fz * (d + k) * (d + k) / k;
	float l = max(smoothstep(2.4, 0.0, fx), smoothstep(2.4, 0.0, wz));
	vec3 col = base.rgb * (1.0 - 0.4 * smoothstep(0.0, 500.0, d));
	col += line.rgb * l * (0.4 + 0.45 * beat) * (0.45 + 0.55 * smoothstep(0.0, 60.0, d));
	col += line.rgb * exp(-d / 9.0) * (0.7 + 0.6 * beat);
	col += line.rgb * exp(-d / 80.0) * 0.14 * (1.0 + drop * beat);
	COLOR = vec4(col, 1.0);
}
