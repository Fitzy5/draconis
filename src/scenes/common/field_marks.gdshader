shader_type canvas_item;
render_mode unshaded;
// What the player must read on the ground, drawn over the filter (WorldFilter): the marks (grid, reach, targets, path)
// and an outline around every unit. A unit is never covered by a mark: where its silhouette is, only outlines are drawn.

uniform sampler2D marks : repeat_disable, filter_linear;
// One flat color per unit: red tells units apart, green is the side, blue is 1 for the unit whose turn it is.
uniform sampler2D silhouettes : repeat_disable, filter_nearest;
uniform float pixel_size = 4.0; // as in world_filter.gdshader, so the outline sits on the same big pixels
uniform vec4 player_color : source_color;
uniform vec4 enemy_color : source_color;
uniform vec4 active_color : source_color;

const float DESIGN_HEIGHT = 720.0;
const float WIDEST = 4.0; // an outline of bigger pixels would hide a small unit

vec4 unit_at(vec2 cell, float side, vec2 window) {
	return texture(silhouettes, (cell + 0.5) * side / window);
}

bool same_unit(vec4 a, vec4 b) {
	return abs(a.r - b.r) < 0.008 && a.a > 0.5 && b.a > 0.5;
}

vec4 side_color(vec4 unit) {
	return unit.g > 0.5 ? enemy_color : player_color;
}

// Back to straight alpha: the 3D view keeps its colors multiplied by alpha, in linear light.
vec4 straight(vec4 c) {
	vec3 linear = pow(c.rgb, vec3(2.2)) / max(c.a, 0.001);
	return vec4(pow(min(linear, vec3(1.0)), vec3(1.0 / 2.2)), c.a);
}

void fragment() {
	vec2 window = 1.0 / SCREEN_PIXEL_SIZE;
	float side = max(1.0, floor(min(pixel_size, WIDEST) * window.y / DESIGN_HEIGHT + 0.01));
	vec2 cell = floor(FRAGCOORD.xy / side);
	vec4 here = unit_at(cell, side, window);

	vec4 beside = vec4(0.0); // another unit touching this cell
	vec4 near_active = vec4(0.0); // the active unit, up to two cells away
	for (int x = -2; x <= 2; x++) {
		for (int y = -2; y <= 2; y++) {
			vec4 other = unit_at(cell + vec2(float(x), float(y)), side, window);
			if (other.a < 0.5 || same_unit(here, other)) {
				continue;
			}
			int away = abs(x) + abs(y);
			// Where two units meet only one of them draws the line, so that it stays one cell wide.
			if (away == 1 && (here.a < 0.5 || other.r > here.r) && other.r > beside.r) {
				beside = other;
			}
			if (away <= 3 && other.b > 0.5) {
				near_active = other;
			}
		}
	}

	if (beside.a > 0.5) {
		COLOR = side_color(beside);
	} else if (near_active.a > 0.5 && here.a < 0.5) {
		COLOR = active_color;
	} else if (here.a > 0.5) {
		COLOR = vec4(0.0);
	} else {
		COLOR = straight(texture(marks, SCREEN_UV));
	}
}
