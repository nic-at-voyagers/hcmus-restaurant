extends RefCounted

const ORDER_ACCEPTED := preload("res://ui/sound_effect/coKhach.wav")
const COOKING := preload("res://ui/sound_effect/nauAn.wav")
const WIN := preload("res://ui/sound_effect/ThangGame.wav")
const LOSS := preload("res://ui/sound_effect/thuaGame.wav")
const POINTS_GAINED := preload("res://ui/sound_effect/nhanTien.wav")
const POINTS_LOST := preload("res://ui/sound_effect/khachGianTruDiem.wav")


static func play(parent: Node, stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = &"SFX"
	parent.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
	return player


static func play_round_result(parent: Node, success: bool) -> void:
	play(parent, WIN if success else LOSS)


static func play_score_change(parent: Node, change: int) -> void:
	if change != 0:
		play(parent, POINTS_GAINED if change > 0 else POINTS_LOST)


static func play_order_accepted(parent: Node) -> void:
	play(parent, ORDER_ACCEPTED)
