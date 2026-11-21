extends Control

signal cooking_finished(success: bool)

const FILL_TIME := 3.0
const TARGET_MIN := 0.70
const TARGET_MAX := 0.85

var active := false
var pouring := false
var level := 0.0

@onready var content: VBoxContainer = $CenterContainer/RecipePanel/Content
@onready var glass: Panel = content.get_node("Glass")
@onready var liquid: Panel = glass.get_node("Liquid")
@onready var target_band: ColorRect = glass.get_node("TargetBand")
@onready var cook_button: Button = content.get_node("CookButton")
@onready var hint_label: Label = content.get_node("HintLabel")
@onready var result_label: Label = content.get_node("ResultLabel")


func _ready() -> void:
	hint_label.hide()
	result_label.hide()
	glass.resized.connect(_update_glass)
	cook_button.pressed.connect(_start_round)
	_update_glass()


func _start_round() -> void:
	active = true
	cook_button.hide()
	hint_label.text = "Giữ Space để rót. Thả trong vùng xanh."
	hint_label.show()


func _input(event: InputEvent) -> void:
	if not active or not is_visible_in_tree() or not event is InputEventKey:
		return
	if event.physical_keycode != KEY_SPACE or event.echo:
		return

	get_viewport().set_input_as_handled()
	if event.pressed:
		pouring = true
	elif pouring:
		_finish_round()


func _process(delta: float) -> void:
	if not pouring:
		return

	level = minf(level + delta / FILL_TIME, 1.0)
	_update_glass()
	if level >= 1.0:
		_finish_round()


func _update_glass() -> void:
	var border := 3.0
	var width := maxf(0.0, glass.size.x - border * 2.0)
	var height := maxf(0.0, glass.size.y - border)

	liquid.visible = level > 0.0
	liquid.position = Vector2(border, height * (1.0 - level))
	liquid.size = Vector2(width, height * level)

	target_band.position = Vector2(border, height * (1.0 - TARGET_MAX))
	target_band.size = Vector2(width, height * (TARGET_MAX - TARGET_MIN))


func _finish_round() -> void:
	active = false
	pouring = false
	var success := level >= TARGET_MIN and level <= TARGET_MAX

	hint_label.hide()
	if success:
		result_label.text = "Trà vừa vạch!"
	elif level < TARGET_MIN:
		result_label.text = "Chưa đủ trà."
	else:
		result_label.text = "Rót quá vạch."

	result_label.show()
	cooking_finished.emit(success)
