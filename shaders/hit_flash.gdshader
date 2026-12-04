shader_type canvas_item;
// Flash de acerto (Issue #16): mistura a cor do sprite com `flash_color` por `flash` (0..1).
// Dissolução (#43): com `dissolve` > 0 o sprite "queima" pelo ruído, com borda brilhante do Rift.
// O ruído usa a posição local do vértice (pixels), então não depende do atlas da animação.

// Variante de bioma (#49): rotação de matiz (rad, espaço YIQ) e saturação, antes do flash.
uniform float hue_shift = 0.0;
uniform float saturation = 1.0;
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
	if (hue_shift != 0.0 || saturation != 1.0) {
		mat3 to_yiq = mat3(vec3(0.299, 0.596, 0.211), vec3(0.587, -0.274, -0.523), vec3(0.114, -0.322, 0.312));
		mat3 to_rgb = mat3(vec3(1.0, 1.0, 1.0), vec3(0.956, -0.272, -1.106), vec3(0.621, -0.647, 1.703));
		vec3 yiq = to_yiq * c.rgb;
		float cs = cos(hue_shift), sn = sin(hue_shift);
		yiq.yz = mat2(vec2(cs, sn), vec2(-sn, cs)) * yiq.yz * saturation;
		c.rgb = clamp(to_rgb * yiq, 0.0, 1.0);
	}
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
