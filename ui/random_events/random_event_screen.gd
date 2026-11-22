extends Control

const GameplaySfx = preload("res://ui/gameplay_sfx.gd")

const HUD_SCENE = preload("res://ui/hud.tscn")
const DIRECTORY := "res://ui/random_events/"
const OPTIONS := ["a", "b", "c"]
const REVIEWER_SUCCESS_CHANCES := {"a": 80, "b": 50}

@export var event_id: StringName
@export var is_result := false
@export var score_change := 0

var hud: CanvasLayer
var _popup_to_close: Control
var _result_screen: Control
var _choice_locked := false
var _previous_mouse_mode: Input.MouseMode
var _previous_crosshair_visible := true

@onready var _dim: ColorRect = $Dim
@onready var _center: CenterContainer = $Center
@onready var _scroll: ScrollContainer = $Center/Panel/Scroll
@onready var _content: VBoxContainer = $Center/Panel/Scroll/Content

func _ready() -> void:
	resized.connect(_fit)
	_content.minimum_size_changed.connect(_fit)
	if is_result:
		var button: Button = _content.get_node("Results/Continue")
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_continue_from_result)
		_show_result_button(button)
	else:
		if hud == null:
			hud = HUD_SCENE.instantiate()
			add_child(hud)
		_previous_mouse_mode = Input.mouse_mode
		_previous_crosshair_visible = hud.crosshair.visible
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		hud.set_crosshair_visible(false)
		for option in OPTIONS:
			var button: Button = _content.get_node("Choices/" + option.to_upper())
			button.focus_mode = Control.FOCUS_NONE
			button.pressed.connect(_choose.bind(option))
	_fit()

func _exit_tree() -> void:
	if is_result:
		return
	Input.mouse_mode = _previous_mouse_mode
	if is_instance_valid(hud) and is_instance_valid(hud.crosshair):
		hud.set_crosshair_visible(_previous_crosshair_visible)

static func result_file(event: StringName, option: String, roll: int) -> String:
	var suffix := ""
	if event == &"reviewer" and REVIEWER_SUCCESS_CHANCES.has(option):
		suffix = "_success" if roll < int(REVIEWER_SUCCESS_CHANCES[option]) else "_failure"
	return "%s%s/result_%s%s.tscn" % [DIRECTORY, event, option, suffix]

func _choose(option: String) -> void:
	if _choice_locked:
		return
	_choice_locked = true
	# Một lần bốc thăm cho mỗi A/B của Reviewer. Các lựa chọn khác cố định.
	var roll := 0
	if event_id == &"reviewer" and REVIEWER_SUCCESS_CHANCES.has(option):
		roll = randi_range(0, 99)
	var scene := load(result_file(event_id, option, roll)) as PackedScene
	if scene == null:
		_choice_locked = false
		return
	_result_screen = scene.instantiate()
	_result_screen._popup_to_close = self
	_dim.hide()
	_center.hide()
	add_child(_result_screen)
	var change: int = _result_screen.score_change
	GameScore.add_score(change)
	GameplaySfx.play_score_change(self, change)

func _show_result_button(button: Button) -> void:
	# Đợi Container tính xong kích thước sau khi nội dung xuống dòng.
	await get_tree().process_frame
	await get_tree().process_frame
	_scroll.ensure_control_visible(button)

func _continue_from_result() -> void:
	if is_instance_valid(_popup_to_close):
		_popup_to_close.queue_free()
	else:
		queue_free()

func _fit() -> void:
	_scroll.custom_minimum_size = Vector2(
		clampf(size.x - 72.0, 1.0, 740.0),
		clampf(_content.get_combined_minimum_size().y, 1.0, maxf(1.0, size.y - 72.0))
	)
