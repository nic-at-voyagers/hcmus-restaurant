extends Control

## Phát ra sau khi người chơi chọn và màn kết quả đã hiện.
## roll là số bốc thăm (chỉ có ý nghĩa với A/B của Reviewer), score_change là điểm của kết quả.
signal choice_made(option: String, roll: int, score_change: int)

const GameplaySfx = preload("res://ui/gameplay_sfx.gd")

const HUD_SCENE = preload("res://ui/hud.tscn")
const DIRECTORY := "res://ui/random_events/"
const OPTIONS := ["a", "b", "c"]
const REVIEWER_SUCCESS_CHANCES := {"a": 80, "b": 50}
## Món khách sự kiện có thể gọi (theo khach_npc.gd MON_CO_SAN). Server bốc riêng, độc lập với roll.
const DISHES: Array[String] = ["Phở bò", "Cơm tấm"]

@export var event_id: StringName
@export var is_result := false
@export var score_change := 0
## true: tự cộng điểm trên máy này (dùng khi chạy popup riêng lẻ để test).
## random_event_manager.gd đặt false vì server sẽ cộng điểm cho mọi máy.
@export var apply_score_locally := true

var hud: CanvasLayer
## Đặt false trước khi xóa popup lúc rời phòng để không bắt chuột lại.
var restore_mouse_on_exit := true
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
	if restore_mouse_on_exit:
		Input.mouse_mode = _previous_mouse_mode
	if is_instance_valid(hud) and is_instance_valid(hud.crosshair):
		hud.set_crosshair_visible(_previous_crosshair_visible)

## Khoá của kết quả: "a", "c"... hoặc "a_success" / "b_failure" với các lựa chọn có tỉ lệ của Reviewer.
## Scene nhân vật dùng khoá này để cấu hình lời nói, order và điểm.
static func result_key(event: StringName, option: String, roll: int) -> String:
	if event == &"reviewer" and REVIEWER_SUCCESS_CHANCES.has(option):
		return option + ("_success" if roll < int(REVIEWER_SUCCESS_CHANCES[option]) else "_failure")
	return option

static func result_file(event: StringName, option: String, roll: int) -> String:
	return "%sresult_%s.tscn" % [DIRECTORY + String(event) + "/", result_key(event, option, roll)]

## Đọc score_change của một màn kết quả mà không cần tạo scene (server dùng để kiểm tra).
static func score_of_result(path: String) -> int:
	var scene := load(path) as PackedScene
	if scene == null:
		return 0
	var state := scene.get_state()
	for i in state.get_node_property_count(0):
		if state.get_node_property_name(0, i) == &"score_change":
			return int(state.get_node_property_value(0, i))
	return 0

func _choose(option: String) -> void:
	if _choice_locked:
		return
	_choice_locked = true
	# Một lần bốc thăm mỗi lựa chọn (Reviewer A/B: thành công/thất bại). Server dùng lại đúng số này.
	var roll := randi_range(0, 99)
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
	if apply_score_locally:
		GameScore.add_score(change)
	if change != 0:
		GameplaySfx.play_score_change(self, change)
	choice_made.emit(option, roll, change)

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
