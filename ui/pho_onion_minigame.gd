extends Control

signal cooking_finished(success: bool)

const GameplaySfx = preload("res://ui/gameplay_sfx.gd")

const ROUND_TIME := 10
const CLUMP_COUNT := 6
const REQUIRED_CATCHES := 6
const COLUMN_COUNT := 3
const PREVIEW_TIME := 0.0
const ONION_COLOR := Color("#368457")
const DIVIDER_COLOR := Color("#c1a282")

var cooking_sound: AudioStreamPlayer
var fall_time := randf_range(0.5, 0.8)
var drop_interval := randf_range(0.6, 1)
var CONTACT_TIME := PREVIEW_TIME + fall_time
var playing := false
var elapsed := 0.0
var bowl_column := 1
var caught := 0
var resolved_clumps := 0
var drop_columns: Array[int] = []
var bowl_style := StyleBoxFlat.new()
var onion_style := StyleBoxFlat.new()

@onready var recipe_panel: PanelContainer = %RecipePanel
@onready var start_button: Button = %StartButton
@onready var move_buttons: HBoxContainer = %MoveButtons
@onready var board: Panel = %Board
@onready var score_label: Label = %ScoreLabel
@onready var timer_label: Label = %TimerLabel
@onready var hint_label: Label = %HintLabel
@onready var result_label: Label = %ResultLabel


func _ready() -> void:
	bowl_style.bg_color = Color("#d9e6d0")
	bowl_style.border_color = ONION_COLOR
	bowl_style.set_border_width_all(2)
	bowl_style.set_corner_radius_all(9)
	onion_style.bg_color = ONION_COLOR
	onion_style.set_corner_radius_all(2)

	resized.connect(_fit_panel)
	board.draw.connect(_draw_board)
	board.resized.connect(board.queue_redraw)
	board.hide()
	score_label.hide()
	start_button.pressed.connect(start_cooking)
	%LeftButton.pressed.connect(_move_bowl.bind(-1))
	%RightButton.pressed.connect(_move_bowl.bind(1))
	_fit_panel()


func start_cooking() -> void:
	if not start_button.visible or not is_visible_in_tree():
		return

	board.show()
	score_label.show()
	move_buttons.show()
	elapsed = 0.0
	bowl_column = 1
	caught = 0
	resolved_clumps = 0
	drop_columns.clear()
	for clump in range(CLUMP_COUNT):
		drop_columns.append(randi_range(0, COLUMN_COUNT - 1))

	%Board.show()
	timer_label.show()

	playing = true
	cooking_sound = GameplaySfx.play(self, GameplaySfx.COOKING)
	start_button.hide()
	move_buttons.show()
	_update_board()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey:
		return
	if not event.pressed or event.echo:
		return

	if event.pressed and not event.echo and event.physical_keycode == KEY_E:
		get_viewport().set_input_as_handled()
		start_cooking()

	if playing and event.pressed and not event.echo and event.physical_keycode == KEY_LEFT:
		get_viewport().set_input_as_handled()
		_move_bowl(-1)

	if playing and event.pressed and not event.echo and event.physical_keycode == KEY_RIGHT:
		get_viewport().set_input_as_handled()
		_move_bowl(1)

	if playing and event.pressed and not event.echo and event.physical_keycode == KEY_A:
		get_viewport().set_input_as_handled()
		_move_bowl(-1)

	if playing and event.pressed and not event.echo and event.physical_keycode == KEY_D:
		get_viewport().set_input_as_handled()
		_move_bowl(1)


func _process(delta: float) -> void:
	if not playing:
		return

	elapsed = minf(elapsed + delta, ROUND_TIME)
	while resolved_clumps < CLUMP_COUNT:
		var contact_time := resolved_clumps * drop_interval + CONTACT_TIME
		if elapsed < contact_time:
			break
		if bowl_column == drop_columns[resolved_clumps]:
			caught += 1
		resolved_clumps += 1

	_update_board()
	if elapsed >= ROUND_TIME || resolved_clumps >= REQUIRED_CATCHES:
		_finish_round()


func _move_bowl(direction: int) -> void:
	if playing:
		bowl_column = clampi(bowl_column + direction, 0, COLUMN_COUNT - 1)
		board.queue_redraw()


func _fit_panel() -> void:
	recipe_panel.custom_minimum_size.x = minf(700.0, maxf(0.0, size.x - 24.0))


func _update_board() -> void:
	var seconds := "%.1f" % (ROUND_TIME - elapsed)
	timer_label.text = "%s / %d giây" % [seconds.replace(".", ","), ROUND_TIME]
	score_label.text = "Đã hứng %d/%d" % [caught, CLUMP_COUNT]
	board.queue_redraw()


func _draw_board() -> void:
	var column_width := board.size.x / COLUMN_COUNT
	for column in range(1, COLUMN_COUNT):
		var x := column * column_width
		board.draw_line(Vector2(x, 10), Vector2(x, board.size.y - 11), DIVIDER_COLOR)

	var bowl_x := (bowl_column + 0.5) * column_width
	var bowl_y := board.size.y - 36.0
	board.draw_style_box(bowl_style, Rect2(bowl_x - 33, bowl_y, 66, 26))
	board.draw_line(Vector2(bowl_x - 37, bowl_y), Vector2(bowl_x + 37, bowl_y), ONION_COLOR, 3)

	if not playing or resolved_clumps >= CLUMP_COUNT:
		return

	var drop_time := elapsed - resolved_clumps * drop_interval
	if drop_time < 0.0:
		return

	var drop_x := (drop_columns[resolved_clumps] + 0.5) * column_width
	if drop_time < PREVIEW_TIME:
		var arrow_tip := Vector2(drop_x, 23)
		board.draw_line(arrow_tip + Vector2(-7, -7), arrow_tip, ONION_COLOR, 3, true)
		board.draw_line(arrow_tip, arrow_tip + Vector2(7, -7), ONION_COLOR, 3, true)
		return

	var progress := (drop_time - PREVIEW_TIME) / fall_time
	var drop_y := lerpf(12.0, bowl_y - 20.0, progress)
	board.draw_style_box(onion_style, Rect2(drop_x - 13, drop_y + 7, 7, 10))
	board.draw_style_box(onion_style, Rect2(drop_x - 3, drop_y, 7, 10))
	board.draw_style_box(onion_style, Rect2(drop_x + 7, drop_y + 10, 7, 10))


func _finish_round() -> void:
	playing = false
	var success := caught >= REQUIRED_CATCHES - 1
	move_buttons.hide()
	hint_label.hide()
	var result := "Thành công!" if success else "Thất bại!"
	result_label.text = "%s - Đã hứng %d/%d" % [result, caught, CLUMP_COUNT]
	result_label.show()
	if is_instance_valid(cooking_sound):
		cooking_sound.stop()
		cooking_sound.queue_free()
		cooking_sound = null
	GameplaySfx.play_round_result(self, success)
	cooking_finished.emit(success)
