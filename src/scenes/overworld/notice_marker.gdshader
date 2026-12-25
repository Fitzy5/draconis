shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// The bar of a NoticeMarker: always turned to the camera, a dark frame, the filled part and a notch where a chase begins.

uniform float fill = 0.0; // 0..1
uniform float notch = 0.5; // 0..1
uniform vec2 size = vec2(1.0, 0.2); // of the quad, so that the frame is equally thick on every side
uniform vec4 fill_color : source_color;
uniform vec4 back_color : source_color;

const float FRAME = 0.07; // world units

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 at = UV * size;
	bool framed = any(lessThan(at, vec2(FRAME))) || any(greaterThan(at, size - vec2(FRAME)));
	float along = (at.x - FRAME) / (size.x - 2.0 * FRAME);
	bool notched = abs(along - notch) * size.x < FRAME * 0.5;
	ALBEDO = framed || notched || along > fill ? back_color.rgb : fill_color.rgb;
}
