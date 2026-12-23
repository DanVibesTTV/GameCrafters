shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;

void fragment() {
	vec2 p = SCREEN_UV * 2.0 - 1.0;
	p += p * dot(p, p) * 0.03;
	vec2 uv = p * 0.5 + 0.5;
	vec3 col = texture(screen_tex, uv).rgb;
	col *= 0.88 + 0.12 * sin(uv.y * 240.0 * TAU);
	col *= 0.97 + 0.03 * sin(TIME * 12.0);
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		col = vec3(0.0);
	}
	COLOR = vec4(col, 1.0);
}
