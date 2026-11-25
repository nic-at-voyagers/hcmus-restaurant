@tool
extends Marker3D
# Điểm ngồi của một cái ghế cho khách (gắn vào Marker3D, thường dùng qua scene ghe.tscn).
# - Tự thêm vào group "ghe_ngoi" khi chạy game, không cần thêm group bằng tay.
# - Trong editor hiện mũi tên màu cam: đó là hướng NPC nhìn khi ngồi (hướng -Z), phải chỉ vào bàn.
# - Đặt Marker ở MẶT SÀN ngay chỗ ghế, vì animation ngồi tự hạ cơ thể xuống.

const NHOM_GHE := "ghe_ngoi"         # phải trùng với khach_npc.gd và khach_spawner.gd
const META_DANG_DUNG := "dang_dung"  # phải trùng với khach_npc.gd và khach_spawner.gd

# Nâng (+) hoặc hạ (-) vị trí ngồi, đơn vị mét. Chỉnh khi NPC ngồi bị lơ lửng hoặc lún vào ghế.
@export var do_cao_ngoi: float = 0.0


func _ready() -> void:
	if Engine.is_editor_hint():
		_ve_mui_ten_huong()
		return
	add_to_group(NHOM_GHE)
	set_meta(META_DANG_DUNG, false)


# Vị trí NPC sẽ được đặt vào khi ngồi (khach_npc.gd gọi hàm này)
func vi_tri_ngoi() -> Vector3:
	return global_position + Vector3.UP * do_cao_ngoi


func co_nguoi() -> bool:
	return get_meta(META_DANG_DUNG, false)


# Mũi tên chỉ hiện trong editor (không có owner nên không bị lưu vào scene, và không tồn tại khi chạy game)
func _ve_mui_ten_huong() -> void:
	if get_node_or_null("HuongNhin") != null:
		return

	var mau := StandardMaterial3D.new()
	mau.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mau.albedo_color = Color(1.0, 0.55, 0.1)
	mau.no_depth_test = true

	var than_mesh := BoxMesh.new()
	than_mesh.size = Vector3(0.06, 0.06, 0.5)
	than_mesh.material = mau
	var than := MeshInstance3D.new()
	than.name = "HuongNhin"
	than.mesh = than_mesh
	than.position = Vector3(0.0, 0.05, -0.25)
	add_child(than)

	var dau_mesh := BoxMesh.new()
	dau_mesh.size = Vector3(0.16, 0.16, 0.16)
	dau_mesh.material = mau
	var dau := MeshInstance3D.new()
	dau.mesh = dau_mesh
	dau.position = Vector3(0.0, 0.0, -0.25)  # đầu mũi tên nằm ở phía -Z
	than.add_child(dau)
