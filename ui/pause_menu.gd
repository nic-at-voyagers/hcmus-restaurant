extends Control

signal resume_requested
signal restart_requested
signal main_menu_requested
signal pause_state_changed(paused: bool)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			if visible:
				close_menu()
			else:
				open_menu()
			get_viewport().set_input_as_handled()

func open_menu() -> void:
	show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pause_state_changed.emit(true)

func close_menu() -> void:
	$SettingsMenu.close_menu()
	hide()
	pause_state_changed.emit(false)
	resume_requested.emit()

func _on_resume_button_pressed() -> void:
	close_menu()

func _on_restart_button_pressed() -> void:
	restart_requested.emit()
	print("Yêu cầu chơi lại")

func _on_main_menu_button_pressed() -> void:
	main_menu_requested.emit()
	print("Yêu cầu về menu chính")

# Mở Scene Cài đặt dùng chung, không tạo giao diện bằng code.
func _on_settings_button_pressed() -> void:
	$SettingsMenu.open_menu()
