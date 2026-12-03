class_name BossPattern
extends Resource
## Um padrão de ataque de chefe (Issue #28). O comportamento é escolhido por `id` no script do chefe;
## os números ficam aqui (dados). Ciclo: WINDUP (telegraph) → ACTIVE → RECOVER.

@export var id: StringName = &""
## Comportamento (script do chefe); vazio = o próprio `id`. Variantes (combo, laser duplo) reusam.
@export var kind: StringName = &""
@export var weight: float = 1.0          ## peso no sequenciador
@export var windup: float = 0.9          ## duração do aviso (s)
@export var active: float = 0.4          ## duração do golpe (s)
@export var recover: float = 0.8         ## janela de punição depois do golpe (s)
@export var cooldown: float = 4.0        ## tempo mínimo até repetir este padrão (s)
@export var damage: float = 20.0
@export var radius: float = 200.0        ## raio (px no eixo horizontal) de áreas circulares
@export var length: float = 600.0        ## alcance de feixes/investidas (px)
@export var width: float = 80.0          ## largura de faixas (px)
@export var angle_deg: float = 50.0      ## abertura de cones / arco de varredura
@export var count: int = 1               ## quantidade (drones, cristais, feixes)
## Só é escolhido com o jogador entre estas distâncias (px no chão); 0 = sem limite.
@export var min_range: float = 0.0
@export var max_range: float = 0.0
## Combo: padrão encadeado logo depois deste (mesma fase), sem a pausa entre padrões.
@export var chain_to: StringName = &""


func behaviour() -> StringName:
	return kind if kind != &"" else id


func in_range(ground_distance: float) -> bool:
	return ground_distance >= min_range and (max_range <= 0.0 or ground_distance <= max_range)


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if id == &"":
		errs.append("padrão sem id")
	if weight <= 0.0:
		errs.append("%s: weight deve ser > 0" % id)
	if windup < 0.3:
		errs.append("%s: aviso curto demais (%.2f s) — telegraph precisa ser legível" % [id, windup])
	if max_range > 0.0 and max_range < min_range:
		errs.append("%s: max_range < min_range" % id)
	return errs
