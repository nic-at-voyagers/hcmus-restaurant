extends CharacterBody3D

# Phát khi món trên tay thay đổi ("" = tay trống)
signal mon_dang_cam_thay_doi(ten_mon: String)

const NHOM_NGUOI_CHOI_LOCAL := "nguoi_choi_local"  # người chơi của máy này, để quầy/minigame tìm tới
const PHIM_TUONG_TAC := KEY_E
const PHIM_BO_MON := KEY_Q

@export var speed := 5.0
@export var sprint_speed := 8.5
@export var jump_velocity := 4.5
@export var mouse_sensitivity := 0.003

@export var max_stamina := 100.0
@export var stamina_drain := 22.0
@export var stamina_regen := 13.0
@export var regen_delay := 1.0

# Layer vật lý của các vùng tương tác (khách). Phải trùng với lop_tuong_tac trong khach_npc.gd
@export_range(1, 32) var lop_tuong_tac: int = 8
@export var in_debug_tuong_tac := false   # bật để in ra RayCast đang trúng vật gì

@export_group("Chữ món đang cầm (góc dưới phải)")
@export var cam_mon_cach_phai: float = 64.0    # px từ mép phải màn hình (càng lớn càng lùi vào trái)
@export var cam_mon_cach_duoi: float = 84.0    # px từ đáy màn hình (càng lớn càng cao)
@export var cam_mon_co_chu: int = 28
@export var cam_mon_vien_chu: int = 8          # độ dày viền đen quanh chữ
@export_group("")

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

# ---- Cầm món & tương tác ----
var mon_dang_cam: String = ""            # "Cơm tấm", "Phở bò", "Trà đá" hoặc "" (tay trống)
var _doi_tuong_dang_nhin: Node = null    # vật đang nhìn trúng có hàm tuong_tac()
var _dang_cho_ket_qua := false           # đã gửi món cho khách, đang chờ server trả lời
var _dem_cho_ket_qua := 0.0
var _nhan_goi_y: Label
var _nhan_dang_cam: Label
var _dem_thong_bao := 0.0
var _vat_trung_truoc: Object = null      # chỉ dùng cho debug
var _da_vao_van := false                 # đã vào bếp (bat_dau_choi): mới hiện chữ món đang cầm

# ---- Trạng thái ván & đồng bộ animation ----
# true = được đi lại (phòng chờ và trong ván). game_manager đặt false khi mở menu tạm dừng
# hoặc khi kết thúc ván; bat_dau_choi() bật lại và khoá chuột.
var dang_choi := true
# Hai biến này được MultiplayerSynchronizer gửi sang máy khác để họ thấy nhân vật này chạy/đứng
var anim_dong_bo: String = "idle"
var toc_do_anim: float = 1.0

func _enter_tree():
	# Gán quyền điều khiển nhân vật cho đúng người chơi có ID trùng với tên node
	var id := name.to_int()
	if id == 0:
		# Tên node không phải số (ví dụ "Player" khi chạy thẳng scene để test, chưa Host):
		# giao quyền cho máy hiện tại, vì khi chạy offline ID của máy luôn là 1
		id = 1
	set_multiplayer_authority(id)

func _ready():
	anim.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
	anim.get_animation("run").loop_mode = Animation.LOOP_LINEAR
	stamina = max_stamina

	# RayCast nhìn trúng cả vùng tương tác (Area3D) của khách, và không trúng chính mình
	ray.add_exception(self)
	ray.collide_with_areas = true
	ray.set_collision_mask_value(lop_tuong_tac, true)

	if is_multiplayer_authority():
		$Head/Camera3D.current = true
		# Không khoá chuột ở đây: nhân vật được tạo khi còn ở phòng chờ, cần chuột để bấm nút.
		# Chuột được khoá trong bat_dau_choi() (network_manager gọi khi vào bếp).
		# Chạy thẳng scene để test (chưa có mạng) thì cho chơi luôn.
		if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
			bat_dau_choi()
		add_to_group(NHOM_NGUOI_CHOI_LOCAL)
		_setup_tuong_tac_ui()
		model.visible = false
		if in_debug_tuong_tac:
			print("[Tương tác] RayCast: enabled=%s, target_position=%s, collide_with_areas=%s, mask layer %d=%s" % [
				ray.enabled, str(ray.target_position), ray.collide_with_areas,
				lop_tuong_tac, ray.get_collision_mask_value(lop_tuong_tac)])
		_setup_stamina_ui()

	else:
		$Head/Camera3D.current = false


# network_manager gọi trên máy của người chơi khi vào bếp
func bat_dau_choi() -> void:
	dang_choi = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Chữ "Tay trống / Đang cầm..." chỉ hiện khi đã vào ván, không hiện ở phòng chờ
	_da_vao_van = true
	if _nhan_dang_cam:
		_nhan_dang_cam.visible = true


# Máy khác: phát animation theo giá trị nhận qua MultiplayerSynchronizer
func _process(_delta):
	if is_multiplayer_authority():
		return
	if anim.current_animation != anim_dong_bo and anim.has_animation(anim_dong_bo):
		anim.play(anim_dong_bo)
	anim.speed_scale = toc_do_anim


func _phat_anim(ten: String, toc_do: float = 1.0) -> void:
	anim.play(ten)
	anim.speed_scale = toc_do
	anim_dong_bo = ten
	toc_do_anim = toc_do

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

# Xoay camera theo chuột: dùng _input (chạy TRƯỚC giao diện) thay vì _unhandled_input,
# vì khi khoá chuột con trỏ nằm giữa màn hình, trúng tâm ngắm của HUD / panel phòng chờ
# và bị giao diện "ăn" mất sự kiện -> camera không xoay.
func _input(event):
	if not is_multiplayer_authority():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-89), deg_to_rad(89))


func _unhandled_input(event):
	if not is_multiplayer_authority():
		return

	# Nhấn Esc để thả chuột
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Click chuột trái vào màn hình để khóa lại chuột
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if dang_choi and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# E: tương tác (giao món cho khách, lấy món ở quầy...), Q: bỏ món đang cầm
	# Chỉ người chơi của máy này, và chỉ khi đang khoá chuột (không mở menu / minigame)
	if is_multiplayer_authority() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
			and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == PHIM_TUONG_TAC:
			if in_debug_tuong_tac:
				print("[Tương tác] Bấm E, đang nhìn: %s, đang cầm: '%s'" % [
					_doi_tuong_dang_nhin.name if is_instance_valid(_doi_tuong_dang_nhin) else "không có", mon_dang_cam])
			if is_instance_valid(_doi_tuong_dang_nhin):
				_doi_tuong_dang_nhin.tuong_tac(self)
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == PHIM_BO_MON:
			if mon_dang_cam != "":
				var mon_cu := mon_dang_cam
				bo_mon()
				hien_thong_bao("Đã bỏ " + mon_cu)
			get_viewport().set_input_as_handled()

func _physics_process(delta):
	if not is_multiplayer_authority():
		return

	# Trọng lực
	if not is_on_floor():
		velocity.y -= gravity * delta

	# Nhảy (chỉ khi đã vào ván)
	if dang_choi and Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	# Di chuyển WASD (ở phòng chờ thì đứng yên)
	var input_dir := Vector2.ZERO
	if dang_choi:
		input_dir = Input.get_vector("left", "right", "forward", "back")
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
			_phat_anim("run", 1.5 if is_sprinting else 1.0)
		else:
			_phat_anim("idle")

	move_and_slide()
	if is_multiplayer_authority():
		_cap_nhat_tuong_tac(delta)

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


# ---------------- Cầm món ----------------
# Quầy lấy món / minigame gọi hàm này trên máy của người chơi đó. Trả về false nếu tay đang cầm món khác.
func cam_mon(ten_mon: String) -> bool:
	if mon_dang_cam != "":
		return false
	mon_dang_cam = ten_mon
	_cap_nhat_ui_cam_mon()
	mon_dang_cam_thay_doi.emit(mon_dang_cam)
	return true


func bo_mon() -> void:
	mon_dang_cam = ""
	_cap_nhat_ui_cam_mon()
	mon_dang_cam_thay_doi.emit(mon_dang_cam)


# ---------------- Giao món cho khách ----------------
# khach_npc.gd gọi trước khi gửi món lên server. Trả về false nếu đang chờ kết quả lần trước.
func bat_dau_giao_mon() -> bool:
	if _dang_cho_ket_qua:
		return false
	_dang_cho_ket_qua = true
	_dem_cho_ket_qua = 2.0  # quá 2 giây không có trả lời thì cho giao lại
	return true


# khach_npc.gd gọi khi server trả kết quả về máy này
func nhan_ket_qua_giao_mon(ten_mon: String, ket_qua: String) -> void:
	_dang_cho_ket_qua = false
	match ket_qua:
		"dung":
			_bo_mon_neu_dang_cam(ten_mon)
			hien_thong_bao("Giao đúng món! Khách đã đủ món")
		"con_thieu":
			_bo_mon_neu_dang_cam(ten_mon)
			hien_thong_bao("Đã giao %s, khách còn chờ món khác" % ten_mon)
		"sai":
			_bo_mon_neu_dang_cam(ten_mon)
			hien_thong_bao("Giao sai món! Khách không gọi " + ten_mon)
		_:
			hien_thong_bao("Khách chưa sẵn sàng nhận món")


func _bo_mon_neu_dang_cam(ten_mon: String) -> void:
	if mon_dang_cam == ten_mon:
		bo_mon()


# ---------------- Tương tác bằng RayCast ----------------
func _cap_nhat_tuong_tac(delta: float) -> void:
	if _dang_cho_ket_qua:
		_dem_cho_ket_qua -= delta
		if _dem_cho_ket_qua <= 0.0:
			_dang_cho_ket_qua = false

	_doi_tuong_dang_nhin = null
	var vat_trung: Object = ray.get_collider() if ray.is_colliding() else null
	if vat_trung:
		_doi_tuong_dang_nhin = _tim_doi_tuong_tuong_tac(vat_trung)
	if in_debug_tuong_tac and vat_trung != _vat_trung_truoc:
		_vat_trung_truoc = vat_trung
		if vat_trung == null:
			print("[Tương tác] RayCast không trúng gì")
		else:
			print("[Tương tác] RayCast trúng: %s | tương tác được: %s" % [
				(vat_trung as Node).get_path() if vat_trung is Node else str(vat_trung),
				_doi_tuong_dang_nhin.name if _doi_tuong_dang_nhin else "không"])

	if _nhan_goi_y == null:
		return
	if _dem_thong_bao > 0.0:
		_dem_thong_bao -= delta  # đang hiện thông báo thì giữ nguyên, chưa hiện gợi ý
		return
	var goi_y := ""
	if _doi_tuong_dang_nhin:
		goi_y = _doi_tuong_dang_nhin.lay_goi_y_tuong_tac(self)
	_nhan_goi_y.text = goi_y
	_nhan_goi_y.visible = goi_y != ""


# Vật trúng RayCast có thể là node con (CollisionShape, Area3D...), nên dò ngược lên các node cha
func _tim_doi_tuong_tuong_tac(node: Object) -> Node:
	var hien_tai := node as Node
	for i in 4:
		if hien_tai == null:
			return null
		if hien_tai.has_method("tuong_tac") and hien_tai.has_method("lay_goi_y_tuong_tac"):
			return hien_tai
		hien_tai = hien_tai.get_parent()
	return null


func hien_thong_bao(noi_dung: String, thoi_gian: float = 1.5) -> void:
	if _nhan_goi_y == null:
		return
	_nhan_goi_y.text = noi_dung
	_nhan_goi_y.visible = true
	_dem_thong_bao = thoi_gian


func _setup_tuong_tac_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	# Gợi ý ngay dưới tâm màn hình: "[E] Giao Phở bò", "Khách gọi: ..."
	_nhan_goi_y = Label.new()
	_nhan_goi_y.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nhan_goi_y.anchor_left = 0.5
	_nhan_goi_y.anchor_right = 0.5
	_nhan_goi_y.anchor_top = 0.56
	_nhan_goi_y.anchor_bottom = 0.56
	_nhan_goi_y.offset_left = -300
	_nhan_goi_y.offset_right = 300
	_nhan_goi_y.add_theme_font_size_override("font_size", 22)
	_nhan_goi_y.add_theme_constant_override("outline_size", 6)
	_nhan_goi_y.add_theme_color_override("font_outline_color", Color.BLACK)
	_nhan_goi_y.visible = false
	layer.add_child(_nhan_goi_y)

	# Món đang cầm, góc dưới bên phải
	_nhan_dang_cam = Label.new()
	_nhan_dang_cam.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_nhan_dang_cam.anchor_left = 1.0
	_nhan_dang_cam.anchor_right = 1.0
	_nhan_dang_cam.anchor_top = 1.0
	_nhan_dang_cam.anchor_bottom = 1.0
	# Khung rộng đủ cho dòng dài nhất ("Đang cầm: Phở bò + Trà đá   [Q] Bỏ"), cao ~1.6 lần cỡ chữ.
	# Chữ căn phải nên khung rộng hơn chữ cũng không làm chữ lệch.
	var cao_khung := cam_mon_co_chu * 1.6
	_nhan_dang_cam.offset_right = -cam_mon_cach_phai
	_nhan_dang_cam.offset_left = -cam_mon_cach_phai - cam_mon_co_chu * 22.0
	_nhan_dang_cam.offset_bottom = -cam_mon_cach_duoi
	_nhan_dang_cam.offset_top = -cam_mon_cach_duoi - cao_khung
	_nhan_dang_cam.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_nhan_dang_cam.add_theme_font_size_override("font_size", cam_mon_co_chu)
	_nhan_dang_cam.add_theme_constant_override("outline_size", cam_mon_vien_chu)
	_nhan_dang_cam.add_theme_color_override("font_outline_color", Color.BLACK)
	_nhan_dang_cam.visible = _da_vao_van  # ẩn ở phòng chờ; bat_dau_choi() bật lên khi vào bếp
	layer.add_child(_nhan_dang_cam)
	_cap_nhat_ui_cam_mon()


func _cap_nhat_ui_cam_mon() -> void:
	if _nhan_dang_cam == null:
		return
	if mon_dang_cam == "":
		_nhan_dang_cam.text = "Tay trống"
	else:
		_nhan_dang_cam.text = "Đang cầm: %s   [Q] Bỏ" % mon_dang_cam
