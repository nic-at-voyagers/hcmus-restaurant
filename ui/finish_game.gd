extends Control

signal restart_requested
signal main_menu_requested

@onready var replay_button: Button = $CenterContainer/SummaryPanel/Content/ReplayButton
@onready var main_menu_button: Button = $CenterContainer/SummaryPanel/Content/MainMenuButton
@onready var score_label: Label = $CenterContainer/SummaryPanel/Content/ScoreLabel

func _ready() -> void:
 replay_button.pressed.connect(_on_replay_pressed)
 main_menu_button.pressed.connect(_on_main_menu_pressed)

func _on_replay_pressed() -> void:
 print("Finish: yêu cầu chơi lại")
 restart_requested.emit()


func _on_main_menu_pressed() -> void:
 print("Finish: yêu cầu về menu chính")
 main_menu_requested.emit()

func set_final_score(score: int) -> void:
 score_label.text = "Tổng điểm: %d" % score
