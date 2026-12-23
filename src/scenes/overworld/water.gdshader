shader_type spatial;
// Water surface of the overworld (M13-T3): small waves and moving light bands, continuous across tiles.
render_mode blend_mix, cull_back;

uniform vec4 deep : source_color = vec4(0.13, 0.33, 0.7, 0.92);
uniform vec4 shallow : source_color = vec4(0.45, 0.72, 0.95, 0.92);

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += 0.025 * sin(TIME * 1.8 + world.x * 2.6) * cos(TIME * 1.3 + world.z * 2.2);
}

void fragment() {
	float wave = sin(TIME * 1.4 + world.x * 3.1 + world.z * 1.7) * sin(TIME * 0.9 - world.z * 3.7 + world.x);
	vec4 color = mix(deep, shallow, smoothstep(0.55, 0.95, wave));
	ALBEDO = color.rgb;
	ALPHA = color.a;
	ROUGHNESS = 0.2;
}
