shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, shadows_disabled;
// A little dark cloud with two eyes (DarkCloud), walked through by every ray inside its box: thick in the middle, torn at
// the edges, lit a little from above. The eyes sit inside its front (+z), so from behind the cloud hides them.
// Drawn on the back of the box, so that it is also there for a camera inside it; what stands in front is found in the
// depth picture.

uniform sampler2D depth_picture : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler3D puffs : filter_linear_mipmap, repeat_enable;
uniform vec3 dark : source_color = vec3(0.012, 0.011, 0.018);
uniform vec3 lit : source_color = vec3(0.2, 0.195, 0.25);
uniform vec3 half_box = vec3(0.9);
instance uniform vec3 eyes : source_color = vec3(1.0, 0.25, 0.15);
instance uniform float phase = 0.0; // so that no two move alike
instance uniform float gone = 0.0; // 0: whole, 1: blown away
instance uniform float startled = 0.0; // 1: just hit

const int STEPS = 22;
const vec3 EYE = vec3(0.115, 0.1, 0.33);

varying flat vec3 ray_start; // The camera, in the cloud's own space.

void vertex() {
	ray_start = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

float cloud(vec3 p) {
	float time = TIME + phase * 10.0;
	p.y -= 0.035 * sin(time * 1.3);
	p /= 1.0 + gone * 0.7 + startled * 0.12;
	// A round body, two puffs on its shoulders and a tail that thins out towards the ground.
	float body = 1.0 - length(p * vec3(1.0, 1.15, 1.05)) / 0.5;
	body = max(body, 1.0 - length(p - vec3(0.24, 0.13, -0.08)) / 0.3);
	body = max(body, 1.0 - length(p - vec3(-0.26, 0.06, -0.05)) / 0.29);
	body = max(body, 1.0 - length(p - vec3(0.02, 0.27, -0.06)) / 0.3);
	float down = clamp(-p.y / 0.8, 0.0, 1.0);
	vec2 sway = 0.07 * down * vec2(sin(time * 1.1 + p.y * 7.0), cos(time * 0.9 + p.y * 6.0));
	float tail = 1.0 - length(p.xz + sway) / mix(0.36, 0.05, down) - down * 0.4;
	if (p.y < 0.05) {
		body = max(body, tail - 2.0 * smoothstep(0.55, 0.85, -p.y));
	}
	vec3 drift = vec3(phase, -time * 0.05, phase * 3.0);
	float puff = textureLod(puffs, p * 0.75 + drift, 0.0).r * 0.65 + textureLod(puffs, p * 1.9 + drift * 2.3, 0.0).r * 0.35;
	return smoothstep(0.02, 0.3, body + (puff - 0.52) * (1.0 + gone) - gone * 0.85);
}

void fragment() {
	// From the place on the screen: a value carried over from the corners breaks up along the edges of the triangles.
	mat4 to_cloud = inverse(MODEL_MATRIX) * INV_VIEW_MATRIX;
	vec4 ahead = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 way = normalize(mat3(to_cloud) * (ahead.xyz / ahead.w));
	vec3 to_low = (-half_box - ray_start) / way;
	vec3 to_high = (half_box - ray_start) / way;
	vec3 first = min(to_low, to_high);
	vec3 last = max(to_low, to_high);
	float from = max(max(first.x, max(first.y, first.z)), 0.02);
	float to = min(last.x, min(last.y, last.z));

	// Stop at whatever stands in the cloud or before it.
	float depth = textureLod(depth_picture, SCREEN_UV, 0.0).r;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, CLIP_SPACE_FAR < 0.0 ? depth * 2.0 - 1.0 : depth);
	vec4 seen = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 solid = (to_cloud * vec4(seen.xyz / seen.w, 1.0)).xyz;
	to = min(to, distance(solid, ray_start));
	if (to <= from) {
		discard;
	}

	float stride = (to - from) / float(STEPS);
	float shift = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float clear = 1.0;
	vec3 color = vec3(0.0);
	vec3 shine = vec3(0.0);
	float eye_at[2];
	float eye_light[2];
	for (int e = 0; e < 2; e++) {
		vec3 eye = vec3(e == 0 ? EYE.x : -EYE.x, EYE.y + 0.035 * sin((TIME + phase * 10.0) * 1.3), EYE.z);
		eye_at[e] = dot(eye - ray_start, way);
		vec3 off = ray_start + way * eye_at[e] - eye;
		off.y *= 1.5 + 5.0 * smoothstep(0.985, 1.0, sin(TIME * 0.9 + phase * 40.0)); // narrow, and now and then a blink
		float far = length(off);
		eye_light[e] = (smoothstep(0.05, 0.03, far) * 2.4 + 0.3 * exp(-far * far * 130.0)) * (1.0 - gone);
	}
	for (int i = 0; i < STEPS; i++) {
		if (clear < 0.02) {
			continue; // not break: the software renderer of Mesa then leaves white dots
		}
		float t = from + (float(i) + shift) * stride;
		for (int e = 0; e < 2; e++) {
			if (eye_light[e] > 0.0 && t > eye_at[e] && eye_at[e] < to) {
				shine += eyes * eye_light[e] * clear;
				eye_light[e] = 0.0;
			}
		}
		vec3 p = ray_start + way * t;
		float thick = cloud(p);
		if (thick < 0.01) {
			continue;
		}
		float above = cloud(p + vec3(0.06, 0.15, 0.05));
		float open = clamp(1.0 - above * 0.95 + (p.y - 0.1) * 0.35, 0.0, 1.0);
		float stopped = 1.0 - exp(-thick * stride * 26.0);
		color += mix(dark, lit, open * open) * stopped * clear;
		clear *= 1.0 - stopped;
	}
	float cover = 1.0 - clear;
	ALBEDO = (color + shine) / max(cover, 0.02);
	ALPHA = cover * (1.0 - smoothstep(0.7, 1.0, gone));
}
