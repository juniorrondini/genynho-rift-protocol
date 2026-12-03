class_name Damage
extends RefCounted
## Pipeline de dano (Issue #16): base -> multiplicadores -> crítico -> resistência do tipo -> mínimo.
## Puro e determinístico (recebe o RNG), testado em tests/test_damage.gd.

enum Type { PHYSICAL, ENERGY, CORRUPTION }

const MIN_DAMAGE: float = 1.0
## Resistência máxima (evita imunidade por acúmulo de bônus).
const MAX_RESIST: float = 0.8

var amount: float = 0.0
var type: Type = Type.ENERGY
var critical: bool = false
var knockback: Vector2 = Vector2.ZERO
var source: Node = null


## Atributos ofensivos de quem causa o dano.
class Attack:
	extends RefCounted
	var base: float = 10.0
	var type: Damage.Type = Damage.Type.ENERGY
	var damage_mult: float = 1.0       ## soma dos bônus multiplicativos (1.0 = sem bônus)
	var flat_bonus: float = 0.0
	var crit_chance: float = 0.05      ## 0..1
	var crit_mult: float = 1.5
	var knockback: float = 0.0


## Calcula o dano contra um alvo com `resistances` (tipo -> fração 0..MAX_RESIST, negativo = fraqueza).
static func compute(attack: Attack, resistances: Dictionary, rng: RandomNumberGenerator,
		direction: Vector2 = Vector2.ZERO, source: Node = null) -> Damage:
	var d := Damage.new()
	d.type = attack.type
	d.source = source
	var value := (attack.base + attack.flat_bonus) * maxf(0.0, attack.damage_mult)
	d.critical = rng.randf() < clampf(attack.crit_chance, 0.0, 1.0)
	if d.critical:
		value *= maxf(1.0, attack.crit_mult)
	var resist := clampf(float(resistances.get(attack.type, 0.0)), -1.0, MAX_RESIST)
	value *= 1.0 - resist
	d.amount = maxf(MIN_DAMAGE, roundf(value))
	if direction != Vector2.ZERO:
		d.knockback = direction.normalized() * attack.knockback
	return d
