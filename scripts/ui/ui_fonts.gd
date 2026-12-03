class_name UiFonts
extends RefCounted
## Fonte da UI (Manrope, variável). O peso padrão do arquivo é o mais fino, que some sobre o
## cenário; textos de jogo pedem um peso explícito pelo eixo OpenType `wght`.

const MANROPE := preload("res://assets/ui/fonts/Manrope-Variable.woff2")

static var _cache: Dictionary = {}


static func manrope(weight: int) -> FontVariation:
	if not _cache.has(weight):
		var f := FontVariation.new()
		f.base_font = MANROPE
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_cache[weight] = f
	return _cache[weight]
