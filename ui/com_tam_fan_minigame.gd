extends Control

signal cooking_finished(success: bool)

const GameplaySfx = preload("res://ui/gameplay_sfx.gd")

const PANEL_WIDTH := 650.0
const REQUIRED_PRESSES := 10

var cooking_sound: AudioStreamPlayer
var playing := false
var time_left := 0.0
var round_time := 3.0
var presses := 0

@onready var recipe_panel: PanelContainer = %RecipePanel
@onready var start_button: Button = %StartButton
@onready var action_buttons: HBoxContainer = %ActionButtons
@onready var timer_label: Label = %TimerLabel
@onready var result_label: Label = %ResultLabel
@onready var hint_label: Label = %HintLabel
@onready var score_label: Label = %ScoreLabel
@onready var segments: HBoxContainer = %Segments


func _ready() -> void:
	set_process(false)
	resized.connect(_fit_panel)
	start_button.pressed.connect(start_cooking)
	%Fan.pressed.connect(_fan)
	_fit_panel()


func start_cooking() -> void:
	if not start_button.is_visible_in_tree():
		return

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

	if event.physical_keycode != KEY_SPACE:
		return

	get_viewport().set_input_as_handled()
	if not event.echo:
		_fan()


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


func _fan() -> void:
	if not playing:
		return

	var segment := segments.get_child(presses) as Panel
	var lit_style: StyleBox = segments.get_meta("lit_style")
	segment.add_theme_stylebox_override("panel", lit_style)
	presses += 1
	score_label.text = "Than hồng %d/%d" % [presses, REQUIRED_PRESSES]
	if presses == REQUIRED_PRESSES:
		_finish_round(true, "Than đã hồng")
