extends Node

## 성장곡선 검증용 CSV 로거.
## 저장 위치(user://)는 실행 후 OS.get_user_data_dir()로 콘솔에 출력됨.
## Windows: %APPDATA%/Godot/app_userdata/<프로젝트명>/market_log.csv
## macOS:   ~/Library/Application Support/Godot/app_userdata/<프로젝트명>/market_log.csv
## Linux:   ~/.local/share/godot/app_userdata/<프로젝트명>/market_log.csv

const LOG_PATH := "user://market_log.csv"

func _ready() -> void:
	if not FileAccess.file_exists(LOG_PATH):
		var f := FileAccess.open(LOG_PATH, FileAccess.WRITE)
		f.store_line("turn,item_id,price,stock,gold")
		f.close()
	print("CSV 로그 경로: %s" % ProjectSettings.globalize_path(LOG_PATH))

func log_turn(turn: int) -> void:
	var f := FileAccess.open(LOG_PATH, FileAccess.READ_WRITE)
	f.seek_end()
	for item in MarketSystem.items:
		f.store_line("%d,%s,%d,%d,%d" % [
			turn, item["id"], item["current_price"], item["current_stock"], int(round(PlayerState.gold))
		])
	f.close()
