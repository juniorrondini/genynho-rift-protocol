class_name CrystalShrine
extends RunEvent
## Santuário de cristal (Issue #30): troca. O cristal consome `def.cost` da vida máxima e devolve
## uma escolha extra de carta com sorte `def.luck`. Recusa se a troca deixaria o Genynho abaixo de
## 15% da vida (nunca mata).

const MIN_LEFT: float = 0.15

## Vida consumida (testes/telemetria) e se a carta extra entrou na fila.
var paid: float = 0.0
var granted_card: bool = false


func price(player: Player) -> float:
	return player.health.max_health * def.cost


func affordable(player: Player) -> bool:
	return player.health.health - price(player) >= player.health.max_health * MIN_LEFT


func refusal(player: Player) -> String:
	return "" if affordable(player) else "Vida insuficiente para a troca"


func prompt() -> PackedStringArray:
	return PackedStringArray([def.display_name, "%s  (−%d de vida)" % [def.verb, roundi(def.cost * 100.0)] + "%"])


func interact(player: Player) -> bool:
	if used or player == null or not affordable(player):
		return false
	paid = price(player)
	var h := player.health
	h.health -= paid
	h.changed.emit(h.health, h.max_health)
	EventBus.damage_dealt.emit(player.global_position + Vector2(0, -90), paid, false, true)
	var screen := get_tree().get_first_node_in_group(LevelUpScreen.GROUP) as LevelUpScreen
	if screen != null:
		screen.grant_bonus("%s!" % def.display_name.to_upper(), def.luck)
		granted_card = true
	Sfx.play(&"unlock", global_position, -2.0, 0.0, 0.85)
	burst(110.0, 34)
	finish()
	return true
