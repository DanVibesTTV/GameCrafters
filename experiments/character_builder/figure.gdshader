shader_type spatial;
// Draws numbers instead of colors: which material and part a pixel shows, how
// light it is and how far away. SpriteMaker turns them into pixel art.
render_mode unshaded, fog_disabled, shadows_disabled, cull_back;

uniform float ra = 1.0;
uniform float rb = 1.0;
uniform float len = 1.0;
uniform vec3 squash = vec3(1.0);
uniform vec3 squash_end = vec3(1.0);
// 1 where an end is cut off straight, like the hem of a sleeve.
uniform vec2 flat_ends = vec2(0.0);
uniform float mat = 1.0;
uniform float part = 1.0;
uniform float far = 0.0;
// Darker than "low" is shadow, lighter than "high" is a highlight.
uniform float low = 0.14;
uniform float high = 0.76;
// Light and dark strands of hair: how strong, how many around the head, and how
// much they turn from top to bottom. They run over the whole head.
uniform vec3 streaks = vec3(0.0);
uniform mat4 to_head;
uniform mat4 from_head;
// Hair under a hat ends at this height of the head.
uniform float rim = 1000.0;
// How much of the front is open, at the hips and at the shoulders (1 is all of it).
uniform vec2 open_front = vec2(-1.0);
uniform mat4 to_torso;
varying vec3 on_torso;
varying vec3 normal_view;
varying vec3 on_head;

void vertex() {
	// The mesh is a unit ball cut in half; UV2.x says to which end a half belongs.
	float r = mix(ra, rb, UV2.x);
	vec3 dir = VERTEX;
	vec3 wide = mix(squash, squash_end, UV2.x);
	bool straight = mix(flat_ends.x, flat_ends.y, UV2.x) > 0.5;
	VERTEX = dir * r * wide * vec3(1.0, straight ? 0.0 : 1.0, 1.0) + vec3(0.0, len * UV2.x, 0.0);
	// Between a thick and a thin end the surface leans towards the thin one.
	float lean = clamp((ra - rb) / max(len, 0.01), -1.0, 1.0) * (1.0 - smoothstep(0.0, 0.3, abs(dir.y)));
	normal_view = (MODELVIEW_MATRIX * vec4(normalize(dir / wide + vec3(0.0, lean, 0.0)), 0.0)).xyz;
	on_torso = (to_torso * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	on_head = (to_head * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (on_head.y > rim) {
		on_head.y = rim;
		VERTEX = (inverse(MODEL_MATRIX) * from_head * vec4(on_head, 1.0)).xyz;
	}
}

void fragment() {
	if (on_torso.x > 0.0 && abs(on_torso.z) < mix(open_front.x, open_front.y, clamp(on_torso.y, 0.0, 1.1))) {
		discard;
	}
	float light = dot(normalize(normal_view), normalize(vec3(-0.45, 0.7, 0.65)));
	light += streaks.x * sin(atan(on_head.z, on_head.x) * streaks.y + on_head.y * streaks.z);
	float shade = light > high ? 2.0 : (light < low ? 0.0 : 1.0);
	float away = clamp((-VERTEX.z - 60.0) / 80.0, 0.0, 1.0);
	// Dark values do not come out exactly, so everything starts at 64.
	ALBEDO = vec3(mat * 16.0 + far * 8.0 + 68.0, part * 12.0 + shade * 4.0 + 66.0, away * 180.0 + 64.0) / 255.0;
}
