extends CanvasLayer

var _score := 0

@onready var time_label: Label = %TimeLabel
@onready var score_label: Label = %ScoreLabel
@onready var crosshair: TextureRect = $Crosshair

func _ready() -> void:
	GameScore.score_changed.connect(set_score)
	set_score(GameScore.total_score)
	set_time(600)

func _exit_tree() -> void:
	if GameScore.score_changed.is_connected(set_score):
		GameScore.score_changed.disconnect(set_score)

func set_score(value: int) -> void:
	_score = value
	score_label.text = "Điểm: %d" % _score

func set_time(seconds: int) -> void:
	var minutes: int = seconds / 60
	var secs: int = seconds % 60
	time_label.text = "%02d:%02d" % [minutes, secs]

func set_crosshair_visible(value: bool) -> void:
	crosshair.visible = value

func _on_pause_menu_pause_state_changed(paused: bool) -> void:
	set_crosshair_visible(not paused)
