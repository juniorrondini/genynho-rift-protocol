class_name BossDef
extends Resource
## Definição de chefe (Issue #28; dados em `data/bosses/*.tres`).

@export var id: StringName = &""
@export var name_key: String = ""
@export var max_health: float = 3000.0
@export var contact_damage: float = 18.0
@export var move_speed: float = 70.0
@export var radius: float = 70.0             ## corpo no chão (px)
@export var hurt_radius: float = 80.0
@export var hurt_height: float = 120.0
@export var sprite_frames: SpriteFrames
## Variante de bioma (#49): rotação de matiz (graus) e saturação aplicadas no shader do sprite;
## mesma arte, outra paleta (ex.: as Ruínas Digitais puxam para o verde-circuito e o magenta).
@export_range(-180.0, 180.0) var hue_shift_deg: float = 0.0
@export var saturation: float = 1.0
## Inimigo invocado pelo padrão summon (nulo = Drone Infectado da floresta).
@export var summon: EnemyDef
@export var sprite_offset: Vector2 = Vector2.ZERO
@export var visual_scale: float = 1.0
## Fases em ordem, com `threshold` decrescente (a primeira = 1.0).
@export var phases: Array[BossPhase] = []
## Duração da transição de fase (invulnerável, animação de dor e rugido).
@export var transition_time: float = 1.6
## Recompensa exclusiva (GDD §9): fragmentos de Núcleo extras (faixa) e desbloqueio.
@export var reward_fragments_min: int = 40
@export var reward_fragments_max: int = 80
@export var reward_unlock: StringName = &"stability_core"


func phase_index_for(fraction: float) -> int:
	var idx := 0
	for i in phases.size():
		if fraction <= phases[i].threshold:
			idx = i
	return idx


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if id == &"":
		errs.append("id vazio")
	if phases.is_empty():
		errs.append("%s: sem fases" % id)
		return errs
	if not is_equal_approx(phases[0].threshold, 1.0):
		errs.append("%s: primeira fase deve começar em 1.0" % id)
	for i in phases.size():
		if phases[i].patterns.is_empty():
			errs.append("%s: fase %d sem padrões" % [id, i + 1])
		if i > 0 and phases[i].threshold >= phases[i - 1].threshold:
			errs.append("%s: limiares das fases devem decrescer" % id)
		for p in phases[i].patterns:
			errs.append_array(p.validate())
	if reward_fragments_max < reward_fragments_min:
		errs.append("%s: faixa de recompensa invertida" % id)
	return errs
