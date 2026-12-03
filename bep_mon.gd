extends Node3D
# Quản lý việc nấu MỘT món (Phở bò / Cơm tấm / Trà đá). Món gồm nhiều bước, mỗi bước là một
# TramBuoc (Area3D + tram_buoc.gd) nằm bên trong node này và có thể đặt ở vị trí khác nhau.
# - Phải làm đúng thứ tự: bước 1 -> 2 -> 3. Trạm của bước chưa tới sẽ chỉ hiện gợi ý.
# - Thành công -> sang bước sau. Thất bại -> làm lại bước đó. ESC -> thoát, giữ tiến độ.
# - Xong bước cuối -> món vào tay người vừa nấu (player.cam_mon), người đó quay về bước 1.
# - MỖI NGƯỜI CHƠI CÓ TIẾN ĐỘ RIÊNG, và nhiều người được nấu cùng lúc ở cùng một trạm.
#   Server giữ tiến độ của từng người (theo peer id) và chỉ gửi tiến độ về đúng máy của người đó.
#
# Cấu trúc:
#   BepPho (Node3D, script này)
#   ├── BuocCanhLua (Area3D, tram_buoc.gd, Thu Tu = 1) + CollisionShape3D
#   ├── BuocHungHanh (Area3D, tram_buoc.gd, Thu Tu = 2) + CollisionShape3D
#   └── BuocTopping  (Area3D, tram_buoc.gd, Thu Tu = 3) + CollisionShape3D

const NHOM_TRAM := "tram_nau"   # GameManager gọi call_group("tram_nau", "server_reset")
const NHOM_NGUOI_CHOI_LOCAL := "nguoi_choi_local"

@export var mon: String = "Phở bò"               # phải trùng tên món khách gọi
@export var thoi_gian_xem_ket_qua: float = 1.5    # giây giữ màn kết quả minigame trước khi đóng
@export var lop_giao_dien: int = 4                # CanvasLayer của minigame (menu tạm dừng = 5)

var cac_tram: Array = []        # các TramBuoc, sắp theo thu_tu

# --- Chỉ dùng trên SERVER: tiến độ riêng của từng người chơi ---
var _tien_do: Dictionary = {}   # peer id -> bước hiện tại của người đó (0 = bước 1)
var _dang_nau: Dictionary = {}  # peer id -> bước người đó đang mở minigame

# --- Trên mọi máy: tiến độ của người chơi Ở MÁY NÀY (server gửi riêng về) ---
var buoc_hien_tai: int = 0

# --- Chỉ dùng trên máy đang mở minigame ---
var _lop_ui: CanvasLayer
var _minigame: Control
var _dang_cho_server := false
var _nguoi_choi: Node


func _ready() -> void:
	add_to_group(NHOM_TRAM)
	for tram in find_children("*", "Area3D", true, false):
		if tram.has_method("la_tram_buoc"):
			cac_tram.append(tram)
	cac_tram.sort_custom(func(a, b): return a.thu_tu < b.thu_tu)
	if cac_tram.is_empty():
		push_warning("BepMon %s: không có TramBuoc nào bên trong" % mon)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	set_process(false)


# ================= TramBuoc gọi (máy của người chơi) =================
func goi_y_cho_tram(tram: Node, nguoi_choi: Node) -> String:
	var i := cac_tram.find(tram)
	if i == -1 or cac_tram.is_empty():
		return ""
	if i != buoc_hien_tai:
		return "%s - %s (bước %d/%d)\nBạn đang ở bước %d: %s" % [
			mon, tram.ten_buoc, i + 1, cac_tram.size(),
			buoc_hien_tai + 1, cac_tram[buoc_hien_tai].ten_buoc]
	if _la_buoc_cuoi(i) and nguoi_choi.get("mon_dang_cam") != "":
		return "Bước cuối: cần tay trống, bấm [Q] để bỏ món"
	return "[E] %s - %s" % [mon, tram.ten_buoc]


func xin_nau(tram: Node, nguoi_choi: Node) -> void:
	if _dang_cho_server or is_instance_valid(_minigame):
		return
	var i := cac_tram.find(tram)
	if i == -1 or i != buoc_hien_tai:
		return
	# Xong bước cuối món sẽ vào tay -> phải trống tay ngay từ đầu bước cuối
	if _la_buoc_cuoi(i) and nguoi_choi.get("mon_dang_cam") != "":
		nguoi_choi.hien_thong_bao("Tay đang cầm %s, bấm [Q] để bỏ trước" % nguoi_choi.get("mon_dang_cam"))
		return
	_nguoi_choi = nguoi_choi
	_dang_cho_server = true
	_xin_dung.rpc_id(1, i)


# ================= Server =================
@rpc("any_peer", "call_local", "reliable")
func _xin_dung(buoc: int) -> void:
	if not multiplayer.is_server():
		return
	var nguoi_gui := _nguoi_gui()
	var buoc_cua_nguoi: int = _tien_do.get(nguoi_gui, 0)
	if buoc != buoc_cua_nguoi:
		_dong_bo.rpc_id(nguoi_gui, buoc_cua_nguoi)  # máy đó bị lệch -> gửi lại tiến độ đúng
		_tra_loi_xin_dung.rpc_id(nguoi_gui, false, buoc, "Chưa tới bước này")
		return
	# Không khoá trạm: ai cũng được nấu, kể cả khi người khác đang nấu cùng trạm
	_dang_nau[nguoi_gui] = buoc
	_tra_loi_xin_dung.rpc_id(nguoi_gui, true, buoc, "")


# thanh_cong: kết quả minigame. huy = true khi bấm ESC thoát giữa chừng.
@rpc("any_peer", "call_local", "reliable")
func _bao_ket_qua(thanh_cong: bool, huy: bool) -> void:
	if not multiplayer.is_server():
		return
	var nguoi_gui := _nguoi_gui()
	if not _dang_nau.has(nguoi_gui):
		return  # không mở minigame qua server, hoặc ván đã bị reset giữa chừng
	var buoc: int = _dang_nau[nguoi_gui]
	_dang_nau.erase(nguoi_gui)
	if buoc != _tien_do.get(nguoi_gui, 0):
		return
	if thanh_cong and not huy:
		buoc += 1
		if buoc >= cac_tram.size():
			buoc = 0
			_nhan_mon.rpc_id(nguoi_gui, mon)
		_tien_do[nguoi_gui] = buoc
	_dong_bo.rpc_id(nguoi_gui, _tien_do.get(nguoi_gui, 0))


# GameManager gọi khi bắt đầu / chơi lại ván: mọi người về bước 1
func server_reset() -> void:
	if not multiplayer.is_server():
		return
	_tien_do.clear()
	_dang_nau.clear()
	_dong_bo.rpc(0)


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server():
		_tien_do.erase(id)
		_dang_nau.erase(id)


func _nguoi_gui() -> int:
	var id := multiplayer.get_remote_sender_id()
	return 1 if id == 0 else id  # host tự gọi trực tiếp


# ================= Server -> máy khách =================
# Gửi riêng cho từng người (rpc_id), riêng server_reset gửi cho tất cả
@rpc("authority", "call_local", "reliable")
func _dong_bo(buoc: int) -> void:
	buoc_hien_tai = buoc


@rpc("authority", "call_local", "reliable")
func _tra_loi_xin_dung(dong_y: bool, buoc: int, ly_do: String) -> void:
	_dang_cho_server = false
	if not is_instance_valid(_nguoi_choi):
		return
	if not dong_y:
		_nguoi_choi.hien_thong_bao(ly_do)
		return
	_mo_minigame(buoc)


@rpc("authority", "call_local", "reliable")
func _nhan_mon(ten_mon: String) -> void:
	var nguoi_choi := get_tree().get_first_node_in_group(NHOM_NGUOI_CHOI_LOCAL)
	if nguoi_choi == null:
		return
	if nguoi_choi.cam_mon(ten_mon):
		nguoi_choi.hien_thong_bao("Đã nấu xong %s! Mang ra cho khách" % ten_mon, 2.5)
	else:
		nguoi_choi.hien_thong_bao("Tay đang cầm món khác, %s bị bỏ" % ten_mon, 2.5)


# ================= Mở / đóng minigame (máy của người chơi) =================
func _mo_minigame(buoc: int) -> void:
	var scene: PackedScene = cac_tram[buoc].minigame if buoc < cac_tram.size() else null
	if scene == null:
		push_warning("BepMon %s: bước %d chưa gán minigame" % [mon, buoc + 1])
		_bao_ket_qua.rpc_id(1, false, true)
		return
	_lop_ui = CanvasLayer.new()
	_lop_ui.layer = lop_giao_dien
	add_child(_lop_ui)
	_minigame = scene.instantiate()
	_lop_ui.add_child(_minigame)
	_minigame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_minigame.connect("cooking_finished", _on_cooking_finished, CONNECT_ONE_SHOT)

	# Đứng yên, hiện chuột để bấm nút trong minigame
	if is_instance_valid(_nguoi_choi):
		_nguoi_choi.set("dang_choi", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_process(true)


func _on_cooking_finished(thanh_cong: bool) -> void:
	await get_tree().create_timer(thoi_gian_xem_ket_qua).timeout
	if not is_instance_valid(_minigame):
		return  # đã bị đóng (ESC / hết ván / rời phòng)
	_dong_minigame()
	_bao_ket_qua.rpc_id(1, thanh_cong, false)
	if is_instance_valid(_nguoi_choi) and not thanh_cong:
		_nguoi_choi.hien_thong_bao("Chưa đạt, bấm [E] để làm lại bước này")


# ESC khi đang mở minigame = thoát (chạy trước menu tạm dừng nên menu không mở)
func _input(event: InputEvent) -> void:
	if not is_instance_valid(_minigame):
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_dong_minigame()
		_bao_ket_qua.rpc_id(1, false, true)


func _process(_delta: float) -> void:
	# Hết ván / rời phòng khi đang mở minigame -> đóng luôn, không trả lại quyền điều khiển
	var gm := get_tree().current_scene.get_node_or_null("GameManager")
	if gm and not gm.get("dang_choi") and is_instance_valid(_minigame):
		_dong_minigame(false)


func _dong_minigame(tra_dieu_khien: bool = true) -> void:
	set_process(false)
	if is_instance_valid(_lop_ui):
		_lop_ui.queue_free()
	_lop_ui = null
	_minigame = null
	if tra_dieu_khien and is_instance_valid(_nguoi_choi):
		_nguoi_choi.bat_dau_choi()  # đi lại được + khoá chuột


func _la_buoc_cuoi(i: int) -> bool:
	return i == cac_tram.size() - 1
