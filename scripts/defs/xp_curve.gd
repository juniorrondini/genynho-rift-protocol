class_name XpCurve
extends Resource
## Curva de experiência (Issue #21): XP para passar do nível `n` ao `n + 1`
##   round(base + growth * (n - 1) ^ exponent)
## Dados em `data/progression/xp_curve.tres`; ajustada no balanceamento (#45).

@export var base: float = 5.0
@export var growth: float = 3.0
@export var exponent: float = 1.35
## Nível máximo da run (0 = sem limite).
@export var max_level: int = 0


func xp_to_next(level: int) -> int:
	if max_level > 0 and level >= max_level:
		return 0
	return maxi(1, roundi(base + growth * pow(float(maxi(level, 1) - 1), exponent)))


## XP total acumulado para chegar ao nível `level` partindo do nível 1.
func total_for(level: int) -> int:
	var sum := 0
	for n in range(1, level):
		sum += xp_to_next(n)
	return sum


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if base < 1.0:
		errs.append("xp_curve: base deve ser >= 1")
	if growth < 0.0 or exponent < 0.0:
		errs.append("xp_curve: growth/exponent não podem ser negativos")
	return errs
