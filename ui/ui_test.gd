extends Control

@onready var hud = $HUD
@onready var pause_menu = $PauseMenu

func _ready() -> void:
	pause_menu.resume_requested.connect(_on_resume_requested)
	$FinishGame.restart_requested.connect(_on_finish_restart_requested)
	$FinishGame.main_menu_requested.connect(_on_finish_main_menu_requested)
	_preview_finish()
	
func _process(_delta: float) -> void:
	hud.set_process(not pause_menu.visible)
	hud.set_process_input(not pause_menu.visible)

func _on_resume_requested() -> void:
	print("Tiếp tục trò chơi")

func _preview_finish() -> void:
	await get_tree().create_timer(3.0).timeout
	$HUD.hide()
	$OrderBoard.hide()
	$FinishGame.set_final_score(245)
	$FinishGame.show()

func _on_finish_restart_requested() -> void:
	get_tree().reload_current_scene()

func _on_finish_main_menu_requested() -> void:
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")
