extends HBoxContainer

# Một dòng trong danh sách. Không xử lý kết nối mạng.
func set_player(player_name: String, host: bool = false) -> void:
	%NameLabel.text = player_name if not player_name.is_empty() else "Đang chờ..."
	%HostLabel.visible = host and not player_name.is_empty()
	%PlayerIcon.texture = preload("res://ui/assets/player_filled.svg") if not player_name.is_empty() else preload("res://ui/assets/player_empty.svg")
