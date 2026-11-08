extends Control

@onready var hud = $HUD
@onready var pause_menu = $PauseMenu

func _ready() -> void:
	pause_menu.resume_requested.connect(_on_resume_requested)

func _process(_delta: float) -> void:
	hud.set_process(not pause_menu.visible)
	hud.set_process_input(not pause_menu.visible)

func _on_resume_requested() -> void:
	print("Tiếp tục trò chơi")
