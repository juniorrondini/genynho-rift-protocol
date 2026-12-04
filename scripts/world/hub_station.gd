class_name HubStation
extends Node2D
## Estação interativa do HUB (#36): sprite pré-renderizado (atlas hub_props) com origem nos pés
## (Y-sort correto no nó World, Skill depth-sorting-occlusion) e um raio de interação no chão.
## O HubWorld escolhe a estação mais próxima dentro do raio e chama `interact()`.

signal interacted(station: HubStation)

## Identificador estável (portal, talents, records, arsenal).
var id: StringName = &""
## Nome mostrado no aviso de interação.
var title: String = ""
## Verbo do aviso ("Entrar no Rift", "Abrir", ...).
var verb: String = ""
## Raio de interação, em unidades de chão (1 = 1 tile de lado).
var radius_units: float = 1.5
## Altura (px de tela) do aviso acima da origem.
var prompt_height: float = 150.0


static func make(lib: PropLibrary, prop: String, station_id: StringName, station_title: String,
		station_verb: String, radius: float, height: float, lights: bool) -> HubStation:
	var s := HubStation.new()
	s.name = String(station_id).capitalize().replace(" ", "")
	s.id = station_id
	s.title = station_title
	s.verb = station_verb
	s.radius_units = radius
	s.prompt_height = height
	s.add_child(lib.make(prop, lights, true))
	return s


## Distância no chão (desfaz o achatamento 2:1), em unidades.
func ground_distance(world_pos: Vector2) -> float:
	var d := world_pos - global_position
	return Vector2(d.x, d.y * 2.0).length() / Iso.PX_PER_UNIT


func in_range(world_pos: Vector2) -> bool:
	return ground_distance(world_pos) <= radius_units


func interact() -> void:
	interacted.emit(self)
