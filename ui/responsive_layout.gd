@tool
extends Control

# Bố cục được thiết kế trên khung 1280 × 720 rồi phóng theo màn hình.
# Zoom có thể chỉnh ngay trong Inspector.
@export var zoom: float = 1.08
const DESIGN_SIZE := Vector2(1280, 720)

func _ready() -> void:
	get_parent().resized.connect(_resize_layout)
	_resize_layout.call_deferred()

func _resize_layout() -> void:
	var screen: Vector2 = get_parent().size
	var ratio := minf(screen.x / DESIGN_SIZE.x, screen.y / DESIGN_SIZE.y) * zoom
	size = DESIGN_SIZE
	scale = Vector2.ONE * ratio
	position = (screen - DESIGN_SIZE * ratio) / 2.0
