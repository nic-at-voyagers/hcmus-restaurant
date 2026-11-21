extends CharacterBody3D

@export var speed := 5.0
@export var sprint_speed := 8.0
@export var jump_velocity := 4.5
@export var mouse_sensitivity := 0.003

@export var max_stamina := 100.0
@export var stamina_drain := 22.0
@export var stamina_regen := 13.0
@export var regen_delay := 1.0

@onready var head: Node3D = $Head
@onready var ray: RayCast3D = $Head/Camera3D/RayCast3D
@onready var model: Node3D = $Model
@onready var anim: AnimationPlayer = $Model/AnimationPlayer

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")

var stamina := 0.0
var is_sprinting := false
var is_exhausted := false
var regen_timer := 0.0
var stamina_bar: ProgressBar

func _enter_tree():
	# Gán quyền điều khiển nhân vật cho đúng người chơi có ID trùng với tên node
	set_multiplayer_authority(name.to_int())

func _ready():
	anim.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
	anim.get_animation("run").loop_mode = Animation.LOOP_LINEAR
	stamina = max_stamina
	_setup_stamina_ui()
	if is_multiplayer_authority():
		$Head/Camera3D.current = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		#_setup_stamina_ui()

	else:
		$Head/Camera3D.current = false

func _setup_stamina_ui():
	var layer := CanvasLayer.new()
	add_child(layer)

	stamina_bar = ProgressBar.new()
	stamina_bar.min_value = 0
	stamina_bar.max_value = max_stamina
	stamina_bar.value = max_stamina
	stamina_bar.show_percentage = false
	layer.add_child(stamina_bar)

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.5)
	bg.set_corner_radius_all(0)
	bg.set_border_width_all(2)
	bg.border_color = Color(1, 1, 1, 0.8)

	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1,1,1)
	fill.set_corner_radius_all(0)

	stamina_bar.add_theme_stylebox_override("background", bg)
	stamina_bar.add_theme_stylebox_override("fill", fill)

	stamina_bar.anchor_left = 0.5
	stamina_bar.anchor_right = 0.5
	stamina_bar.anchor_top = 0.9
	stamina_bar.anchor_bottom = 0.9
	stamina_bar.offset_left = -150   
	stamina_bar.offset_right = 150
	stamina_bar.offset_top = -16     
	stamina_bar.offset_bottom = 0
	stamina_bar.visible = false

func _unhandled_input(event):
	#if not is_multiplayer_authority():
		#return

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
	#if not is_multiplayer_authority():
		#return

	# Trọng lực
	if not is_on_floor():
		velocity.y -= gravity * delta

	# Nhảy
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	# Di chuyển WASD
	var input_dir := Input.get_vector("left", "right", "forward", "back")
	var direction := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	_update_sprint(delta, direction != Vector3.ZERO)
	var current_speed := sprint_speed if is_sprinting else speed
	if direction:
		velocity.x = direction.x * current_speed
		velocity.z = direction.z * current_speed
	else:
		velocity.x = move_toward(velocity.x, 0, current_speed)
		velocity.z = move_toward(velocity.z, 0, current_speed)
	if is_on_floor():
		if velocity.length() > 0.1:
			anim.play("run")
			anim.speed_scale = 1.5 if is_sprinting else 1.0
		else:
			anim.play("idle")

	move_and_slide()
	if ray.is_colliding():
		var target = ray.get_collider()
		print("Raycast Placeholder", target.name)
func _update_sprint(delta: float, is_moving: bool):
	is_sprinting = Input.is_action_pressed("sprint") and is_moving and stamina > 0.0

	if is_sprinting:
		stamina -= stamina_drain * delta
		regen_timer = regen_delay
		if stamina <= 0.0:
			stamina = 0.0
			is_sprinting = false
	else:
		if regen_timer > 0.0:
			regen_timer -= delta
		else:
			stamina = minf(stamina + stamina_regen * delta, max_stamina)

	_update_stamina_ui()

func _update_stamina_ui():
	if stamina_bar == null:
		return
	stamina_bar.value = stamina
	stamina_bar.visible = is_sprinting or stamina < max_stamina
