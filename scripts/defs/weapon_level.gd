class_name WeaponLevel
extends Resource
## Melhoria de um nível de arma (Issue #24). Os níveis são cumulativos: o nível N aplica as
## entradas 2..N de `WeaponDef.levels` sobre os valores base.

@export var description: String = ""
@export var damage_add: float = 0.0
@export var cooldown_mult: float = 1.0
@export var count_add: int = 0
@export var pierce_add: int = 0
@export var range_add: float = 0.0
## Multiplica o tamanho da área do padrão: raio da órbita, alcance do salto do raio.
@export var area_mult: float = 1.0
