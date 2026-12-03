extends CharacterBody3D
# NPC khách hàng: đi tới ghế trống -> ngồi -> gọi 1 món có sẵn -> chờ món -> nhận món -> đứng dậy -> rời đi.
# Logic AI và tính điểm chạy trên SERVER (id = 1). Client chỉ nhận vị trí qua MultiplayerSynchronizer,
# còn bong bóng thoại, animation, điểm số và âm thanh nhận qua RPC.

const GameplaySfx = preload("res://ui/gameplay_sfx.gd")
const CAC_MODEL: Array[PackedScene] = [
	preload("res://khach_npc_model.glb"),
	preload("res://khach_ao_trang_quan_den.glb"),
	preload("res://khach_ao_do_quan_den.glb"),
	preload("res://khach_ao_den_quan_xanh_den.glb"),
	preload("res://khach_npc_model_base.glb")
]

## Tên node model trong khach_npc.tscn. Không tìm thấy tên này thì tự lấy node con đầu tiên có AnimationPlayer
@export var ten_node_model := "Model"

## Chỉ số trong CAC_MODEL (-1 = giữ model có sẵn trong scene).
## Server gán qua chon_model_ngau_nhien() trước khi add_child; MultiplayerSynchronizer gửi sang client lúc spawn
## (tab Replication: tích Spawn, Replicate = Never)
@export var kieu_model := -1:
	set(gia_tri):
		if gia_tri == kieu_model:
			return  # Replicate lỡ để Always/On Change thì không đổi model lại liên tục
		kieu_model = gia_tri
		if is_inside_tree():
			# Client nhận giá trị lúc khách ĐANG được thêm vào scene: lúc đó Godot cấm thêm/xoá node con,
			# nên phải đợi hết khung hình rồi mới đổi
			_doi_model.call_deferred()
		else:
			_doi_model()  # server: gán trước add_child, đổi ngay được

var _model_dang_dung: int = -1   # chỉ số model đã thực sự được thay vào
var _anim_hien_tai: String = ""  # để phát lại animation đang chạy sau khi đổi model

signal da_goi_mon(npc: Node, order: Dictionary)   # order cùng định dạng với order_board.gd
signal da_nhan_mon(npc: Node, dung_mon: bool)      # phát cho cả giao đúng và giao sai
signal het_han_order(id: int)
signal da_roi_di(npc: Node)
# Phát trên máy của người giao món (không phải server) khi có kết quả giao.
# ket_qua: "dung" (đủ món), "con_thieu" (nhận 1 món, còn chờ món khác), "sai", "chua_goi" (khách chưa gọi món)
signal ket_qua_giao_mon(ten_mon: String, ket_qua: String)

enum TrangThai { DI_DEN_GHE, DANG_NGOI, DOI_MON, DUNG_LEN, ROI_DI }

# Danh sách món có sẵn trong menu (sửa theo game của bạn)
const MON_CO_SAN: Array[String] = ["Cơm tấm", "Phở bò"]
const MON_PHU := "Trà đá"           # món gọi thêm (ti_le_goi_tra_da)
const NHOM_GHE := "ghe_ngoi"        # Marker3D ghế (ghe.gd) tự vào group này
const META_DANG_DUNG := "dang_dung" # meta đánh dấu ghế đã có người

@export var thoi_gian_xem_menu: float = 2.0   # ngồi xuống bao lâu thì gọi món
@export var thoi_gian_cho_mon: int = 60       # giây, dùng cho đồng hồ trên order board và để tính điểm
@export_range(0.0, 1.0, 0.05) var ti_le_goi_tra_da: float = 0.35   # xác suất khách gọi thêm trà đá
@export var thoi_gian_them_tra_da: int = 15   # giây cộng thêm khi khách gọi 2 món
@export var in_debug: bool = false            # bật để in thông tin chẩn đoán vào Output
# Layer vật lý của vùng tương tác (RayCast của người chơi nhìn trúng). Phải trùng với lop_tuong_tac trong player.gd
@export_range(1, 32) var lop_tuong_tac: int = 8

@export_group("Di chuyển")
@export var toc_do: float = 2.5               # m/s
@export var gia_toc: float = 10.0             # m/s², càng lớn càng đổi hướng gắt
@export var toc_do_xoay: float = 8.0          # tốc độ quay người theo hướng đi
@export var khoang_cach_ngoi: float = 0.7     # mét, cách Marker ghế bao nhiêu (theo mặt phẳng ngang) thì ngồi xuống
@export var ne_nhau: bool = true              # các NPC tự né nhau khi đi
@export var ban_kinh_ne: float = 0.4          # mét, bán kính thân NPC dùng khi né nhau

@export_group("Tên animation")  # đổi cho khớp với tên animation trong model của bạn
@export var anim_dung_yen: String = "idle"
@export var anim_di_bo: String = "run"
@export var anim_ngoi: String = "sit"
@export var anim_dung_len: String = "stand"

# Ưu tiên node tên "BongBong", nếu không có thì lấy Label3D đầu tiên tìm được trong NPC
@onready var bong_bong: Label3D = _tim_bong_bong()
# Tự tìm AnimationPlayer ở bất kỳ đâu trong NPC (kể cả bên trong model .glb)
@onready var anim: AnimationPlayer = find_child("AnimationPlayer", true, false) as AnimationPlayer

var trang_thai: TrangThai = TrangThai.DI_DEN_GHE
var ghe: Node3D = null
var mon_da_goi: String = ""              # món chính
var mon_con_thieu: Array[String] = []    # các món khách đã gọi mà chưa được giao
var order_id: int = 0
var thoi_gian_con_lai: float = 0.0       # giây còn lại của order (server), không âm
var mon_dang_cho: Array[String] = []     # bản sao của mon_con_thieu trên MỌI máy, dùng cho gợi ý tương tác
var _diem_roi_di: Vector3
var _layer_goc: int = 1
var _mask_goc: int = 1

# ---- Đường đi (tự tính bằng NavigationServer3D, không cần NavigationAgent3D) ----
const KHOANG_CACH_TOI_DIEM := 0.3        # mét, tới gần điểm này (theo mặt phẳng ngang) là coi như đã qua
const THOI_GIAN_TINH_LAI_DUONG := 2.0    # giây, tính lại đường định kỳ để bám đường sau khi né
const THOI_GIAN_CHO_DUONG := 0.5         # giây, chờ trước khi thử tính lại khi chưa có đường
const THOI_GIAN_KIEM_TRA_KET := 0.8      # giây, chu kỳ kiểm tra bị kẹt
const QUANG_DUONG_TOI_THIEU := 0.15      # mét, đi được ít hơn mức này trong một chu kỳ là bị kẹt
const THOI_GIAN_LACH := 0.4              # giây, thời gian lách ra khỏi chỗ kẹt
const KHOANG_CACH_NGOI_KHI_KET := 1.5    # mét, kẹt nhiều lần mà cách ghế ít hơn mức này thì ngồi luôn
var _duong_di: PackedVector3Array = PackedVector3Array()
var _chi_so_diem: int = 0
var _dich: Vector3
var _co_duong: bool = false
var _dem_cho_duong: float = 0.0
var _dem_tinh_lai_duong: float = 0.0
var _dem_ket: float = 0.0
var _vi_tri_moc: Vector3
var _so_lan_ket: int = 0
var _dem_lach: float = 0.0
var _huong_lach: Vector3 = Vector3.ZERO

# ---- Né nhau (avoidance của NavigationServer3D) ----
var _agent: RID
var _van_toc_an_toan: Vector3 = Vector3.ZERO
var _co_van_toc_an_toan: bool = false


func _ready() -> void:
	if bong_bong:
		bong_bong.visible = false
	_cai_dat_lap_animation()
	_phat_animation_local(anim_dung_yen)
	_debug("_ready: is_server=%s, có AnimationPlayer=%s, có Label3D=%s" % [
		multiplayer.is_server(), anim != null, bong_bong != null])
	_tao_vung_tuong_tac()  # máy nào cũng cần, để người chơi ở mọi máy nhìn trúng được khách

	# Client không chạy AI, chỉ hiển thị
	if not multiplayer.is_server():
		set_physics_process(false)
		return

	_layer_goc = collision_layer
	_mask_goc = collision_mask

	# Đợi 1 khung hình để spawner kịp đặt vị trí, và đợi navigation map đồng bộ lần đầu
	await get_tree().physics_frame
	if NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map) == 0:
		await NavigationServer3D.map_changed
	_diem_roi_di = global_position  # rời đi về chỗ spawn
	_tao_agent_ne()
	_tim_ghe_va_di()


func _exit_tree() -> void:
	_tra_ghe()
	if _agent.is_valid():
		NavigationServer3D.free_rid(_agent)
		_agent = RID()


# ---------------- Tìm ghế ----------------
func _tim_ghe_va_di() -> void:
	var danh_sach_ghe: Array = []
	for g in get_tree().get_nodes_in_group(NHOM_GHE):
		if not g.get_meta(META_DANG_DUNG, false):
			danh_sach_ghe.append(g)

	_debug("Ghế trống: %d / tổng số ghế trong group: %d" % [
		danh_sach_ghe.size(), get_tree().get_nodes_in_group(NHOM_GHE).size()])
	if danh_sach_ghe.is_empty():
		# Hết ghế -> bỏ đi (chưa gọi món nên không tính điểm)
		_roi_di()
		return

	# Chọn ghế trống gần nhất
	danh_sach_ghe.sort_custom(func(a, b):
		return a.global_position.distance_squared_to(global_position) \
			< b.global_position.distance_squared_to(global_position))
	ghe = danh_sach_ghe[0]
	ghe.set_meta(META_DANG_DUNG, true)  # giữ chỗ ngay để NPC khác không chọn trùng

	trang_thai = TrangThai.DI_DEN_GHE
	_dat_dich(ghe.global_position)
	_phat_animation.rpc(anim_di_bo)


func _tra_ghe() -> void:
	if is_instance_valid(ghe):
		ghe.set_meta(META_DANG_DUNG, false)
	ghe = null


# ---------------- Vòng lặp chính ----------------
func _physics_process(delta: float) -> void:
	match trang_thai:
		TrangThai.DI_DEN_GHE:
			if ghe == null:
				return  # chưa tìm được ghế (đang đợi khởi tạo)
			_di_chuyen(delta)
			# Tới đủ gần ghế là ngồi luôn: ghế nằm trong lỗ navmesh hoặc có collision
			# thì NPC không thể đứng đúng vị trí Marker, nên không đợi đi hết đường
			var cach_ghe := _khoang_cach_ngang(ghe.global_position)
			if _da_toi_noi() or cach_ghe < khoang_cach_ngoi \
					or (_so_lan_ket >= 2 and cach_ghe < KHOANG_CACH_NGOI_KHI_KET):
				_ngoi_xuong()
		TrangThai.DOI_MON:
			thoi_gian_con_lai = maxf(0.0, thoi_gian_con_lai - delta)
			if thoi_gian_con_lai <= 0.0:
				_dong_bo_mon_cho.rpc([])
				_ghi_diem.rpc(order_id, 0, false)
				_hien_bong_bong.rpc("Tôi đợi lâu quá!", false)
				_roi_di()
				het_han_order.emit(order_id)
		TrangThai.ROI_DI:
			_di_chuyen(delta)
			# Kẹt quá nhiều lần trên đường về thì cho khách biến mất luôn, tránh đứng mãi một chỗ
			if _da_toi_noi() or _so_lan_ket >= 4:
				da_roi_di.emit(self)
				queue_free()


# ---------------- Đường đi ----------------
# Đặt đích mới (reset bộ đếm kẹt) rồi tính đường
func _dat_dich(dich: Vector3) -> void:
	_dich = dich
	_so_lan_ket = 0
	_dem_ket = 0.0
	_dem_lach = 0.0
	_vi_tri_moc = global_position
	_tinh_duong()


# Tính lại đường từ vị trí hiện tại tới đích hiện tại
func _tinh_duong() -> void:
	_dem_tinh_lai_duong = 0.0
	_chi_so_diem = 0
	_duong_di = NavigationServer3D.map_get_path(get_world_3d().navigation_map, global_position, _dich, true)
	_co_duong = not _duong_di.is_empty()
	if _co_duong:
		_debug("Đường đi có %d điểm" % _duong_di.size())
	else:
		# Không đi thẳng (sẽ đâm vào bàn ghế): đứng chờ rồi tính lại
		_dem_cho_duong = THOI_GIAN_CHO_DUONG
		_debug("KHÔNG tìm được đường tới %s. Kiểm tra navmesh đã bake chưa, NPC và ghế có nằm gần vùng xanh không." % str(_dich))


func _da_toi_noi() -> bool:
	if _khoang_cach_ngang(_dich) < KHOANG_CACH_TOI_DIEM:
		return true
	return _co_duong and _chi_so_diem >= _duong_di.size()


# Khoảng cách chỉ tính theo mặt phẳng ngang (x, z), bỏ qua độ cao
func _khoang_cach_ngang(diem: Vector3) -> float:
	return Vector2(diem.x - global_position.x, diem.z - global_position.z).length()


# Bỏ qua các điểm đã tới, và các điểm đã đi lố qua (do né nhau hoặc bị đẩy) để NPC không quay đầu lại
func _cap_nhat_diem_tiep_theo() -> void:
	while _chi_so_diem < _duong_di.size():
		var diem := _duong_di[_chi_so_diem]
		if _khoang_cach_ngang(diem) < KHOANG_CACH_TOI_DIEM:
			_chi_so_diem += 1
			continue
		if _chi_so_diem > 0 and _khoang_cach_ngang(diem) < 1.0:
			var truoc := _duong_di[_chi_so_diem - 1]
			var huong_vao := Vector2(diem.x - truoc.x, diem.z - truoc.z)
			var qua_diem := Vector2(global_position.x - diem.x, global_position.z - diem.z)
			if huong_vao.dot(qua_diem) > 0.0:
				_chi_so_diem += 1
				continue
		break


func _di_chuyen(delta: float) -> void:
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * delta
	var mong_muon := Vector3.ZERO

	if _dem_lach > 0.0:
		# Đang lách ra khỏi chỗ kẹt, lách xong thì tính lại đường
		_dem_lach -= delta
		mong_muon = _huong_lach * toc_do * 0.7
		if _dem_lach <= 0.0:
			_tinh_duong()
	elif not _co_duong:
		# Chưa có đường: đứng yên và thử lại sau một lúc
		_dem_cho_duong -= delta
		if _dem_cho_duong <= 0.0:
			_so_lan_ket += 1
			_tinh_duong()
	else:
		_dem_tinh_lai_duong += delta
		if _dem_tinh_lai_duong >= THOI_GIAN_TINH_LAI_DUONG:
			_tinh_duong()
		_cap_nhat_diem_tiep_theo()
		if not _da_toi_noi() and _chi_so_diem < _duong_di.size():
			var huong := _duong_di[_chi_so_diem] - global_position
			huong.y = 0.0
			if huong.length() > 0.001:
				mong_muon = huong.normalized() * toc_do

	# Né các NPC khác: gửi vận tốc mong muốn, dùng vận tốc an toàn server trả về (trễ 1 khung hình)
	if _agent.is_valid() and ne_nhau:
		NavigationServer3D.agent_set_position(_agent, global_position)
		NavigationServer3D.agent_set_velocity(_agent, mong_muon)
		if _co_van_toc_an_toan and mong_muon != Vector3.ZERO:
			mong_muon = Vector3(_van_toc_an_toan.x, 0.0, _van_toc_an_toan.z)

	# Tăng/giảm tốc mượt thay vì đổi vận tốc tức thì
	var ngang := Vector3(velocity.x, 0.0, velocity.z).move_toward(mong_muon, gia_toc * delta)
	velocity.x = ngang.x
	velocity.z = ngang.z
	if ngang.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-ngang.x, -ngang.z), toc_do_xoay * delta)
	move_and_slide()

	if mong_muon != Vector3.ZERO and _dem_lach <= 0.0:
		_kiem_tra_ket(delta)
	else:
		_dem_ket = 0.0
		_vi_tri_moc = global_position


# Mỗi chu kỳ kiểm tra NPC có nhích được không. Không nhích được thì lách sang bên rồi tính lại đường.
func _kiem_tra_ket(delta: float) -> void:
	_dem_ket += delta
	if _dem_ket < THOI_GIAN_KIEM_TRA_KET:
		return
	var da_di := _khoang_cach_ngang(_vi_tri_moc)
	_dem_ket = 0.0
	_vi_tri_moc = global_position
	if da_di >= QUANG_DUONG_TOI_THIEU:
		return
	_so_lan_ket += 1
	_huong_lach = _tim_huong_lach()
	_dem_lach = THOI_GIAN_LACH
	_debug("Bị kẹt (lần %d), lách theo hướng %s rồi tính lại đường" % [_so_lan_ket, str(_huong_lach)])


# Hướng lách: lùi ra khỏi vật cản một chút và trượt dọc theo nó về phía đích
func _tim_huong_lach() -> Vector3:
	var toi_dich := _dich - global_position
	toi_dich.y = 0.0
	var phap_tuyen := Vector3.ZERO
	for i in get_slide_collision_count():
		var n := get_slide_collision(i).get_normal()
		n.y = 0.0  # bỏ va chạm với sàn
		if n.length() > phap_tuyen.length():
			phap_tuyen = n
	if phap_tuyen.length() < 0.01:
		# Không chạm vật cản (thường do NPC khác chắn): lách sang ngang ngẫu nhiên
		var ben := toi_dich.cross(Vector3.UP)
		if ben.length() < 0.01:
			return Vector3.ZERO
		return ben.normalized() * (1.0 if randf() < 0.5 else -1.0)
	phap_tuyen = phap_tuyen.normalized()
	var tiep_tuyen := phap_tuyen.cross(Vector3.UP)
	if tiep_tuyen.dot(toi_dich) < 0.0:
		tiep_tuyen = -tiep_tuyen
	return (phap_tuyen * 0.6 + tiep_tuyen).normalized()


# ---------------- Né nhau ----------------
func _tao_agent_ne() -> void:
	_agent = NavigationServer3D.agent_create()
	NavigationServer3D.agent_set_map(_agent, get_world_3d().navigation_map)
	NavigationServer3D.agent_set_radius(_agent, ban_kinh_ne)
	NavigationServer3D.agent_set_height(_agent, 1.8)
	NavigationServer3D.agent_set_max_speed(_agent, toc_do)
	NavigationServer3D.agent_set_neighbor_distance(_agent, 3.0)
	NavigationServer3D.agent_set_max_neighbors(_agent, 8)
	NavigationServer3D.agent_set_time_horizon_agents(_agent, 1.0)
	NavigationServer3D.agent_set_position(_agent, global_position)
	NavigationServer3D.agent_set_avoidance_callback(_agent, _on_van_toc_an_toan)
	NavigationServer3D.agent_set_avoidance_enabled(_agent, ne_nhau)


func _bat_ne(bat: bool) -> void:
	_co_van_toc_an_toan = false
	if not _agent.is_valid():
		return
	NavigationServer3D.agent_set_velocity(_agent, Vector3.ZERO)
	NavigationServer3D.agent_set_position(_agent, global_position)
	NavigationServer3D.agent_set_avoidance_enabled(_agent, bat and ne_nhau)


func _on_van_toc_an_toan(van_toc: Vector3) -> void:
	_van_toc_an_toan = van_toc
	_co_van_toc_an_toan = true


# ---------------- Ngồi & gọi món ----------------
func _ngoi_xuong() -> void:
	trang_thai = TrangThai.DANG_NGOI
	_debug("Ngồi xuống, lúc đó còn cách ghế %.2f m" % _khoang_cach_ngang(ghe.global_position))
	velocity = Vector3.ZERO
	_bat_ne(false)  # đang ngồi thì không tham gia né, để khách khác đi ngang không bị lệch
	# Đặt đúng vị trí ghế và quay theo hướng ghế (hướng -Z của ghế = hướng nhìn vào bàn)
	global_position = ghe.vi_tri_ngoi() if ghe.has_method("vi_tri_ngoi") else ghe.global_position
	rotation.y = ghe.global_rotation.y
	# Tắt va chạm để không cản người chơi
	collision_layer = 0
	collision_mask = 0
	_phat_animation.rpc(anim_ngoi)

	await get_tree().create_timer(thoi_gian_xem_menu).timeout
	if not is_inside_tree():
		return
	_goi_mon()


func _goi_mon() -> void:
	mon_da_goi = MON_CO_SAN.pick_random()
	mon_con_thieu = [mon_da_goi]
	var tong_thoi_gian := thoi_gian_cho_mon
	if randf() < ti_le_goi_tra_da:
		mon_con_thieu.append(MON_PHU)
		tong_thoi_gian += thoi_gian_them_tra_da
	thoi_gian_con_lai = float(tong_thoi_gian)
	trang_thai = TrangThai.DOI_MON

	order_id = get_instance_id()  # id duy nhất trên server, board và GameScore dùng để nhận diện order
	var order := {
		"id": order_id,
		"dish": " + ".join(mon_con_thieu),   # ví dụ "Phở bò + Trà đá"
		"seconds": tong_thoi_gian,
		"accepted": false,
		"countdown": true,
	}
	da_goi_mon.emit(self, order)
	_debug("Gọi món: %s (có %d nơi nhận signal da_goi_mon)" % [
		order["dish"], da_goi_mon.get_connections().size()])
	var cau_goi := " và ".join(mon_con_thieu.map(func(m): return "1 " + m))
	_hien_bong_bong.rpc("Cho tôi " + cau_goi, true)  # giữ hiển thị khi đang chờ món
	_dong_bo_mon_cho.rpc(mon_con_thieu)
	_bao_co_khach.rpc()


# ---------------- Tương tác với người chơi (chạy trên máy của người chơi) ----------------
# player.gd gọi 2 hàm này khi RayCast nhìn trúng vùng tương tác của khách.
func lay_goi_y_tuong_tac(nguoi_choi: Node) -> String:
	if mon_dang_cho.is_empty():
		return ""  # khách chưa gọi món hoặc đã xong: không hiện gợi ý
	var mon_cam: String = nguoi_choi.get("mon_dang_cam")
	if mon_cam == "":
		return "Khách gọi: " + " + ".join(mon_dang_cho)
	return "[E] Giao %s" % mon_cam


func tuong_tac(nguoi_choi: Node) -> void:
	var mon_cam: String = nguoi_choi.get("mon_dang_cam")
	if mon_cam == "" or mon_dang_cho.is_empty():
		return
	if not nguoi_choi.bat_dau_giao_mon():
		return  # đang chờ kết quả lần giao trước
	var nhan_ket_qua := Callable(nguoi_choi, "nhan_ket_qua_giao_mon")
	if not ket_qua_giao_mon.is_connected(nhan_ket_qua):
		ket_qua_giao_mon.connect(nhan_ket_qua, CONNECT_ONE_SHOT)
	yeu_cau_giao_mon.rpc_id(1, mon_cam)


# ---------------- Giao món (xử lý trên server) ----------------
# Người chơi ở bất kỳ máy nào gửi lên server. Server xử lý rồi báo kết quả về đúng máy đã gửi.
@rpc("any_peer", "call_local", "reliable")
func yeu_cau_giao_mon(ten_mon: String) -> void:
	if not multiplayer.is_server():
		return
	var nguoi_gui := multiplayer.get_remote_sender_id()
	if nguoi_gui == 0:
		nguoi_gui = 1  # host tự gọi trực tiếp
	var ket_qua := giao_mon(ten_mon)
	_tra_ket_qua_giao.rpc_id(nguoi_gui, ten_mon, ket_qua)


# Chỉ chạy trên server, mỗi lần giao MỘT món. Trả về:
# - "dung": giao đủ hết món -> hoàn tất order (đúng)
# - "con_thieu": món có trong phiếu nhưng khách còn chờ món khác
# - "sai": món không có trong phiếu (hoặc giao lại món đã giao) -> hoàn tất order (sai)
# - "chua_goi": khách chưa gọi món / đã xong, không nhận
func giao_mon(ten_mon: String) -> String:
	if not multiplayer.is_server() or trang_thai != TrangThai.DOI_MON:
		return "chua_goi"

	if mon_con_thieu.has(ten_mon):
		mon_con_thieu.erase(ten_mon)
		if mon_con_thieu.is_empty():
			_hoan_tat_order(true)
			return "dung"
		_hien_bong_bong.rpc("Cảm ơn! Còn thiếu: " + ", ".join(mon_con_thieu), true)
		_dong_bo_mon_cho.rpc(mon_con_thieu)
		return "con_thieu"

	_hoan_tat_order(false)
	return "sai"


# Server -> máy đã giao món
@rpc("authority", "call_local", "reliable")
func _tra_ket_qua_giao(ten_mon: String, ket_qua: String) -> void:
	ket_qua_giao_mon.emit(ten_mon, ket_qua)


# Server -> mọi máy: danh sách món khách còn chờ (rỗng = không nhận món)
@rpc("authority", "call_local", "reliable")
func _dong_bo_mon_cho(cac_mon: Array) -> void:
	mon_dang_cho.assign(cac_mon)


# Vùng để RayCast của người chơi nhìn trúng. Dùng Area3D riêng vì khi ngồi, thân NPC tắt va chạm.
func _tao_vung_tuong_tac() -> void:
	var vung := Area3D.new()
	vung.name = "VungTuongTac"
	vung.collision_layer = 0
	vung.collision_mask = 0
	vung.set_collision_layer_value(lop_tuong_tac, true)
	vung.monitoring = false
	var hinh := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 1.8
	hinh.shape = capsule
	hinh.position.y = 0.9  # gốc NPC ở chân
	vung.add_child(hinh)
	add_child(vung)


func _hoan_tat_order(dung: bool) -> void:
	_dong_bo_mon_cho.rpc([])
	# Mọi máy cùng gọi GameScore.complete_order để điểm và HUD khớp nhau
	_ghi_diem.rpc(order_id, ceili(thoi_gian_con_lai), dung)
	da_nhan_mon.emit(self, dung)

	if dung:
		_hien_bong_bong.rpc("Ngon quá, cảm ơn! 😋", false)
	else:
		_hien_bong_bong.rpc("Tôi đâu có gọi món này!", false)
	_roi_di()


# Server: nhân viên từ chối đơn của khách trên OrderBoard -> khách bực mình bỏ đi.
# Điểm (-20) do OrderBoard trừ trên mọi máy; ở đây chỉ dừng chờ món và cho khách rời ghế.
# KhachSpawner gọi hàm này khi nhận signal order_bi_tu_choi(id) với id == order_id.
func server_bi_tu_choi() -> void:
	if not multiplayer.is_server() or trang_thai != TrangThai.DOI_MON:
		return
	mon_con_thieu.clear()
	_dong_bo_mon_cho.rpc([])  # mọi máy: khách không nhận món nữa
	_hien_bong_bong.rpc("Không làm thì thôi, tôi đi quán khác!", false)
	_roi_di()


# ---------------- Đứng dậy & rời đi ----------------
func _roi_di() -> void:
	# Đang ngồi thì đứng dậy trước (phát animation đứng, đợi xong mới đi)
	if trang_thai == TrangThai.DANG_NGOI or trang_thai == TrangThai.DOI_MON:
		trang_thai = TrangThai.DUNG_LEN
		_phat_animation.rpc(anim_dung_len)
		var thoi_gian_dung := _do_dai_animation(anim_dung_len)
		if thoi_gian_dung > 0.0:
			await get_tree().create_timer(thoi_gian_dung).timeout
			if not is_inside_tree():
				return

	_tra_ghe()
	trang_thai = TrangThai.ROI_DI
	# Bật lại va chạm và né nhau khi đã đứng dậy
	collision_layer = _layer_goc
	collision_mask = _mask_goc
	_bat_ne(true)
	_dat_dich(_diem_roi_di)
	_phat_animation.rpc(anim_di_bo)


func _tim_bong_bong() -> Label3D:
	var nhan := get_node_or_null("BongBong") as Label3D
	if nhan == null:
		var cac_nhan := find_children("*", "Label3D", true, false)
		if not cac_nhan.is_empty():
			nhan = cac_nhan[0] as Label3D
	return nhan


func _debug(noi_dung: String) -> void:
	if in_debug:
		print("[Khách %s] %s" % [name, noi_dung])


# ---------------- Model ngẫu nhiên (bộ quần áo) ----------------
# khach_spawner.gd gọi hàm này trên server, TRƯỚC khi add_child
func chon_model_ngau_nhien() -> void:
	if CAC_MODEL.is_empty():
		return
	kieu_model = randi() % CAC_MODEL.size()


# Thay node model trong scene bằng CAC_MODEL[kieu_model]. Các model dùng chung bộ xương và tên animation.
# - Server: chạy trước add_child (trước _ready), biến @onready "anim" tự lấy AnimationPlayer của model mới.
# - Client: chạy deferred sau _ready, nên phải tìm lại AnimationPlayer và phát lại animation đang chạy.
func _doi_model() -> void:
	if kieu_model < 0 or kieu_model >= CAC_MODEL.size() or kieu_model == _model_dang_dung:
		return
	if not is_inside_tree() and get_parent() != null:
		return  # đang bị gỡ khỏi scene, bỏ qua
	var cu := _tim_node_model()
	if cu == null:
		push_warning("Khách %s: không tìm thấy node model để đổi (ten_node_model = \"%s\")" % [name, ten_node_model])
		return
	# Ghi lại animation đang chạy của model cũ TRƯỚC khi xoá nó
	var vi_tri_anim := 0.0
	var anim_da_chay_xong := false
	if is_instance_valid(anim):
		if anim.is_playing():
			vi_tri_anim = anim.current_animation_position
		elif anim.assigned_animation != "":
			anim_da_chay_xong = true  # vd: đã ngồi xong, đang giữ khung cuối

	var moi: Node3D = CAC_MODEL[kieu_model].instantiate()
	moi.name = cu.name          # giữ nguyên tên để các đường dẫn tới model vẫn đúng
	moi.transform = cu.transform
	var cha := cu.get_parent()
	var vi_tri := cu.get_index()
	cha.remove_child(cu)
	cu.free()                   # free ngay (không queue_free) để không bị trùng tên
	cha.add_child(moi)
	cha.move_child(moi, vi_tri)
	_model_dang_dung = kieu_model

	# Đã qua _ready (client): biến anim đang trỏ vào AnimationPlayer của model cũ vừa bị xoá -> lấy lại
	if is_node_ready():
		anim = moi.find_child("AnimationPlayer", true, false) as AnimationPlayer
		_cai_dat_lap_animation()
		var ten := _anim_hien_tai if _anim_hien_tai != "" else anim_dung_yen
		_phat_animation_local(ten)
		if is_instance_valid(anim) and anim.has_animation(ten):
			var do_dai := anim.get_animation(ten).length
			anim.seek(do_dai if anim_da_chay_xong else minf(vi_tri_anim, do_dai), true)


func _tim_node_model() -> Node3D:
	var theo_ten := get_node_or_null(ten_node_model) as Node3D
	if theo_ten:
		return theo_ten
	for con in get_children():
		if con is Node3D and con.find_child("AnimationPlayer", true, false) != null:
			return con
	return null


# ---------------- Animation ----------------
# Animation idle và walk cần lặp lại
func _cai_dat_lap_animation() -> void:
	if not is_instance_valid(anim):
		return
	for ten in [anim_dung_yen, anim_di_bo]:
		if anim.has_animation(ten):
			anim.get_animation(ten).loop_mode = Animation.LOOP_LINEAR
	# Ngồi và đứng dậy chỉ chạy một lần, giữ nguyên khung cuối
	for ten in [anim_ngoi, anim_dung_len]:
		if anim.has_animation(ten):
			anim.get_animation(ten).loop_mode = Animation.LOOP_NONE


func _do_dai_animation(ten: String) -> float:
	if not is_instance_valid(anim) or not anim.has_animation(ten):
		return 0.0
	return anim.get_animation(ten).length / maxf(anim.speed_scale, 0.01)


func _phat_animation_local(ten: String) -> void:
	if ten != "":
		_anim_hien_tai = ten
	if not is_instance_valid(anim) or ten == "" or not anim.has_animation(ten):
		return
	anim.play(ten)


# Server -> mọi máy: phát animation (client không chạy AI nên cần RPC này)
@rpc("authority", "call_local", "reliable")
func _phat_animation(ten: String) -> void:
	_phat_animation_local(ten)


# ---------------- RPC điểm số & âm thanh (server -> mọi máy) ----------------
# Gọi GameScore.complete_order trên từng máy với cùng tham số (GameScore tự bỏ qua id trùng)
@rpc("authority", "call_local", "reliable")
func _ghi_diem(id: int, con_lai: int, dung: bool) -> void:
	GameScore.complete_order(str(id), con_lai, dung)  # GameScore dùng order_id kiểu String
	GameplaySfx.play_score_change(get_tree().current_scene, OrderScore.calculate(con_lai, dung))


# Âm báo có khách gọi món. Xoá hàm này và lời gọi trong _goi_mon nếu không muốn phát
@rpc("authority", "call_local", "reliable")
func _bao_co_khach() -> void:
	GameplaySfx.play_order_accepted(get_tree().current_scene)


# ---------------- RPC hiển thị (server -> mọi máy) ----------------
# giu_lai = true: bong bóng không tự tắt (dùng cho câu gọi món)
@rpc("authority", "call_local", "reliable")
func _hien_bong_bong(noi_dung: String, giu_lai: bool = false) -> void:
	if bong_bong == null:
		return
	bong_bong.text = noi_dung
	bong_bong.visible = true
	if giu_lai:
		return
	await get_tree().create_timer(3.0).timeout
	if is_instance_valid(bong_bong):
		bong_bong.visible = false
