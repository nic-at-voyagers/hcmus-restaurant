extends Node
# Quản lý một ván chơi: đồng hồ 10 phút, kết thúc ván, chơi lại, menu tạm dừng.
# Gắn vào node "GameManager" (con của NetworkManager).
# - Đồng hồ chỉ đếm trên SERVER, mỗi giây gửi số giây còn lại cho mọi máy.
# - Menu tạm dừng KHÔNG dừng game (game mạng), chỉ nhả chuột và khoá di chuyển trên máy đó.
# - network_manager.gd gọi bat_dau_van() trong start_game() và dung_van() trong leave_game().

const GameplaySfx = preload("res://ui/gameplay_sfx.gd")
const NHOM_NGUOI_CHOI_LOCAL := "nguoi_choi_local"  # player.gd tự vào group này trên máy của mình

@export var thoi_gian_van: int = 600  # giây (10 phút)

@onready var network: Node = get_parent()
@onready var hud: CanvasLayer = $"../HUD"
@onready var order_board: Control = $"../OrderBoard"
@onready var pause_menu: Control = $"../Overlay/PauseMenu"
@onready var finish_game: Control = $"../Overlay/FinishGame"
@onready var khach_spawner: Node = $"../Kitchen/KhachSpawner"

var dang_choi := false          # có ở mọi máy: đang trong ván hay không
var giay_con_lai: int = 0       # server giữ số chuẩn, client nhận qua RPC
var _dem_giay: float = 0.0


func _ready() -> void:
	set_process(false)
	# Spawner nằm trong scene nhà hàng nên không gán được OrderBoard trong Inspector -> gán bằng code
	khach_spawner.order_board = order_board

	_an_giao_dien_van()
	# ESC chỉ mở menu tạm dừng khi đang trong ván (không mở ở menu chính / phòng chờ).
	# Gọi trễ: GameManager _ready trước PauseMenu, mà khi PauseMenu sẵn sàng Godot tự bật lại
	# _unhandled_key_input (script có hàm này) -> tắt ngay bây giờ sẽ bị ghi đè.
	pause_menu.set_process_unhandled_key_input.call_deferred(false)

	pause_menu.pause_state_changed.connect(_on_pause_state_changed)
	pause_menu.pause_state_changed.connect(hud._on_pause_menu_pause_state_changed)
	pause_menu.restart_requested.connect(_yeu_cau_choi_lai)
	pause_menu.main_menu_requested.connect(_ve_menu_chinh)
	finish_game.restart_requested.connect(_yeu_cau_choi_lai)
	finish_game.main_menu_requested.connect(_ve_menu_chinh)


# ---------------- Bắt đầu / kết thúc (server) ----------------
# network_manager.start_game() gọi, chỉ trên server. Gọi lại lần nữa = chơi lại từ đầu.
func bat_dau_van() -> void:
	if not multiplayer.is_server():
		return
	_xoa_het_order()
	order_board.next_order_number = 1
	get_tree().call_group("tram_nau", "server_reset")
	giay_con_lai = thoi_gian_van
	_dem_giay = 0.0
	_bat_dau_van_moi_may.rpc(thoi_gian_van)
	set_process(true)


func _process(delta: float) -> void:
	# Chỉ server chạy (set_process(true) chỉ được gọi trên server)
	if not dang_choi:
		return
	_dem_giay += delta
	while _dem_giay >= 1.0 and dang_choi:
		_dem_giay -= 1.0
		giay_con_lai = maxi(giay_con_lai - 1, 0)
		_cap_nhat_gio.rpc(giay_con_lai)
		if giay_con_lai <= 0:
			_het_gio()


func _het_gio() -> void:
	set_process(false)
	khach_spawner.dung(true)  # dừng spawn và xoá khách
	# Dừng sự kiện bất ngờ để popup không hiện trên màn hình tổng kết
	# (chơi lại thì network.start_game() gọi RandomEvents.bat_dau() như cũ)
	var su_kien := network.get_node_or_null("RandomEvents")
	if su_kien:
		su_kien.dung()
	_xoa_het_order()
	_ket_thuc_van.rpc(GameScore.total_score)


func _xoa_het_order() -> void:
	for id in order_board.orders.keys():
		order_board.server_xoa_order(id)


# ---------------- RPC server -> mọi máy ----------------
@rpc("authority", "call_local", "reliable")
func _bat_dau_van_moi_may(tong_giay: int) -> void:
	dang_choi = true
	GameScore.reset_score()
	finish_game.hide()
	pause_menu.hide()
	hud.show()
	hud.set_time(tong_giay)
	hud.set_crosshair_visible(true)
	order_board.show()
	pause_menu.set_process_unhandled_key_input(true)

	# Ván mới: bỏ món còn cầm từ ván trước
	var nguoi_choi := _nguoi_choi_local()
	if nguoi_choi and nguoi_choi.mon_dang_cam != "":
		nguoi_choi.bo_mon()


@rpc("authority", "call_local", "reliable")
func _cap_nhat_gio(giay: int) -> void:
	giay_con_lai = giay
	hud.set_time(giay)


@rpc("authority", "call_local", "reliable")
func _ket_thuc_van(diem_cuoi: int) -> void:
	dang_choi = false
	pause_menu.set_process_unhandled_key_input(false)
	pause_menu.hide()
	hud.hide()
	order_board.hide()
	finish_game.set_final_score(diem_cuoi)
	finish_game.show()

	var nguoi_choi := _nguoi_choi_local()
	if nguoi_choi:
		nguoi_choi.dang_choi = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameplaySfx.play_round_result(self, diem_cuoi > 0)


# ---------------- Chơi lại / về menu ----------------
func _yeu_cau_choi_lai() -> void:
	if multiplayer.is_server():
		network.start_game()
	else:
		_xin_choi_lai.rpc_id(1)


# Client bấm "Chơi lại" -> nhờ server bắt đầu lại cho cả phòng
@rpc("any_peer", "reliable")
func _xin_choi_lai() -> void:
	if multiplayer.is_server():
		network.start_game()


func _ve_menu_chinh() -> void:
	network.leave_game()  # leave_game() sẽ gọi dung_van()


# network_manager.leave_game() gọi trên máy rời phòng (kể cả khi bị mất kết nối)
func dung_van() -> void:
	set_process(false)
	dang_choi = false
	GameScore.reset_score()
	for id in order_board.orders.keys():
		order_board.dong_bo_xoa_order(id)  # gọi trực tiếp (không RPC) để xoá thẻ trên máy này
	pause_menu.set_process_unhandled_key_input(false)
	_an_giao_dien_van()


# ---------------- Menu tạm dừng ----------------
func _on_pause_state_changed(paused: bool) -> void:
	var nguoi_choi := _nguoi_choi_local()
	if nguoi_choi == null:
		return
	if paused:
		nguoi_choi.dang_choi = false   # đứng yên, không xoay camera (pause_menu đã nhả chuột)
	elif dang_choi:
		nguoi_choi.bat_dau_choi()      # đi lại được và khoá chuột lại


# ---------------- Tiện ích ----------------
func _an_giao_dien_van() -> void:
	hud.hide()
	order_board.hide()
	pause_menu.hide()
	finish_game.hide()


func _nguoi_choi_local() -> Node:
	return get_tree().get_first_node_in_group(NHOM_NGUOI_CHOI_LOCAL)
