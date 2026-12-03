class_name MapGenParams
extends Resource
## Parâmetros do gerador de mapas (Issue #14), dados em `data/maps/*.tres`.

## Grade total (células) e faixa de floresta em volta da área de salas (emoldura a câmera).
@export var grid_size: int = 88
@export var pad: int = 20
@export_group("BSP")
@export var min_leaf: int = 11
@export var max_leaf: int = 22
@export_group("Grafo")
## Chance de cada adjacência fora da árvore geradora virar caminho alternativo (laço).
@export_range(0.0, 1.0) var loop_chance: float = 0.3
@export var min_loops: int = 2
@export var poi_templates: PackedStringArray = ["ruin_hall", "crystal_grove", "corrupt_pool"]
@export var secret_count: int = 1
@export_group("Corredores")
## Probabilidade de o passeio aleatório dar um passo em direção ao alvo.
@export_range(0.5, 1.0) var corridor_bias: float = 0.72
@export_group("Bordas e decoração")
@export var ca_iterations: int = 2
## Distância (células) entre árvores na borda da floresta e até onde a floresta é desenhada.
@export var tree_spacing: float = 1.8
@export var tree_band: int = 14
@export_range(0.0, 1.0) var small_prop_density: float = 0.05
@export var spawn_safe_radius: int = 6


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if grid_size - 2 * pad < 2 * min_leaf:
		errs.append("área de salas menor que duas folhas mínimas")
	if min_leaf < 7 or max_leaf <= min_leaf:
		errs.append("min_leaf >= 7 e max_leaf > min_leaf")
	if tree_spacing < 1.0:
		errs.append("tree_spacing >= 1")
	return errs
