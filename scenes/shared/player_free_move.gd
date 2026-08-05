class_name FreeMovePlayer
extends CharacterBody2D
## 자유이동 플레이어. 상점·던전 공통 (§9-1)
## 씬(shop_scene, dungeon_scene)에서 인스턴스화해서 사용.
##
## 걷기 연출: 프레임 바이 프레임 애니메이션 대신 "코드 제어" 방식 채택
## (정지 스프라이트 1장 + Tween/삼각함수로 바운스·좌우반전만 부여, 그림 작업량 최소화)

const SPEED: float = 128.0   # §9-1
const BOUNCE_AMPLITUDE: float = 2.0    # 걷는 동안 위아래로 흔들리는 폭(px)
const BOUNCE_SPEED: float = 12.0       # 바운스 진동 속도

@onready var camera: Camera2D = $Camera2D
@onready var body_placeholder: ColorRect = $Body

var visual: Node2D = null   # 실제 애니메이션을 적용할 대상 (Sprite2D 또는 ColorRect 플레이스홀더)
var _walk_cycle_time: float = 0.0
var _facing_left: bool = false


func _ready() -> void:
	add_to_group("player")
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 5.0
	camera.zoom = Vector2(1.2,1.2)
	var sprite: Sprite2D = SpriteAssets.apply_sprite(body_placeholder, SpriteAssets.character_path("player.png"))
	visual = sprite if sprite else body_placeholder


func _physics_process(delta: float) -> void:
	if FadeTransition.is_fading or UIModalState.is_modal_open:
		velocity = Vector2.ZERO
		move_and_slide()
		_update_walk_visual(delta, false)
		return

	var input_dir: Vector2 = Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_down") - Input.get_action_strength("move_up")
	)
	if input_dir.length() > 0.0:
		input_dir = input_dir.normalized()

	velocity = input_dir * SPEED
	move_and_slide()

	_update_walk_visual(delta, velocity.length() > 1.0)

	if velocity.x < -1.0:
		_facing_left = true
	elif velocity.x > 1.0:
		_facing_left = false

	if visual is Sprite2D:
		(visual as Sprite2D).flip_h = _facing_left


## 걷는 동안에는 위아래로 살짝 통통 튀고, 멈추면 원위치로 부드럽게 복귀
func _update_walk_visual(delta: float, is_walking: bool) -> void:
	if visual == null:
		return

	if is_walking:
		_walk_cycle_time += delta * BOUNCE_SPEED
		visual.position.y = -abs(sin(_walk_cycle_time)) * BOUNCE_AMPLITUDE
	else:
		_walk_cycle_time = 0.0
		visual.position.y = move_toward(visual.position.y, 0.0, BOUNCE_AMPLITUDE * 4.0 * delta)


## 방/씬이 바뀔 때 호출해서 카메라 이동 범위를 갱신 (§9-6)
func set_camera_limits(left: float, top: float, right: float, bottom: float) -> void:
	camera.limit_left = int(left)
	camera.limit_top = int(top)
	camera.limit_right = int(right)
	camera.limit_bottom = int(bottom)
