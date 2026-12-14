shader_type canvas_item;
render_mode unshaded;
// Moving water of a CurrentStream, in the style of the pipe art: streaks and small bubbles in
// blocks of 5 px. UV = (distance along the path, distance from the middle), in px.

uniform float length_px = 900.0;
uniform float width_px = 200.0;
uniform float speed_px = 450.0;
uniform float fade_px = 160.0;
uniform vec4 water_color : source_color = vec4(0.45, 0.75, 0.9, 0.09);
uniform vec4 streak_color : source_color = vec4(0.5, 0.82, 0.91, 0.8);
uniform vec4 foam_color : source_color = vec4(0.91, 0.98, 1.0, 0.95);

const float ART_PIXEL = 5.0;
const float LANE = 13.0;

varying vec2 world;

float hash(float n) {
	return fract(sin(n * 91.345 + 7.13) * 47453.5453);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	// Snap to the grid of the pixel art: evaluate everything at the centre of the art pixel.
	vec2 to_centre = (floor(world / ART_PIXEL) + 0.5) * ART_PIXEL - world;
	vec2 screen = inverse(mat2(dFdx(world), dFdy(world))) * to_centre;
	vec2 p = UV + dFdx(UV) * screen.x + dFdy(UV) * screen.y;

	float half_width = width_px * 0.5;
	float side = abs(p.y) / half_width;
	if (side > 1.0 || p.x < 0.0 || p.x > length_px) {
		discard;
	}
	vec4 color = water_color;
	color.a *= 1.0 - smoothstep(0.5, 1.0, side);

	// Streaks: each lane has its own speed, gap and length; bright head, thinning tail.
	float lane = floor((p.y + half_width) / LANE);
	if (mod(p.y + half_width, LANE) < 7.0 && hash(lane) < 0.75) {
		float period = mix(260.0, 520.0, hash(lane + 1.0));
		float tail = mix(50.0, 120.0, hash(lane + 2.0));
		float run = speed_px * mix(0.75, 1.15, hash(lane + 3.0));
		float x = mod(p.x - TIME * run + hash(lane + 4.0) * period, period);
		if (x < tail) {
			vec4 streak = x > tail - 10.0 ? foam_color : streak_color;
			streak.a *= (x / tail) * (1.0 - smoothstep(0.7, 1.0, side));
			color = mix(color, vec4(streak.rgb, 1.0), streak.a);
		}
	}

	// Bubbles: small round drops drifting along.
	float row = floor((p.y + half_width) / 45.0);
	float u = p.x - TIME * speed_px * 0.8 + hash(row + 9.0) * 340.0;
	float cell = floor(u / 340.0);
	vec2 bubble = vec2(mod(u, 340.0) - 170.0,
			mod(p.y + half_width, 45.0) - 22.5 - (hash(row * 17.0 + mod(cell, 64.0)) - 0.5) * 20.0);
	if (length(bubble) < 6.5 && side < 0.8) {
		color = mix(color, vec4(foam_color.rgb, 1.0), foam_color.a * 0.75);
	}

	// Broken edge lines show how wide the current is.
	if (abs(abs(p.y) - (half_width - 6.0)) < 3.0
			&& mod(p.x - TIME * speed_px * 0.35, 70.0) < 30.0) {
		color = mix(color, vec4(streak_color.rgb, 1.0), 0.45);
	}

	color.a *= smoothstep(0.0, fade_px * 0.75, p.x) * smoothstep(0.0, fade_px, length_px - p.x);
	COLOR = color;
}
