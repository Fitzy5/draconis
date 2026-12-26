shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// One sheet of the fog that lies around the land (WorldLight stacks a few). Clear over the land itself, solid further out,
// with a ragged border that drifts slowly.

uniform vec4 fog_color : source_color;
uniform vec4 land; // x, z, width and depth of the clear ground
uniform float fog_from = 3.0; // this far outside the land the fog begins
uniform float fog_to = 10.0; // and here nothing shows through
uniform float drift = 0.25; // world units per second

varying vec3 world;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 half_size = land.zw * 0.5;
	float outside = length(max(abs(world.xz - land.xy - half_size) - half_size, 0.0));
	vec2 at = world.xz + vec2(TIME * drift, world.y * 7.0);
	if (outside <= fog_from) {
		discard; // clear here, and most of the screen is
	}
	// The puffs may only bring the border further out, so the land itself is never covered.
	float puffs = noise(at * 0.35) * 0.65 + noise(at * 0.9) * 0.35;
	ALBEDO = fog_color.rgb;
	ALPHA = smoothstep(fog_from + puffs * (fog_to - fog_from) * 0.6, fog_to, outside);
}
