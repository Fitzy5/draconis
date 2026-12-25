shader_type spatial;
// The overworld ground (M27-T9). Vertex color, in sRGB; its alpha is how much of the color shines by itself, so that the
// road is found in the shadow of trees and mountains too.

uniform float shine = 0.3;

void fragment() {
	vec3 color = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	ALBEDO = color;
	EMISSION = color * COLOR.a * shine;
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
}
