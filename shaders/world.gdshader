// Blocchi, punte e molle (sprite statici dell'atlante): il neon si accende sulla cassa e un'onda di luce
// corre lungo il livello a tempo.
shader_type canvas_item;

global uniform float beat;
global uniform float mtime;
global uniform float drop;

varying float wx;

void vertex() {
	wx = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).x;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float neonish = smoothstep(0.55, 0.9, mx) * smoothstep(0.1, 0.45, mx - mn + (mx > 0.95 ? 0.3 : 0.0));
	float wave = pow(0.5 + 0.5 * sin(wx * 0.012 - mtime * 5.0), 10.0);
	c.rgb += c.rgb * neonish * (0.35 * beat + 0.45 * wave + 0.2 * drop * beat);
	COLOR = c;
}
