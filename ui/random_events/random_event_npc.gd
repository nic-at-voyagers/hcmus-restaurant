extends Node3D
## Nhân vật của một sự kiện bất ngờ. random_event_manager.gd sinh nó trên mọi máy cùng tên node.
## Server điều khiển di chuyển, các máy khác nội suy theo vị trí server gửi về.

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
const MON_PHU := "Trà đá"            # giống khach_npc.gd

## Hitbox nằm ở layer 8 (lop_tuong_tac của player.gd). RayCast của player trúng Hitbox,
## dò ngược lên node cha và gọi tuong_tac() / lay_goi_y_tuong_tac() ở đây.

@export var event_id: StringName
@export var ten_hien_thi := ""
@export var toc_do := 2.0
## Cách Marker ghế bao nhiêu mét (mặt phẳng ngang) thì ngồi xuống, giống khach_npc.gd.
@export var khoang_cach_ngoi := 0.7
## Gắn model thật vào đây (ví dụ model của khách) để thay hình nhân tạm.
## AnimationPlayer ở bất kỳ đâu bên trong model (kể cả trong .glb) sẽ được tự tìm.
@export var model_scene: PackedScene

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
var _vi_tri_mang := Vector3.ZERO
var _goc_mang := 0.0
var _co_vi_tri_mang := false

@onready var _model: Node3D = $Model
@onready var _ten: Label3D = $NameLabel
@onready var _dau_hieu: Label3D = $Marker
@onready var _diem_nhin: Marker3D = $HeadPoint
@onready var _agent: NavigationAgent3D = $NavAgent
@onready var bong_bong: Label3D = get_node_or_null("BongBong") as Label3D

func _ready() -> void:
	if ten_hien_thi != "":
		_ten.text = ten_hien_thi
	if model_scene != null:
		for con in _model.get_children():
			con.hide()
		_model.add_child(model_scene.instantiate())
	# Tìm sau khi đã gắn model_scene, vì AnimationPlayer thường nằm trong model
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
	_agent.target_position = dich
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
	di_toi(dich)

func _ngoi_xuong() -> void:
	_dang_di = false
	dang_ngoi = true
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
	# Đứng yên khi đang nói chuyện với người chơi.
	if not _dang_di or trang_thai == TrangThai.DANG_XU_LY:
		return
	_thoi_gian_di += delta
	var dang_toi_ghe := is_instance_valid(ghe) and not dang_roi_di
	if dang_toi_ghe:
		var cach_ghe := Vector2(ghe.global_position.x - global_position.x, ghe.global_position.z - global_position.z).length()
		# Ghế thường nằm trong lỗ navmesh nên không đứng đúng Marker được: tới gần là ngồi.
		if cach_ghe < khoang_cach_ngoi or _thoi_gian_di >= THOI_GIAN_DI_TOI_DA:
			_ngoi_xuong()
			return
	var tiep := _dich
	var ban_do := _agent.get_navigation_map()
	if ban_do.is_valid() and NavigationServer3D.map_get_iteration_id(ban_do) > 0:
		if _agent.is_navigation_finished():
			if dang_toi_ghe:
				_ngoi_xuong()
			else:
				_dung_lai()
			return
		tiep = _agent.get_next_path_position()
	var phang := tiep - global_position
	phang.y = 0.0
	if phang.length_squared() > 0.0001:
		rotation.y = atan2(-phang.x, -phang.z)
	global_position = global_position.move_toward(tiep, toc_do * delta)
	var con_lai := _dich - global_position
	con_lai.y = 0.0
	if con_lai.length() <= 0.35:
		if dang_toi_ghe:
			_ngoi_xuong()
		else:
			_dung_lai()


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
