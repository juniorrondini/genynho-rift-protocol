shader_type canvas_item;
// Projéteis desenhados por MultiMeshInstance2D (ProjectilePool, Issue #17).
// A tira de textura tem `frames` quadros na horizontal; INSTANCE_CUSTOM.r escolhe o quadro.
render_mode blend_add;

uniform int frames = 4;

varying float v_frame;

void vertex() {
	v_frame = INSTANCE_CUSTOM.r;
}

void fragment() {
	// QuadMesh vem do 3D (Y para cima): inverte V para a tira ficar na orientação da textura.
	vec2 uv = vec2((UV.x + floor(v_frame + 0.5)) / float(frames), 1.0 - UV.y);
	COLOR = texture(TEXTURE, uv);
}
