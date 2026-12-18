shader_type canvas_item;
// Mobile-safe radial crimson damage & low-HP vignette (Godot 4.8)

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.76, 0.08, 0.06, 1.0);

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float dist = length(centered);
	float edge = smoothstep(0.45, 1.32, dist);
	float pulse = 0.88 + 0.12 * sin(TIME * 5.2);
	COLOR = vec4(tint.rgb, edge * intensity * pulse * 0.82);
}
