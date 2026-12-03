class_name BossPhase
extends Resource
## Fase de chefe (Issue #28): começa quando a vida cai a `threshold` (fração) ou menos.

@export var name: String = ""
@export_range(0.0, 1.0) var threshold: float = 1.0
@export var patterns: Array[BossPattern] = []
@export var move_speed_mult: float = 1.0
@export var damage_taken_mult: float = 1.0   ## ex.: núcleo exposto = 1,5
@export var recover_mult: float = 1.0        ## < 1 = menos tempo de punição (fases finais)
## Pausa entre padrões nesta fase (s).
@export var idle_between: float = 0.8
