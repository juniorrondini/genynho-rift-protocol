class_name PassiveDef
extends Resource
## Passiva da run (Issue #25; dados em `data/passives/*.tres`), oferecida no level up.
## Diferente da melhoria de atributo, muda o comportamento da build: o efeito é aplicado pelo
## `PassiveRunner` do jogador, por `effect`. `values[n - 1]` e `values2[n - 1]` são os números do
## nível n; `description` usa `{v}` e `{v2}` para eles.

enum Effect {
	ENERGY_SURGE,     ## cada abate reduz a recarga da habilidade ativa em v s
	FRAGMENTATION,    ## inimigo abatido estilhaça: v de dano em raio v2 (no chão)
	THERMAL_CORE,     ## acertos queimam: v de dano por segundo por v2 s (renova, não acumula)
	REACTIVE_SHIELD,  ## +v de escudo máximo; cada dash recarrega v2 de escudo
	DATA_SIPHON,      ## cada abate cura v de vida
	DASH_ECHO,        ## o dash deixa um pulso de v de dano em raio v2 no ponto de partida
}

@export var id: StringName = &""
@export var name_key: String = ""
@export var description: String = ""
@export var effect: Effect = Effect.ENERGY_SURGE
@export var values: PackedFloat32Array = []
@export var values2: PackedFloat32Array = []
@export var weight: float = 1.0
@export var min_player_level: int = 1
@export var icon: Texture2D


func max_level() -> int:
	return values.size()


func value(level: int) -> float:
	return values[clampi(level, 1, values.size()) - 1] if level > 0 and not values.is_empty() else 0.0


func value2(level: int) -> float:
	return values2[clampi(level, 1, values2.size()) - 1] if level > 0 and not values2.is_empty() else 0.0


## Texto do efeito no nível `level`.
func describe(level: int) -> String:
	return description.replace("{v}", _num(value(level))).replace("{v2}", _num(value2(level)))


static func _num(x: float) -> String:
	return str(roundi(x)) if is_equal_approx(x, roundf(x)) else ("%.1f" % x).replace(".", ",")


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if id == &"":
		errs.append("passiva sem id")
	if values.is_empty():
		errs.append("%s: sem valores por nível" % id)
	if not values2.is_empty() and values2.size() != values.size():
		errs.append("%s: values2 com tamanho diferente de values" % id)
	if description.contains("{v2}") and values2.is_empty():
		errs.append("%s: descrição usa {v2} sem values2" % id)
	for i in range(1, values.size()):
		if values[i] < values[i - 1]:
			errs.append("%s: valores devem crescer com o nível" % id)
	if weight <= 0.0:
		errs.append("%s: weight deve ser > 0" % id)
	if icon == null:
		errs.append("%s: sem ícone" % id)
	return errs
