shader_type canvas_item;
render_mode unshaded;
// The dark, smeared, pixelated look over the 3D view (WorldFilter). The four numbers are those of ScreenLook.
// Every big pixel ("cell") is painted in one color: the paint is dragged into it from along a stroke, then limited to a
// few shades, then darkened.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float pixel_size = 4.0;
uniform float smear = 40.0;
uniform float darkness = 40.0;
uniform float colors = 8.0;
uniform float character_smear = 1.0; // share of the smear that is left on characters
// The flat copies the outlines are made from (field_marks.gdshader). Things that are no character have a green of 0.3.
uniform sampler2D silhouettes : repeat_disable, filter_nearest;

const float DESIGN_HEIGHT = 720.0; // pixel_size is measured in a window this high
const float MAX_DRAG = 0.16; // of the window height, at smear 100
const int STEPS = 24;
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

void fragment() {
	vec2 window = 1.0 / SCREEN_PIXEL_SIZE;
	float side = max(1.0, pixel_size * window.y / DESIGN_HEIGHT);
	vec2 cell = floor(FRAGCOORD.xy / side);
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
	vec3 paint = mix(mixed / total, strongest, 0.65);

	// The brightness is cut into shades and the tint kept, with coarser steps: no stray colors in gray stone.
	// Where two shades meet, whole strokes fall to one side or the other, so the border looks smeared as well.
	float ragged = (hash(vec2(streak, floor(place.y * 14.0)) + 7.0) - 0.5) * strength * 0.5 + (hash(cell) - 0.5) * 0.15;
	float gray = dot(paint, LUMA);
	float shades = max(colors - 1.0, 1.0);
	float shade = floor(sqrt(gray) * shades + 0.5 + ragged) / shades;
	shade *= shade;
	shade = mix(shade, smoothstep(0.0, 1.0, shade), darkness / 100.0);
	vec3 tint = paint / max(gray, 0.004);
	tint = floor(tint * shades + 0.5) / shades;
	paint = tint * shade;

	// Dark falls hardest on the middle tones, so that lights and pale things still stand out.
	float dark = darkness / 100.0;
	paint = mix(paint, vec3(shade), dark * 0.35);
	paint *= (1.0 - dark * 0.5) * (1.0 - dark * 0.85 * (1.0 - clamp(shade, 0.0, 1.0)));
	vec2 from_middle = (at / window - 0.5) * 1.5;
	paint *= 1.0 - dark * 0.7 * smoothstep(0.25, 1.1, dot(from_middle, from_middle));

	COLOR = vec4(paint, 1.0);
}
