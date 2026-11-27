extends Control

signal cooking_finished(success: bool)

const GameplaySfx = preload("res://ui/gameplay_sfx.gd")

const PANEL_WIDTH := 620.0
const MIN_ICE := 3
const MAX_ICE := 6
const SECONDS_PER_CUBE := 0.5

var cooking_sound: AudioStreamPlayer
var playing := false
var time_left := 0.0
var round_time := 0.0
var required_ice := 0
var ice_count := 0

@onready var recipe_panel: PanelContainer = %RecipePanel
@onready var start_button: Button = %StartButton
@onready var action_buttons: HBoxContainer = %ActionButtons
@onready var timer_label: Label = %TimerLabel
@onready var result_label: Label = %ResultLabel
@onready var hint_label: Label = %HintLabel
@onready var order_label: Label = %OrderLabel
@onready var score_label: Label = %ScoreLabel
@onready var cubes: HBoxContainer = %Cubes


func _ready() -> void:
	set_process(false)
	resized.connect(_fit_panel)
	start_button.pressed.connect(start_cooking)
	%AddIce.pressed.connect(_add_ice)
	%Submit.pressed.connect(_submit)
	_fit_panel()


func start_cooking() -> void:
	if not start_button.is_visible_in_tree():
		return

	required_ice = randi_range(MIN_ICE, MAX_ICE)
	round_time = required_ice * SECONDS_PER_CUBE
	order_label.text = "PHIẾU GỌI :  %d VIÊN" % required_ice
	_update_score()
	
	%Board.show()

	playing = true
	cooking_sound = GameplaySfx.play(self, GameplaySfx.COOKING)
	time_left = round_time
	_update_clock()
	start_button.hide()
	action_buttons.show()
	timer_label.show()
	set_process(true)


func _process(delta: float) -> void:
	time_left = maxf(0.0, time_left - delta)
	_update_clock()
	if time_left <= 0.0:
		_finish_round(false, "Hết giờ")


func _input(event: InputEvent) -> void:
	if not playing or not is_visible_in_tree() or not event is InputEventKey:
		return
	if not event.pressed:
		return

	match event.physical_keycode:
		KEY_SPACE:
			get_viewport().set_input_as_handled()
			if not event.echo:
				_add_ice()
		KEY_ENTER, KEY_KP_ENTER:
			get_viewport().set_input_as_handled()
			if not event.echo:
				_submit()


func _fit_panel() -> void:
	recipe_panel.custom_minimum_size.x = minf(PANEL_WIDTH, maxf(0.0, size.x - 24.0))


func _update_clock() -> void:
	var remaining := ("%.1f" % (ceilf(time_left * 10.0) / 10.0)).replace(".", ",")
	var duration := (str(round_time)).replace(".", ",")
	timer_label.text = "%s / %s giây" % [remaining, duration]


func _finish_round(success: bool, reason: String) -> void:
	if not playing:
		return

	playing = false
	set_process(false)
	action_buttons.hide()
	var title := "Thành công!" if success else "Thất bại!"
	result_label.text = "%s - %s" % [title, reason]
	result_label.show()
	hint_label.hide()
	if is_instance_valid(cooking_sound):
		cooking_sound.stop()
		cooking_sound.queue_free()
		cooking_sound = null
	GameplaySfx.play_round_result(self, success)
	cooking_finished.emit(success)


func _add_ice() -> void:
	if not playing:
		return

	ice_count += 1
	_update_score()
	if cubes.get_child_count() <= MAX_ICE:
		var cube := Panel.new()
		cube.custom_minimum_size = Vector2(24, 23)
		cube.size_flags_vertical = Control.SIZE_SHRINK_END
		cube.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cube_style: StyleBox = cubes.get_meta("cube_style")
		cube.add_theme_stylebox_override("panel", cube_style)
		cubes.add_child(cube)


func _update_score() -> void:
	score_label.text = "Trong ly %d/%d" % [ice_count, required_ice]


func _submit() -> void:
	if not playing:
		return

	if ice_count == required_ice:
		_finish_round(true, "Đủ %d viên đá" % required_ice)
	elif ice_count < required_ice:
		_finish_round(false, "Thiếu đá")
	else:
		_finish_round(false, "Thừa đá")
