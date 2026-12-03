extends SceneTree
## Valida N seeds com o MapValidator (Issue #15) e lista as que falham com o motivo.
##   godot --headless --path . -s res://tools/sim/map_batch.gd -- --count=500 --start=1

var _done: bool = false


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	var count := 500
	var start := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--count="):
			count = int(a.get_slice("=", 1))
		elif a.begins_with("--start="):
			start = int(a.get_slice("=", 1))
	var gen: RefCounted = (load("res://scripts/procedural/map_generator.gd") as GDScript).new()
	var val: GDScript = load("res://scripts/procedural/map_validator.gd")
	var fails := 0
	var t0 := Time.get_ticks_msec()
	for s in range(start, start + count):
		var errs: PackedStringArray = val.validate(gen.generate(s))
		if not errs.is_empty():
			fails += 1
			print("FAIL seed=%d: %s" % [s, "; ".join(errs)])
	print("BATCH %d seeds, %d falhas, %.1f s" % [count, fails, (Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if fails > 0 else 0)
	return true
