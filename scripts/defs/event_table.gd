class_name EventTable
extends Resource
## Tabela de eventos de um bioma (Issue #30): quais eventos existem e como se espalham pelo mapa.

@export var events: Array[EventDef] = []
## Fração das salas (room/poi) que recebem um evento; as demais podem receber um baú.
@export_range(0.0, 1.0) var event_fraction: float = 0.5
## Chance de uma sala sem evento ter baú e, dele, de ser raro (senão comum).
@export_range(0.0, 1.0) var chest_chance: float = 0.6
@export_range(0.0, 1.0) var rare_chest_chance: float = 0.3
## Raridade do baú da sala secreta (Chest.Rarity: 2 = épico).
@export var secret_chest_rarity: int = 2
## Distância mínima (células) entre o spawn e qualquer evento.
@export var min_spawn_distance: int = 8
## Folga (células livres em volta) exigida por evento e por baú.
@export var event_clearance: int = 2
@export var chest_clearance: int = 1


func placed_events() -> Array[EventDef]:
	var out: Array[EventDef] = []
	for e in events:
		if e.placed:
			out.append(e)
	return out


func find(id: StringName) -> EventDef:
	for e in events:
		if e.id == id:
			return e
	return null


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	var ids := {}
	for e in events:
		errs.append_array(e.validate())
		if ids.has(e.id):
			errs.append("id repetido: %s" % e.id)
		ids[e.id] = true
	if placed_events().size() < 3:
		errs.append("menos de 3 eventos no mapa")
	return errs
