shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 core_color : source_color = vec4(1.0, 0.96, 0.82, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.52, 0.12, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float spikes = 0.55 + 0.45 * abs(cos(a * 3.0));
	float glow = (1.0 - smoothstep(0.05, spikes, r));
	ALBEDO = mix(edge_color.rgb, core_color.rgb, glow);
	ALPHA = glow;
}
