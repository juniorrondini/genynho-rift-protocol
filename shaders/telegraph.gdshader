shader_type canvas_item;
// Telegraph de ataque inimigo (ART_DIRECTION §7): contorno vermelho-magenta e preenchimento que
// cresce até o impacto. Textura: R = contorno, G = coordenada de progresso, A = máscara.
render_mode unshaded;

uniform vec4 tint : source_color = vec4(1.0, 0.231, 0.42, 1.0);   // #FF3B6B
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float pulse = 0.0;

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float filled = step(t.g, progress);
	float front = smoothstep(0.08, 0.0, abs(t.g - progress)) * step(0.001, progress);
	float outline = t.r * (0.75 + 0.25 * pulse);
	float a = t.a * max(outline, filled * 0.42 + front * 0.7);
	vec3 col = mix(tint.rgb, vec3(1.0, 0.75, 0.82), front * 0.5);
	COLOR = vec4(col, a * tint.a);
}
