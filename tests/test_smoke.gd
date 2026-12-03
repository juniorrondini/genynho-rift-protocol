extends TestCase


func test_project_name() -> void:
	t.eq(ProjectSettings.get_setting("application/config/name"), "Genynho: Rift Protocol", "nome do projeto")


func test_renderer_is_compatibility() -> void:
	t.eq(ProjectSettings.get_setting("rendering/renderer/rendering_method"), "gl_compatibility", "renderer")
