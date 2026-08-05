class_name InteractableArea
extends Area2D
## 근접 상호작용 감지. §9-3
## 오브젝트마다 이 씬을 인스턴스로 붙이고 interacted 시그널에 연결해서 사용.

signal interacted
signal player_entered
signal player_exited

@export var auto_trigger: bool = false   # true면 근접만으로 즉시 발동 (문)

## 기본은 반경 48px 원형 판정. 문/레버처럼 다른 모양이 필요하면 이 값을 (0,0)이 아닌 값으로 설정
## (중첩된 씬 인스턴스 내부 노드를 tscn에서 직접 오버라이드하는 방식은 오류가 나기 쉬워 코드로 처리)
@export var rectangle_size: Vector2 = Vector2.ZERO

var _player_in_range: bool = false

@onready var collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D")
@onready var hint: Node = get_node_or_null("Hint")


func _ready() -> void:
	if rectangle_size != Vector2.ZERO and collision_shape != null:
		var rect: RectangleShape2D = RectangleShape2D.new()
		rect.size = rectangle_size
		collision_shape.shape = rect

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	_player_in_range = true
	player_entered.emit()
	if hint:
		hint.visible = true
	if auto_trigger and not FadeTransition.is_fading and not UIModalState.is_modal_open:
		interacted.emit()


func _on_body_exited(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	_player_in_range = false
	player_exited.emit()
	if hint:
		hint.visible = false


func _process(_delta: float) -> void:
	if auto_trigger or not _player_in_range or FadeTransition.is_fading or UIModalState.is_modal_open:
		return
	if Input.is_action_just_pressed("interact"):
		interacted.emit()
