extends CharacterBody3D
## Nhân vật của một sự kiện bất ngờ. random_event_manager.gd sinh nó trên mọi máy cùng tên node.
## Server điều khiển di chuyển (CharacterBody3D + move_and_slide, có trọng lực và va chạm tường,
## tìm đường bằng NavigationServer3D giống khach_npc.gd); các máy khác nội suy theo vị trí server gửi về.

## Server: order sau sự kiện đã kết thúc (giao đủ, giao sai, hết giờ, bị từ chối) -> manager cho khách rời đi.
signal xong_don_hang(npc: Node)
## Server: khách cải trang đã nhận đủ món gọi trước -> manager mở 3 lựa chọn cho peer_id (người vừa giao).
signal mo_su_kien(npc: Node, peer_id: int)
## Phát trên máy của người giao món khi có kết quả giao (giống khach_npc.gd).
signal ket_qua_giao_mon(ten_mon: String, ket_qua: String)

const GameplaySfx = preload("res://ui/gameplay_sfx.gd")

# DOI_MON: sau sự kiện khách gọi món và chờ như khách thường
enum TrangThai { CHO, DANG_XU_LY, XONG, DOI_MON }

const NHOM_GHE := "ghe_ngoi"         # phải trùng với ghe.gd, khach_npc.gd và khach_spawner.gd
const META_DANG_DUNG := "dang_dung"  # phải trùng với ghe.gd, khach_npc.gd và khach_spawner.gd
const THOI_GIAN_DI_TOI_DA := 25.0    # giây, đi mãi chưa tới ghế (kẹt) thì cho ngồi luôn
const TRONG_LUC := 9.8
# ---- Đường đi (giống khach_npc.gd) ----
const KHOANG_CACH_TOI_DIEM := 0.3        # mét, tới gần điểm này (mặt phẳng ngang) là coi như đã qua
const THOI_GIAN_TINH_LAI_DUONG := 2.0    # giây, tính lại đường định kỳ
const THOI_GIAN_CHO_DUONG := 0.5         # giây, chờ trước khi thử tính lại khi chưa có đường
const THOI_GIAN_KIEM_TRA_KET := 0.8      # giây, chu kỳ kiểm tra bị kẹt
const QUANG_DUONG_TOI_THIEU := 0.15      # mét, đi được ít hơn mức này trong một chu kỳ là bị kẹt
const THOI_GIAN_LACH := 0.4              # giây, thời gian lách ra khỏi chỗ kẹt
const KHOANG_CACH_NGOI_KHI_KET := 1.5    # mét, kẹt nhiều lần mà cách ghế ít hơn mức này thì ngồi luôn
const MON_PHU := "Trà đá"            # giống khach_npc.gd

## Hitbox nằm ở layer 8 (lop_tuong_tac của player.gd). RayCast của player trúng Hitbox,
## dò ngược lên node cha và gọi tuong_tac() / lay_goi_y_tuong_tac() ở đây.

@export var event_id: StringName
@export var ten_hien_thi := ""
@export var toc_do := 2.0
@export var gia_toc := 10.0         # m/s², giống khach_npc.gd
@export var toc_do_xoay := 8.0
## Cách Marker ghế bao nhiêu mét (mặt phẳng ngang) thì ngồi xuống, giống khach_npc.gd.
@export var khoang_cach_ngoi := 0.7
## Gắn model thật vào đây (ví dụ model của khách) để thay hình nhân tạm.
## AnimationPlayer ở bất kỳ đâu bên trong model (kể cả trong .glb) sẽ được tự tìm.
@export var model_scene: PackedScene
## Xoay model_scene quanh trục Y (độ). Model khách (khach_npc_model_base) vốn nhìn về -Z,
## trùng hướng đi của nhân vật nên để 0. Model nào nhìn về +Z thì đặt 180.
@export var xoay_model_do: float = 0.0

@export_group("Gọi món sau sự kiện")
## Khác rỗng: khách vào quán như khách thường và gọi món này trước (ví dụ Gordon gọi "Phở bò").
## Giao đủ món đó thì mới hiện 3 lựa chọn cho người vừa giao. Không có dấu "!" trên đầu.
@export var goi_mon_truoc_su_kien: String = ""
@export var thoi_gian_xem_menu: float = 2.0   # ngồi xuống bao lâu thì gọi món, giống khach_npc.gd
## true: lời nói, gọi món mới và rời đi chỉ xảy ra khi người chọn bấm TIẾP TỤC.
## false: xảy ra ngay lúc chọn.
@export var hau_qua_khi_tiep_tuc: bool = false
## Khoá của 3 biến dưới: "a"/"b"/"c", hoặc "a_success"/"a_failure"/"b_success"/"b_failure"
## với lựa chọn có tỉ lệ thành công (Reviewer A/B, xem REVIEWER_SUCCESS_CHANCES trong random_event_screen.gd).
## Kết quả nào khiến khách ở lại gọi món: {"a": {"tra_da": false, "diem": 100, ...}, ...}
## Các mục của mỗi order (chỉ "diem" là cần có):
##   "diem": điểm khi giao đúng và đủ          "tra_da": có gọi thêm Trà đá không
##   "mon": món cố định (bỏ trống = server bốc ngẫu nhiên Phở bò / Cơm tấm)
##   "loi_hoan_thanh": câu nói khi nhận đủ món   "loi_sai": câu nói khi giao sai hoặc hết giờ
##   "diem_sai": điểm khi giao sai hoặc hết giờ (bỏ trống = diem_sai_hoac_het_gio)
##   "thoi_gian": số giây chờ (bỏ trống = thoi_gian_cho_mon, +thoi_gian_them_tra_da nếu có trà đá)
##   "diem_nhanh" + "giay_nhanh": giao đủ trong giay_nhanh giây đầu thì được diem_nhanh thay cho diem
##   "diem_theo_thoi_gian": true -> tính điểm như khách thường (GameScore.complete_order / OrderScore)
##   "nhan": chữ thay cho "#số" trên thẻ OrderBoard (ví dụ "Obama")
##   "uu_tien": true -> thẻ được đẩy lên đầu OrderBoard
@export var don_hang_theo_lua_chon: Dictionary = {}
## Kết quả nào khiến khách nói (bong bóng trên đầu) rồi bỏ đi ngay.
@export var lua_chon_roi_di_ngay: Array[String] = []
## Câu khách nói trên đầu ngay sau khi chọn, {mon} được thay bằng món khách gọi: {"a": "...", ...}
@export var loi_noi_theo_lua_chon: Dictionary = {}
@export var diem_sai_hoac_het_gio: int = -50
@export var thoi_gian_cho_mon: int = 60       # giây, giống khach_npc.gd
@export var thoi_gian_them_tra_da: int = 15   # giây cộng thêm khi có trà đá

@export_group("Tên animation")  # giống khach_npc.gd, đổi cho khớp với tên animation trong model
@export var anim_dung_yen: String = "idle"
@export var anim_di_bo: String = "run"
@export var anim_ngoi: String = "sit"
@export var anim_dung_len: String = "stand"

var uid := 0
var manager: Node # random_event_manager.gd, gán khi sinh
var trang_thai := TrangThai.CHO
var nguoi_xu_ly := 0
var diem_vao := Vector3.ZERO
var dang_roi_di := false
var ghe: Node3D = null     # chỉ có trên server
var dang_ngoi := false

# ---- Gọi món ----
var order_id := 0
var mon_con_thieu: Array[String] = []    # server: các món còn chưa giao
var mon_dang_cho: Array[String] = []     # bản sao trên MỌI máy, dùng cho gợi ý tương tác
var thoi_gian_con_lai := 0.0             # server
var _diem_hoan_thanh := 0
var _loi_hoan_thanh := ""
var _loi_sai := ""
var _diem_sai := 0
var _diem_nhanh := 0
var _giay_nhanh := 0.0
var _tong_thoi_gian := 0.0
var _diem_theo_thoi_gian := false
var _so_order := 0
var _order_mo_dau := false   # order đang chờ là món gọi trước sự kiện
var _da_goi_mo_dau := false
var _dau_su_kien := false    # mọi máy: khách cải trang đã lộ sự kiện -> giữ dấu "!" vàng tới khi rời đi
var _order_board: Node

var _dich := Vector3.ZERO
var _dang_di := false
var _dang_dung_len := false
var anim: AnimationPlayer
var _thoi_gian_di := 0.0
var _duong_di := PackedVector3Array()
var _chi_so_diem := 0
var _co_duong := false
var _dem_cho_duong := 0.0
var _dem_tinh_lai_duong := 0.0
var _dem_ket := 0.0
var _vi_tri_moc := Vector3.ZERO
var _so_lan_ket := 0
var _dem_lach := 0.0
var _huong_lach := Vector3.ZERO
var _layer_goc := 1
var _mask_goc := 1
var _vi_tri_mang := Vector3.ZERO
var _goc_mang := 0.0
var _co_vi_tri_mang := false

@onready var _model: Node3D = $Model
@onready var _ten: Label3D = $NameLabel
@onready var _dau_hieu: Label3D = $Marker
@onready var _diem_nhin: Marker3D = $HeadPoint
@onready var bong_bong: Label3D = get_node_or_null("BongBong") as Label3D

func _ready() -> void:
	_layer_goc = collision_layer
	_mask_goc = collision_mask
	if ten_hien_thi != "":
		_ten.text = ten_hien_thi
	var model: Node = null
	if model_scene != null:
		# Ẩn hình nhân tạm: chỉ ẩn node hiển thị (Node3D); AnimationPlayer... không có hide()
		for con in _model.get_children():
			if con is Node3D:
				(con as Node3D).hide()
		model = model_scene.instantiate()
		if model is Node3D:
			(model as Node3D).rotation_degrees.y = xoay_model_do
		_model.add_child(model)
	# Tìm sau khi đã gắn model_scene; ưu tiên AnimationPlayer của model vừa gắn (model đặt sẵn đã bị ẩn)
	if model != null:
		anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if anim == null:
		anim = find_child("AnimationPlayer", true, false) as AnimationPlayer
	_cai_dat_lap_animation()
	_phat_animation_local(anim_dung_yen)
	if goi_mon_truoc_su_kien != "":
		trang_thai = TrangThai.DOI_MON  # mọi máy: khách cải trang, chưa nói chuyện được
	if bong_bong:
		bong_bong.visible = false
	_cap_nhat_dau_hieu()

## Điểm camera của người chơi sẽ nhìn vào khi tương tác.
func diem_nhin() -> Vector3:
	return _diem_nhin.global_position

# --- Giao tiếp với player.gd ---

func lay_goi_y_tuong_tac(nguoi_choi: Node) -> String:
	match trang_thai:
		TrangThai.CHO:
			return "[E] Nói chuyện với " + ten_hien_thi
		TrangThai.DANG_XU_LY:
			return "Đồng đội đang tiếp " + ten_hien_thi
		TrangThai.DOI_MON:
			# Giống khach_npc.gd
			if mon_dang_cho.is_empty():
				return ""
			var mon_cam: String = nguoi_choi.get("mon_dang_cam")
			if mon_cam == "":
				return "Khách gọi: " + " + ".join(mon_dang_cho)
			return "[E] Giao %s" % mon_cam
	return ""

func tuong_tac(nguoi_choi: Node) -> void:
	if trang_thai == TrangThai.CHO:
		if is_instance_valid(manager):
			manager.gui_yeu_cau_xu_ly(uid)
		return
	if trang_thai != TrangThai.DOI_MON:
		return
	# Giao món: giống khach_npc.gd
	var mon_cam: String = nguoi_choi.get("mon_dang_cam")
	if mon_cam == "" or mon_dang_cho.is_empty():
		return
	if not nguoi_choi.bat_dau_giao_mon():
		return  # đang chờ kết quả lần giao trước
	var nhan_ket_qua := Callable(nguoi_choi, "nhan_ket_qua_giao_mon")
	if not ket_qua_giao_mon.is_connected(nhan_ket_qua):
		ket_qua_giao_mon.connect(nhan_ket_qua, CONNECT_ONE_SHOT)
	yeu_cau_giao_mon.rpc_id(1, mon_cam)

func dat_trang_thai(moi: int, peer_id: int) -> void:
	trang_thai = moi as TrangThai
	nguoi_xu_ly = peer_id
	_cap_nhat_dau_hieu()
	# Đang đi mà có người tới nói chuyện thì đứng lại (idle), xong việc thì đi tiếp
	if multiplayer.is_server() and _dang_di and not dang_ngoi:
		_phat_animation.rpc(anim_dung_yen if trang_thai == TrangThai.DANG_XU_LY else anim_di_bo)

func _cap_nhat_dau_hieu() -> void:
	if _dau_su_kien:
		_dau_hieu.text = "!"
		_dau_hieu.show()
		return
	match trang_thai:
		TrangThai.CHO:
			_dau_hieu.text = "!"
			_dau_hieu.show()
		TrangThai.DANG_XU_LY:
			_dau_hieu.text = "..."
			_dau_hieu.show()
		_:
			_dau_hieu.hide()

func _exit_tree() -> void:
	tra_ghe()

# --- Server ---

## Chọn ngẫu nhiên một ghế trống, giữ chỗ ngay rồi đi tới. Trả về false nếu hết ghế.
func chon_ghe_trong() -> bool:
	var ghe_trong: Array[Node3D] = []
	for g in get_tree().get_nodes_in_group(NHOM_GHE):
		if g is Node3D and not g.get_meta(META_DANG_DUNG, false):
			ghe_trong.append(g)
	if ghe_trong.is_empty():
		return false
	ghe = ghe_trong.pick_random()
	ghe.set_meta(META_DANG_DUNG, true)  # khách thường và KhachSpawner sẽ coi ghế này đã có người
	di_toi(ghe.global_position)
	return true

func tra_ghe() -> void:
	if is_instance_valid(ghe):
		ghe.set_meta(META_DANG_DUNG, false)
	ghe = null
	dang_ngoi = false

func di_toi(dich: Vector3) -> void:
	_dich = dich
	_dang_di = true
	_thoi_gian_di = 0.0
	_so_lan_ket = 0
	_dem_ket = 0.0
	_dem_lach = 0.0
	_vi_tri_moc = global_position
	_tinh_duong()
	_phat_animation.rpc(anim_di_bo)

## Rời quán: đang ngồi thì phát animation đứng dậy, đợi xong mới trả ghế và đi (giống khach_npc.gd).
func roi_di(dich: Vector3) -> void:
	dang_roi_di = true
	if _dau_su_kien:
		_dong_bo_dau_su_kien.rpc(false)
	if dang_ngoi:
		_dang_dung_len = true
		_phat_animation.rpc(anim_dung_len)
		var thoi_gian_dung := _do_dai_animation(anim_dung_len)
		if thoi_gian_dung > 0.0:
			await get_tree().create_timer(thoi_gian_dung).timeout
			if not is_inside_tree():
				return
		_dang_dung_len = false
	tra_ghe()  # trả ghế khi đã đứng dậy để khách thường dùng được
	# Bật lại va chạm khi đã đứng dậy (giống khach_npc.gd)
	collision_layer = _layer_goc
	collision_mask = _mask_goc
	di_toi(dich)

func _ngoi_xuong() -> void:
	_dang_di = false
	dang_ngoi = true
	velocity = Vector3.ZERO
	# Tắt va chạm khi ngồi để không cản người chơi (giống khach_npc.gd)
	collision_layer = 0
	collision_mask = 0
	# Giống khach_npc.gd: đặt đúng chỗ ngồi và quay mặt theo hướng -Z của ghế (nhìn vào bàn)
	global_position = ghe.vi_tri_ngoi() if ghe.has_method("vi_tri_ngoi") else ghe.global_position
	rotation.y = ghe.global_rotation.y
	_phat_animation.rpc(anim_ngoi)
	_goi_mon_mo_dau()

func _dung_lai() -> void:
	_dang_di = false
	_phat_animation.rpc(anim_dung_yen)
	_goi_mon_mo_dau()

# Khách cải trang: ngồi xem menu rồi gọi món như khách thường (giống khach_npc.gd)
func _goi_mon_mo_dau() -> void:
	if goi_mon_truoc_su_kien == "" or _da_goi_mo_dau or dang_roi_di:
		return
	_da_goi_mo_dau = true
	await get_tree().create_timer(thoi_gian_xem_menu).timeout
	if not is_inside_tree() or trang_thai != TrangThai.DOI_MON:
		return
	var board: Node = null
	if is_instance_valid(manager):
		board = manager.get_node_or_null(manager.order_board_path)
	bat_dau_goi_mon(goi_mon_truoc_su_kien, {}, "Cho tôi 1 " + goi_mon_truoc_su_kien, board, true)

func da_den_noi() -> bool:
	return not _dang_di and not _dang_dung_len

func quay_ve(diem: Vector3) -> void:
	if dang_ngoi:
		return  # đang ngồi thì giữ hướng nhìn vào bàn
	var huong := diem - global_position
	huong.y = 0.0
	if huong.length_squared() > 0.0001:
		rotation.y = atan2(-huong.x, -huong.z)

# --- Client ---

func nhan_vi_tri(vi_tri: Vector3, goc_y: float) -> void:
	_vi_tri_mang = vi_tri
	_goc_mang = goc_y
	_co_vi_tri_mang = true

func _physics_process(delta: float) -> void:
	if multiplayer.is_server():
		_di_chuyen(delta)
		if trang_thai == TrangThai.DOI_MON and not mon_con_thieu.is_empty():
			thoi_gian_con_lai = maxf(0.0, thoi_gian_con_lai - delta)
			if thoi_gian_con_lai <= 0.0:
				_ket_thuc_order("het_gio")
	elif _co_vi_tri_mang:
		var t := minf(1.0, delta * 10.0)
		global_position = global_position.lerp(_vi_tri_mang, t)
		rotation.y = lerp_angle(rotation.y, _goc_mang, t)

func _di_chuyen(delta: float) -> void:
	# Đang ngồi / đang đứng dậy: đứng yên tại ghế (va chạm đã tắt nên không áp trọng lực)
	if dang_ngoi or _dang_dung_len:
		velocity = Vector3.ZERO
		return
	velocity.y = 0.0 if is_on_floor() else velocity.y - TRONG_LUC * delta
	var mong_muon := Vector3.ZERO
	# Đứng yên (chỉ chịu trọng lực) khi đang nói chuyện với người chơi
	if _dang_di and trang_thai != TrangThai.DANG_XU_LY:
		_thoi_gian_di += delta
		var dang_toi_ghe := is_instance_valid(ghe) and not dang_roi_di
		if dang_toi_ghe:
			var cach_ghe := _khoang_cach_ngang(ghe.global_position)
			# Ghế thường nằm trong lỗ navmesh nên không đứng đúng Marker được: tới gần là ngồi
			if cach_ghe < khoang_cach_ngoi or _thoi_gian_di >= THOI_GIAN_DI_TOI_DA \
					or (_so_lan_ket >= 2 and cach_ghe < KHOANG_CACH_NGOI_KHI_KET):
				_ngoi_xuong()
				return
		elif _thoi_gian_di >= THOI_GIAN_DI_TOI_DA:
			_dung_lai()
		if _dang_di:
			mong_muon = _huong_mong_muon(delta)
			if dang_ngoi:
				return  # vừa tới ghế và ngồi xuống trong _huong_mong_muon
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


# Vận tốc mong muốn theo đường đi; tới nơi thì ngồi xuống / đứng lại
func _huong_mong_muon(delta: float) -> Vector3:
	if _dem_lach > 0.0:
		# Đang lách ra khỏi chỗ kẹt, lách xong thì tính lại đường
		_dem_lach -= delta
		if _dem_lach <= 0.0:
			_tinh_duong()
		return _huong_lach * toc_do * 0.7
	if not _co_duong:
		# Chưa có đường: đứng yên rồi thử lại (không đi thẳng để khỏi xuyên tường)
		_dem_cho_duong -= delta
		if _dem_cho_duong <= 0.0:
			_so_lan_ket += 1
			_tinh_duong()
		return Vector3.ZERO
	_dem_tinh_lai_duong += delta
	if _dem_tinh_lai_duong >= THOI_GIAN_TINH_LAI_DUONG:
		_tinh_duong()
	while _chi_so_diem < _duong_di.size() and _khoang_cach_ngang(_duong_di[_chi_so_diem]) < KHOANG_CACH_TOI_DIEM:
		_chi_so_diem += 1
	if _chi_so_diem >= _duong_di.size() or _khoang_cach_ngang(_dich) < 0.35:
		if is_instance_valid(ghe) and not dang_roi_di:
			_ngoi_xuong()
		else:
			_dung_lai()
		return Vector3.ZERO
	var huong := _duong_di[_chi_so_diem] - global_position
	huong.y = 0.0
	return huong.normalized() * toc_do if huong.length() > 0.001 else Vector3.ZERO


func _tinh_duong() -> void:
	_dem_tinh_lai_duong = 0.0
	_chi_so_diem = 0
	var ban_do := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(ban_do) == 0:
		_duong_di = PackedVector3Array()
	else:
		_duong_di = NavigationServer3D.map_get_path(ban_do, global_position, _dich, true)
	_co_duong = not _duong_di.is_empty()
	if not _co_duong:
		_dem_cho_duong = THOI_GIAN_CHO_DUONG


func _khoang_cach_ngang(diem: Vector3) -> float:
	return Vector2(diem.x - global_position.x, diem.z - global_position.z).length()


# Mỗi chu kỳ kiểm tra có nhích được không; không nhích được thì lách sang bên rồi tính lại đường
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


# Hướng lách: lùi khỏi vật cản một chút và trượt dọc theo nó về phía đích (giống khach_npc.gd)
func _tim_huong_lach() -> Vector3:
	var toi_dich := _dich - global_position
	toi_dich.y = 0.0
	var phap_tuyen := Vector3.ZERO
	for i in get_slide_collision_count():
		var n := get_slide_collision(i).get_normal()
		n.y = 0.0
		if n.length() > phap_tuyen.length():
			phap_tuyen = n
	if phap_tuyen.length() < 0.01:
		var ben := toi_dich.cross(Vector3.UP)
		if ben.length() < 0.01:
			return Vector3.ZERO
		return ben.normalized() * (1.0 if randf() < 0.5 else -1.0)
	phap_tuyen = phap_tuyen.normalized()
	var tiep_tuyen := phap_tuyen.cross(Vector3.UP)
	if tiep_tuyen.dot(toi_dich) < 0.0:
		tiep_tuyen = -tiep_tuyen
	return (phap_tuyen * 0.6 + tiep_tuyen).normalized()


# ---------------- Gọi món sau sự kiện (server) ----------------
## Server, khi khách đang ở DOI_MON. cau_hinh là một mục của don_hang_theo_lua_chon (xem chú thích ở trên).
## loi_noi lấy từ loi_noi_theo_lua_chon (đã thay {mon}). mo_dau = true: món gọi trước sự kiện.
func bat_dau_goi_mon(mon: String, cau_hinh: Dictionary, loi_noi: String, order_board: Node,
		mo_dau: bool = false) -> void:
	if not multiplayer.is_server():
		return
	_order_board = order_board
	_order_mo_dau = mo_dau
	_diem_hoan_thanh = int(cau_hinh.get("diem", 0))
	_loi_hoan_thanh = str(cau_hinh.get("loi_hoan_thanh", ""))
	_loi_sai = str(cau_hinh.get("loi_sai", ""))
	_diem_sai = int(cau_hinh.get("diem_sai", diem_sai_hoac_het_gio))
	_diem_nhanh = int(cau_hinh.get("diem_nhanh", 0))
	_giay_nhanh = float(cau_hinh.get("giay_nhanh", 0.0))
	_diem_theo_thoi_gian = bool(cau_hinh.get("diem_theo_thoi_gian", false))
	mon_con_thieu = [mon]
	var tong_thoi_gian := thoi_gian_cho_mon
	if bool(cau_hinh.get("tra_da", false)):
		mon_con_thieu.append(MON_PHU)
		tong_thoi_gian += thoi_gian_them_tra_da
	tong_thoi_gian = int(cau_hinh.get("thoi_gian", tong_thoi_gian))
	_tong_thoi_gian = float(tong_thoi_gian)
	thoi_gian_con_lai = _tong_thoi_gian
	# id duy nhất trên server (giống khach_npc.gd), cộng thêm số thứ tự vì một khách sự kiện có thể gọi nhiều lần
	_so_order += 1
	order_id = get_instance_id() + _so_order
	var order := {
		"id": order_id,
		"dish": " + ".join(mon_con_thieu),
		"seconds": tong_thoi_gian,
		"accepted": false,
		"countdown": true,
		"co_the_tu_choi": false,  # order của khách sự kiện không có nút Từ chối trên OrderBoard
	}
	if cau_hinh.has("nhan"):
		order["nhan"] = str(cau_hinh["nhan"])
	if bool(cau_hinh.get("uu_tien", false)):
		order["uu_tien"] = true
	if loi_noi == "":
		# Không có lời riêng thì gọi món như khách thường
		loi_noi = "Cho tôi " + " và ".join(mon_con_thieu.map(func(m): return "1 " + m))
	if is_instance_valid(_order_board):
		_order_board.server_them_order(order)
	_hien_bong_bong.rpc(loi_noi, true)  # giữ hiển thị khi đang chờ món
	_dong_bo_mon_cho.rpc(mon_con_thieu)
	_bao_co_khach.rpc()

## Khách nói một câu (server gọi), ví dụ trước khi bỏ đi.
func noi(loi_noi: String) -> void:
	if multiplayer.is_server():
		_hien_bong_bong.rpc(loi_noi, false)

## OrderBoard từ chối đơn: điểm -20 do OrderBoard tự trừ, ở đây chỉ cho khách bỏ đi.
func server_bi_tu_choi() -> void:
	if multiplayer.is_server() and trang_thai == TrangThai.DOI_MON and not mon_con_thieu.is_empty():
		_ket_thuc_order("tu_choi")

## Rời phòng / dọn ván khi khách còn đang chờ: xoá thẻ trên OrderBoard.
func server_huy_order() -> void:
	if multiplayer.is_server() and trang_thai == TrangThai.DOI_MON and not mon_con_thieu.is_empty():
		mon_con_thieu.clear()
		if is_instance_valid(_order_board):
			_order_board.server_xoa_order(order_id)

@rpc("any_peer", "call_local", "reliable")
func yeu_cau_giao_mon(ten_mon: String) -> void:
	if not multiplayer.is_server():
		return
	var nguoi_gui := multiplayer.get_remote_sender_id()
	if nguoi_gui == 0:
		nguoi_gui = 1  # host tự gọi trực tiếp
	_tra_ket_qua_giao.rpc_id(nguoi_gui, ten_mon, _giao_mon(ten_mon, nguoi_gui))

# Giống khach_npc.gd: "dung" / "con_thieu" / "sai" / "chua_goi"
func _giao_mon(ten_mon: String, nguoi_gui: int) -> String:
	if trang_thai != TrangThai.DOI_MON or mon_con_thieu.is_empty():
		return "chua_goi"
	if mon_con_thieu.has(ten_mon):
		mon_con_thieu.erase(ten_mon)
		if mon_con_thieu.is_empty():
			if _order_mo_dau:
				_xong_order_mo_dau(nguoi_gui)
			else:
				_ket_thuc_order("dung")
			return "dung"
		_hien_bong_bong.rpc("Cảm ơn! Còn thiếu: " + ", ".join(mon_con_thieu), true)
		_dong_bo_mon_cho.rpc(mon_con_thieu)
		return "con_thieu"
	_ket_thuc_order("sai")
	return "sai"

# Món gọi trước sự kiện đã đủ: chưa tính điểm, xoá thẻ rồi để manager mở 3 lựa chọn cho người vừa giao.
func _xong_order_mo_dau(nguoi_gui: int) -> void:
	_order_mo_dau = false
	mon_con_thieu.clear()
	_dong_bo_mon_cho.rpc([])
	_an_bong_bong.rpc()
	_dong_bo_dau_su_kien.rpc(true)  # Gordon lộ diện: hiện lại dấu "!" vàng
	if is_instance_valid(_order_board):
		_order_board.server_xoa_order(order_id)
	mo_su_kien.emit(self, nguoi_gui)

func _ket_thuc_order(ly_do: String) -> void:
	mon_con_thieu.clear()
	_dong_bo_mon_cho.rpc([])
	var diem := _diem_sai
	match ly_do:
		"dung":
			diem = _diem_hoan_thanh
			if _diem_nhanh != 0 and _tong_thoi_gian - thoi_gian_con_lai <= _giay_nhanh:
				diem = _diem_nhanh
			_hien_bong_bong.rpc(_loi_hoan_thanh if _loi_hoan_thanh != "" else "Ngon quá, cảm ơn!", false)
		"sai":
			_hien_bong_bong.rpc(_loi_sai if _loi_sai != "" else "Tôi đâu có gọi món này!", false)
		"het_gio":
			_hien_bong_bong.rpc(_loi_sai if _loi_sai != "" else "Tôi đợi lâu quá!", false)
		"tu_choi":
			diem = 0  # OrderBoard đã trừ điểm và xoá thẻ
			_hien_bong_bong.rpc("Không làm thì thôi, tôi đi quán khác!", false)
	if _diem_theo_thoi_gian:
		if ly_do != "tu_choi":
			_ghi_diem_thuong.rpc(order_id, ceili(thoi_gian_con_lai), ly_do == "dung")
	elif diem != 0:
		_ghi_diem.rpc(order_id, diem)
	if ly_do != "tu_choi" and is_instance_valid(_order_board):
		_order_board.server_xoa_order(order_id)
	xong_don_hang.emit(self)

# Server -> máy đã giao món
@rpc("authority", "call_local", "reliable")
func _tra_ket_qua_giao(ten_mon: String, ket_qua: String) -> void:
	ket_qua_giao_mon.emit(ten_mon, ket_qua)

# Server -> mọi máy: danh sách món khách còn chờ (rỗng = không nhận món)
@rpc("authority", "call_local", "reliable")
func _dong_bo_mon_cho(cac_mon: Array) -> void:
	mon_dang_cho.assign(cac_mon)

# Server -> mọi máy: hoàn tất order sự kiện với điểm cố định (mỗi order chỉ tính một lần).
@rpc("authority", "call_local", "reliable")
func _ghi_diem(id: int, diem: int) -> void:
	if GameScore.completed_orders.has(str(id)):
		return
	GameScore.complete_order_with_points(str(id), diem)
	GameplaySfx.play_score_change(get_tree().current_scene, diem)

# Server -> mọi máy: tính điểm như khách thường (giống _ghi_diem của khach_npc.gd)
@rpc("authority", "call_local", "reliable")
func _ghi_diem_thuong(id: int, con_lai: int, dung: bool) -> void:
	GameScore.complete_order(str(id), con_lai, dung)
	GameplaySfx.play_score_change(get_tree().current_scene, OrderScore.calculate(con_lai, dung))

@rpc("authority", "call_local", "reliable")
func _bao_co_khach() -> void:
	GameplaySfx.play_order_accepted(get_tree().current_scene)

# Server -> mọi máy: bật/tắt dấu "!" của khách cải trang sau khi lộ sự kiện
@rpc("authority", "call_local", "reliable")
func _dong_bo_dau_su_kien(hien: bool) -> void:
	_dau_su_kien = hien
	_cap_nhat_dau_hieu()

@rpc("authority", "call_local", "reliable")
func _an_bong_bong() -> void:
	if bong_bong:
		bong_bong.visible = false

# giu_lai = true: bong bóng không tự tắt (giống khach_npc.gd)
@rpc("authority", "call_local", "reliable")
func _hien_bong_bong(noi_dung: String, giu_lai: bool = false) -> void:
	if bong_bong == null:
		return
	bong_bong.text = noi_dung
	bong_bong.visible = true
	if giu_lai:
		return
	await get_tree().create_timer(3.0).timeout
	if is_instance_valid(bong_bong) and bong_bong.text == noi_dung:
		bong_bong.visible = false


# ---------------- Animation (giống khach_npc.gd) ----------------
# Animation đứng yên và đi bộ cần lặp lại
func _cai_dat_lap_animation() -> void:
	if anim == null:
		return
	for ten in [anim_dung_yen, anim_di_bo]:
		if anim.has_animation(ten):
			anim.get_animation(ten).loop_mode = Animation.LOOP_LINEAR
	# Ngồi và đứng dậy chỉ chạy một lần, giữ nguyên khung cuối
	for ten in [anim_ngoi, anim_dung_len]:
		if anim.has_animation(ten):
			anim.get_animation(ten).loop_mode = Animation.LOOP_NONE


func _do_dai_animation(ten: String) -> float:
	if anim == null or not anim.has_animation(ten):
		return 0.0
	return anim.get_animation(ten).length / maxf(anim.speed_scale, 0.01)


func _phat_animation_local(ten: String) -> void:
	if anim == null or ten == "" or not anim.has_animation(ten):
		return
	anim.play(ten)


# Server -> mọi máy: phát animation (client chỉ nội suy vị trí nên cần RPC này).
# Nhân vật có cùng đường dẫn node trên mọi máy (RandomEvents/SuKien_<uid>) nên RPC tới đúng nhân vật.
@rpc("authority", "call_local", "reliable")
func _phat_animation(ten: String) -> void:
	_phat_animation_local(ten)
