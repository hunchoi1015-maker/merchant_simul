class_name GatherNodeVisual
extends Node2D
## 채집 노드. §2-2(상호작용 규칙), §9-1-1(방 내부 실좌표 배치)

const GATHER_DURATION: float = 2.0   # §2-2

var node_id: String

@onready var body: ColorRect = $Body
@onready var progress_bar: ProgressBar = $ProgressBar
@onready var area: Area2D = $Area2D

var _player_in_range: bool = false


var _sprite: Sprite2D = null


func setup(id: String) -> void:
	node_id = id


func _ready() -> void:
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)
	progress_bar.visible = false
	_sprite = SpriteAssets.apply_tintable_sprite(body, SpriteAssets.object_path("gather_node.png"))


func _on_body_entered(body_node: Node2D) -> void:
	if body_node.is_in_group("player"):
		_player_in_range = true


func _on_body_exited(body_node: Node2D) -> void:
	if body_node.is_in_group("player"):
		_player_in_range = false


func _process(delta: float) -> void:
	var data: Dictionary = DungeonState.node_instances[node_id]

	if data["status"] == "DEPLETED":
		progress_bar.visible = false
		_refresh_visual(data)
		return

	# §2-2: 좌클릭을 누르고 있는 동안 진행, 이동/이탈 시 진행률 유지된 채 일시정지
	if _player_in_range and Input.is_action_pressed("interact") and not FadeTransition.is_fading:
		data["status"] = "IN_PROGRESS"
		data["progress_seconds"] = min(data["progress_seconds"] + delta, GATHER_DURATION)
		progress_bar.visible = true
		progress_bar.value = (data["progress_seconds"] / GATHER_DURATION) * 100.0

		if data["progress_seconds"] >= GATHER_DURATION:
			_complete(data)
	else:
		progress_bar.visible = data["progress_seconds"] > 0.0 and data["status"] != "DEPLETED"

	_refresh_visual(data)


func _complete(data: Dictionary) -> void:
	var added: bool = DungeonState.add_to_cargo(data["material_id"], data["rarity"])
	if not added:
		print("[Cargo] 카고가 가득 찼습니다 — 자원 획득 실패 (§2-3)")
	data["status"] = "DEPLETED"
	progress_bar.visible = false


func _refresh_visual(data: Dictionary) -> void:
	var color: Color
	match data["status"]:
		"IN_PROGRESS":
			color = Color.WHITE
		"DEPLETED":
			color = Color(0.2, 0.2, 0.2)
		_:
			color = _rarity_color(data["rarity"])

	body.color = color
	if _sprite:
		_sprite.modulate = color


func _rarity_color(rarity: String) -> Color:
	match rarity:
		"COMMON":
			return Color(0.8, 0.8, 0.8)
		"RARE":
			return Color(0.3, 0.5, 1.0)
		"EPIC":
			return Color(1.0, 0.6, 0.0)
	return Color.WHITE
