extends SceneTree
## Runner de testes headless, sem dependências.
## Uso: godot --headless --path . -s res://tests/run_tests.gd
## Descobre res://tests/test_*.gd, instancia cada script (RefCounted) e executa
## todos os métodos test_*. Sai com código 1 se houver falha.

const TEST_DIR := "res://tests"

var _failures: Array[String] = []
var _passed: int = 0


var _started: bool = false
## Erros de script durante um teste o reprovam (um erro aborta a função sem falhar nenhum check).
var _trap := ErrorTrap.new()


func _process(_delta: float) -> bool:
	# roda no primeiro frame: a árvore já está ativa (nós recebem _ready, física existe)
	if not _started:
		_started = true
		OS.add_logger(_trap)
		_run_all()
	return false


func _run_all() -> void:
	var files := DirAccess.get_files_at(TEST_DIR)
	var scripts: Array[String] = []
	for f in files:
		if f.begins_with("test_") and f.ends_with(".gd") and _selected(f):
			scripts.append(TEST_DIR.path_join(f))
	scripts.sort()
	for path in scripts:
		await _run_script(path)
	print("")
	print("==== %d aprovados, %d falhas ====" % [_passed, _failures.size()])
	for f in _failures:
		printerr("  FALHA: " + f)
	quit(1 if _failures.size() > 0 else 0)


## `-- --only=test_x` roda só os arquivos cujo nome contém o filtro (depuração local).
func _selected(file: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			return file.contains(arg.trim_prefix("--only="))
	return true


func _run_script(path: String) -> void:
	var script: GDScript = load(path)
	# erro de compilação devolve um script inválido: conta como falha (nunca "0 falhas" silencioso)
	if script == null or not script.can_instantiate():
		_failures.append("%s: não carregou (erro de script)" % path)
		return
	var has_tests := false
	for m in script.get_script_method_list():
		if String(m["name"]).begins_with("test_"):
			has_tests = true
	if not has_tests:
		_failures.append("%s: nenhum método test_*" % path)
		return
	for m in script.get_script_method_list():
		var name: String = m["name"]
		if not name.begins_with("test_"):
			continue
		var inst: Object = script.new()
		var ctx := TestContext.new()
		if inst.has_method("set_context"):
			inst.call("set_context", ctx)
		if OS.get_cmdline_user_args().has("--trace"):   # mostra o teste que travar
			print("  ..   %s::%s" % [path.get_file(), name])
		_trap.take()
		if inst.has_method("before_each"):   # preparação/limpeza opcionais por teste
			await inst.call("before_each")
		await inst.call(name)  # testes podem ser corrotinas (await de frames de física)
		if inst.has_method("after_each"):
			await inst.call("after_each")
		for err in _trap.take():
			ctx.errors.append("erro de script: " + err)
		if ctx.errors.is_empty():
			_passed += 1
			print("  ok   %s::%s" % [path.get_file(), name])
		else:
			for e in ctx.errors:
				_failures.append("%s::%s — %s" % [path.get_file(), name, e])
			print("  FAIL %s::%s" % [path.get_file(), name])
		if inst is Node:
			(inst as Node).free()
