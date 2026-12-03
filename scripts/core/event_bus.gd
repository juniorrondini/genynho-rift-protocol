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
