shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// The flame of a torch or a campfire seen from close by (NearFlame): a flat picture that turns to the camera, licking up.

uniform vec3 core : source_color = vec3(1.0, 0.94, 0.69);
uniform vec3 glow : source_color = vec3(1.0, 0.54, 0.16);
uniform sampler2D licks : filter_linear_mipmap, repeat_enable;
instance uniform float phase = 0.0;

void vertex() {
	// Turned around the upright axis only.
	vec3 to_camera = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	vec3 side = normalize(vec3(to_camera.z, 0.0, -to_camera.x) + vec3(0.0001, 0.0, 0.0));
	float size = length(MODEL_MATRIX[1].xyz);
	vec3 at = MODEL_MATRIX[3].xyz + (side * VERTEX.x + vec3(0.0, VERTEX.y, 0.0)) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y); // -1..1 across, 0 at the foot
	float time = TIME * 0.9 + phase * 7.0;
	float lick = textureLod(licks, vec2(p.x * 0.22 + phase, p.y * 0.3 - time), 0.0).r - 0.5;
	float fine = textureLod(licks, vec2(p.x * 0.5 - phase, p.y * 0.55 - time * 1.7), 0.0).r - 0.5;
	p.x += (lick * 0.8 + fine * 0.35) * p.y;
	float width = 0.8 * sqrt(clamp(p.y * 5.0, 0.0, 1.0)) * pow(clamp(1.0 - p.y, 0.0, 1.0), 0.75);
	float inside = 1.0 - abs(p.x) / max(width, 0.001);
	float heat = smoothstep(0.0, 0.5, inside + fine * 0.5 * p.y);
	float hot = smoothstep(0.45, 1.1, inside - p.y * 0.6);
	ALBEDO = mix(glow * 1.7, core * 1.5, hot);
	ALPHA = heat;
}
