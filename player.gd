extends Node3D

var speed = 5.0
var mouse_sensitivity = 0.002 # Độ nhạy của chuột

func _enter_tree():
	$MultiplayerSynchronizer.set_multiplayer_authority(name.to_int())

func _ready():
	# CHỈ BẬT CAMERA NẾU NHÂN VẬT NÀY LÀ CỦA MÁY BẠN
	if $MultiplayerSynchronizer.get_multiplayer_authority() == multiplayer.get_unique_id():
		$Camera3D.current = true
		# Khóa trỏ chuột vào giữa màn hình và làm ẩn nó đi để bắt đầu xoay góc nhìn
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _unhandled_input(event):
	if $MultiplayerSynchronizer.get_multiplayer_authority() != multiplayer.get_unique_id():
		return
		
	# 1. BẤM ESC ĐỂ NHẢ CHUỘT
	if Input.is_action_just_pressed("ui_cancel"):
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		
	# 2. CLICK CHUỘT TRÁI ĐỂ KHÓA CHUỘT (Giờ đây nó sẽ không tranh giành click với nút UI nữa)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	# 3. LỚP KHÓA AN TOÀN
	if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		if event is InputEventMouseMotion:
			rotate_y(-event.relative.x * mouse_sensitivity)
			$Camera3D.rotate_x(-event.relative.y * mouse_sensitivity)
			$Camera3D.rotation.x = clamp($Camera3D.rotation.x, deg_to_rad(-80), deg_to_rad(80))

func _process(delta):
	if $MultiplayerSynchronizer.get_multiplayer_authority() != multiplayer.get_unique_id():
		return
		
	var input_dir = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	
	# LƯU Ý: transform.basis giúp biến đổi hướng bấm phím theo góc mà nhân vật đang nhìn
	# Ví dụ: Bạn đang xoay mặt sang phải, bấm nút "Đi thẳng" (Up) thì nhân vật sẽ lao về phía bên phải
	var direction = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	
	if direction:
		position += direction * speed * delta
