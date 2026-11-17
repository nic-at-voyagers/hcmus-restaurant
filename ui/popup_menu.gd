extends Control

# Dùng chung cho Cài đặt và Luật chơi. Giao diện nằm trong file .tscn.
func open_menu() -> void:
	show()
	%CloseButton.grab_focus()

func close_menu() -> void:
	hide()

func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_menu()
		get_viewport().set_input_as_handled()
