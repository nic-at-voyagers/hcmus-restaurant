extends Control

signal cooking_finished(success: bool)

const TARGET_START := 0.45
const TARGET_END := 0.65
const TRAVEL_TIME := 1.0
const MARKER_WIDTH := 6.0

var playing := false
var elapsed := 0.0
var marker_ratio := 0.0

@onready var content: VBoxContainer = $CenterContainer/RecipePanel/Content
@onready var cook_button: Button = content.get_node("CookButton")
@onready var track: ColorRect = content.get_node("TimingTrack")
@onready var target: ColorRect = track.get_node("TargetZone")
@onready var marker: ColorRect = track.get_node("Marker")
@onready var hint_label: Label = content.get_node("HintLabel")
@onready var result_label: Label = content.get_node("ResultLabel")


func _ready() -> void:
	cook_button.pressed.connect(start_cooking)
	track.hide()
	hint_label.hide()
	result_label.hide()
	hint_label.text = ""
	result_label.text = ""
	track.resized.connect(_update_track)


func start_cooking() -> void:
	if playing:
		return

	elapsed = 0.0
	marker_ratio = 0.0
	playing = true
	result_label.text = ""
	hint_label.text = "Nhấn Space khi vạch nằm trong vùng xanh"
	hint_label.show()
	content.get_node("IngredientsTitle").hide()
	content.get_node("IngredientsLabel").hide()
	content.get_node("ToolLabel").hide()
	cook_button.hide()
	track.show()
	_update_track()


func _process(delta: float) -> void:
	if playing:
		elapsed += delta
		marker_ratio = pingpong(elapsed / TRAVEL_TIME, 1.0)
		_update_track()


func _input(event: InputEvent) -> void:
	if not playing or not is_visible_in_tree() or not event is InputEventKey:
		return

	if event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		_finish_cooking()
	
func _update_track() -> void:
	var usable_width := maxf(0.0, track.size.x - MARKER_WIDTH)
	var left := MARKER_WIDTH * 0.5
	target.position = Vector2(left + usable_width * TARGET_START, 0.0)
	target.size = Vector2(usable_width * (TARGET_END - TARGET_START), track.size.y)
	marker.position = Vector2(usable_width * marker_ratio, 0.0)
	marker.size = Vector2(MARKER_WIDTH, track.size.y)


func _finish_cooking() -> void:
	playing = false
	var success := marker_ratio >= TARGET_START and marker_ratio <= TARGET_END
	result_label.text = "Món ăn thành công!" if success else "Món ăn bị lỗi"
	hint_label.hide()
	result_label.show()
	cooking_finished.emit(success)
