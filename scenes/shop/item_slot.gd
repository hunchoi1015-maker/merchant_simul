class_name ItemSlot
extends Panel
## 인벤토리 아이템 한 칸 또는 진열대 한 칸을 표현하는 UI.
## §3-3: 드래그 앤 드롭 — 빈 칸이면 배치, 아이템 있는 칸이면 스왑.

@export var is_shelf_slot: bool = false
@export var shelf_index: int = -1

var item: Variant = null   # Dictionary(ItemInstance) 또는 null

@onready var label: Label = $Label
@onready var icon_rect: TextureRect = $IconRect

const ICON_FILE_MAP := {
	"HELMET": "item_helmet.png",
	"ARMOR": "item_armor.png",
	"ARM": "item_arm.png",
	"LEG": "item_leg.png",
	"RING": "item_ring.png",
}


func set_item(new_item: Variant) -> void:
	item = new_item
	_refresh()


func _refresh() -> void:
	if item == null:
		label.text = "(빈 칸)" if is_shelf_slot else ""
		self_modulate = Color(1, 1, 1, 1) if is_shelf_slot else Color(1, 1, 1, 0.15)
		icon_rect.visible = false
	else:
		label.text = "%s\n%s\n%d G" % [item["item_type"], item["quality"], item["recommended_price"]]
		var quality_color: Color = _quality_color(item["quality"])
		self_modulate = quality_color
		_refresh_icon(quality_color)


func _refresh_icon(quality_color: Color) -> void:
	var file_name: String = ICON_FILE_MAP.get(item["item_type"], "")
	var path: String = SpriteAssets.item_path(file_name) if file_name != "" else ""

	if path != "" and ResourceLoader.exists(path):
		icon_rect.texture = load(path)
		icon_rect.modulate = quality_color
		icon_rect.visible = true
	else:
		icon_rect.visible = false


func _quality_color(quality: String) -> Color:
	match quality:
		"EPIC":
			return Color(1.0, 0.7, 0.2)
		"RARE":
			return Color(0.4, 0.6, 1.0)
		"COMMON":
			return Color(0.85, 0.85, 0.85)
	return Color.WHITE


func _get_drag_data(_at_position: Vector2) -> Variant:
	if item == null:
		return null

	var preview: Label = Label.new()
	preview.text = item["item_type"]
	set_drag_preview(preview)

	return {"source_slot": self, "item": item}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return typeof(data) == TYPE_DICTIONARY and data.has("item")


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	var source_slot: ItemSlot = data["source_slot"]
	var dragged_item: Dictionary = data["item"]

	if source_slot == self:
		return   # 같은 칸에 도로 놓으면 아무 일 없음

	if is_shelf_slot:
		# 진열대 칸에 드롭 → §3-3 규칙대로 배치/스왑
		ShopState.place_on_shelf(dragged_item, shelf_index)
		if source_slot.is_shelf_slot and source_slot.shelf_index != shelf_index:
			# 진열대 칸 → 진열대 칸으로 옮긴 경우, 원래 칸은 비움
			ShopState.shelf[source_slot.shelf_index] = null
	elif source_slot.is_shelf_slot:
		# 진열대 → 인벤토리로 드롭
		ShopState.remove_from_shelf_to_inventory(source_slot.shelf_index)
