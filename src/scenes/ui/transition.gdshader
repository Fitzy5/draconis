shader_type canvas_item;
// The change of scene (transition.gd): the picture breaks into big square pixels that run down the window and drown in black.
// `progress` goes from 0 (the clear picture) to 1 (black everywhere).

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_nearest;
uniform vec4 black : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float pixel = 8.0; // side of a square in a window 720 high; it grows with the window
uniform float length_down = 0.55; // how far the paint runs, in window heights

float noise(float at) {
	return fract(sin(at * 91.345) * 47453.5453);
}

void fragment() {
	vec2 size = 1.0 / SCREEN_PIXEL_SIZE;
	float pixel_side = pixel * size.y / 720.0;
	vec2 cell = floor(SCREEN_UV * size / pixel_side);
	// Drips two squares wide, each with its own speed.
	float drip = floor(cell.x / 2.0);
	float speed = 0.45 + 0.55 * mix(noise(drip), noise(floor(drip / 5.0) + 7.0), 0.5);
	// The paint stretches down and loses its detail on the way.
	float tall = pixel_side * (1.0 + floor(progress * 8.0 * speed));
	vec2 at = vec2(cell.x + 0.5, 0.0) * pixel_side / size;
	at.y = (floor(SCREEN_UV.y * (1.0 - progress * speed * length_down) * size.y / tall) + 0.5) * tall / size.y;
	vec3 paint = texture(screen, clamp(at, vec2(0.0), vec2(1.0))).rgb;
	// Black runs down from the top along the same drips, and the rest sinks into it.
	float front = progress * progress * (0.5 + 0.8 * speed);
	float covered = step(cell.y * pixel_side / size.y, front) * step(0.001, progress);
	float dark = max(covered, smoothstep(0.3, 1.0, progress));
	COLOR = vec4(mix(paint, black.rgb, dark), 1.0);
}
