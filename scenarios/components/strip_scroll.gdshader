shader_type spatial;
render_mode cull_disabled;

uniform vec4 base_color : source_color = vec4(0.7, 0.7, 0.75, 1.0);
uniform vec4 slack_color : source_color = vec4(0.2, 0.4, 1.0, 1.0);
uniform vec4 tension_color : source_color = vec4(1.0, 0.15, 0.1, 1.0);
uniform float tint_strength = 1.0;
uniform float tension = 0.0;

uniform float tile_length = 0.5;
uniform float scroll = 0.0;
uniform float mark_fraction = 0.15;
uniform float mark_darkening = 0.5;

void fragment() {
	float pos = UV.x - scroll;
	float t = fract(pos / tile_length);
	float mark = step(t, mark_fraction);

	vec3 tint = tension < 0.0 ? slack_color.rgb : tension_color.rgb;
	vec3 col = mix(base_color.rgb, tint, abs(tension) * tint_strength);
	col *= 1.0 - mark * mark_darkening;

	ALBEDO = col;
	METALLIC = 0.8;
	ROUGHNESS = 0.35;
}
