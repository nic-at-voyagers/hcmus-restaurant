extends RefCounted
class_name OrderScore

static func calculate(time_left: float, correct_order: bool) -> int:
	if not correct_order or time_left <= 0.0:
		return -50

	if time_left > 20.0:
		return 100

	if time_left >= 10.0:
		return 70

	return 40
