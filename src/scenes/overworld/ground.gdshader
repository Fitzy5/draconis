shader_type spatial;
// The overworld ground (M27-T9). The vertex color, in sRGB, is the land; its alpha says how near the road is. The road
// shines a little by itself, so that it is found in the shadow of trees and mountains too. On top of it lie fine pixels that stay in their place in the
// world: soft patches and short blades on open ground, grains and ruts on the road, layers on steep rock.

uniform float shine = 0.16;
uniform vec3 road_color; // in sRGB, like the vertex colors

const float PIXELS = 40.0; // per tile

varying vec3 world;
varying vec3 slope;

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
	slope = NORMAL;
}

void fragment() {
	vec2 fine = world.xz * PIXELS;
	vec2 texel = floor(fine);
	// Far away, where a texel is smaller than a pixel, they would only flicker.
	float seen = 1.0 - smoothstep(0.7, 1.8, max(length(dFdx(fine)), length(dFdy(fine))));
	vec2 place = texel / PIXELS;
	// Land and road meet in a ragged edge of whole pixels.
	float road = step(0.5, COLOR.a + (noise(place * 5.0 + 3.0) - 0.5) * 0.7 + (hash(texel + 2.0) - 0.5) * 0.25);
	vec3 base = mix(COLOR.rgb, road_color * 0.86, road);

	float patches = floor((noise(place * 2.3) * 0.6 + noise(place * 6.0 + 9.0) * 0.4) * 6.0) / 6.0 - 0.42;
	float grain = hash(texel) - 0.5;
	// Blades: columns of three or four texels, light at the top and dark at the root.
	vec2 blade = vec2(texel.x, floor(texel.y / 4.0 + hash(vec2(texel.x, 3.0)) * 4.0));
	float along = fract(texel.y / 4.0 + hash(vec2(texel.x, 3.0)) * 4.0);
	float grass = step(0.72, hash(blade + 17.0)) * (0.5 - along);
	float meadow = patches * 0.3 + (grain * 0.13 + grass * 0.42) * seen;
	float worn = patches * 0.14 + (grain * 0.12 - step(0.93, hash(floor(texel / 2.0) + 5.0)) * 0.13) * seen;
	float layers = floor(noise(vec2(place.x * 1.5 + place.y, world.y * 9.0)) * 4.0) / 4.0 - 0.4;
	float rock = layers * 0.4 + grain * 0.14 * seen;
	float light = mix(mix(meadow, rock, smoothstep(0.88, 0.7, normalize(slope).y)), worn, road);

	vec3 srgb = base * (1.0 + light);
	vec3 color = mix(pow((srgb + 0.055) / 1.055, vec3(2.4)), srgb / 12.92, lessThan(srgb, vec3(0.04045)));
	ALBEDO = color;
	EMISSION = color * road * shine;
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
}
