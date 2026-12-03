extends Node
# Spawn khách hàng (chỉ chạy trên SERVER).
# - Vào game: spawn 1 khách ngay lập tức.
# - Khoảng cách giữa các khách bắt đầu ở 45 giây và giảm đều xuống 20 giây sau 15 phút, sau đó giữ 20 giây.
# - Hết ghế trống (không còn Marker nào trong group ghe_ngoi chưa có người) thì bỏ qua lượt spawn đó.
# - Mỗi khách được chọn ngẫu nhiên 1 model (bộ quần áo) qua khach_npc.chon_model_ngau_nhien().
#
# Gắn vào một Node trong scene nhà hàng (ví dụ "KhachSpawner"), rồi gán các biến export trong Inspector.
# Bắt đầu: $KhachSpawner.bat_dau()   (gọi trong start_game() của script network, trên server)
# Dừng:    $KhachSpawner.dung()      (khi kết thúc game hoặc leave_game())

const NHOM_GHE := "ghe_ngoi"         # phải trùng với khach_npc.gd
const META_DANG_DUNG := "dang_dung"  # phải trùng với khach_npc.gd

@export var khach_scene: PackedScene                # res://khach_npc.tscn
@export var cac_diem_spawn: Array[Marker3D] = []     # DiemSpawn, DiemSpawn2... mỗi khách chọn ngẫu nhiên 1 điểm
@export var npc_container: Node3D                    # node chứa khách, là Spawn Path của MultiplayerSpawner
@export var order_board: Node                        # node OrderBoard (có server_them_order / server_xoa_order)

@export var khoang_dau: float = 45.0                 # giây giữa 2 khách lúc mới vào game
@export var khoang_cuoi: float = 20.0                # giây giữa 2 khách sau khi đã giảm hết
# Bật để tự spawn ngay khi chạy scene (dùng khi test bằng Run Current Scene). TẮT khi chơi thật,
# lúc đó start_game() của script network sẽ gọi bat_dau()
@export var tu_bat_dau: bool = false
@export var thoi_gian_giam: float = 900.0           # giảm đều trong 15 phút (900 giây)

var dang_chay: bool = false
var thoi_gian_da_troi: float = 0.0
var _dem_nguoc: float = 0.0
var _so_khach: int = 0


func _ready() -> void:
	set_process(false)
	if tu_bat_dau:
		bat_dau.call_deferred()  # đợi cả scene sẵn sàng (ghế, navmesh) rồi mới spawn


func bat_dau() -> void:
	if not multiplayer.is_server():
		return
	dung(true)
	_noi_tin_hieu_order_board()
	dang_chay = true
	thoi_gian_da_troi = 0.0
	_so_khach = 0
	_spawn_khach()                      # khách đầu tiên xuất hiện ngay
	_dem_nguoc = khoang_hien_tai()
	set_process(true)


func dung(xoa_khach: bool = false) -> void:
	dang_chay = false
	set_process(false)
	if xoa_khach and multiplayer.is_server() and is_instance_valid(npc_container):
		for khach in npc_container.get_children():
			khach.queue_free()


func _process(delta: float) -> void:
	if not dang_chay:
		return
	thoi_gian_da_troi += delta
	_dem_nguoc -= delta
	if _dem_nguoc <= 0.0:
		_spawn_khach()
		_dem_nguoc = khoang_hien_tai()  # tính theo thời điểm hiện tại, nên khoảng cách ngắn dần


# Khoảng cách giữa 2 khách tại thời điểm hiện tại (giảm tuyến tính từ khoang_dau về khoang_cuoi)
func khoang_hien_tai() -> float:
	var t := clampf(thoi_gian_da_troi / maxf(thoi_gian_giam, 0.001), 0.0, 1.0)
	return lerpf(khoang_dau, khoang_cuoi, t)


# Còn ít nhất một ghế chưa có khách chọn không? (dùng cùng group và meta với khach_npc.gd)
func con_ghe_trong() -> bool:
	for ghe in get_tree().get_nodes_in_group(NHOM_GHE):
		if not ghe.get_meta(META_DANG_DUNG, false):
			return true
	return false


func _spawn_khach() -> void:
	if khach_scene == null or cac_diem_spawn.is_empty() or npc_container == null:
		push_warning("KhachSpawner: chưa gán khach_scene, cac_diem_spawn hoặc npc_container")
		return

	# Hết ghế thì bỏ qua lượt spawn này (lượt kế tiếp vẫn tính theo khoảng cách hiện tại)
	if not con_ghe_trong():
		return

	var diem_spawn: Marker3D = cac_diem_spawn.pick_random()
	var npc := khach_scene.instantiate()
	_so_khach += 1
	npc.name = "Khach_%d" % _so_khach        # tên duy nhất, MultiplayerSpawner cần để đồng bộ
	# Đặt vị trí TRƯỚC khi add_child, để lúc MultiplayerSpawner gửi khách sang máy khách
	# thì vị trí đã đúng (tránh khách hiện ở gốc toạ độ 1 khung hình rồi mới nhảy tới cửa)
	npc.position = npc_container.to_local(diem_spawn.global_position)
	npc.rotation.y = diem_spawn.global_rotation.y - npc_container.global_rotation.y
	# Chọn ngẫu nhiên bộ quần áo TRƯỚC khi add_child: kieu_model được MultiplayerSynchronizer
	# gửi kèm lúc spawn, nên mọi máy đều thấy cùng một model cho khách này
	if npc.has_method("chon_model_ngau_nhien"):
		npc.chon_model_ngau_nhien()
	npc_container.add_child(npc, true)

	npc.da_goi_mon.connect(_on_khach_goi_mon)
	npc.da_nhan_mon.connect(_on_khach_nhan_mon)
	if npc.has_signal("het_han_order"):
		npc.connect("het_han_order", _on_het_han_order)


# Khách gọi món -> thêm thẻ lên order board ở mọi máy
func _on_khach_goi_mon(_npc: Node, order: Dictionary) -> void:
	if is_instance_valid(order_board):
		order_board.server_them_order(order)


# Giao đủ món hoặc giao sai đều hoàn tất order -> xoá thẻ khỏi order board
func _on_khach_nhan_mon(npc: Node, _dung_mon: bool) -> void:
	if is_instance_valid(order_board):
		order_board.server_xoa_order(npc.order_id)


# Khách chờ quá lâu (hết giờ) -> xoá thẻ khỏi order board. Điểm -50 do khach_npc.gd tự trừ.
func _on_het_han_order(id: int) -> void:
	if is_instance_valid(order_board):
		order_board.server_xoa_order(id)


# Nghe OrderBoard: đơn bị từ chối -> khách của đơn đó bỏ đi.
# Nối trong bat_dau() vì order_board được GameManager gán lúc chạy (sau _ready của spawner).
func _noi_tin_hieu_order_board() -> void:
	if not is_instance_valid(order_board) or not order_board.has_signal("order_bi_tu_choi"):
		return
	if not order_board.is_connected("order_bi_tu_choi", _on_order_bi_tu_choi):
		order_board.connect("order_bi_tu_choi", _on_order_bi_tu_choi)


func _on_order_bi_tu_choi(id: int) -> void:
	if not is_instance_valid(npc_container):
		return
	for khach in npc_container.get_children():
		if khach.get("order_id") == id and khach.has_method("server_bi_tu_choi"):
			khach.server_bi_tu_choi()
			return
