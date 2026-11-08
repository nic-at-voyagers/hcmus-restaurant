extends Control

const PORT = 7777
var dang_trong_bep = false
const MAX_PLAYERS = 4
var player_scene = preload("res://player.tscn")

func _ready():
	mouse_filter = MOUSE_FILTER_IGNORE
	
	$MainMenu/VBoxContainer/HostButton.pressed.connect(host_game)
	$MainMenu/VBoxContainer/JoinButton.pressed.connect(_on_join_button_pressed)
	
	$StartGameButton.pressed.connect(_on_start_button_pressed)
	$StartGameButton.hide()
	
	multiplayer.peer_connected.connect(_on_player_connected)

func host_game():
	var peer = ENetMultiplayerPeer.new()
	peer.create_server(PORT, MAX_PLAYERS)
	multiplayer.multiplayer_peer = peer
	print("Đã tạo phòng! Bạn là Server (ID hệ thống luôn là: 1)")
	
	$StartGameButton.show()
	$MainMenu.hide()
	_add_player(1, dang_trong_bep)

func _on_join_button_pressed():
	var ip_go_vao = $MainMenu/VBoxContainer/IPInput.text
	
	if ip_go_vao == "":
		ip_go_vao = "127.0.0.1"
		
	join_game(ip_go_vao)

func join_game(ip_address: String = "127.0.0.1"):
	var peer = ENetMultiplayerPeer.new()
	peer.create_client(ip_address, PORT)
	multiplayer.multiplayer_peer = peer
	print("Đang kết nối vào bếp...")
	
	$MainMenu.hide()

func _on_player_connected(id):
	print("Tuyệt vời! Đầu bếp mang ID " + str(id) + " đã chính thức bước vào bếp!")
	
	if multiplayer.is_server():
		# Server trực tiếp truyền trạng thái dang_trong_bep hiện tại xuống cho người mới
		_add_player(id, dang_trong_bep)

func _add_player(id, trang_thai_hien_tai: bool):
	var player_instance = player_scene.instantiate()
	player_instance.name = str(id)
	
	$SpawnArea.add_child(player_instance)
	
	var diem_spawn
	# Dựa hoàn toàn vào trạng thái do Server truyền vào để quyết định điểm rơi
	if trang_thai_hien_tai == false:
		diem_spawn = $LobbySpawnPoint.global_position
	else:
		diem_spawn = $KitchenSpawnPoint.global_position
	
	var xec_dich_ngau_nhien = Vector3(randf_range(-1.0, 1.0), 0, randf_range(-1.0, 1.0))
	player_instance.global_position = diem_spawn + xec_dich_ngau_nhien

func _on_start_button_pressed():
	if multiplayer.is_server():
		dang_trong_bep = true
		var diem_roi = $KitchenSpawnPoint.global_position
		teleport_to_kitchen.rpc(diem_roi, dang_trong_bep)
		$StartGameButton.hide()

@rpc("authority", "call_local", "reliable")
func teleport_to_kitchen(target_position: Vector3, trang_thai_moi: bool):
	dang_trong_bep = trang_thai_moi
	
	var my_id = str(multiplayer.get_unique_id())
	
	if $SpawnArea.has_node(my_id):
		var my_character = $SpawnArea.get_node(my_id)
		var random_offset = Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
		
		my_character.global_position = target_position + random_offset
		print("Đã thả rơi đầu bếp xuống bếp an toàn!")
