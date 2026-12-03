shader_type canvas_item;
// LightField: cor final = cor do mundo x (ambiente + luzes). O buffer guarda só a soma das luzes
// (fundo transparente = sem luz). Lê a tela (uma cópia por frame) para permitir luz acima de 1,
// como as luzes 2D do Godot em modo Add: objetos perto de uma fonte ficam mais claros que a textura.
render_mode unshaded;

uniform vec4 ambient : source_color = vec4(0.56, 0.65, 0.79, 1.0);
uniform float light_gain = 1.0;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;

void fragment() {
	vec3 world = texture(screen_tex, SCREEN_UV).rgb;
	vec3 light = ambient.rgb + light_gain * texture(TEXTURE, UV).rgb;
	COLOR = vec4(world * light, 1.0);
}
