shader_type spatial;
// Water surface of the overworld (M13-T3, dark look M27-T9): slow, nearly black water with thin glints in fine pixels,
// continuous across tiles. TerrainView gives the colors from the Palette.
render_mode blend_mix, cull_back;

uniform vec4 deep : source_color;
uniform vec4 shallow : source_color;
uniform vec4 glint : source_color;
uniform float cover = 0.94;
uniform float shine = 0.0; // how much it glows by itself: embers in the battlefields

const float PIXELS = 40.0; // per tile of the map

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += 0.025 * sin(TIME * 1.2 + world.x * 2.6) * cos(TIME * 0.9 + world.z * 2.2);
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 texel = floor(world.xz * PIXELS);
	vec2 place = texel / PIXELS;
	float swell = sin(TIME * 0.5 + place.x * 1.3 + place.y * 0.8) * sin(TIME * 0.35 - place.y * 1.6 + place.x * 0.5);
	// Thin crests across the water, broken into short pieces; the waves differ in length, so that no pattern shows.
	float bend = sin(place.x * 1.1 + TIME * 0.3) * 0.9 + sin(place.x * 2.7 - TIME * 0.2) * 0.5 + sin(place.x * 6.3 + TIME * 0.4) * 0.25;
	float crest = sin(place.y * 26.0 + bend * 3.0);
	float where = sin(place.x * 2.9 + place.y * 3.7 + TIME * 0.4) * sin(place.x * 1.3 - place.y * 4.9 - TIME * 0.3);
	float grain = hash(texel + floor(TIME * 3.0)) - 0.5;
	float shades = floor((smoothstep(-0.5, 0.7, swell) + crest * 0.12 + grain * 0.12) * 5.0) / 5.0;
	vec3 color = mix(deep.rgb, shallow.rgb, clamp(shades, 0.0, 1.0));
	float shining = step(1.42, crest + where * 0.8 + grain * 0.25);
	ALBEDO = mix(color, glint.rgb, shining * 0.6);
	EMISSION = glint.rgb * shining * 0.1 + color * shine;
	ALPHA = cover;
	ROUGHNESS = 0.35;
}
