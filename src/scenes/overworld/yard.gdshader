shader_type spatial;
render_mode cull_disabled;
// Trodden ground under a place on the map (YardMaterial), on the top of a flat disc: grains and small stones in fine pixels
// that stay in their place in the world, thinner towards a ragged edge, as wide as on the ground around it (ground.gdshader).

uniform vec3 color : source_color = vec3(0.5);
uniform float radius = 0.5; // of the disc's top, before the node's scale
uniform float shine = 0.18;

const float PIXELS = 40.0; // per tile

varying vec3 world;
varying vec2 local;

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
	local = VERTEX.xz / radius;
}

void fragment() {
	vec2 fine = world.xz * PIXELS;
	vec2 texel = floor(fine);
	float seen = 1.0 - smoothstep(0.7, 1.8, max(length(dFdx(fine)), length(dFdy(fine))));
	vec2 place = texel / PIXELS;
	float soft = noise(place * 3.0) * 0.6 + noise(place * 8.0 + 4.0) * 0.4;
	float grain = hash(texel) - 0.5;
	float edge = length(local) + (soft - 0.5) * 0.3 + grain * 0.1;
	if (edge > 0.88) {
		discard;
	}
	float light = floor(soft * 6.0) / 6.0 * 0.4 - 0.22 - smoothstep(0.6, 0.88, edge) * 0.2;
	light += (grain * 0.13 + step(0.95, hash(floor(texel / 2.0) + 5.0)) * 0.12) * seen;
	ALBEDO = color * (1.0 + light) * (1.0 + light);
	EMISSION = ALBEDO * shine;
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
