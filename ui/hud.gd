extends CanvasLayer

var _score := 0

@onready var time_label: Label = %TimeLabel
@onready var score_label: Label = %ScoreLabel
@onready var crosshair: ColorRect = $Crosshair

func _ready() -> void:
	set_score(0)
	set_time(600)

func set_score(value: int) -> void:
	_score = value
	score_label.text = "Điểm: %d" % _score

func add_score(change: int) -> void:
	set_score(_score + change)

func set_time(seconds: int) -> void:
	var minutes: int = seconds / 60
	var secs: int = seconds % 60
	time_label.text = "%02d:%02d" % [minutes, secs]

func set_crosshair_visible(value: bool) -> void:
	crosshair.visible = value


func _on_pause_menu_pause_state_changed(paused: bool) -> void:
	set_crosshair_visible(not paused)
