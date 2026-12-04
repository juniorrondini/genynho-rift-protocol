class_name EnemyDef
extends Resource
## Definição de inimigo (dados em `data/enemies/*.tres`).

@export var id: StringName = &""
@export var name_key: String = ""
@export var max_health: float = 20.0
@export var move_speed: float = 120.0
@export var contact_damage: float = 8.0
@export var xp_value: int = 1
@export var radius: float = 26.0             ## raio do corpo (eixo horizontal, px)
@export var sprite_frames: SpriteFrames
## Variante de bioma (#49): rotação de matiz (graus) e saturação aplicadas no shader do sprite;
## mesma arte, outra paleta (ex.: as Ruínas Digitais puxam para o verde-circuito e o magenta).
@export_range(-180.0, 180.0) var hue_shift_deg: float = 0.0
@export var saturation: float = 1.0
@export var sprite_offset: Vector2 = Vector2(0, -44)
@export var light_color: Color = Color(0, 0, 0, 0)  ## alfa 0 = sem luz
## Área atingível: raio (px) e altura do centro acima dos pés (px). Inimigos que flutuam (drone)
## têm o corpo mais alto; os grandes (besouro), raio maior.
@export var hurt_radius: float = 28.0
@export var hurt_height: float = 30.0
## Custo no orçamento de ameaça do SpawnDirector (Issue #20): perseguidor comum = 1.
@export var threat: float = 1.0
## Escala visual (sprite, sombra, área atingível). Elites usam 1,3–1,6 (ART_DIRECTION §5).
@export var visual_scale: float = 1.0
## Variante elite: aura no chão, caminho próprio por A*, atributos multiplicados.
@export var elite: bool = false
## Afixos do elite (#27): multiplicadores já aplicados nesta cópia; comportamentos no EliteAffixes.
@export var affixes: Array[AffixDef] = []

enum Archetype { CHASER, TANK, RANGED }

@export_group("IA")
## Perseguidor (bote curto), tanque (investida em linha, carapaça frontal) ou à distância
## (mantém faixa de distância e dispara `ranged_weapon`).
@export var archetype: Archetype = Archetype.CHASER
@export var aggro_range: float = 2400.0
## Distância no chão (px) para iniciar o ataque corpo a corpo (perseguidor/tanque).
@export var attack_range: float = 150.0
@export var attack_cooldown: float = 2.0
@export var windup_time: float = 0.35
@export var attack_time: float = 0.25
@export var recover_time: float = 0.45
## Velocidade do bote/investida em múltiplos de `move_speed`.
@export var attack_speed_mult: float = 2.6
## Dano de contato durante o ataque em múltiplos de `contact_damage`.
@export var attack_contact_mult: float = 1.5
@export var stun_time: float = 0.22
## Preparação e ataque não são interrompidos por acertos (tanque).
@export var super_armor: bool = false
## Redução do dano recebido pela frente (0..0.9), p.ex. carapaça.
@export_range(0.0, 0.9) var frontal_resist: float = 0.0
## Faixa de distância (px de chão) que o arquétipo à distância tenta manter.
@export var keep_min: float = 260.0
@export var keep_max: float = 420.0
## Caminho próprio por A* (AStarGrid2D) em vez do campo de fluxo da horda: para elites e chefes,
## que podem ter alvo ou regras diferentes. Recalcula a cada `repath_interval` s.
@export var individual_path: bool = false
@export var repath_interval: float = 0.5

@export_group("Ataque à distância")
## Arma de projétil (equipe ENEMY). Nula = só contato.
@export var ranged_weapon: WeaponDef
## Distância no chão (px, sem o achatamento 2:1) a partir da qual dispara no jogador.
@export var ranged_range: float = 520.0


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if id == &"":
		errs.append("id vazio")
	if max_health <= 0.0:
		errs.append("%s: max_health deve ser > 0" % id)
	if xp_value < 0:
		errs.append("%s: xp_value negativo" % id)
	if archetype == Archetype.RANGED and ranged_weapon == null:
		errs.append("%s: arquétipo à distância sem ranged_weapon" % id)
	if keep_min >= keep_max:
		errs.append("%s: keep_min deve ser < keep_max" % id)
	if windup_time < 0.0 or attack_time <= 0.0 or recover_time < 0.0:
		errs.append("%s: tempos de ataque inválidos" % id)
	if threat <= 0.0:
		errs.append("%s: threat deve ser > 0" % id)
	if visual_scale <= 0.0:
		errs.append("%s: visual_scale deve ser > 0" % id)
	if hurt_radius <= 0.0:
		errs.append("%s: hurt_radius deve ser > 0" % id)
	if sprite_frames == null:
		errs.append("%s: sem sprite_frames" % id)
	if ranged_weapon != null:
		for e in ranged_weapon.validate():
			errs.append("%s/%s" % [id, e])
	return errs
