extends Node

signal score_changed(new_score: int)

var total_score: int = 0
var completed_orders: Dictionary = {}

func add_score(amount: int) -> void:
	total_score += amount
	score_changed.emit(total_score)

func reset_score() -> void:
	total_score = 0
	completed_orders.clear()
	score_changed.emit(total_score)

func complete_order(
	order_id: String,
	time_left: float,
	correct_order: bool
) -> void:
	if completed_orders.has(order_id):
		return

	completed_orders[order_id] = true

	var points: int = OrderScore.calculate(
		time_left,
		correct_order
	)
	add_score(points)
