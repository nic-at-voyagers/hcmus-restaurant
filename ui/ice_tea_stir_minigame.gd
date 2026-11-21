extends Control

signal cooking_finished(success: bool)

const GameplaySfx = preload("res://ui/gameplay_sfx.gd")

const PANEL_WIDTH := 620.0
const REQUIRED_BEATS := 6
const LEFT := 0
const RIGHT := 1
const ACTIVE_INK := Color("#fff5e2")
const INK := Color("#302624")

var cooking_sound: AudioStreamPlayer
var playing := false
var time_left := 0.0
var round_time := 5.0
var next_direction := LEFT
var beats := 0

@onready var recipe_panel: PanelContainer = %RecipePanel
@onready var start_button: Button = %StartButton
@onready var action_buttons: HBoxContainer = %ActionButtons
@onready var timer_label: Label = %TimerLabel
@onready var result_label: Label = %ResultLabel
@onready var hint_label: Label = %HintLabel
@onready var score_label: Label = %ScoreLabel
@onready var arrows: Array[Label] = [%LeftArrow, %RightArrow]


func _ready() -> void:
	set_process(false)
	resized.connect(_fit_panel)
	start_button.pressed.connect(start_cooking)
	%Left.pressed.connect(_stir.bind(LEFT))
	%Right.pressed.connect(_stir.bind(RIGHT))
	_fit_panel()


func start_cooking() -> void:
	if not start_button.is_visible_in_tree():
		return

	next_direction = randi_range(LEFT, RIGHT)
	_update_arrows(true)
	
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

	var direction: int
	match event.physical_keycode:
		KEY_LEFT:
			direction = LEFT
		KEY_RIGHT:
			direction = RIGHT
		_:
			return

	get_viewport().set_input_as_handled()
	if not event.echo:
		_stir(direction)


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
	_update_arrows(false)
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


func _stir(direction: int) -> void:
	if not playing or direction != next_direction:
		return

	beats += 1
	score_label.text = "Đúng %d/%d nhịp" % [beats, REQUIRED_BEATS]
	if beats == REQUIRED_BEATS:
		_update_arrows(false)
		_finish_round(true, "Đủ sáu nhịp")
		return

	next_direction = RIGHT if direction == LEFT else LEFT
	_update_arrows(true)


func _update_arrows(show_cue: bool) -> void:
	for index in range(arrows.size()):
		var arrow := arrows[index]
		var active := show_cue and index == next_direction
		var style: StyleBox = arrow.get_meta("active_style" if active else "idle_style")
		arrow.add_theme_stylebox_override("normal", style)
		arrow.add_theme_color_override("font_color", ACTIVE_INK if active else INK)
