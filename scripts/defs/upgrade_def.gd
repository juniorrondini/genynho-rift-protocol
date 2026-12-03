class_name UpgradeDef
extends Resource
## Melhoria oferecida no level up (Issue #22; dados em `data/upgrades/*.tres`).
## `modifiers`: estatística -> valor de UMA escolha na raridade comum, ex.: {"damage_mult": 0.08}.
## A raridade sorteada multiplica o valor (`RARITY_MULT`); escolhas repetidas somam (até `max_level`).
## Estatísticas conhecidas e seus textos: `PlayerStats.STATS`.

enum Rarity { COMMON, UNCOMMON, RARE, EPIC, LEGENDARY }

const RARITY_NAMES: PackedStringArray = ["Comum", "Incomum", "Rara", "Épica", "Lendária"]
const RARITY_COLORS: Array[Color] = [Color("#C9D3E3"), Color("#7CFFB2"), Color("#46E6FF"), Color("#E15BFF"), Color("#FF9A3D")]
## Multiplicador do valor por raridade.
const RARITY_MULT: PackedFloat32Array = [1.0, 1.3, 1.65, 2.1, 2.8]
## Peso base de cada raridade no sorteio (sorte desloca para as altas).
const RARITY_WEIGHT: PackedFloat32Array = [60.0, 25.0, 10.0, 4.0, 1.0]

@export var id: StringName = &""
@export var name_key: String = ""            ## nome exibido (chave de tradução ou texto pt_BR)
@export var description_key: String = ""
## Raridades em que esta melhoria pode sair (inclusive).
@export var min_rarity: Rarity = Rarity.COMMON
@export var max_rarity: Rarity = Rarity.LEGENDARY
@export var max_level: int = 5               ## quantas vezes pode ser escolhida na run
@export var weight: float = 1.0              ## peso relativo no sorteio
@export var min_player_level: int = 1        ## só aparece a partir deste nível do jogador
## Só aparece se o jogador tiver esta arma (vazio = sempre).
@export var requires_weapon: StringName = &""
@export var modifiers: Dictionary = {}
@export var icon: Texture2D


## Valor acumulado de um modificador comum no nível `level` (1..max_level).
func modifier_at(stat: String, level: int) -> float:
	return float(modifiers.get(stat, 0.0)) * clampi(level, 0, max_level)


## Valor de uma escolha de `stat` na raridade `rarity`.
func value_for(stat: String, rarity: int) -> float:
	return float(modifiers.get(stat, 0.0)) * RARITY_MULT[clampi(rarity, 0, Rarity.LEGENDARY)]


func allows_rarity(rarity: int) -> bool:
	return rarity >= min_rarity and rarity <= max_rarity


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if id == &"":
		errs.append("id vazio")
	if max_level < 1:
		errs.append("%s: max_level deve ser >= 1" % id)
	if weight <= 0.0:
		errs.append("%s: weight deve ser > 0" % id)
	if modifiers.is_empty():
		errs.append("%s: sem modificadores" % id)
	if min_rarity > max_rarity:
		errs.append("%s: min_rarity > max_rarity" % id)
	for stat: String in modifiers:
		if not PlayerStats.STATS.has(stat):
			errs.append("%s: estatística desconhecida %s" % [id, stat])
	return errs
