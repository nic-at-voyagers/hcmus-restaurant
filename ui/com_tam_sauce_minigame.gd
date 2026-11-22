extends Control

signal cooking_finished(success: bool)

const GameplaySfx = preload("res://ui/gameplay_sfx.gd")

const PANEL_WIDTH := 600.0
const PARTS := ["Cơm", "Sườn", "Đồ chua"]
const ORDERS: Array[Vector3i] = [
	Vector3i(0, 1, 2), Vector3i(0, 2, 1), Vector3i(1, 0, 2),
	Vector3i(1, 2, 0), Vector3i(2, 0, 1), Vector3i(2, 1, 0),
]

static var tickets: Array[Vector3i] = []
static var last_ticket := Vector3i(-1, -1, -1)

var cooking_sound: AudioStreamPlayer
var playing := false
var time_left := 0.0
var round_time := 4.0
var ticket := Vector3i(-1, -1, -1)
var completed := 0

@onready var recipe_panel: PanelContainer = %RecipePanel
@onready var start_button: Button = %StartButton
@onready var action_buttons: HBoxContainer = %ActionButtons
@onready var timer_label: Label = %TimerLabel
@onready var result_label: Label = %ResultLabel
@onready var hint_label: Label = %HintLabel
@onready var ticket_labels: Array[Label] = [%TicketItem1, %TicketItem2, %TicketItem3]


func _ready() -> void:
	set_process(false)
	resized.connect(_fit_panel)
	start_button.pressed.connect(start_cooking)
	%Rice.pressed.connect(_choose.bind(0))
	%Pork.pressed.connect(_choose.bind(1))
	%Pickles.pressed.connect(_choose.bind(2))
	_fit_panel()


func start_cooking() -> void:
	if not start_button.is_visible_in_tree():
		return

	ticket = _draw_ticket()
	for index in range(ticket_labels.size()):
		ticket_labels[index].text = PARTS[ticket[index]]
	for item in %Items.get_children():
		item.show()
		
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

	var choice: int
	match event.physical_keycode:
		KEY_1, KEY_KP_1:
			choice = 0
		KEY_2, KEY_KP_2:
			choice = 1
		KEY_3, KEY_KP_3:
			choice = 2
		_:
			return

	get_viewport().set_input_as_handled()
	if not event.echo:
		_choose(choice)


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
	var title := "Thành công!" if success else "Thất bại"
	result_label.text = "%s - %s" % [title, reason]
	result_label.show()
	hint_label.hide()
	if is_instance_valid(cooking_sound):
		cooking_sound.stop()
		cooking_sound.queue_free()
		cooking_sound = null
	GameplaySfx.play_round_result(self, success)
	cooking_finished.emit(success)


static func _draw_ticket() -> Vector3i:
	if tickets.is_empty():
		tickets.assign(ORDERS)
		tickets.shuffle()
		if tickets[0] == last_ticket:
			var swap_index := randi_range(1, tickets.size() - 1)
			tickets[0] = tickets[swap_index]
			tickets[swap_index] = last_ticket

	last_ticket = tickets.pop_front()
	return last_ticket


func _choose(choice: int) -> void:
	if not playing:
		return

	if choice != ticket[completed]:
		_finish_round(false, "Rưới sai thứ tự")
		return

	var label := ticket_labels[completed]
	var checked: StyleBox = label.get_meta("checked_style")
	label.add_theme_stylebox_override("normal", checked)
	completed += 1
	if completed == PARTS.size():
		_finish_round(true, "Rưới đủ cả ba phần")
