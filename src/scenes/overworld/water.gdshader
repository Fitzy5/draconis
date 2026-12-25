shader_type spatial;
// Water surface of the overworld (M13-T3, dark look M27-T9): slow, nearly black water with a few long glints, continuous
// across tiles. TerrainView gives the colors from the Palette.
render_mode blend_mix, cull_back;

uniform vec4 deep : source_color;
uniform vec4 shallow : source_color;
uniform vec4 glint : source_color;
uniform float cover = 0.94;
uniform float shine = 0.0; // how much it glows by itself: embers in the battlefields

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += 0.025 * sin(TIME * 1.2 + world.x * 2.6) * cos(TIME * 0.9 + world.z * 2.2);
}

void fragment() {
	float swell = sin(TIME * 0.5 + world.x * 1.3 + world.z * 0.8) * sin(TIME * 0.35 - world.z * 1.6 + world.x * 0.5);
	// Long and thin across the water; the second and third waves differ in length, so that no pattern shows.
	float bend = sin(world.x * 1.1 + TIME * 0.3) * 0.9 + sin(world.x * 2.7 - TIME * 0.2) * 0.4;
	float wave = sin(world.z * 7.0 + bend * 2.0) * sin(world.x * 1.7 + world.z * 2.3 + TIME * 0.5)
			* sin(world.x * 0.73 - world.z * 1.9 - TIME * 0.35);
	vec3 color = mix(deep.rgb, shallow.rgb, smoothstep(-0.4, 0.6, swell));
	float shining = smoothstep(0.62, 0.72, wave);
	ALBEDO = mix(color, glint.rgb, shining);
	EMISSION = glint.rgb * shining * 0.25 + color * shine;
	ALPHA = cover;
	ROUGHNESS = 0.35;
}
