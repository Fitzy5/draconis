shader_type canvas_item;
render_mode unshaded;
// The dark, muted, pixelated look over the 3D view (WorldFilter). The numbers are those of ScreenLook.
// Every pixel of the look ("cell") is painted in one color. Without smear, as in the game's own look, that is the picture
// under it, made a little crisper: five reads per pixel. With smear the paint is dragged into it from along a stroke, which
// costs many times as much. Then it is graded (muted, darker), and limited to a few shades that are woven into each other.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float pixel_size = 4.0;
uniform float smear = 40.0;
uniform float darkness = 40.0;
uniform float muted = 20.0;
uniform float colors = 8.0;
uniform float character_smear = 1.0; // share of the smear that is left on characters
// The flat copies the outlines are made from (field_marks.gdshader). Things that are no character have a green of 0.3.
uniform sampler2D silhouettes : repeat_disable, filter_nearest;

const float DESIGN_HEIGHT = 720.0; // pixel_size is measured in a window this high
const float MAX_DRAG = 0.16; // of the window height, at smear 100
const int STEPS = 24;
const float CRISP = 0.45; // how much a cell differs more from its neighbours than in the picture
const vec3 LUMA = vec3(0.3, 0.6, 0.1);

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// How far the strokes lean sideways here, in window heights.
float sway(vec2 place) {
	return (noise(place * vec2(3.0, 5.0)) - 0.5) * 0.14 - place.y * 0.25;
}

bool is_character(vec2 uv) {
	vec4 unit = textureLod(silhouettes, uv, 0.0);
	return unit.a > 0.5 && (unit.g < 0.1 || unit.g > 0.5);
}

// 0 to 1 in an even weave of 4x4 cells: which of two shades a cell takes when its brightness lies between them.
float weave(vec2 cell) {
	ivec2 p = ivec2(cell) & ivec2(3);
	int low = (p.x ^ p.y) & 1;
	int high = ((p.x ^ p.y) >> 1) & 1;
	return (float(low * 8 + (p.y & 1) * 4 + high * 2 + ((p.y >> 1) & 1)) + 0.5) / 16.0;
}

// The picture under a cell. Read in the middle of a cell two pixels wide, the filter gives the mean of all four.
vec3 under(vec2 cell, float side, vec2 window) {
	return textureLod(screen, (cell + 0.5) * side / window, max(0.0, log2(side) - 1.0)).rgb;
}

vec3 crisp(vec2 cell, float side, vec2 window) {
	vec3 here = under(cell, side, window);
	vec3 around = under(cell + vec2(1.0, 0.0), side, window) + under(cell - vec2(1.0, 0.0), side, window)
			+ under(cell + vec2(0.0, 1.0), side, window) + under(cell - vec2(0.0, 1.0), side, window);
	return max(here + clamp(here - around * 0.25, vec3(-0.12), vec3(0.12)) * CRISP, vec3(0.0));
}

vec3 smeared(vec2 cell, float side, vec2 window) {
	vec2 at = (cell + 0.5) * side; // middle of the cell, in window pixels
	bool on_character = is_character(at / window);
	float strength = smear / 100.0 * (on_character ? character_smear : 1.0);

	// Strokes hang down and sway with slow noise; each one has its own length, so their ends are ragged.
	vec2 place = at / window.y;
	float here = sway(place);
	vec2 stroke = normalize(vec2((here - sway(place + vec2(0.0, 0.01))) / 0.01, 1.0));
	float streak = floor((place.x + here) * window.y / side);
	float reach = strength * MAX_DRAG * window.y * mix(0.25, 1.0, hash(vec2(streak, floor(place.y * 6.0))));

	// Two kinds of smear at once: the strongest paint on the stroke covers the cell (hard streaks), over a soft mix.
	float level = max(0.0, log2(side) - 0.5);
	vec3 mixed = vec3(0.0);
	float total = 0.0;
	vec3 strongest = vec3(0.0);
	float best = -1.0;
	int steps = clamp(int(ceil(reach)), 1, STEPS); // more than one per window pixel would change nothing
	for (int i = 0; i <= steps; i++) {
		float t = float(i) / float(steps);
		vec2 from = (at - stroke * reach * t) / window;
		// A character's paint does not run far onto what is around it either.
		if (!on_character && t > character_smear && is_character(from)) {
			continue;
		}
		vec3 tap = textureLod(screen, from, level).rgb;
		float bright = dot(tap, LUMA);
		float vivid = max(tap.r, max(tap.g, tap.b)) - min(tap.r, min(tap.g, tap.b));
		float weight = (1.0 - t) * (0.1 + bright);
		mixed += tap * weight;
		total += weight;
		float cover = (bright + vivid * 0.7 + 0.12) * (1.0 - 0.55 * t);
		if (cover > best) {
			best = cover;
			strongest = tap;
		}
	}
	return mix(mixed / total, strongest, 0.65);
}

void fragment() {
	vec2 window = 1.0 / SCREEN_PIXEL_SIZE;
	float side = max(1.0, floor(pixel_size * window.y / DESIGN_HEIGHT + 0.01)); // whole pixels, or cells differ in size
	vec2 cell = floor(FRAGCOORD.xy / side);
	vec3 paint = smear > 0.0 ? smeared(cell, side, window) : crisp(cell, side, window);

	// Strong colors lose more than pale ones, so nothing shines out but what is bright.
	float gray = dot(paint, LUMA);
	float vivid = max(paint.r, max(paint.g, paint.b)) - min(paint.r, min(paint.g, paint.b));
	paint = mix(paint, vec3(gray), muted / 100.0 * (0.7 + 0.6 * vivid));
	// Dark falls hardest on the middle tones, so that lights and pale things still stand out.
	float dark = darkness / 100.0;
	paint *= (1.0 - dark * 0.4) * (1.0 - dark * 0.7 * (1.0 - smoothstep(0.0, 0.9, gray)));
	vec2 from_middle = ((cell + 0.5) * side / window - 0.5) * 1.5;
	paint *= 1.0 - dark * 0.7 * smoothstep(0.25, 1.1, dot(from_middle, from_middle));

	// The brightness is cut into shades and the tint kept: no stray colors in gray stone.
	gray = dot(paint, LUMA);
	float shades = max(colors - 1.0, 1.0);
	float shade = floor(sqrt(gray) * shades + mix(0.5, weave(cell), 0.7)) / shades;
	COLOR = vec4(paint / max(gray, 0.004) * shade * shade, 1.0);
}
