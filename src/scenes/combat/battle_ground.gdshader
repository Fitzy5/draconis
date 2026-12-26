shader_type spatial;
// The ground of a battle (BattleArena). Two pictures, laid once per tile: the land, and the worn ground of tracks and bare
// patches (UV2.x says how worn, 0 to 1), which meet in a ragged edge of whole pixels. Steep ground shows rock, and the
// ground beside water or embers is darker. The vertex color, in sRGB, darkens it all.

uniform sampler2D land : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D worn : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D rock : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec4 rock_color : source_color;
uniform float worn_shade = 1.0;
uniform float worn_calm = 0.65;
uniform float shore_y = -0.05; // below this the ground is wet or burnt
uniform float shore_shade = 0.55;

varying vec3 world;
varying vec3 world_normal;

const float PIXELS = 64.0; // per tile, half as many as the pictures have

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
}

void fragment() {
	float grain = hash(floor(UV * PIXELS)) * 0.6 + hash(floor(UV * PIXELS / 4.0) + 7.0) * 0.4 - 0.5;
	vec3 color = texture(land, UV).rgb;
	// Bare ground is a softer picture, or its dots would repeat all over the field.
	vec3 bare = mix(texture(worn, UV).rgb, textureLod(worn, UV, 5.0).rgb, worn_calm) * worn_shade;
	color = mix(color, bare, step(0.5, UV2.x + grain * 0.45));
	float steep = step(normalize(world_normal).y + grain * 0.16, 0.8);
	vec2 along = abs(world_normal.x) > abs(world_normal.z) ? world.zy : world.xy;
	color = mix(color, texture(rock, along * 0.5).rgb * rock_color.rgb, steep);
	color *= mix(1.0, shore_shade, step(world.y + grain * 0.08, shore_y));
	ALBEDO = color * to_linear(COLOR.rgb);
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
}
