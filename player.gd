extends CharacterBody3D

@export var speed := 5.0
@export var jump_velocity := 4.5
@export var mouse_sensitivity := 0.003

@onready var head: Node3D = $Head
@onready var ray: RayCast3D = $Head/Camera3D/RayCast3D
@onready var model: Node3D = $Model
@onready var anim: AnimationPlayer = $Model/AnimationPlayer

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

func _enter_tree():
	# Gán quyền điều khiển nhân vật cho đúng người chơi có ID trùng với tên node
	set_multiplayer_authority(name.to_int())

func _ready():
<<<<<<< Updated upstream
	if is_multiplayer_authority():
		$Head/Camera3D.current = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		$Head/Camera3D.current = false
=======
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	anim.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
	anim.get_animation("run").loop_mode = Animation.LOOP_LINEAR
>>>>>>> Stashed changes

func _unhandled_input(event):
	if not is_multiplayer_authority():
		return

	# Xoay camera theo chuột
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-89), deg_to_rad(89))

	# Nhấn Esc để thả chuột
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Click chuột trái vào màn hình để khóa lại chuột
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta):
	if not is_multiplayer_authority():
		return

	# Trọng lực
	if not is_on_floor():
		velocity.y -= gravity * delta

	# Nhảy
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	# Di chuyển WASD
	var input_dir := Input.get_vector("left", "right", "forward", "back")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if direction:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0, speed)
		velocity.z = move_toward(velocity.z, 0, speed)
	
	if is_on_floor():
		if velocity.length() > 0.1:
			anim.play("run")
		else:
			anim.play("idle")

	move_and_slide()
	if ray.is_colliding():
		var target = ray.get_collider()
		print("Raycast Placeholder", target.name)
