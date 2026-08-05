class_name TimingBarNote
extends Node2D
## 개별 타이밍 바(노트).

@onready var body: ColorRect = $Body

var speed: float = 350.0     # px/s (§1-3, CraftingBundle에서 주입)
var pitch_index: int = 0
var resolved: bool = false


func _ready() -> void:
	SpriteAssets.apply_sprite(body, SpriteAssets.crafting_path("timing_bar_note.png"))


func _process(delta: float) -> void:
	if resolved:
		return
	position.x += speed * delta
