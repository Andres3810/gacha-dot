extends SceneTree

const Picker = preload("res://common/stage_picker.gd")
const Fixture = preload("res://tests/gdext_parity.gd")
const Navigation = preload("res://hub/navigation.gd")
const HASH := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
# spec/color-palettes.md: orden de botón de la UI, no la lista de admisión offline.
const PALETTE_HASH := "b6ac4ea4357186be4a005c265a3db176aac7724b051d0d12c00524f2b24a08df"
const REGISTER := Vector2(1067.8,65.65)
const GRID := Vector2i(271,103)
const CELL := Vector2i(18,20)
const BG_KEYS := ["pagerightbt","bgbt2","moverightbt","scaleupbt","tintupbt","bgcolorbt2","fgbt","closebt",
	"tintallcolorbt","tintallupbt","tintallcharbt","outlineallcharbt","tintallpetsbt","outlineallobjectsbt"]
const FG_KEYS := ["fgpagerightbt","fgbt1","fgtintupbt","fgtintcolorbt","closebt"]
const COLOR_KEYS := ["mainbt","subbt","outlinebt","extrabt","removebt","closebta"]

var bundle := Picker.Bundle.new()
var skin := Picker.UIClips.new()
var session: RefCounted
var palette := PackedStringArray()
var plane: Control
var under: Button
var modal: Picker
var registered: WeakRef
var folder := ""
var failures := 0
var changes := 0
var closes := 0
var under_clicks := 0
var gl := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok


func json(file: String, data: Dictionary) -> bool:
	var writer := FileAccess.open(folder.path_join(file), FileAccess.WRITE)
	return check(writer != null and writer.store_string(JSON.stringify(data, "", false, true)), "Escribir " + file)


func tree(file: String, id: int, timelines: Array) -> bool:
	return json(file, {"schemaVersion":2, "swfSha256":HASH, "rootSymbolId":id, "timelines":timelines})


static func put(depth: int, id: int, key: Variant, pos: Vector2, factor := Vector2.ONE) -> Dictionary:
	var p := Fixture.placed(depth, id, key)
	p.matrix.merge({"tx":pos.x, "ty":pos.y, "a":factor.x, "d":factor.y}, true)
	return p


static func cell(i: int) -> Vector2i:
	# Permutación coprima y fila desplazada: una cuadrícula deducida del ordinal no funciona.
	var k := (37*i + 19) % 336
	var row := floori(k / 21.0)
	return Vector2i(k % 21, row) * CELL + Vector2i(row % 2 * 3, 0)


static func key_at(keys: Array, key: String, y: int) -> Vector2:
	return Vector2(40 + 55 * keys.find(key), y)


static func controls(rows: Array, keys: Array, y: int, origin: Vector2) -> void:
	for key: String in keys:
		rows.append(put(10 + rows.size(), 4277, key, key_at(keys,key,y)-origin, Vector2(3,2)))


func fixture() -> bool:
	var qa := OS.get_environment("STAGE_PICKER_QA_ROOT")
	if qa.is_empty(): qa = OS.get_user_data_dir()
	if not check(qa.is_absolute_path() and DirAccess.dir_exists_absolute(qa), "Se requiere una carpeta temporal de QA existente"): return false
	var unique := qa.path_join("stage-picker-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	if not check(DirAccess.make_dir_absolute(unique) == OK, "Crear directorio exclusivo"): return false
	folder = unique
	var assets := {}
	var atlas := Image.create_empty(21*CELL.x+3,16*CELL.y,false,Image.FORMAT_RGBA8)
	for i in 336: atlas.fill_rect(Rect2i(cell(i),Vector2i(16,16)), Color(palette[i]))
	for id in [70,71,72,73,74,28298]:
		var image := atlas if id == 74 else Image.create_empty(8,8,false,Image.FORMAT_RGBA8)
		if id != 74: image.fill({70:Color.TRANSPARENT,71:Color.RED,72:Color.BLUE,73:Color.MAGENTA,28298:Color(1,1,1,2.0/255)}[id])
		var file := "%d.png" % id
		if not check(image.save_png(folder.path_join(file)) == OK, "Crear " + file): return false
		assets[str(id)] = {"type":"shape", "png":file, "offset_x":-4 if id == 70 else 0, "offset_y":-4 if id == 70 else 0,
			"width":image.get_width(), "height":image.get_height()}
	if not json("leaves.json", {"schemaVersion":1,"swfSha256":HASH,"assets":assets,"unsupported":{}}): return false
	var hit := Fixture.timeline(4277, [[Fixture.placed(1,70)]])
	var bg := [put(1,28247,"overpic",Vector2(150,140)-REGISTER)]
	var fg := [put(1,28301,"fg1",Vector2(150,220)-REGISTER)]
	controls(bg,BG_KEYS,60,REGISTER)
	controls(fg,FG_KEYS,115,REGISTER)
	var red := [Fixture.placed(1,71)]
	var blue := [Fixture.placed(1,72)]
	var bank := []; bank.resize(21); bank.fill(red); bank[20] = blue
	var mask := Fixture.placed(1,28298); mask.clipDepth = 2
	if not tree("picker.json",28303,[Fixture.timeline(28303,[[],bg,fg]),hit,Fixture.timeline(28247,[red,blue]),
		Fixture.timeline(28301,[[mask,Fixture.placed(2,25648,"fgx")],red]),Fixture.timeline(25648,bank)]): return false
	var wheel := [put(1,74,null,GRID)]
	var markers := []
	for i in 336:
		var pos := GRID + cell(i)
		wheel.append(put(i+2,4277,"colorbt%d"%(i+1),pos+Vector2i(8,8),Vector2(2,2)))
		markers.append([put(1,73,null,pos,Vector2(0.5,0.5))])
	markers.append([])
	wheel.append(Fixture.placed(340,28330,"coloron"))
	controls(wheel,COLOR_KEYS,30,Vector2.ZERO)
	if not tree("wheel.json",28343,[Fixture.timeline(28343,[[],wheel]),hit,Fixture.timeline(28330,markers)]): return false
	if not tree("base.json",24708,[Fixture.timeline(24708,bank)]) or not tree("fg.json",25648,[Fixture.timeline(25648,bank)]): return false
	return json("bundle.json", {"schema_version":1,"source_swf_sha256":HASH,"scale":1,"modules":{
		"ui":{"leaf_assets":"leaves.json","timelines":{"palette":"wheel.json","background_picker":"picker.json"}},
		"backgrounds":{"leaf_assets":"leaves.json","timelines":{"base":"base.json","foreground":"fg.json"}}}})


func mount() -> void:
	modal = Picker.new()
	plane.add_child(modal)
	modal.changed.connect(func(): changes += 1)
	modal.closed.connect(on_close)


func on_close() -> void:
	closes += 1
	check(registered == null or registered.get_ref() == null, "closed emitida antes de liberar el DrawView")
	registered = null


func click(pos: Vector2) -> void:
	var point := plane.get_global_transform_with_canvas() * pos
	var motion := InputEventMouseMotion.new(); motion.position = point; motion.global_position = point
	root.push_input(motion,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point; event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT; event.pressed = down
		root.push_input(event,true)


func tap(keys: Array, key: String) -> void:
	click(key_at(keys,key,60 if keys == BG_KEYS else (115 if keys == FG_KEYS else 30)))


func screenshot() -> Image:
	for _i in 2: await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func pixel(image: Image, pos: Vector2) -> String:
	return image.get_pixelv(Vector2i(plane.get_global_transform_with_canvas() * pos)).to_html(false).to_upper()


func field(i: int) -> Variant:
	return session.call(&"get_field", 2, i).value


func exercise() -> void:
	if not check(session.call(&"set_active_slot",2).ok, "Elegir slot de prueba"): return
	var other: Dictionary = session.call(&"get_all_fields",0).fields
	skin.bind(bundle)
	mount(); modal.open_background(bundle,skin,session)
	if not check(modal.clips.views.has(modal.art), "28303 sin vista registrada"): return
	registered = weakref(modal.clips.views[modal.art])
	var first: WeakRef = weakref(modal)
	click(Vector2(890,480))
	tap(BG_KEYS,"pagerightbt"); tap(BG_KEYS,"bgbt2")
	check(session.call(&"get_scene_state").base_frame == 17 and field(240) == 17 and changes == 1, "Página 2, muestra 2: escena y ficha")
	if gl: check(pixel(await screenshot(),Vector2(154,144)) == "0000FF", "overpic no cambió de frame")
	var x: int = field(241); var sy: int = field(244); var tint: int = field(245)
	for key in ["moverightbt","scaleupbt","tintupbt"]: tap(BG_KEYS,key)
	check(field(241) == x+1 and field(244) == sy+1 and field(245) == tint+1, "Mover, escalar y teñir")
	tap(BG_KEYS,"tintallcolorbt"); click(GRID+cell(331)+Vector2i(8,8)); tap(COLOR_KEYS,"closebta")
	var outline: int = field(96)
	for key in ["tintallupbt","tintallcharbt","outlineallcharbt"]: tap(BG_KEYS,key)
	check(field(434) == "0x352E2B" and field(96) != outline, "Tinte y contorno del personaje")
	for key in ["tintallpetsbt","outlineallobjectsbt"]:
		var prev := changes
		tap(BG_KEYS,key)
		check(changes == prev and modal.notice.visible and ("pets" if "pets" in key else "objects") in modal.notice.text, "Aviso sin mutar: "+key)
	tap(BG_KEYS,"bgcolorbt2"); click(GRID+cell(264)+Vector2i(8,8)); tap(COLOR_KEYS,"closebta")
	check(field(442) == "0xB19A63" and modal.bg_page == 2 and closes == 0, "Volver a la página sin cerrar el selector")
	tap(BG_KEYS,"fgbt"); tap(FG_KEYS,"fgpagerightbt"); tap(FG_KEYS,"fgbt1"); tap(FG_KEYS,"fgtintupbt")
	check(field(246) == 21 and session.call(&"get_scene_state").foreground == 21 and int(field(247)) > 0, "Primera muestra de la segunda página de frente")
	if gl: check(pixel(await screenshot(),Vector2(154,224)) == "0000FF", "Frame y cobertura de máscara de la miniatura fgx")
	tap(FG_KEYS,"closebt")
	check(closes == 1 and under_clicks == 0 and not modal.visible and modal.is_queued_for_deletion(), "Cierre inmediato sin clics a través del plano: cierres=%d, clics=%d" % [closes,under_clicks])
	# A post-draw click can queue deletion after this frame's deletion flush.
	for i in 2:
		await process_frame
		if first.get_ref() == null: break
	check(first.get_ref() == null, "Liberar el modal al terminar el frame")

	mount(); modal.open_palette(bundle,skin,session,[298,301])
	if not check(modal.clips.views.has(modal.art), "28343 sin vista registrada"): return
	registered = weakref(modal.clips.views[modal.art])
	tap(COLOR_KEYS,"subbt")
	var before: Dictionary = session.call(&"get_all_fields",2).fields
	var count := changes
	if gl:
		var image := await screenshot()
		for i in 336:
			var actual := pixel(image, GRID+cell(i)+Vector2i(8,8))
			if not check(actual == palette[i], "Muestra %d: %s ≠ %s" % [i+1,actual,palette[i]]): break
	for i in 336:
		click(GRID+cell(i)+Vector2i(8,8))
		var expected := "0x"+palette[i]
		if not check(field(300) == expected and field(303) == expected and changes == count+i+1, "Receptor o canal equivocado en muestra %d" % (i+1)): break
		if i % 8 == 7: await process_frame
	before.eye1Rgb3 = "0x"+palette[335]; before.eye2Rgb3 = before.eye1Rgb3
	check(session.call(&"get_all_fields",2).fields == before, "No escribir otros canales de la ficha")
	click(Vector2(893,480)) # Fuera del último receptor, para no muestrear el foco del botón.
	if gl: check(pixel(await screenshot(), GRID+cell(335)+Vector2i(2,2)) == "FF00FF", "Indicador en el último RGB seleccionado")
	for key in ["removebt","extrabt"]:
		tap(COLOR_KEYS,key)
		check(modal.notice.visible and changes == count+336, "Operación no disponible: " + key)
	tap(COLOR_KEYS,"outlinebt"); click(GRID+cell(264)+Vector2i(8,8))
	check(field(299) == "0xB19A63" and field(302) == field(299) and field(300) == before.eye1Rgb3, "Contorno bilateral sin tocar el secundario")
	var second: WeakRef = weakref(modal)
	var esc := InputEventKey.new(); esc.keycode = KEY_ESCAPE; esc.pressed = true; root.push_input(esc,true)
	await process_frame
	check(second.get_ref() == null and closes == 2 and skin.bundle == bundle, "Escape libera la paleta, no la piel del padre")
	check(session.call(&"get_all_fields",0).fields == other, "El otro slot no cambia")


func fallback() -> void:
	var initial := closes
	for wheel in [false,true]:
		mount()
		var ref: WeakRef = weakref(modal)
		if wheel: modal.open_palette(Picker.Bundle.new(),skin,session,[279])
		else: modal.open_background(Picker.Bundle.new(),skin,session)
		await process_frame
		check(ref.get_ref() == null, "Sin arte o DLL no queda un modal invisible")
	check(closes == initial+2, "Cada apertura fallida emite closed una vez")
	var count := under_clicks
	click(Vector2(890,480))
	check(under_clicks == count+1, "Recuperar el control nativo tras el fallback")


func run() -> void:
	Navigation.load_native_if_present()
	gl = DisplayServer.get_name() != "headless"
	if gl: check(RenderingServer.get_current_rendering_method() == "gl_compatibility", "Se requiere OpenGL Compatibility para verificar píxeles")
	var start := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	root.size = Vector2i(1080,600)
	plane = Control.new(); root.add_child(plane)
	plane.size = Vector2(900,500); plane.position = Vector2(18,14); plane.scale = Vector2.ONE*1.125
	under = Button.new(); plane.add_child(under); under.size = plane.size; under.z_index = 100
	under.pressed.connect(func(): under_clicks += 1)
	var native := Navigation.can_use(&"CharaEngine") and Navigation.can_use(&"CharaEditorSession")
	var without := "--without-dll" in OS.get_cmdline_user_args()
	if check(native != without, "Ejecutar normalmente con DLL, o -- --without-dll en una copia sin ella") and native:
		session = ClassDB.instantiate(&"CharaEditorSession")
		palette = session.call(&"get_ui_palette").ui
		if check(palette.size() == 336 and "|".join(palette).sha256_text() == PALETTE_HASH, "Paleta canónica de 336 RGB") and fixture() and check(bundle.open(folder,session),bundle.error):
			await exercise()
	await fallback()
	plane.free(); skin.clear(); session = null; bundle = null
	await process_frame
	var end := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(start == 0 and end == 0, "Nodos huérfanos: %d → %d" % [start,end])
	if not folder.is_empty():
		for file in DirAccess.get_files_at(folder): check(DirAccess.remove_absolute(folder.path_join(file)) == OK, "Limpiar " + file)
		check(DirAccess.remove_absolute(folder) == OK, "Limpiar directorio sintético")
	print("stage_picker_gdext: %s, %s, %d fallo(s), %d → %d huérfanos" % ["OpenGL" if gl else "headless", "sin DLL" if without else "con DLL", failures,start,end])
	quit(1 if failures else 0)
