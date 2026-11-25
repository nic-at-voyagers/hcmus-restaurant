extends Area3D
# Một bước nấu, đặt ở vị trí riêng (nồi, rổ hành, thùng đá...). Phải nằm BÊN TRONG một node
# có bep_mon.gd (không cần là con trực tiếp). Người chơi nhìn vào + bấm E -> BepMon mở minigame.
#
# Khớp với player.gd: có tuong_tac(nguoi_choi) và lay_goi_y_tuong_tac(nguoi_choi),
# nằm trên layer vật lý lop_tuong_tac (mặc định 8) để RayCast của người chơi nhìn trúng.
# Thêm một CollisionShape3D làm con, bao trùm (to hơn) dụng cụ nấu.

@export var thu_tu: int = 1                     # bước thứ mấy của món (1, 2, 3...)
@export var ten_buoc: String = "Bước"           # tên hiển thị, ví dụ "Hứng hành"
@export var minigame: PackedScene               # ví dụ res://ui/pho_onion_minigame.tscn
@export_range(1, 32) var lop_tuong_tac: int = 8 # phải trùng với player.gd / khach_npc.gd

var bep: Node   # node BepMon chứa trạm này


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(lop_tuong_tac, true)
	monitoring = false
	bep = _tim_bep()
	if bep == null:
		push_warning("TramBuoc %s: không nằm trong node nào có bep_mon.gd" % name)


func la_tram_buoc() -> bool:
	return true


func lay_goi_y_tuong_tac(nguoi_choi: Node) -> String:
	if bep == null:
		return ""
	return bep.goi_y_cho_tram(self, nguoi_choi)


func tuong_tac(nguoi_choi: Node) -> void:
	if bep:
		bep.xin_nau(self, nguoi_choi)


func _tim_bep() -> Node:
	var node := get_parent()
	while node:
		if node.has_method("xin_nau"):
			return node
		node = node.get_parent()
	return null
