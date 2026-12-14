extends Control

const Clips = preload("res://common/ui_clips.gd")
const Bundle = preload("res://common/bundle.gd")
const Particles = preload("res://title/title_particles.gd")
const LAYERS := {
	"title_background":[390.05,253.85,65536], "title_beats":[446.9,249.75,65536],
	"title_logo":[294.25,93.0,51964], "title_caption":[451.25,447.6,65536],
	"title_brand":[7.05,484.3,31689], "title_prompt":[449.8,461.75,63586],
	"title_exit_fade":[-224.0,150.05,65536], "screen_fade":[-224.4,148.85,65536]}
var hosts := {}
var skin: Clips
var prompt_label: Label
var phase := 0
var particles: Particles


func reset(clips: Clips) -> bool:
	skin = clips
	for host: Control in hosts.values():
		if skin.views.has(host): skin.views.erase(host)
		skin.requests.erase(host)
		host.free()
	hosts.clear()
	if particles != null: particles.free(); particles = null
	prompt_label = null
	phase = 0
	if skin.bundle.audited_tree("screens","title_background",Bundle.SCREENS).is_empty(): return false
	for role: String in LAYERS:
		var spec: Array = LAYERS[role]
		var host := Control.new()
		host.mouse_filter = MOUSE_FILTER_IGNORE
		host.position = Vector2(spec[0],spec[1])
		host.scale = Vector2.ONE * (spec[2]/65536.0)
		if role == "title_beats":
			var basis := Vector2(68528,-14313)/65536.0
			host.rotation = basis.angle(); host.scale = Vector2.ONE * basis.length(); host.modulate.a = 141.0/256
		elif role == "title_brand": host.modulate.a = 172.0/256
		add_child(host)
		hosts[role] = host
		if role == "title_logo":
			var module: Dictionary = skin.bundle.modules.screens
			if int(module.get("leaf_roots",{}).get(role,0)) != 24426: continue
			var index: Bundle.DrawData = skin.bundle.indices[module.leaf_assets]
			if not index.textures.has("24426"):
				index.load_leaf(skin.bundle.folder.path_join(module.leaf_assets).get_base_dir(), "24426")
			if index.missing.has("24426"): return skin.fail(host,role,index.missing["24426"])
			var logo := Sprite2D.new(); logo.centered = false
			logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			logo.texture = index.textures["24426"]; logo.transform = index.leaf_transform("24426")
			var mat := CanvasItemMaterial.new(); mat.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
			logo.material = mat; host.add_child(logo)
		elif role in ["title_caption","title_brand"]: skin.screen_layer(host, role)
	var tree := skin.bundle.audited_tree("screens","title_particle",Bundle.SCREENS)
	if not tree.is_empty():
		var data := skin.compose("screens",tree,1,[])
		if not data.error.is_empty(): return skin.fail(self,"title_particle",data.error)
		if data.textures.has("4280"):
			particles = Particles.new(); add_child(particles); move_child(particles,1)
			var row: Dictionary = data.assets["4280"]
			particles.populate(data.textures["4280"],Rect2(row.offset_x,row.offset_y,row.width,row.height))
	return paint(0)


func paint(tick: int, exiting := 0) -> bool:
	if particles != null and tick > phase: particles.advance(tick-phase)
	phase = tick
	var bundle := skin.bundle
	var bg := bundle.audited_tree("screens","title_background",Bundle.SCREENS)
	var f := 1 + tick % int(bg.frames[bg.root])
	var overrides := []
	if f >= 86 and bg.frames.has(24461): overrides.append({"path":[2],"frame":1+(f-86)%29})
	# The first 85 snapshots of the audited background are identical.
	if not skin.screen_layer(hosts.title_background,"title_background",1 if bg.root == 24516 and f <= 85 and bg.frames[bg.root] == 132 else f,overrides): return false
	for role: String in ["title_beats", "title_prompt"]:
		var tree := bundle.audited_tree("screens",role,Bundle.SCREENS)
		if tree.is_empty(): continue
		var child := 24517 if role == "title_beats" else 24526
		var selections := []
		for p: Dictionary in Bundle.placements(tree,tree.root):
			if int(p.symbolId) == child and tree.frames.has(child): selections.append({"path":[int(p.depth)],"frame":1 + tick % int(tree.frames[child])})
		if not skin.screen_layer(hosts[role],role,1,selections): return false
	if skin.views.has(hosts.title_prompt):
		var translated := TranslationServer.get_locale() == "es"
		var view: Clips.DrawView = skin.views[hosts.title_prompt]
		for i in view.batch.items.size():
			if int(view.batch.items[i].symbol_id) == 24527 and view.sprites[i] != null: view.sprites[i].visible = not translated
		if translated and prompt_label == null:
			prompt_label = Label.new(); prompt_label.text = "Tap to start"
			prompt_label.position = Vector2(-146,-23); prompt_label.size = Vector2(292,46)
			prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			prompt_label.theme_type_variation = &"TitleLabel"; prompt_label.add_theme_font_size_override("font_size",25)
			Clips.caption(prompt_label,true); hosts.title_prompt.add_child(prompt_label)
		if prompt_label != null: prompt_label.visible = translated
	for role: String in ["screen_fade", "title_exit_fade"]:
		var tree := bundle.audited_tree("screens",role,Bundle.SCREENS)
		var state := tick+2 if role == "screen_fade" and tick < 6 and exiting == 0 else (exiting if role == "title_exit_fade" else 0)
		hosts[role].visible = state >= 2 and not tree.is_empty() and state <= tree.frames[tree.root]
		if hosts[role].visible and not skin.screen_layer(hosts[role],role,state): return false
	return true
