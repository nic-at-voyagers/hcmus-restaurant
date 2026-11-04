@tool
extends CSGCombiner3D

@export_group("Thông Số Cầu Thang")
@export var step_count: int = 15:
	set(value):
		step_count = max(1, value)
		_generate_stairs()

@export var step_size: Vector3 = Vector3(2.0, 0.2, 0.3):
	set(value):
		step_size = value
		_generate_stairs()

func _ready() -> void:
	use_collision = true
	_generate_stairs()

func _generate_stairs() -> void:
	# Xóa trực tiếp node con ngay lập tức trong Editor bằng free()
	for child in get_children():
		remove_child(child)
		child.free()

	# Tạo các bậc cầu thang
	for i in range(step_count):
		var step = CSGBox3D.new()
		step.name = "Step_" + str(i + 1)
		step.size = step_size
		
		var pos_y = (i * step_size.y) + (step_size.y / 2.0)
		var pos_z = - (i * step_size.z) - (step_size.z / 2.0)
		step.position = Vector3(0, pos_y, pos_z)
		
		add_child(step)
		
		if Engine.is_editor_hint() and get_tree() and get_tree().edited_scene_root:
			step.owner = get_tree().edited_scene_root
