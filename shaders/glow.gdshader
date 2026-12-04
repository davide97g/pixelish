// Bagliore additivo dietro i blocchi: respira sul battito.
shader_type canvas_item;
render_mode blend_add;

global uniform float beat;
global uniform float drop;

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	c.rgb *= c.a * (0.55 + 0.6 * beat + 0.3 * drop);
	COLOR = vec4(c.rgb, 1.0);
}
