extends "res://ui/popup_menu.gd"

# Chỉ xử lý cài đặt. Muốn sửa giao diện: mở settings_menu.tscn.
const SAVE_PATH := "user://restayrant_ui.cfg"
var config := ConfigFile.new()

func _ready() -> void:
	config.load(SAVE_PATH)
	_setup_volume(%MusicSlider, "Music")
	_setup_volume(%SFXSlider, "SFX")
	%MuteButton.set_pressed_no_signal(config.get_value("audio", "muted", false))
	AudioServer.set_bus_mute(0, %MuteButton.button_pressed)
	%ScreenMode.select(int(config.get_value("display", "mode", 0)))
	%ScreenMode.disabled = OS.has_feature("web")
	if not OS.has_feature("web"):
		_apply_screen_mode(%ScreenMode.selected)

func _setup_volume(slider: HSlider, bus_name: String) -> void:
	var bus := AudioServer.get_bus_index(bus_name)
	slider.editable = bus >= 0
	slider.tooltip_text = "Chưa có âm thanh" if bus < 0 else ""
	slider.set_value_no_signal(config.get_value("audio", bus_name, 1.0))
	if bus >= 0:
		AudioServer.set_bus_volume_linear(bus, slider.value)
	slider.value_changed.connect(_on_volume_changed.bind(bus_name))

func _on_volume_changed(value: float, bus_name: String) -> void:
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(bus_name), value)
	_save("audio", bus_name, value)

func _on_mute_toggled(muted: bool) -> void:
	AudioServer.set_bus_mute(0, muted)
	_save("audio", "muted", muted)

func _on_screen_selected(index: int) -> void:
	_apply_screen_mode(index)
	_save("display", "mode", index)

func _apply_screen_mode(index: int) -> void:
	var mode := DisplayServer.WINDOW_MODE_WINDOWED
	if index == 1:
		mode = DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(mode)

func _save(section: String, key: String, value: Variant) -> void:
	config.set_value(section, key, value)
	var error := config.save(SAVE_PATH)
	%SaveStatus.text = "Không thể lưu cài đặt."
	%SaveStatus.visible = error != OK
