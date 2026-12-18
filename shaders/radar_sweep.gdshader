shader_type canvas_item;
// Mobile-safe UAV radar sweep shader

uniform float speed : hint_range(0.2, 4.0) = 1.4;
uniform vec4 sweep_color : source_color = vec4(0.85, 0.62, 0.18, 0.28);

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p);
	if (r > 0.5) {
		discard;
	}
	float angle = atan(p.y, p.x);
	float head = mod(TIME * speed, 6.2831853) - 3.1415926;
	float diff = mod(head - angle + 6.2831853, 6.2831853);
	float trail = (1.0 - smoothstep(0.0, 1.1, diff));
	COLOR = vec4(sweep_color.rgb, trail * sweep_color.a);
}
