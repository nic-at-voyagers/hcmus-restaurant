extends Control

signal host_requested
signal join_requested(ip: String)

@onready var status_label: Label = %StatusLabel

func _ready() -> void:
	status_label.text = ""

func _on_host_button_pressed() -> void:
	status_label.text = "Đang yêu cầu tạo phòng..."
	host_requested.emit()

func _on_join_button_pressed() -> void:
	status_label.text = "Đang quét mạng LAN..."
	join_requested.emit("")

func _on_quit_button_pressed() -> void:
	get_tree().quit()

func _on_settings_button_pressed() -> void:
	$RulesMenu.close_menu()
	$SettingsMenu.open_menu()

func _on_guide_button_pressed() -> void:
	$SettingsMenu.close_menu()
	$RulesMenu.open_menu()
