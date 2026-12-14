extends "res://tests/extra_slots_gdext.gd"

const Visuals = preload("res://customizer/item_visuals.gd")
const TextLeaf = preload("res://scripts/swf_text.gd")
const HAIR := 323
const LAST := HAIR+19
const ORANGE := Color("f76b17")
const MINT := Color("13e787")
const CYAN := Color("09b9ea")
const TIP := Color("f51173")
const PLUM := Color("b81bed")
const PINK := Color("ed176d")
const MODDIR := "user://mods/"
var mods: Node
var watches: Array[WeakRef] = []
var graphical := false
var previous := {}


func png(folder: String, path: String, color: Color, band := -1) -> void:
	var image := Image.create_empty(96,72,false,Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	image.fill_rect(Rect2i(2 if band<0 else band*32+2,2,92 if band<0 else 28,68),color)
	check(image.save_png(MODDIR+folder+"/"+path)==OK,"Write private PNG "+path)


func piece(id: String, cat: String, asset: String, override := false) -> Dictionary:
	var e := {"entry_id":id,"mode":"override" if override else "add","category":cat,"image":asset,"tintable":false}
	if override: e.target_id=1
	return e


func manifest(id: String, entries: Array, schema: Variant=1) -> void:
	var data := {"schema_version":schema,"id":id,"version":"1.2.3","author":"QA","name":id.capitalize(),"description":"Generated in this test only","entries":entries}
	check(Store.write_text(MODDIR+id+"/mod.json",JSON.stringify(data)).is_empty(),"Write private manifest "+id)


func fixtures() -> void:
	for id in ["alpha","beta","broken","corrupt","escape","absolute","wrong-type","trailing"]:
		check(DirAccess.make_dir_recursive_absolute(MODDIR+id)==OK,"Create marked test fixture "+id)
	png("alpha","solid.png",MINT); png("beta","solid.png",ORANGE); png("beta","object.png",PLUM)
	var image := Image.create_empty(1024,1024,false,Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(86,603,768,220),CYAN)
	image.fill_rect(Rect2i(86,439,162,164),TIP)
	check(image.save_png(MODDIR+"beta/hat.png")==OK,"Synthetic asymmetrical 1024px hat with off-centre padding")
	for i in 3: png("beta",["base.png","sub.png","outline.png"][i],Color.WHITE,i)
	var a := [piece("hair","front_hair","solid.png",true)]
	# Cross the original 17-page boundary, rather than merely selecting an unused last-page cell.
	for i in 18: a.append(piece("extra-%d"%i,"front_hair","solid.png"))
	a.append(piece("object","object","solid.png")); manifest("alpha",a)
	var layered := {"entry_id":"bands","mode":"add","category":"front_hair","layers":{"base":"base.png","sub":"sub.png","outline":"outline.png"},"tintable":true}
	var hat := piece("cap","hat","hat.png",true)
	manifest("beta",[piece("hair","front_hair","solid.png",true),layered,hat,piece("shirt","shirt","solid.png"),piece("object","object","object.png")])
	check(Store.write_text(MODDIR+"broken/mod.json","{broken").is_empty(),"Write malformed JSON")
	check(Store.write_text(MODDIR+"corrupt/bad.png","not a PNG").is_empty(),"Write malformed image")
	manifest("corrupt",[piece("bad","hat","bad.png")]); manifest("escape",[piece("escape","hat","../alpha/solid.png")])
	manifest("absolute",[piece("absolute","hat",ProjectSettings.globalize_path(MODDIR+"alpha/solid.png"))])
	png("wrong-type","solid.png",CYAN); manifest("wrong-type",[piece("wrong","hat","solid.png")],true)
	png("trailing","solid.png",CYAN); manifest("trailing",[piece("bad","hat","solid.png")])
	var path:=MODDIR+"trailing/mod.json"; var raw:=FileAccess.get_file_as_string(path)
	check(Store.write_text(path,raw.trim_suffix("}")+",}").is_empty(),"Generate trailing-comma wire JSON")


func neighbors() -> Dictionary:
	var out := {}
	for file in ["save_slots.dat","custom_media.json","studio_state.dat","profile_economy.json","audio_preferences.json","ui_preferences.json"]:
		out[file]=FileAccess.get_sha256("user://"+file) if FileAccess.file_exists("user://"+file) else "absent"
	return out


func seed_neighbors(home) -> void:
	check(home.economy.persist(home.economy.data).is_empty() and root.get_node("I18n").persist(true),"Seed independent wallet and UI preferences")
	check(Store.write_text(home.audio.prefs_path,JSON.stringify(home.audio.prefs)).is_empty() and home.audio.media.commit({},{}).is_empty(),"Seed independent audio and custom media preferences")
	var state:=preload("res://studio/studio_state.gd").new()
	check(state.bind(home.session,home.bundle).is_empty() and state.save_memory(1).is_empty(),"Seed separate Studio scene and memory")


func find_row(id: String) -> Dictionary:
	for r: Dictionary in mods.rows():
		if r.folder==id: return r
	return {}


func contract() -> void:
	check(mods.reload_mods().is_empty(),"Broken neighbors cannot defeat reload")
	check(mods.rows().size()==8,"Every discovered folder has a row")
	for id in ["broken","corrupt","escape","absolute","wrong-type","trailing"]:
		var row := find_row(id)
		check(not row.is_empty() and not str(row.get("error","")).is_empty() and not row.get("active",true) and not mods.set_active(id,true).is_empty(),"Invalid mod isolated: "+id)
	for id in ["alpha","beta"]:
		var row := find_row(id)
		check(row.get("author")=="QA" and row.get("version")=="1.2.3" and row.get("error")=="" and row.get("count")== (20 if id=="alpha" else 5),"Metadata for "+id)
	check(mods.effective_max("front_hair",HAIR)==HAIR and mods.entry("front_hair",1).is_empty(),"New folders do not activate themselves")
	var raw:=piece("raw","hat","hat.png"); raw.fit="raw"
	var raw_entry: Dictionary=mods._parse_entry(raw,"qa","beta",{})
	check(raw_entry.get("fit_size")==Vector2i.ZERO and raw_entry.crops.is_empty() and raw_entry.scale==1.0,"Raw keeps original canvas and density")
	raw.fit="fill"; check(mods._parse_entry(raw,"qa","beta",{}).has("error"),"Unknown fit must not silently fall back")


func activate() -> void:
	check(mods.set_active("alpha",true).is_empty() and mods.set_active("beta",true).is_empty(),"Enable both valid mods")
	check(mods.entry("front_hair",1).get("ref")=="beta:hair" and mods.entry("front_hair",LAST).get("ref")=="beta:bands","Later override wins and later additive IDs follow earlier mods")
	check(mods.effective_max("front_hair",HAIR)==LAST and mods.effective_max("object",386)==388 and mods.effective_max("shirt",97)==98,"Category-specific maxima")
	check(mods.texture("beta:cap/image").get_size()==Vector2(768,384),"Auto removes transparent padding, not visible pixels")
	for channel in ["base","sub","outline"]:
		check(mods.texture("beta:bands/"+channel).get_size()==Vector2(92,68),"Every tint channel preserves the common registration: "+channel)


func texture_witness() -> WeakRef:
	var a: Texture2D=mods.texture("beta:hair/image")
	if not check(a!=null,"Resolve active mod texture"): return null
	check(a==mods.texture("beta:hair/image") and a.get_image().get_pixel(30,33)==ORANGE,"Actual decoded PNG cached by resource identity")
	return weakref(a)


func equip(g: RefCounted, id: int, obj: int) -> void:
	check(g.set_fields(0,{0:"Persistent OC",22:id,38:1,284:"0xED176D"}).ok,"Equip synthetic hair and cap")
	var record := Entities.initial(false,1); record.modelo=obj; g.set_meta(Entities.META,{Entities.OBJECT:{1:record}})


func child_read(kind: String, saved_hash: String) -> void:
	var g:=session(); var store:=Store.new()
	if not check(mods.bind_native(g).is_empty() and store.restore(g).is_empty() and not store.protected_save,"Safe open: "+kind): return
	var id: int=g.get_field(0,22).value; var obj: int=g.get_meta(Entities.META)[Entities.OBJECT][1].modelo
	var reserve: int=g.get_reserve_fields(7).fields.frontHairId
	if kind=="reader":
		check(id==HAIR+1 and reserve==id and mods.entry("front_hair",id).get("ref")=="beta:bands" and obj==387 and mods.entry("object",obj).get("ref")=="beta:object","Reordered active, reserve and object follow B, not old numeric ID")
	else: check(id==0 and reserve==0 and obj==1,"Unavailable B becomes safe vanilla hair and object")
	check(g.get_adjustment(0,149).value==Vector2i(-17,1) and g.get_adjustment(0,150).value==Vector2i(40,2),"Local adjust survived independent process and catalog changes")
	check(g.get_field(0,0).value=="Persistent OC" and g.get_reserve_fields(7).fields.displayName=="Reserve OC" and FileAccess.get_sha256(store.save_path)==saved_hash,"No collateral edits or implicit overwrite on open")
	print("MODS_READ ",kind," failures=",failures)


func reopen_child(kind: String, hash_value: String) -> void:
	var cmd := PackedStringArray(["--headless","--audio-driver","Dummy","--path",ProjectSettings.globalize_path("res://"),"--script",get_script().resource_path,"--",kind,hash_value])
	var log := []; var rc:=preload("res://tests/mods_process.gd").execute(cmd,log,true)
	check(rc==0 and ("MODS_READ "+kind+" failures=0") in str(log),"Independent private reopen: "+str(log))


func persistence() -> void:
	activate(); var g:=session(); var store:=Store.new()
	if not check(mods.bind_native(g).is_empty() and store.restore(g).is_empty(),"Bind native session before editing"): return
	var legacy: String=g.export_offline_code(0).code
	check(g.import_offline_code(1,legacy,"full",1).ok and g.export_offline_code(1).code==legacy,"Unmodified offline codes are byte-identical")
	equip(g,LAST,388); check(g.set_fields(1,{0:"Reserve OC",22:LAST}).ok and g.swap_reserve(1,7).ok,"Equip and store actor in reserve")
	var offline: Dictionary=g.export_offline_code(0); check(not offline.ok and not str(offline.get("error","")).is_empty() and not offline.has("code"),"Non-portable additive item is explicitly rejected, never mistaken for vanilla")
	check(g.set_adjustments(0,{149:Vector2i(-17,1),150:Vector2i(40,2)}).ok,"Save local adjustments beside the catalog references")
	if not check(store.save(g,true).is_empty(),"Persist active, reserve and inventory"): return
	var hash_value:=FileAccess.get_sha256(store.save_path); var text:=FileAccess.get_file_as_string(store.save_path)
	check(text.contains("beta:bands") and text.contains("beta:object"),"Save contains both kinds of stable references")
	var refs_texture:=texture_witness(); check(mods.move_mod("beta",-1).is_empty(),"Reorder beta")
	check(mods.entry("front_hair",1).get("ref")=="alpha:hair" and g.get_field(0,22).value==HAIR+1,"Live reorder preserves selection, changes override")
	check(hash_value==FileAccess.get_sha256(store.save_path),"Reorder only persists mod settings")
	reopen_child("reader",hash_value)
	check(mods.set_active("beta",false).is_empty() and g.get_field(0,22).value==0 and mods.texture("beta:hair/image")==null,"Live disable and texture fallback")
	check(refs_texture!=null and refs_texture.get_ref()==null,"No retained texture after reload/disable")
	reopen_child("fallback-reader",hash_value)
	check(hash_value==FileAccess.get_sha256(store.save_path),"Disable does not rewrite the OC")


func shot(label: String) -> void:
	if mode!="visual": return
	var im:=root.get_texture().get_image()
	check(im!=null and im.get_size()==root.size and im.save_png(base.path_join("cap/"+label+".png"))==OK,"Physical framebuffer capture "+label)


func chrome(ui: Control, label: String) -> void:
	var observed:={}; Chrome.inspect_node(ui,ui,label,observed)
	check(observed.is_empty() and Chrome.check_visible(ui),label+" chrome/tooltip: "+str(observed))


func row_button(page, id: String) -> Button:
	var i:=0
	for row: Dictionary in mods.rows():
		if row.id==id: return page.buttons.get("Row%d"%i)
		i+=1
	return null


func manager_ui(home) -> void:
	home.open_options(); await settle()
	if home.stage.nominal: click(home.get_node("%OptionsPanel/Art").hits.Advanced)
	else: home.get_node("%Advanced").pressed.emit()
	await settle()
	if not check(home.advanced!=null and home.advanced.buttons.has("Mods"),"Advanced exposes Mods"): return
	click(home.advanced.buttons.Mods); await settle()
	var page=home.get("mods_page"); if not check(is_instance_valid(page),"Physical Mods entry"): return
	watches.append(weakref(page)); click(page.buttons.Reload); await settle()
	check(mods.rows().size()==8,"Physical Reload discovered newly generated folders"); contract()
	check(page.buttons.Reload.accessibility_name==("Recargar mods" if language=="es" else "Reload mods"),"Localized Reload caption")
	if home.stage.nominal: chrome(home,"Mods manager")
	for id in ["alpha","beta"]:
		click(row_button(page,id)); await settle(); click(page.buttons.Toggle); await settle()
		check(find_row(id).get("active")==true,"Physical toggle "+id)
	click(row_button(page,"beta")); await settle(); click(page.buttons.Up); await settle()
	check(mods.entry("front_hair",1).get("ref")=="alpha:hair","Priority up takes effect without restarting")
	click(row_button(page,"beta")); await settle(); click(page.buttons.Down); await settle()
	check(mods.entry("front_hair",1).get("ref")=="beta:hair","Priority down takes effect without restarting")
	click(row_button(page,"alpha")); await settle(); click(page.buttons.Toggle); await settle()
	check(mods.effective_max("front_hair",HAIR)==HAIR+1,"Disabled mod leaves the live range")
	click(page.buttons.Toggle); await settle(); check(mods.effective_max("front_hair",HAIR)==LAST,"Re-enable restores range")
	shot("manager"); click(page.buttons.Close); await settle()


func near_color(value: Color, expected: Color) -> bool:
	return maxi(absi(value.r8-expected.r8),maxi(absi(value.g8-expected.g8),absi(value.b8-expected.b8)))<=8


func count_ink(im: Image, rect: Rect2i, color: Color, uncovered: Image=null) -> int:
	var count:=0; var area:=rect.intersection(Rect2i(Vector2i.ZERO,im.get_size()))
	for y in range(area.position.y,area.end.y,2):
		for x in range(area.position.x,area.end.x,2):
			if near_color(im.get_pixel(x,y),color) and (not uncovered or not near_color(uncovered.get_pixel(x,y),color)): count+=1
	return count


func ink(node: CanvasItem, colors: Array, label: String) -> void:
	if not graphical: return
	await settle(); var before:=root.get_texture().get_image(); node.hide(); await settle(); var bare:=root.get_texture().get_image()
	for c: Color in colors:
		var n:=count_ink(before,Rect2i(Vector2i.ZERO,root.size),c,bare); check(n>=8,"%s: expected visible %s ink, observed %d samples"%[label,c.to_html(),n])
	node.show(); await settle()


func button_ink(b: Button, color: Color, label: String) -> void:
	if graphical:
		var box: Rect2 = b.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,b.size)
		check(count_ink(root.get_texture().get_image(),Rect2i(box),color)>=3,label+": no synthetic thumbnail in target cell")


func pigment(image: Image, color: Color) -> Rect2i:
	var lo := image.get_size(); var hi := Vector2i(-1,-1)
	var bytes := image.get_data(); var stride := image.get_width()
	var channels := 4 if image.get_format()==Image.FORMAT_RGBA8 else 3
	for y in image.get_height():
		for x in stride:
			var at := (y*stride+x)*channels
			if absi(bytes[at]-color.r8)>2 or absi(bytes[at+1]-color.g8)>2 or absi(bytes[at+2]-color.b8)>2: continue
			lo=lo.min(Vector2i(x,y)); hi=hi.max(Vector2i(x,y))
	return Rect2i(lo,hi-lo+Vector2i.ONE) if hi.x>=0 else Rect2i()


func framed_hat(ui) -> Array[Rect2i]:
	var image: Image = ui.stage.views[1].view.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	return [pigment(image,CYAN),pigment(image,TIP)]


func portrait_bar(view, description: String) -> void:
	check(not view.batch.items.any(func(cmd): return cmd.has("mod_resource")),description+": authored portrait without equipment overlays")
	if graphical:
		var image: Image = view.view.get_texture().get_image(); image.convert(Image.FORMAT_RGBA8)
		check(not pigment(image,TIP).has_area() and not pigment(image,CYAN).has_area(),description+": zero mod pixels anywhere in the framebuffer")


func hat_adjust(ui) -> void:
	var p=ui.panel_controls; ui.panel_go(69); await settle(); click(p.layer.get_node("adjbta1"))
	await settle()
	if not check(p.section==73 and p.adjust_fields()[2]==149,"Actual Adjust Hat page"): return
	click(p.layer.get_node("adjresetbt2")); await settle(); chrome(ui,"Adjust Hat")
	var original: Array[Rect2i] = []; var flipped: Array[Rect2i] = []
	if graphical:
		original=framed_hat(ui)
		var head: Rect2i = original[0].merge(original[1]); var actor: Rect2i = ui.stage.views[1].view.get_texture().get_image().get_used_rect()
		check(original[0].has_area() and original[1].has_area() and head.size.x>actor.size.x*0.12 and head.size.x<=actor.size.x*1.05 and head.size.y<actor.size.y*0.35,"1024px hat vs actor frame: %s / %s"%[head,actor])
	shot("adjust-hat")
	click(p.layer.get_node("FlipX")); await settle()
	check(p.layer.get_node("FlipX").button_pressed and p.layer.get_node("FlipX").accessibility_name==("Invertir X" if language=="es" else "Flip X"),"Visible localized horizontal toggle")
	if graphical:
		flipped=framed_hat(ui)
		check((original[1].get_center().x-original[0].get_center().x)*(flipped[1].get_center().x-flipped[0].get_center().x)<0,"X flip reverses contrasting hat tip")
	shot("adjust-flip-x"); click(p.layer.get_node("FlipY")); await settle()
	if graphical:
		var both:=framed_hat(ui)
		check((flipped[1].get_center().y-flipped[0].get_center().y)*(both[1].get_center().y-both[0].get_center().y)<0,"Y flip reverses contrasting hat tip")
	click(p.layer.get_node("FlipY")); await settle()
	for i in 12: click(p.layer.get_node("adjleftscalexbt2")); await process_frame
	await settle(); check(ui.session.get_adjustment(ui.active,149).value==Vector2i(-12,1),"Clicks cross the lower vanilla boundary without wrapping")
	if graphical: check(framed_hat(ui)[0].size.x < original[0].size.x*0.65,"Actual reduced hat footprint")
	shot("adjust-small")
	click(p.layer.get_node("adjresetbt2")); await settle()
	for i in 12: click(p.layer.get_node("adjrightscalexbt2")); await process_frame
	await settle(); check(ui.session.get_adjustment(ui.active,149).value==Vector2i(12,0),"Clicks cross the upper vanilla boundary")
	click(p.layer.get_node("adjresetbt2")); await settle()
	check(not p.layer.get_node("FlipX").button_pressed and not p.layer.get_node("FlipY").button_pressed and ui.session.get_adjustment(ui.active,149).value==Vector2i.ZERO,"Reset restores original registration and state")
	if graphical: check(framed_hat(ui)==original,"Neutral framebuffer restored after Reset")
	portrait_bar(ui.skin.views[ui.plane.hosts.editor_slot],"25842")
	click(p.layer.get_node("FlipX")); await settle()


func hair_counter(ui, id: int) -> void:
	var pos:=Visuals.locate(ui.panel_controls.tree,ui.panel_frame,"txt1.fronthairxx")
	var view=ui.skin.views[ui.plane.hosts.customizer]
	for leaf in view.sprites:
		if leaf is TextLeaf and leaf.row.id==pos.get("id") and Visuals.Bundle.placement_matrix(leaf.command).is_equal_approx(pos.xf):
			check(leaf.layout.get_child(0).text.ends_with("%d/%d"%[id,LAST]),"Visible hair counter: "+leaf.layout.get_child(0).text); return
	check(false,"Missing 28001 hair counter")


func gallery(ui) -> void:
	ui.pause_animation(true); ui.panel_go(11); await settle(); var p=ui.panel_controls; var picker=p.picker
	check(ui.panel_assign({22:1,38:1,284:"0xED176D"}),"Prepare real preview"); ui.panel_redraw(); await settle()
	click(p.layer.get_node("fronthairbt")); await settle()
	if not check(picker.maximum==LAST and picker.surface!=null,"Extended G2 gallery, no native dialog"): return
	var s=picker.surface; watches.append(weakref(s)); chrome(ui,"Override gallery")
	# The authored selection marker adds translucent ink. Measure the unselected thumbnail.
	click(s.buttons.itemx2); await settle(); button_ink(s.buttons.itemx1,ORANGE,"Override gallery"); click(s.buttons.itemx1); await settle()
	await ink(ui.stage.views[1],[ORANGE],"28001 override"); shot("gallery-override")
	click(s.buttons.leftbt); await settle(); check(picker.page==18 and s.buttons.itemx3.disabled,"Genuine extra page, beyond 17 vanilla pages")
	button_ink(s.buttons.itemx2,PINK,"Layered additive gallery"); click(s.buttons.itemx2); await settle()
	check(p.value(22)==LAST and s.buttons.itemx2.button_pressed,"Equip additive from the final page")
	chrome(ui,"Additive gallery"); shot("gallery-add"); click(s.buttons.closebt); await settle(); hair_counter(ui,LAST)
	await ink(ui.stage.views[1],[PINK,CYAN],"28001 additive and override")
	click(p.layer.get_node("fronthaircolorbt1")); await settle(); var palette=ui.modal
	if not check(palette!=null and palette.colors.size()==336,"Open 336-color palette"): return
	var picked:=0
	for i in palette.colors.size():
		var c:=Color(palette.colors[i]); var b: Button=palette.buttons.get("colorbt%d"%(i+1))
		if c.g>0.55 and c.r<0.4 and c.b<0.6 and b and not b.disabled: picked=i+1; click(b); break
	if not check(picked>0,"Reachable contrasting palette swatch"): return
	var painted:=Color(palette.colors[picked-1]); palette.close(); await settle()
	check(p.value(284)=="0x"+painted.to_html(false).to_upper(),"Palette applied to the expected RGB channel")
	await ink(ui.stage.views[1],[painted],"Actual palette recolor")
	check(ui.panel_assign({284:"0xED176D"}),"Restore reference pigment"); await hat_adjust(ui); ui.panel_go(103); await settle()
	p.selected_object=1; p.set_entity("modelo",388); await settle()
	check(p.entity().modelo==388,"Objects 103 equips additive model"); chrome(ui,"Objects 103"); shot("object")
	if graphical: check(count_ink(root.get_texture().get_image(),Rect2i(Vector2i.ZERO,root.size),PLUM)>10,"Object ink in Objects 103")


func tour_mods() -> void:
	var home=Home.instantiate(); root.add_child(home); current_scene=home
	if mode!="no-dll": home.select_folder(bundle_path,false); await settle()
	if not check(home.stage.nominal==(mode!="no-dll"),"Expected 612c presentation or safe no-DLL fallback"): return
	home.pause_animation(true)
	if mode!="no-dll": check(home.save(true).is_empty(),"Seed vanilla slot baseline"); seed_neighbors(home)
	previous=neighbors(); await manager_ui(home); check(neighbors()==previous,"Mod configuration touched neighboring saves")
	if failures or mode=="no-dll": return
	watches.append(weakref(home.session)); home.open_editor(home.CUSTOMIZER,2,"",11); await scene_changed
	var ui=current_scene; watches.append(weakref(ui)); await gallery(ui); if failures: return
	if mode=="bench": ui.panel_go(11); await settle(); await measure(ui,"28001")
	ui.panel_go(1); await scene_changed; home=current_scene; home.pause_animation(true); await settle()
	await ink(home.stage.views[1],[PINK,CYAN],"Home actor"); shot("home")
	check(home.session.get_adjustment(0,149).value==Vector2i(0,1),"Home keeps edited hat reflection")
	if graphical:
		var hat:=framed_hat(home); check(hat[1].get_center().x>hat[0].get_center().x,"Home renders reflected tip on the right")
	portrait_bar(home.skin.views[home.plane.hosts.slots],"25837 / 25831")
	portrait_bar(home.skin.views[home.plane.hosts.top_bar],"25447")
	portrait_bar(home.skin.views[home.plane.hosts.news_banner],"25546")
	var extra=await front(home)
	if extra:
		portrait_bar(extra.clips.views[extra.art],"Extra Slots 1"); shot("extra-1"); hit(extra,"pagebt"); await settle()
		portrait_bar(extra.clips.views[extra.art],"Extra Slots 2"); shot("extra-2"); hit(extra,"closebt"); await settle()
	home.get_node("%Scenery").pressed.emit(); await scene_changed; var studio=current_scene
	if not check(studio.operational,"Studio ready"): return
	watches.append(weakref(studio)); check(studio.state.set_entity("actor",1,{"on":true,"x":350,"y":370,"step":19}).is_empty(),"Place actor")
	check(studio.state.set_entity("object",1,{"on":true,"x":610,"y":350,"step":19}).is_empty(),"Place mod object")
	studio.paint(); await settle(); await ink(studio.stage.rows[0],[PINK,CYAN],"Studio actor"); await ink(studio.stage.rows[30],[PLUM],"Studio object"); shot("studio")
	portrait_bar(studio.plane.clips.views[studio.plane.hosts.actor_slots],"Studio actor slots")
	check(studio.stage.rows[0].actor.playback.get_adjustment(0,149).value==Vector2i(0,1),"Studio playback inherits piece reflection without mirroring other actors")
	if mode=="bench":
		for i in 10: check(studio.state.set_entity("actor",i+1,{"on":true,"x":95+i*50,"y":330}).is_empty(),"Benchmark actor")
		for i in 30: check(studio.state.set_entity("object",i+1,{"on":true,"x":80+i%10*66,"y":370+floori(i/10.0)*30}).is_empty(),"Benchmark object")
		studio.paint(); await measure(studio,"studio")


func run() -> void:
	if not check(isolated() and FileAccess.file_exists(base.path_join(".mods-qa")),"Use marked per-process QA profile"): quit(1); return
	var args:=OS.get_cmdline_user_args(); if args.is_empty(): quit(1); return
	mode=args[0]; mods=root.get_node_or_null("ViewerMods")
	if not check(mods!=null,"ViewerMods autoload missing"): quit(1); return
	Nav.load_native_if_present(); set_meta(Nav.FROM_MENU,true); var initial:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	if mode in ["reader","fallback-reader"]: child_read(mode,args[1]); quit(int(failures>0)); return
	if not check(args.size()==4 and Nav.can_use(&"CharaEditorSession")== (mode!="no-dll"),"Expected QA arguments and debug binary"): quit(1); return
	language=args[1]; resolution=args[2]; bundle_path=args[3]; graphical=DisplayServer.get_name()!="headless"
	root.get_node("I18n").apply(language)
	if not graphical: root.size=Vector2i(resolution.get_slice("x",0).to_int(),resolution.get_slice("x",1).to_int())
	if mode=="bench": DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps=0; root.gui_disable_input=false
	for node in root.get_children():
		if node is CanvasLayer: node.hide(); node.process_mode=Node.PROCESS_MODE_DISABLED; node.set_process_input(false)
	fixtures()
	if mode=="core": contract(); persistence()
	elif mode in ["visual","bench","ui","no-dll"]: await tour_mods()
	else: check(false,"Unknown QA mode")
	if is_instance_valid(current_scene): current_scene.free()
	await settle()
	for ref in watches: check(ref.get_ref()==null,"Retained UI or native session after teardown")
	var end:=int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)); check(initial==0 and end==0,"Orphaned nodes")
	print("MODS ",mode," failures=",failures," orphans=",initial,"->",end); quit(int(failures>0))
