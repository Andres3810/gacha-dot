extends RefCounted


static func grouped(value: int) -> String:
	var digits := str(value)
	for i in range(digits.length() - 3, 1 if value < 0 else 0, -3):
		digits = digits.insert(i, ",")
	return digits
