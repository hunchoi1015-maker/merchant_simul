extends Node2D
## 외부 씬 — 상점과 던전 사이의 허브 공간.
## "대장간을 나가면 곧장 던전"이 아니라, 외부에서 상점行/던전行을 각각 선택하는 구조.

const EXTERIOR_LIMITS := {"left": 0.0, "top": 0.0, "right": 700.0, "bottom": 400.0}
const DEFAULT_SPAWN := Vector2(350, 350)
const FLOOR_TINT := Color(0.2, 0.28, 0.2)   # 기존 Floor ColorRect 색과 동일

# 외부 씬 내 두 문의 위치와, 그 문 앞으로 돌아올 때 쓰는 스폰 좌표(문 판정범위 밖)
const SHOP_DOOR_POSITION := Vector2(200, 150)
const SHOP_DOOR_SPAWN := Vector2(200, 230)      # 상점에서 나올 때 이 위치로 스폰

const DUNGEON_DOOR_POSITION := Vector2(500, 150)
const DUNGEON_DOOR_SPAWN := Vector2(500, 230)   # 던전에서 나올 때 이 위치로 스폰

@onready var player: FreeMovePlayer = $Player
@onready var shop_door: InteractableArea = $ShopDoor/InteractArea
@onready var dungeon_door: InteractableArea = $DungeonDoor/InteractArea


func _ready() -> void:
	player.set_camera_limits(EXTERIOR_LIMITS["left"], EXTERIOR_LIMITS["top"], EXTERIOR_LIMITS["right"], EXTERIOR_LIMITS["bottom"])
	player.position = SceneTransitionState.consume_spawn(DEFAULT_SPAWN)

	SpriteAssets.apply_sprite($ShopDoor/Body, SpriteAssets.object_path("door_exit.png"))
	SpriteAssets.apply_sprite($DungeonDoor/Body, SpriteAssets.object_path("door_exit.png"))
	SpriteAssets.apply_tile_texture($FloorTile, SpriteAssets.tile_path("floor_tile.png"), FLOOR_TINT)

	shop_door.hint.text = "대장간으로 들어가기"
	dungeon_door.hint.text = "던전으로 가기"

	shop_door.interacted.connect(_on_shop_door)
	dungeon_door.interacted.connect(_on_dungeon_door)


func _on_shop_door() -> void:
	FadeTransition.transition(func():
		get_tree().change_scene_to_file("res://scenes/shop/shop_scene.tscn")
	)


func _on_dungeon_door() -> void:
	FadeTransition.transition(func():
		get_tree().change_scene_to_file("res://scenes/dungeon/dungeon_scene.tscn")
	)
