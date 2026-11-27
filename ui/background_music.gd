extends AudioStreamPlayer

const TRACK := preload("res://ui/sound_effect/nhacNen1.mp3")
const SETTINGS_PATH := "user://restayrant_ui.cfg"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	bus = &"Music"
	volume_db = -14.0

	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		for bus_name in ["Music", "SFX"]:
			var index := AudioServer.get_bus_index(bus_name)
			var saved_volume := float(config.get_value("audio", bus_name, 1.0))
			AudioServer.set_bus_volume_linear(index, clampf(saved_volume, 0.0, 1.0))
		AudioServer.set_bus_mute(0, bool(config.get_value("audio", "muted", false)))

	var music := TRACK.duplicate() as AudioStreamMP3
	music.loop = true
	stream = music
	play()
