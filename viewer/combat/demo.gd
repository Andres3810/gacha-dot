extends RefCounted
## Datos sintéticos del visor; no son un catálogo ni una partida del original.

const BOSSES := {1: 36, 2: 72, 3: 108, 8: 35, 9: 71, 15: 253, 16: 254, 22: 258, 23: 259}
const STORY_EXAMPLE := {"level": 1, "xp": 10, "waves": [[1, 2, 3, 0, 0], [2, 3, 0, 0, 0]]}
const TEAM := [9, 12, 13, 14, 15]


static func tokens(count: int, value: String) -> PackedStringArray:
	var a := PackedStringArray()
	a.resize(count)
	a.fill(value)
	return a


static func image() -> Dictionary:
	var main := tokens(475, "0")
	main[13] = "649950"
	main[24] = "61"
	for i in 6: main[25 + i] = "1" if i < 3 else "11"
	main[31] = "3"
	for i in 3: main[32 + i] = "4"
	for i in range(166, 171): main[i] = "1"
	for i in range(401, 461): main[i] = "3"
	var copies := tokens(277, "-1")
	for i in TEAM.size():
		main[171 + i] = str(TEAM[i])
		copies[TEAM[i] - 1] = "0"
	copies[70] = "0" # Permite alternar la dificultad del jefe 9 sin ganar antes.
	var wallet := tokens(50, "0")
	wallet[0] = "99999999"
	return {"firsttime": 2, "mainstring": "|".join(main), "ostring": "|".join(wallet),
		"cstring": "|".join(copies), "xpstring": "|".join(tokens(277, "0")),
		"skstring": "|".join(tokens(277, "1")), "pastring": "|".join(tokens(277, "1")),
		"pstring": "|".join(tokens(150, "0"))}


static func units() -> Array:
	var rows := []
	for id in range(1, 278):
		var active := 21 if id == 12 else (11 if id == 13 else 1)
		rows.append({"id": id, "label": "Demo %d" % id, "element": 1, "active": active,
			"passive": 2, "hp": 2800, "atk": 40000, "def": 0})
	return rows


static func shadow(id: int) -> Dictionary:
	return {"name": "Demo card %d" % id, "element": 2 if id == 9 else 1, "portrait": BOSSES[id],
		"actions": [2, 1, 3 if id == 1 else 2, 1], "increase": [0, 0, 0, 0], "decrease": [0, 0, 0, 0]}


static func training(id: int) -> Dictionary:
	var grade := (id - 1) % 4 + 1 if id <= 12 else id
	var rows := {}
	for wave in range(1, 4):
		if (grade == 1 and wave == 1) or (grade in [3, 4] and wave >= 2):
			continue # El motor posee estas recetas, incluido el fallo 1065.
		var slots := []
		for i in range(1, 6): slots.append({"bank": "normal", "suffix": i})
		rows[wave] = [50, 49, 49, 49, 49] if id == 13 and wave == 3 else slots
	return rows
