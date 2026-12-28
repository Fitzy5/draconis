shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
// One shaft of light (SunRays): a strip that starts on the ground, leans towards the sun or the moon and turns its broad
// side to the camera. It fades at both ends, at its edges and close to the camera, and breathes slowly.

uniform vec4 ray_color : source_color;
uniform float strength = 0.0;
uniform vec3 to_light = vec3(0.0, 1.0, 0.0);
uniform vec3 middle; // rays far from here fade out, so none pops in at the edge of the field
uniform float field = 40.0;
uniform float ray_length = 16.0;

varying float seen;

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec4 own = INSTANCE_CUSTOM; // width, phase, share of the strength, share of the length
	vec3 at = foot + to_light * ray_length * own.w * UV.y;
	vec3 side = cross(to_light, CAMERA_POSITION_WORLD - at);
	at += normalize(side + vec3(0.0001, 0.0, 0.0)) * (UV.x - 0.5) * own.x * (1.0 + UV.y * 0.6);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	float near = smoothstep(2.0, 7.0, -VERTEX.z);
	float far = 1.0 - smoothstep(field * 0.7, field, distance(foot.xz, middle.xz));
	seen = own.z * near * far * (0.7 + 0.3 * sin(TIME * 0.5 + own.y * 6.283));
}

void fragment() {
	float edge = sin(UV.x * PI);
	float along = smoothstep(0.0, 0.3, UV.y) * pow(1.0 - UV.y, 1.3);
	ALBEDO = ray_color.rgb * edge * edge * along * seen * strength;
}
