shader_type canvas_item;
// Flash de acerto (Issue #16): mistura a cor do sprite com `flash_color` por `flash` (0..1).
// Dissolução (#43): com `dissolve` > 0 o sprite "queima" pelo ruído, com borda brilhante do Rift.
// O ruído usa a posição local do vértice (pixels), então não depende do atlas da animação.

uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D dissolve_noise : hint_default_white, repeat_enable, filter_linear;
uniform vec4 edge_color : source_color = vec4(0.88, 0.36, 1.0, 1.0);
uniform float edge_width = 0.12;
uniform float noise_scale = 0.007;   // ciclos de ruído por pixel do sprite (manchas grandes)

varying vec2 local_px;

void vertex() {
	local_px = VERTEX;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	c.rgb = mix(c.rgb, flash_color.rgb, flash);
	if (dissolve > 0.0) {
		float n = texture(dissolve_noise, local_px * noise_scale).r;
		float d = n - dissolve * (1.0 + edge_width);
		if (d < 0.0) {
			discard;
		}
		float e = 1.0 - smoothstep(0.0, edge_width, d);
		c.rgb = mix(c.rgb, edge_color.rgb * 1.8, e);
	}
	COLOR = c;
}
