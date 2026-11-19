extends Node

const PORT = 7777
const MAX_PLAYERS = 4
var player_scene = preload("res://player.tscn")
var peer = ENetMultiplayerPeer.new()
var ip_hien_tai: String = "127.0.0.1"

func _ready():
	$LobbyUI.hide()
	
	# 1. Nối tín hiệu từ MainMenu
	$MainMenu.host_requested.connect(host_game)
	$MainMenu.join_requested.connect(join_game)
	
	# 2. Nối tín hiệu từ LobbyUI
	$LobbyUI.start_requested.connect(start_game)
	$LobbyUI.leave_requested.connect(leave_game)
	
	# 3. Lắng nghe các sự kiện mạng
	multiplayer.peer_connected.connect(_on_player_connected)
	multiplayer.peer_disconnected.connect(_on_player_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.server_disconnected.connect(leave_game)
	
	$LobbyUI.mouse_filter = Control.MOUSE_FILTER_IGNORE

func host_game():
	var error = peer.create_server(PORT, MAX_PLAYERS)
	if error != OK:
		print("Lỗi tạo phòng: ", error)
		return
		
	multiplayer.multiplayer_peer = peer
	_add_player(1)
	
	$MainMenu.hide()
	$LobbyUI.show()
	$LobbyUI.set_host(true) # Mở khóa nút Bắt đầu cho chủ phòng
	$LobbyUI.set_room_ip("127.0.0.1")
	_cap_nhat_danh_sach_phong()

func join_game(ip: String):
	ip_hien_tai = ip
	var error = peer.create_client(ip, PORT)
	if error != OK:
		print("Lỗi kết nối: ", error)
		return

	multiplayer.multiplayer_peer = peer

func _on_connected_to_server():
	# Chạy trên máy khách ngay khi kết nối thành công vào phòng
	$MainMenu.hide()
	$LobbyUI.show()
	$LobbyUI.set_host(false) # Khóa nút Bắt đầu bên máy khách
	$LobbyUI.set_room_ip(ip_hien_tai)

func _on_player_connected(id):
	if multiplayer.is_server():
		_add_player(id)
		_cap_nhat_danh_sach_phong()

func _on_player_disconnected(id):
	if multiplayer.is_server():
		if $SpawnArea.has_node(str(id)):
			$SpawnArea.get_node(str(id)).queue_free()
		_cap_nhat_danh_sach_phong()

func _add_player(id):
	var player_instance = player_scene.instantiate()
	player_instance.name = str(id)
	
	var diem_tha_lobby = Vector3(0, 1.5, 0)
	var xec_dich = Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5))
	player_instance.position = diem_tha_lobby + xec_dich
	
	$SpawnArea.add_child(player_instance)

func _cap_nhat_danh_sach_phong():
	if not multiplayer.is_server():
		return
	var danh_sach: Array = []
	danh_sach.append({"name": "Đầu bếp 1 (Chủ phòng)", "is_host": true})
	
	var stt = 2
	for peer_id in multiplayer.get_peers():
		danh_sach.append({"name": "Đầu bếp " + str(stt), "is_host": false})
		stt += 1
		
	nhan_danh_sach_phong.rpc(danh_sach)

@rpc("authority", "call_local", "reliable")
func nhan_danh_sach_phong(danh_sach: Array):
	$LobbyUI.set_players(danh_sach)

func start_game():
	if multiplayer.is_server():
		var diem_roi = $Kitchen/SpawnPoint.global_position
		teleport_to_kitchen.rpc(diem_roi)

@rpc("authority", "call_local", "reliable")
func teleport_to_kitchen(target_position: Vector3):
	$LobbyUI.hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	
	var my_id = str(multiplayer.get_unique_id())
	if $SpawnArea.has_node(my_id):
		var my_character = $SpawnArea.get_node(my_id)
		var random_offset = Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
		my_character.global_position = target_position + random_offset

func leave_game():
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	peer = ENetMultiplayerPeer.new()
	
	for player in $SpawnArea.get_children():
		player.queue_free()
		
	$LobbyUI.hide()
	$MainMenu.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
