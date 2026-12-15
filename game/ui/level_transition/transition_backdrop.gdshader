shader_type canvas_item;
render_mode unshaded;
// Dark water of the level transition with fine streaks flowing to the right, in blocks of 5 px
// like the pipe art. The script sets size_px and scroll.

uniform vec2 size_px = vec2(1920.0, 1080.0);
uniform float scroll = 0.0;
uniform vec4 edge_color : source_color = vec4(0.015, 0.03, 0.06, 1.0);
uniform vec4 mid_color : source_color = vec4(0.04, 0.12, 0.2, 1.0);
uniform vec4 streak_color : source_color = vec4(0.35, 0.65, 0.8, 1.0);

const float ART_PIXEL = 5.0;

float hash(float n) {
	return fract(sin(n * 91.345 + 7.13) * 47453.5453);
}

void fragment() {
	vec2 px = floor(UV * size_px / ART_PIXEL) * ART_PIXEL;
	float middle = 1.0 - clamp(abs(px.y / size_px.y - 0.45) * 2.0, 0.0, 1.0);
	vec4 color = mix(edge_color, mid_color, floor(middle * 5.0) / 5.0);
	float lane = floor(px.y / (ART_PIXEL * 2.0));
	if (hash(lane) < 0.3) {
		float period = mix(300.0, 700.0, hash(lane + 1.0));
		float tail = mix(80.0, 220.0, hash(lane + 2.0));
		float run = mix(0.6, 1.4, hash(lane + 3.0));
		float x = mod(px.x - scroll * run + hash(lane + 4.0) * period, period);
		if (x < tail) {
			float strength = x > tail - 10.0 ? 0.9 : floor(x / tail * 3.0) / 3.0 * 0.5;
			color = mix(color, streak_color, strength);
		}
	}
	COLOR = color;
}
