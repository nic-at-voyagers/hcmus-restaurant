extends Node
## Quản lý sự kiện bất ngờ trong ván chơi.
## - Server: hẹn giờ bốc sự kiện, sinh nhân vật trên mọi máy, nhận lựa chọn rồi cộng điểm cho mọi máy.
## - Mỗi máy: player.gd bấm E vào nhân vật (RayCast, layer 8) thì xin server cho tương tác,
##   khóa người chơi, xoay camera nhìn vào nhân vật và mở popup 3 lựa chọn.
## Đặt node này trong network_manager.tscn, tên RandomEvents, là con của NetworkManager.

const GameplaySfx = preload("res://ui/gameplay_sfx.gd")
const RandomEventScreen = preload("res://ui/random_events/random_event_screen.gd")
const RandomEventNpc = preload("res://ui/random_events/random_event_npc.gd")
const THEME = preload("res://ui/new_theme.tres")
const CREAM_PANEL = preload("res://ui/cream_panel.tres")

const DIRECTORY := "res://ui/random_events/"
const CAC_SU_KIEN: Array[String] = ["difficult_guest", "gordon", "obama", "reviewer"]
const TEN_SU_KIEN := {
	"difficult_guest": "Khách khó tính",
	"gordon": "Gordon Ramsay cải trang",
	"obama": "Obama ăn phở",
	"reviewer": "Reviewer Tít Tót",
}
const CHU_KY_DONG_BO := 0.1
const THOI_GIAN_ROI_DI_TOI_DA := 25.0

@export_group("Đường dẫn")
@export var kitchen_path := NodePath("../Kitchen")
@export var spawn_area_path := NodePath("../SpawnArea")
@export var hud_path := NodePath("../HUD")
## OrderBoard để thêm/xoá thẻ khi khách sự kiện gọi món (ví dụ Khách khó tính chọn A/B).
@export var order_board_path := NodePath("../OrderBoard")
## Màn hình kết thúc ván: khi nó hiện lên thì tự dọn sự kiện (dung()) trên máy đó.
@export var finish_game_path := NodePath("../Overlay/FinishGame")
@export_group("Thời gian (giây)")
@export var lan_dau_toi_thieu := 45.0
@export var lan_dau_toi_da := 75.0
@export var khoang_toi_thieu := 70.0
@export var khoang_toi_da := 110.0
## Không ai tiếp sau bấy nhiêu giây thì khách tự bỏ đi, không trừ điểm (0 = chờ mãi).
@export var thoi_gian_cho_toi_da := 90.0
## Người chọn chưa bấm TIẾP TỤC sau bấy nhiêu giây thì khách vẫn rời quán.
@export var thoi_gian_xem_ket_qua := 30.0
@export_group("Sự kiện đặc trưng")
## Các sự kiện này chỉ xuất hiện tối đa 1 lần mỗi ván (kể cả khi khách bỏ đi vì không ai tiếp).
@export var su_kien_dac_trung: Array[String] = ["obama", "gordon"]

var _tickets: Array[String] = []
var _last_ticket := ""
var _dac_trung_da_xay_ra := {} # event_id -> true, xoá khi bắt đầu ván mới

# --- Server ---
var _dang_chay := false
var _hen_gio := 0.0
var _uid_tiep := 1
var _dem_dong_bo := 0.0
var _thoi_gian_trang_thai := {} # uid -> số giây kể từ lần đổi trạng thái
var _hau_qua_cho := {} # uid -> {"khoa", "mon", "nguoi"}: hậu quả chờ người chọn bấm TIẾP TỤC

# --- Mọi máy ---
var _npcs := {} # uid -> nhân vật

# --- Máy của từng người chơi ---
var _lop_giao_dien: CanvasLayer
var _thong_bao: PanelContainer
var _chu_thong_bao: Label
var _tween_thong_bao: Tween
var _popup: RandomEventScreen
var _uid_popup := 0
var _player_bi_khoa: Node
var _dang_choi_cu := true
var _tween_camera: Tween

func _ready() -> void:
	_tao_giao_dien()
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	var finish := get_node_or_null(finish_game_path) as CanvasItem
	if finish != null:
		finish.visibility_changed.connect(_on_finish_game_visibility_changed.bind(finish))
	else:
		push_warning("RandomEvents: không tìm thấy FinishGame, hãy gọi dung() khi kết thúc ván")


# Host -> mọi máy: dọn nhân vật sự kiện còn sót của ván trước (chơi lại), popup, hẹn giờ.
@rpc("authority", "call_local", "reliable")
func _don_dep_moi_may() -> void:
	dung()


# Hết ván (màn hình FinishGame hiện ra trên máy này): xoá nhân vật sự kiện, đóng popup, dừng hẹn giờ.
func _on_finish_game_visibility_changed(finish: CanvasItem) -> void:
	if finish.visible:
		dung()

## Server gọi khi bắt đầu ván (network_manager.start_game).
func bat_dau() -> void:
	if not multiplayer.is_server():
		return
	# "Chơi lại" (menu tạm dừng / màn hình kết thúc) đều đi qua start_game() -> bat_dau():
	# dọn sự kiện của ván trước trên mọi máy rồi mới bật hẹn giờ cho ván mới.
	if _dang_ket_noi():
		_don_dep_moi_may.rpc()
	else:
		dung()
	_dang_chay = true
	_hen_gio = randf_range(lan_dau_toi_thieu, lan_dau_toi_da)
	_noi_tin_hieu_order_board()
	# Ván mới: Obama/Gordon lại được xuất hiện một lần.
	_tickets.clear()
	_last_ticket = ""
	_dac_trung_da_xay_ra.clear()

## Gọi trên MỌI máy khi rời phòng hoặc hết ván: dọn nhân vật, đóng popup, trả camera.
func dung() -> void:
	_dang_chay = false
	# Hết ván / chơi lại / rời phòng: không đụng tới dang_choi của người đang mở popup,
	# để game_manager (khoá khi hết ván) và start_game (bat_dau_choi khi chơi lại) quyết định.
	_player_bi_khoa = null
	_dong_popup(false)
	for uid in _npcs.keys():
		_xoa_npc(uid)
	_thoi_gian_trang_thai.clear()
	_thong_bao.hide()

func _physics_process(delta: float) -> void:
	# Bấm Esc/tiếp tục từ menu tạm dừng sẽ gọi bat_dau_choi() và khoá chuột lại: mở chuột cho popup.
	if is_instance_valid(_popup):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if is_instance_valid(_player_bi_khoa):
			_player_bi_khoa.set("dang_choi", false)
	if _dang_chay and multiplayer.is_server():
		_cap_nhat_server(delta)

# ================= Server =================

func _cap_nhat_server(delta: float) -> void:
	_hen_gio -= delta
	if _hen_gio <= 0.0:
		if _npcs.is_empty():
			_sinh_ngau_nhien()
			_hen_gio = randf_range(khoang_toi_thieu, khoang_toi_da)
		else:
			_hen_gio = 10.0 # Còn sự kiện đang diễn ra, thử lại sau.

	for uid in _npcs.keys():
		var npc: RandomEventNpc = _npcs[uid]
		var t: float = _thoi_gian_trang_thai.get(uid, 0.0) + delta
		_thoi_gian_trang_thai[uid] = t
		if npc.trang_thai == RandomEventNpc.TrangThai.CHO:
			if thoi_gian_cho_toi_da > 0.0 and t >= thoi_gian_cho_toi_da:
				_dat_trang_thai.rpc(uid, RandomEventNpc.TrangThai.XONG, 0)
				_cho_roi_di(uid)
		elif npc.trang_thai == RandomEventNpc.TrangThai.XONG:
			if not npc.dang_roi_di:
				if t >= thoi_gian_xem_ket_qua:
					_sau_khi_tiep_tuc(uid)
			elif npc.da_den_noi() or t >= THOI_GIAN_ROI_DI_TOI_DA:
				_xoa_su_kien.rpc(uid)

	_dem_dong_bo += delta
	if _dem_dong_bo >= CHU_KY_DONG_BO:
		_dem_dong_bo = 0.0
		for uid in _npcs:
			var npc: RandomEventNpc = _npcs[uid]
			_dong_bo_vi_tri.rpc(uid, npc.global_position, npc.rotation.y)

func _sinh_ngau_nhien() -> void:
	var kitchen := get_node_or_null(kitchen_path) as Node3D
	if kitchen == null:
		push_warning("RandomEvents: không tìm thấy Kitchen")
		return
	var cac_cua: Array[Vector3] = []
	for ten in ["DiemSpawn", "DiemSpawn2"]:
		var diem := kitchen.get_node_or_null(ten) as Node3D
		if diem != null:
			cac_cua.append(diem.global_position)
	if cac_cua.is_empty():
		cac_cua.append(kitchen.global_position)
	var diem_vao: Vector3 = cac_cua.pick_random()
	var uid := _uid_tiep
	_uid_tiep += 1
	var event_id := _rut_su_kien()
	if event_id == "":
		return # Hết sự kiện có thể xuất hiện trong ván này.
	_sinh_su_kien.rpc(uid, event_id, diem_vao, _chon_diem_dung(kitchen, diem_vao))

## Điểm dự phòng khi hết ghế: ưu tiên Marker3D tên DiemSuKien... trong Kitchen, không có thì SpawnPoint.
func _chon_diem_dung(kitchen: Node3D, diem_vao: Vector3) -> Vector3:
	var cac_diem := kitchen.find_children("DiemSuKien*", "Node3D", true, false)
	if not cac_diem.is_empty():
		return (cac_diem.pick_random() as Node3D).global_position
	var spawn := kitchen.get_node_or_null("SpawnPoint") as Node3D
	if spawn != null:
		return Vector3(spawn.global_position.x, diem_vao.y, spawn.global_position.z)
	return diem_vao

## Túi xáo trộn: mỗi lượt các sự kiện ra đủ một lần mới lặp lại.
## Sự kiện đặc trưng đã xảy ra trong ván thì không được bỏ vào túi nữa.
func _rut_su_kien() -> String:
	if _tickets.is_empty():
		for id in CAC_SU_KIEN:
			if not _dac_trung_da_xay_ra.has(id):
				_tickets.append(id)
		_tickets.shuffle()
		if _tickets.size() > 1 and _tickets[0] == _last_ticket:
			var tam := _tickets[0]
			_tickets[0] = _tickets[1]
			_tickets[1] = tam
	if _tickets.is_empty():
		return ""
	_last_ticket = _tickets.pop_front()
	if su_kien_dac_trung.has(_last_ticket):
		_dac_trung_da_xay_ra[_last_ticket] = true
	return _last_ticket

## Server: khách sự kiện giao đủ / giao sai / hết giờ / bị từ chối -> đứng dậy rời quán.
func _on_xong_don_hang(_npc: Node, uid: int) -> void:
	var npc: RandomEventNpc = _npcs.get(uid)
	if npc == null:
		return
	_dat_trang_thai.rpc(uid, RandomEventNpc.TrangThai.XONG, npc.nguoi_xu_ly)
	_cho_roi_di(uid)

## Server: khách cải trang đã nhận đủ món gọi trước -> mở 3 lựa chọn cho người vừa giao món.
func _on_mo_su_kien(_npc: Node, peer_id: int, uid: int) -> void:
	if _npcs.has(uid):
		_dat_trang_thai.rpc(uid, RandomEventNpc.TrangThai.DANG_XU_LY, peer_id)

## Server: OrderBoard từ chối đơn -> nếu là đơn của khách sự kiện thì khách bỏ đi.
func _noi_tin_hieu_order_board() -> void:
	var board := get_node_or_null(order_board_path)
	if board == null or not board.has_signal("order_bi_tu_choi"):
		return
	if not board.is_connected("order_bi_tu_choi", _on_order_bi_tu_choi):
		board.connect("order_bi_tu_choi", _on_order_bi_tu_choi)

func _on_order_bi_tu_choi(id: int) -> void:
	for uid in _npcs:
		var npc: RandomEventNpc = _npcs[uid]
		if npc.order_id == id:
			npc.server_bi_tu_choi()
			return

func _cho_roi_di(uid: int) -> void:
	var npc: RandomEventNpc = _npcs.get(uid)
	if npc == null:
		return
	npc.roi_di(npc.diem_vao)  # đứng dậy (nếu đang ngồi), trả ghế rồi đi về cửa
	_thoi_gian_trang_thai[uid] = 0.0

func _nguoi_goi() -> int:
	var id := multiplayer.get_remote_sender_id()
	return multiplayer.get_unique_id() if id == 0 else id

@rpc("any_peer", "reliable")
func yeu_cau_xu_ly(uid: int) -> void:
	if not multiplayer.is_server():
		return
	var npc: RandomEventNpc = _npcs.get(uid)
	if npc == null or npc.trang_thai != RandomEventNpc.TrangThai.CHO:
		return
	_dat_trang_thai.rpc(uid, RandomEventNpc.TrangThai.DANG_XU_LY, _nguoi_goi())

@rpc("any_peer", "reliable")
func gui_lua_chon(uid: int, option: String, roll: int) -> void:
	if not multiplayer.is_server():
		return
	var npc: RandomEventNpc = _npcs.get(uid)
	if npc == null or npc.trang_thai != RandomEventNpc.TrangThai.DANG_XU_LY:
		return
	if npc.nguoi_xu_ly != _nguoi_goi() or not RandomEventScreen.OPTIONS.has(option):
		return
	# Server tự đọc điểm từ đúng file kết quả, không tin số điểm client gửi.
	roll = clampi(roll, 0, 99)
	var nguoi_chon := npc.nguoi_xu_ly
	var path := RandomEventScreen.result_file(npc.event_id, option, roll)
	_ap_dung_ket_qua.rpc(uid, nguoi_chon, RandomEventScreen.score_of_result(path))

	# Hậu quả trong thế giới game, cấu hình trên scene nhân vật (difficult_guest_npc.tscn, reviewer_npc.tscn...).
	# Khoá là "a"/"b"/"c", hoặc "a_success"/"b_failure"... với lựa chọn có tỉ lệ thành công.
	var khoa := RandomEventScreen.result_key(npc.event_id, option, roll)
	var mon: String = RandomEventScreen.DISHES.pick_random()
	var don_hang = npc.don_hang_theo_lua_chon.get(khoa)
	if don_hang is Dictionary and don_hang.has("mon"):
		mon = str(don_hang["mon"])  # món cố định, ví dụ Gordon luôn gọi Phở bò
	_hau_qua_cho[uid] = {"khoa": khoa, "mon": mon, "nguoi": nguoi_chon}
	if not npc.hau_qua_khi_tiep_tuc:
		_thuc_hien_hau_qua(uid, false)

## Server: áp dụng hậu quả đã chọn. luc_tiep_tuc = true khi người chọn đã bấm TIẾP TỤC.
func _thuc_hien_hau_qua(uid: int, luc_tiep_tuc: bool) -> void:
	var npc: RandomEventNpc = _npcs.get(uid)
	var hau_qua: Dictionary = _hau_qua_cho.get(uid, {})
	_hau_qua_cho.erase(uid)
	if npc == null or hau_qua.is_empty():
		return
	var khoa: String = hau_qua["khoa"]
	var mon: String = hau_qua["mon"]
	var loi_noi := str(npc.loi_noi_theo_lua_chon.get(khoa, "")).format({"mon": mon})
	var don_hang = npc.don_hang_theo_lua_chon.get(khoa)
	if don_hang is Dictionary:
		# Khách ở lại gọi món và chờ như khách thường
		_dat_trang_thai.rpc(uid, RandomEventNpc.TrangThai.DOI_MON, hau_qua["nguoi"])
		npc.bat_dau_goi_mon(mon, don_hang, loi_noi, get_node_or_null(order_board_path))
	elif npc.lua_chon_roi_di_ngay.has(khoa) or luc_tiep_tuc:
		if loi_noi != "":
			npc.noi(loi_noi)
		_cho_roi_di(uid)
	elif loi_noi != "":
		npc.noi(loi_noi)  # chỉ nói, rồi rời quán như bình thường sau khi bấm TIẾP TỤC

## Server: người chọn bấm TIẾP TỤC (hoặc quá thoi_gian_xem_ket_qua, hoặc người chọn thoát).
func _sau_khi_tiep_tuc(uid: int) -> void:
	if _hau_qua_cho.has(uid):
		_thuc_hien_hau_qua(uid, true)
		return
	var npc: RandomEventNpc = _npcs.get(uid)
	if npc != null and npc.trang_thai == RandomEventNpc.TrangThai.XONG and not npc.dang_roi_di:
		_cho_roi_di(uid)

@rpc("any_peer", "reliable")
func ket_thuc_xu_ly(uid: int) -> void:
	if not multiplayer.is_server():
		return
	var npc: RandomEventNpc = _npcs.get(uid)
	if npc == null or npc.nguoi_xu_ly != _nguoi_goi():
		return
	if npc.trang_thai == RandomEventNpc.TrangThai.DANG_XU_LY:
		# Popup bị đóng khi chưa chọn: nhân vật chờ người khác.
		_dat_trang_thai.rpc(uid, RandomEventNpc.TrangThai.CHO, 0)
	elif npc.trang_thai == RandomEventNpc.TrangThai.XONG:
		_sau_khi_tiep_tuc(uid)

func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	for uid in _npcs.keys():
		var npc: RandomEventNpc = _npcs[uid]
		if npc.nguoi_xu_ly != id:
			continue
		if npc.trang_thai == RandomEventNpc.TrangThai.DANG_XU_LY:
			_dat_trang_thai.rpc(uid, RandomEventNpc.TrangThai.CHO, 0)
		elif npc.trang_thai == RandomEventNpc.TrangThai.XONG:
			_sau_khi_tiep_tuc(uid)

# ================= RPC từ server tới mọi máy =================

@rpc("authority", "call_local", "reliable")
func _sinh_su_kien(uid: int, event_id: String, diem_vao: Vector3, diem_dung: Vector3) -> void:
	if _npcs.has(uid):
		return
	var scene := load("%s%s/%s_npc.tscn" % [DIRECTORY, event_id, event_id]) as PackedScene
	if scene == null:
		push_warning("RandomEvents: thiếu scene nhân vật của " + event_id)
		return
	var npc: RandomEventNpc = scene.instantiate()
	npc.name = "SuKien_%d" % uid
	npc.uid = uid
	npc.manager = self
	npc.diem_vao = diem_vao
	add_child(npc)
	npc.global_position = diem_vao
	npc.nhan_vi_tri(diem_vao, 0.0)
	_npcs[uid] = npc
	if multiplayer.is_server():
		npc.xong_don_hang.connect(_on_xong_don_hang.bind(uid))
		npc.mo_su_kien.connect(_on_mo_su_kien.bind(uid))
		_thoi_gian_trang_thai[uid] = 0.0
		# Ngồi vào một ghế trống bất kỳ; hết ghế thì đứng ở điểm dự phòng (DiemSuKien / SpawnPoint).
		if not npc.chon_ghe_trong():
			npc.di_toi(diem_dung)
	_hien_thong_bao("SỰ KIỆN BẤT NGỜ: %s vừa ghé quán!" % npc.ten_hien_thi)

@rpc("authority", "call_remote", "unreliable_ordered")
func _dong_bo_vi_tri(uid: int, vi_tri: Vector3, goc_y: float) -> void:
	var npc: RandomEventNpc = _npcs.get(uid)
	if npc != null:
		npc.nhan_vi_tri(vi_tri, goc_y)

@rpc("authority", "call_local", "reliable")
func _dat_trang_thai(uid: int, trang_thai: int, peer_id: int) -> void:
	var npc: RandomEventNpc = _npcs.get(uid)
	if npc == null:
		return
	npc.dat_trang_thai(trang_thai, peer_id)
	if multiplayer.is_server():
		_thoi_gian_trang_thai[uid] = 0.0
	if trang_thai == RandomEventNpc.TrangThai.DANG_XU_LY:
		if multiplayer.is_server():
			var nguoi := _player_theo_id(peer_id)
			if nguoi != null:
				npc.quay_ve(nguoi.global_position)
		if peer_id == multiplayer.get_unique_id():
			_mo_popup(npc)
	elif trang_thai == RandomEventNpc.TrangThai.XONG and peer_id == 0:
		_hien_thong_bao("%s đã rời quán vì không ai tiếp." % npc.ten_hien_thi)

@rpc("authority", "call_local", "reliable")
func _ap_dung_ket_qua(uid: int, peer_id: int, diem: int) -> void:
	# Mỗi máy giữ điểm riêng trong GameScore, nên cùng cộng một lượng để tổng điểm khớp nhau.
	GameScore.add_score(diem)
	var npc: RandomEventNpc = _npcs.get(uid)
	var ten_su_kien := "Sự kiện bất ngờ"
	if npc != null:
		npc.dat_trang_thai(RandomEventNpc.TrangThai.XONG, peer_id)
		ten_su_kien = TEN_SU_KIEN.get(String(npc.event_id), ten_su_kien)
	if multiplayer.is_server():
		_thoi_gian_trang_thai[uid] = 0.0
	# Người chọn đã nghe âm thanh và thấy màn kết quả trong popup.
	if peer_id != multiplayer.get_unique_id() and diem != 0:
		GameplaySfx.play_score_change(self, diem)
		_hien_thong_bao("%s: %+d điểm cho cả quán" % [ten_su_kien, diem])

@rpc("authority", "call_local", "reliable")
func _xoa_su_kien(uid: int) -> void:
	_xoa_npc(uid)

func _xoa_npc(uid: int) -> void:
	if _uid_popup == uid:
		_dong_popup(true)
	var npc = _npcs.get(uid)
	if is_instance_valid(npc):
		if multiplayer.is_server() and _dang_ket_noi():
			npc.server_huy_order()  # còn đang chờ món thì xoá thẻ trên OrderBoard
		npc.queue_free()
	_npcs.erase(uid)
	_thoi_gian_trang_thai.erase(uid)
	_hau_qua_cho.erase(uid)

# ================= Máy của người chơi =================

## random_event_npc.gd gọi khi player của máy này bấm E vào nhân vật (qua tuong_tac() của player.gd).
func gui_yeu_cau_xu_ly(uid: int) -> void:
	if is_instance_valid(_popup):
		return
	if multiplayer.is_server():
		yeu_cau_xu_ly(uid)
	else:
		yeu_cau_xu_ly.rpc_id(1, uid)

func _mo_popup(npc: RandomEventNpc) -> void:
	var scene := load("%s%s/random_popup.tscn" % [DIRECTORY, npc.event_id]) as PackedScene
	if scene == null:
		push_warning("RandomEvents: thiếu popup của " + String(npc.event_id))
		return
	_dong_popup(true)
	var popup: RandomEventScreen = scene.instantiate()
	popup.hud = get_node_or_null(hud_path) as CanvasLayer
	popup.apply_score_locally = false
	popup.choice_made.connect(_on_chon_lua_chon)
	popup.tree_exited.connect(_on_popup_dong)
	_popup = popup
	_uid_popup = npc.uid
	_khoa_camera(npc)
	_lop_giao_dien.add_child(popup)

func _on_chon_lua_chon(option: String, roll: int, _score_change: int) -> void:
	if multiplayer.is_server():
		gui_lua_chon(_uid_popup, option, roll)
	else:
		gui_lua_chon.rpc_id(1, _uid_popup, option, roll)

## Người chơi bấm TIẾP TỤC ở màn kết quả.
func _on_popup_dong() -> void:
	var uid := _uid_popup
	_popup = null
	_uid_popup = 0
	_mo_khoa_camera()
	if uid == 0 or not is_inside_tree() or not _dang_ket_noi():
		return
	if multiplayer.is_server():
		ket_thuc_xu_ly(uid)
	else:
		ket_thuc_xu_ly.rpc_id(1, uid)

func _dong_popup(khoi_phuc_chuot: bool) -> void:
	if is_instance_valid(_popup):
		if _popup.tree_exited.is_connected(_on_popup_dong):
			_popup.tree_exited.disconnect(_on_popup_dong)
		_popup.restore_mouse_on_exit = khoi_phuc_chuot
		_popup.queue_free()
	_popup = null
	_uid_popup = 0
	_mo_khoa_camera()

func _khoa_camera(npc: RandomEventNpc) -> void:
	_mo_khoa_camera()
	var player := _player_cua_minh()
	if player == null:
		return
	# player.gd: dang_choi = false thì không đi/nhảy được và không tự khoá chuột khi click.
	# Chuột đang mở (popup) nên _input của player cũng không xoay camera.
	_player_bi_khoa = player
	_dang_choi_cu = player.get("dang_choi") != false
	player.set("dang_choi", false)
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	# Xoay thân (yaw) và Head (pitch) giống cách player.gd xoay theo chuột,
	# nên khi xong việc người chơi vẫn nhìn vào nhân vật, không bị giật camera.
	var head := player.get_node_or_null("Head") as Node3D
	var cam := get_viewport().get_camera_3d()
	if head == null or cam == null:
		return
	var huong := npc.diem_nhin() - cam.global_position
	var ngang := Vector2(huong.x, huong.z).length()
	if ngang < 0.01:
		return
	var yaw_dich := atan2(-huong.x, -huong.z)
	var pitch_dich := clampf(atan2(huong.y, ngang), deg_to_rad(-89), deg_to_rad(89))
	var yaw_dau := player.rotation.y
	var pitch_dau := head.rotation.x
	var xoay := func(t: float) -> void:
		if is_instance_valid(player) and is_instance_valid(head):
			player.rotation.y = lerp_angle(yaw_dau, yaw_dich, t)
			head.rotation.x = lerpf(pitch_dau, pitch_dich, t)
	_tween_camera = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween_camera.tween_method(xoay, 0.0, 1.0, 0.35)

func _mo_khoa_camera() -> void:
	if _tween_camera != null:
		_tween_camera.kill()
		_tween_camera = null
	if is_instance_valid(_player_bi_khoa):
		_player_bi_khoa.set("dang_choi", _dang_choi_cu)
	_player_bi_khoa = null

func _player_cua_minh() -> Node3D:
	return _player_theo_id(multiplayer.get_unique_id())

func _player_theo_id(id: int) -> Node3D:
	var spawn_area := get_node_or_null(spawn_area_path)
	if spawn_area == null:
		return null
	return spawn_area.get_node_or_null(str(id)) as Node3D

func _dang_ket_noi() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

# ================= Thông báo nhỏ trên màn hình =================

func _tao_giao_dien() -> void:
	_lop_giao_dien = CanvasLayer.new()
	_lop_giao_dien.name = "RandomEventLayer"
	_lop_giao_dien.layer = 4 # Dưới Overlay (layer 5) để menu tạm dừng vẫn nằm trên cùng.
	add_child(_lop_giao_dien)

	var hang := VBoxContainer.new()
	hang.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	hang.offset_top = 84.0
	hang.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lop_giao_dien.add_child(hang)

	_thong_bao = PanelContainer.new()
	_thong_bao.theme = THEME
	_thong_bao.add_theme_stylebox_override("panel", CREAM_PANEL)
	_thong_bao.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_thong_bao.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hang.add_child(_thong_bao)

	_chu_thong_bao = Label.new()
	_chu_thong_bao.add_theme_font_size_override("font_size", 24)
	_chu_thong_bao.add_theme_color_override("font_color", Color(0.161, 0.153, 0.169))
	_chu_thong_bao.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_thong_bao.add_child(_chu_thong_bao)
	_thong_bao.hide()

func _hien_thong_bao(noi_dung: String) -> void:
	_chu_thong_bao.text = noi_dung
	_thong_bao.modulate.a = 1.0
	_thong_bao.show()
	if _tween_thong_bao != null:
		_tween_thong_bao.kill()
	_tween_thong_bao = create_tween()
	_tween_thong_bao.tween_interval(3.5)
	_tween_thong_bao.tween_property(_thong_bao, "modulate:a", 0.0, 0.6)
	_tween_thong_bao.tween_callback(_thong_bao.hide)
