extends Control

signal cooking_finished(success: bool)

const GameplaySfx = preload("res://ui/gameplay_sfx.gd")

const TARGET_START := 0.45
const TARGET_END := 0.65
const ROUND_TIME := 3.0
const TRAVEL_TIME := 1.0
const MARKER_WIDTH := 6.0

var cooking_sound: AudioStreamPlayer
var playing := false
var elapsed := 0.0
var marker_ratio := 0.0

@onready var content: VBoxContainer = $CenterContainer/RecipePanel/Content
@onready var cook_button: Button = content.get_node("CookButton")
@onready var track: ColorRect = content.get_node("TimingTrack")
@onready var target: ColorRect = track.get_node("TargetZone")
@onready var marker: ColorRect = track.get_node("Marker")
@onready var hint_label: Label = content.get_node("HintLabel")
@onready var timer_label: Label = %TimerLabel
@onready var result_label: Label = content.get_node("ResultLabel")


func _ready() -> void:
	cook_button.pressed.connect(start_cooking)
	track.hide()
	result_label.hide()
	result_label.text = ""
	track.resized.connect(_update_track)


func start_cooking() -> void:
	if playing or not cook_button.visible:
		return

	elapsed = 0.0
	marker_ratio = 0.0
	playing = true
	cooking_sound = GameplaySfx.play(self, GameplaySfx.COOKING)
	result_label.text = ""
	cook_button.hide()
	track.show()
	_update_timer()
	timer_label.show()
	_update_track()


func _process(delta: float) -> void:
	if playing:
		elapsed += delta
		_update_timer()
		if elapsed >= ROUND_TIME:
			_finish_cooking(true)
			return
		marker_ratio = pingpong(elapsed / TRAVEL_TIME, 1.0)
		_update_track()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey:
		return

	if event.pressed and not event.echo and event.physical_keycode == KEY_E:
		get_viewport().set_input_as_handled()
		start_cooking()


	if playing and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
		get_viewport().set_input_as_handled()
		_finish_cooking()
	
func _update_track() -> void:
	var usable_width := maxf(0.0, track.size.x - MARKER_WIDTH)
	var left := MARKER_WIDTH * 0.5
	target.position = Vector2(left + usable_width * TARGET_START, 0.0)
	target.size = Vector2(usable_width * (TARGET_END - TARGET_START), track.size.y)
	marker.position = Vector2(usable_width * marker_ratio, 0.0)
	marker.size = Vector2(MARKER_WIDTH, track.size.y)


func _finish_cooking(timed_out: bool = false) -> void:
	playing = false
	var success := not timed_out and marker_ratio >= TARGET_START and marker_ratio <= TARGET_END
	result_label.text = "Thành công! - Canh lửa chuẩn" if success else "Thất bại! - Canh lửa sai"
	if timed_out:
		result_label.text = "Thất bại! - Hết giờ"
	result_label.show()
	hint_label.hide()
	if is_instance_valid(cooking_sound):
		cooking_sound.stop()
		cooking_sound.queue_free()
		cooking_sound = null
	GameplaySfx.play_round_result(self, success)
	cooking_finished.emit(success)


func _update_timer() -> void:
	var remaining := maxf(0.0, ROUND_TIME - elapsed)
	timer_label.text = ("%.1f / %.0f giây" % [ceilf(remaining * 10.0) / 10.0, ROUND_TIME]).replace(".", ",")
