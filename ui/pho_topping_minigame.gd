extends Control

signal cooking_finished(success: bool)

const GameplaySfx = preload("res://ui/gameplay_sfx.gd")

const PANEL_WIDTH := 650.0
const TOPPINGS := ["Giá", "Rau thơm", "Hành lá", "Ớt"]
const SELECTED_COLOR := Color("#265c3d")

static var tickets: Array[Vector2i] = []
static var last_ticket := Vector2i(-1, -1)

var cooking_sound: AudioStreamPlayer
var playing := false
var time_left := 0.0
var round_time := 3.0
var ticket := Vector2i(-1, -1)
var selected: Array[int] = []

@onready var recipe_panel: PanelContainer = %RecipePanel
@onready var start_button: Button = %StartButton
@onready var action_buttons: HBoxContainer = %ActionButtons
@onready var timer_label: Label = %TimerLabel
@onready var result_label: Label = %ResultLabel
@onready var hint_label: Label = %HintLabel
@onready var ticket_labels: Array[Label] = [%TicketItem1, %TicketItem2]


func _ready() -> void:
	set_process(false)
	resized.connect(_fit_panel)
	start_button.pressed.connect(start_cooking)
	%BeanSprouts.pressed.connect(_choose.bind(0))
	%Herbs.pressed.connect(_choose.bind(1))
	%Scallions.pressed.connect(_choose.bind(2))
	%Chili.pressed.connect(_choose.bind(3))
	_fit_panel()


func start_cooking() -> void:
	if not start_button.is_visible_in_tree():
		return

	ticket = _draw_ticket()
	ticket_labels[0].text = TOPPINGS[ticket.x]
	ticket_labels[1].text = TOPPINGS[ticket.y]
	for label in ticket_labels:
		label.show()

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
	if not is_visible_in_tree() or not event is InputEventKey:
		return
	if not event.pressed:
		return

	if event.physical_keycode == KEY_E:
		start_cooking()
		return

	var choice: int
	match event.physical_keycode:
		KEY_1, KEY_KP_1:
			choice = 0
		KEY_2, KEY_KP_2:
			choice = 1
		KEY_3, KEY_KP_3:
			choice = 2
		KEY_4, KEY_KP_4:
			choice = 3
		_:
			return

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


static func _draw_ticket() -> Vector2i:
	if tickets.is_empty():
		for first in range(TOPPINGS.size()):
			for second in range(first + 1, TOPPINGS.size()):
				tickets.append(Vector2i(first, second))
		tickets.shuffle()
		if tickets[0] == last_ticket:
			var swap_index := randi_range(1, tickets.size() - 1)
			tickets[0] = tickets[swap_index]
			tickets[swap_index] = last_ticket

	last_ticket = tickets.pop_front()
	return last_ticket


func _choose(choice: int) -> void:
	if not playing or selected.has(choice):
		return

	if choice != ticket.x and choice != ticket.y:
		_finish_round(false, "Chọn sai topping")
		return

	selected.append(choice)
	var label := ticket_labels[0 if choice == ticket.x else 1]
	var checked: StyleBox = label.get_meta("checked_style")
	label.add_theme_stylebox_override("normal", checked)
	label.add_theme_color_override("font_color", SELECTED_COLOR)

	if selected.size() == ticket_labels.size():
		_finish_round(true, "Đúng cả hai topping")
