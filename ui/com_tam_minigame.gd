extends Control

signal cooking_finished(success: bool)

const ROUND_TIME := 3.0
const BEATS: Array[Vector2] = [Vector2(0.8, 1.42), Vector2(2.12, 2.74)]

var playing := false
var elapsed := 0.0
var hits: Array[int] = []
var cue_style := StyleBoxFlat.new()

@onready var content: VBoxContainer = $CenterContainer/RecipePanel/Content
@onready var cook_button: Button = content.get_node("CookButton")
@onready var cue_label: Label = content.get_node("CueLabel")
@onready var hint_label: Label = content.get_node("HintLabel")
@onready var result_label: Label = content.get_node("ResultLabel")


func _ready() -> void:
	cue_style.set_corner_radius_all(12)
	cue_label.add_theme_stylebox_override("normal", cue_style)
	cue_label.hide()
	hint_label.text = "Nhấn Space khi ô hiện LẬT!"
	hint_label.show()
	result_label.hide()
	cook_button.pressed.connect(_start_round)


func _start_round() -> void:
	playing = true
	cook_button.hide()
	cue_label.show()
	hint_label.show()
	_update_cue()


func _process(delta: float) -> void:
	if not playing:
		return

	elapsed += delta
	if elapsed >= ROUND_TIME:
		_finish_round()
		return

	_update_cue()


func _input(event: InputEvent) -> void:
	if not playing or not is_visible_in_tree() or not event is InputEventKey:
		return
	if event.physical_keycode != KEY_SPACE or not event.pressed or event.echo:
		return

	get_viewport().set_input_as_handled()
	var beat := _current_beat()
	if beat >= 0 and not hits.has(beat):
		hits.append(beat)
		_update_cue()


func _current_beat() -> int:
	for index in range(BEATS.size()):
		var window := BEATS[index]
		if elapsed >= window.x and elapsed < window.y:
			return index
	return -1


func _update_cue() -> void:
	var beat := _current_beat()
	var can_flip := beat >= 0 and not hits.has(beat)
	cue_style.bg_color = Color("#368457") if can_flip else Color("#51443F")
	cue_label.text = "LẬT!" if can_flip else "Chờ nhịp…"
	hint_label.text = "Nhấn Space khi ô sáng xanh - Đúng %d/2" % hits.size()


func _finish_round() -> void:
	playing = false
	var success := hits.size() == BEATS.size()
	cue_label.hide()
	hint_label.hide()
	result_label.text = "Sườn nướng đạt!" if success else "Sườn bị lỗi · Đúng %d/2 nhịp" % hits.size()
	result_label.show()
	cooking_finished.emit(success)
