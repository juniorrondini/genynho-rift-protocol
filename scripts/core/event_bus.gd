extends Node
## Barramento global de eventos (autoload `EventBus`). Sistemas emitem e escutam sinais
## daqui em vez de se referenciarem diretamente.

@warning_ignore("unused_signal")
signal player_spawned(player: Node2D)
@warning_ignore("unused_signal")
signal player_damaged(amount: float, current: float, maximum: float)
@warning_ignore("unused_signal")
signal player_died
@warning_ignore("unused_signal")
signal screen_shake_requested(strength: float, duration: float)
@warning_ignore("unused_signal")
signal run_started(run_seed: int)
@warning_ignore("unused_signal")
signal run_ended(victory: bool, time: float, kills: int)
@warning_ignore("unused_signal")
signal enemy_killed(enemy: Node2D, xp_value: int)
## Inimigo atingido pelo jogador (Issue #25: passivas por acerto, ex.: Núcleo Térmico).
@warning_ignore("unused_signal")
signal enemy_hit(enemy: Node2D, info: Damage)
@warning_ignore("unused_signal")
signal damage_dealt(world_position: Vector2, amount: float, critical: bool, to_player: bool)
@warning_ignore("unused_signal")
signal hit_stop_requested(duration: float)
@warning_ignore("unused_signal")
signal weapon_fired(world_position: Vector2, weapon: WeaponDef)
@warning_ignore("unused_signal")
signal player_dashed(world_position: Vector2)
@warning_ignore("unused_signal")
signal xp_collected(world_position: Vector2, value: int)
@warning_ignore("unused_signal")
signal xp_changed(xp: int, needed: int, level: int)
@warning_ignore("unused_signal")
signal level_up(level: int)
## Carta escolhida na tela de level up (Issue #22): {kind, def, rarity, weight}.
signal upgrade_chosen(card: Dictionary)

# --- Armas (Issue #24): [{id, icon, level}] na ordem dos slots
@warning_ignore("unused_signal")
signal weapons_changed(slots: Array)
## Arma evoluída (Issue #26).
@warning_ignore("unused_signal")
signal weapon_evolved(evolution: EvolutionDef)

# --- Spawn (Issue #20)
@warning_ignore("unused_signal")
signal elite_spawned(enemy: Node2D)
@warning_ignore("unused_signal")
signal chest_opened(chest: Node2D)

# --- chefes (Issues #28/#29)
@warning_ignore("unused_signal")
signal rift_opened(world_position: Vector2)
@warning_ignore("unused_signal")
signal boss_spawned(boss: Node2D)
@warning_ignore("unused_signal")
signal boss_health_changed(current: float, maximum: float)
@warning_ignore("unused_signal")
signal boss_phase_changed(index: int, phase_name: String)
@warning_ignore("unused_signal")
signal boss_defeated(boss: Node2D)
