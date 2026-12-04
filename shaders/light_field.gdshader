shader_type canvas_item;
// LightField: cor final = cor do mundo x (ambiente + luzes). O buffer guarda só a soma das luzes
// (fundo transparente = sem luz). Lê a tela (uma cópia por frame) para permitir luz acima de 1,
// como as luzes 2D do Godot em modo Add: objetos perto de uma fonte ficam mais claros que a textura.
// Brilho (#43): o excesso de luz acima de `glow_threshold`, borrado em anéis de 8 amostras no
// próprio buffer (pequeno), é somado por cima — halo colorido em volta das fontes de luz. Sem
// mipmaps da tela (o renderizador Compatibility não os garante). `glow_rings` 0 desliga.
render_mode unshaded;

uniform vec4 ambient : source_color = vec4(0.56, 0.65, 0.79, 1.0);
uniform float light_gain = 1.0;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float glow = 0.0;
uniform float glow_threshold = 0.35;
uniform vec4 glow_tint : source_color = vec4(1.0);
uniform float glow_radius_px = 7.0;   // raio do primeiro anel, em pixels do buffer
uniform int glow_rings = 0;

vec3 bright(vec3 c) {
	return max(c - vec3(glow_threshold), vec3(0.0));
}

void fragment() {
	vec3 world = texture(screen_tex, SCREEN_UV).rgb;
	vec3 l = texture(TEXTURE, UV).rgb;
	vec3 col = world * (ambient.rgb + light_gain * l);
	if (glow_rings > 0 && glow > 0.0) {
		vec3 acc = bright(l);
		float wsum = 1.0;
		for (int r = 1; r <= glow_rings; r++) {
			float w = 1.0 / float(r + 1);
			for (int k = 0; k < 8; k++) {
				float a = (float(k) + 0.5 * float(r)) * 0.785398;
				vec2 o = vec2(cos(a), sin(a)) * glow_radius_px * float(r) * TEXTURE_PIXEL_SIZE;
				acc += bright(texture(TEXTURE, UV + o).rgb) * w;
				wsum += w;
			}
		}
		col += glow * glow_tint.rgb * acc / wsum;
	}
	COLOR = vec4(col, 1.0);
}
