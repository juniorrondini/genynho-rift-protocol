shader_type canvas_item;
// Fragmentos de XP desenhados por MultiMeshInstance2D (XpGemField, Issue #21).
// Grade `cols` x `rows`: INSTANCE_CUSTOM.r = quadro (coluna), INSTANCE_CUSTOM.g = tamanho (linha).

uniform int cols = 4;
uniform int rows = 4;

varying vec2 v_cell;

void vertex() {
	v_cell = INSTANCE_CUSTOM.rg;
}

void fragment() {
	// QuadMesh vem do 3D (Y para cima): inverte V.
	vec2 uv = vec2((UV.x + floor(v_cell.x + 0.5)) / float(cols), (1.0 - UV.y + floor(v_cell.y + 0.5)) / float(rows));
	COLOR = texture(TEXTURE, uv);
}
