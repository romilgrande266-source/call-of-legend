shader_type canvas_item;

// Sniper scope: black mask outside the lens, dark crosshair with mil dots inside.
uniform float opacity : hint_range(0.0, 1.0) = 0.0;
uniform float aspect = 1.7778;
uniform float radius = 0.40;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(aspect, 1.0);
	float d = length(p);
	float mask = smoothstep(radius - 0.003, radius + 0.003, d);
	float inside = 1.0 - step(radius, d);
	float w = 0.0012;
	float gap = 0.010;
	float v_line = step(abs(p.x), w) * step(gap, abs(p.y)) * step(abs(p.y), radius);
	float h_line = step(abs(p.y), w) * step(gap, abs(p.x)) * step(abs(p.x), radius);
	float dots = 0.0;
	for (int i = 1; i <= 4; i++) {
		float fi = float(i);
		dots += step(length(p - vec2(0.0, fi * 0.03)), 0.0016);
		dots += step(length(p - vec2(0.0, -fi * 0.03)), 0.0016);
		dots += step(length(p - vec2(fi * 0.03, 0.0)), 0.0016);
		dots += step(length(p - vec2(-fi * 0.03, 0.0)), 0.0016);
	}
	float reticle = clamp(v_line + h_line + dots, 0.0, 1.0) * inside;
	float a = max(mask, reticle * 0.9) * opacity;
	COLOR = vec4(0.0, 0.0, 0.0, a);
}
