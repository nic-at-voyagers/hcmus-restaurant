extends Control

signal start_requested
signal leave_requested

@onready var room_ip_label: Label = %RoomIPLabel
@onready var players_label: Label = %PlayersLabel
@onready var start_button: Button = %StartButton

var is_host: bool = false

func _ready() -> void:
	start_button.disabled = not is_host

func set_room_ip(ip: String) -> void:
	room_ip_label.text = "IP: " + ip

func set_player_count(count: int, max_players: int = 4) -> void:
	players_label.text = "Người chơi: %d/%d" % [count, max_players]

func set_host(value: bool) -> void:
	is_host = value
	if is_node_ready():
		start_button.disabled = not is_host

func _on_start_button_pressed() -> void:
	if not is_host:
		return
	print("Yêu cầu bắt đầu game")
	start_requested.emit()

func _on_leave_button_pressed() -> void:
	print("Yêu cầu rời phòng")
	leave_requested.emit()

# Chỉ cập nhật danh sách UI. Thành viên multiplayer truyền dữ liệu vào.
# Ví dụ: [{"name": "An", "is_host": true}, {"name": "Bình"}]
func set_players(players: Array) -> void:
	var rows := %PlayerList.get_children()
	for i in range(rows.size()):
		if i < players.size():
			rows[i].set_player(str(players[i].get("name", "")), bool(players[i].get("is_host", false)))
		else:
			rows[i].set_player("")
	set_player_count(mini(players.size(), 4))
