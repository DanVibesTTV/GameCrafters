shader_type spatial;
// Draws numbers instead of colors: which material and part a pixel shows, how
// light it is and how far away. SpriteMaker turns them into pixel art.
render_mode unshaded, fog_disabled, shadows_disabled, cull_back;

uniform float ra = 1.0;
uniform float rb = 1.0;
uniform float len = 1.0;
uniform vec3 squash = vec3(1.0);
uniform float mat = 1.0;
uniform float part = 1.0;
uniform float far = 0.0;
// Faces seen up close get less shadow.
uniform float soft = 0.0;
uniform float streaks = 0.0;
varying vec3 normal_view;
varying vec3 at;

void vertex() {
	// The mesh is a unit ball cut in half; UV2.x says to which end a half belongs.
	float r = mix(ra, rb, UV2.x);
	vec3 dir = VERTEX;
	at = dir;
	VERTEX = dir * r * squash + vec3(0.0, len * UV2.x, 0.0);
	normal_view = (MODELVIEW_MATRIX * vec4(normalize(dir / squash), 0.0)).xyz;
}

void fragment() {
	float light = dot(normalize(normal_view), normalize(vec3(-0.45, 0.7, 0.65)));
	light += streaks * sin(atan(at.z, at.y) * 11.0 + at.x * 2.0);
	float shade = light > 0.76 + soft * 0.5 ? 2.0 : (light < 0.14 - soft ? 0.0 : 1.0);
	float away = clamp((-VERTEX.z - 60.0) / 80.0, 0.0, 1.0);
	// Dark values do not come out exactly, so everything starts at 64.
	ALBEDO = vec3(mat * 16.0 + far * 8.0 + 68.0, part * 12.0 + shade * 4.0 + 66.0, away * 180.0 + 64.0) / 255.0;
}
