extends "res://tests/studio_plane_gdext.gd"

const Witness = preload("res://tests/inline_witness.gd")
const Inspector = preload("res://tests/plane_tooltips.gd")
const Inline = preload("res://common/inline_field.gd")


func scan_plane(studio) -> void:
	var found := {}; Inspector.inspect_node(studio.plane,studio,"Studio",found)
	check(found.is_empty(),"Visible native chrome on Studio plane: "+str(found))


func exercise(studio) -> void:
	if not check(studio.operational,"Studio opens with the authorized bundle"): return
	studio.set_process(false)
	press(studio,"actor_slots:slotbt3")
	var state = studio.state
	for pair in [["actor","Actor message"],["narrator","Narrator message"],["name","Narrator name"],["pet","Pet message"]]:
		var role: String = pair[0]; var value: String = pair[1]
		match role:
			"actor": press(studio,"actor_tools:chatbt")
			"narrator","name": press(studio,"scene_tools:narratorbt"); press(studio,"narrator:"+("custombt" if role=="name" else "chatbt"))
			"pet": press(studio,"scene_tools:petsbt"); press(studio,"pets:petbt2"); press(studio,"pets:chatbt")
		var address: String = {"actor":"chat:typex","pet":"pets:chatgo.typex","name":"narrator:starttype.typex","narrator":"narrator:starttype.typex"}[role]
		if not press(studio,address): return
		Witness.type_text(root,value); Witness.key(root,KEY_ENTER); await settle()
		var sizes := [Vector2i(1180,760),Vector2i(1280,720),Vector2i(1394,768)] if role in ["actor","narrator"] else [Vector2i(1280,720)]
		for extent: Vector2i in sizes:
			root.size = extent
			for lang: String in (["en","es"] if role in ["actor","narrator"] else ["en"]):
				root.get_node("I18n").apply(lang); await settle(); scan_plane(studio)
				var rect: Rect2 = studio.plane.get_global_transform_with_canvas() * studio.plane.hits[address]
				var host: Control = studio.plane.hosts[address.get_slice(":",0)]
				var leaf := Inline.presented(studio.plane.clips.views[host],studio.plane.boxes[address])
				if not check(leaf != null and leaf.visible and leaf.command.text_value == value,"Committed text at "+address): return
				var shot := role in ["actor","narrator"] and not captures.is_empty()
				var tag := "%s-%dx%d-%s" % [lang,extent.x,extent.y,role]
				if shot: save_frame(tag+"-rest")
				var blank := await Witness.blank(self,leaf,rect)
				press(studio,address); await settle()
				var field := studio.plane.get_node_or_null("InlineField") as Inline
				if not check(field != null and field.input is TextEdit,"A temporary multiline editor opens on "+address): return
				var ref: WeakRef = weakref(field)
				await Witness.check_empty(self,field,rect,blank)
				Witness.type_text(root,"Other draft"); await settle(); scan_plane(studio)
				await Witness.check_written(self,field,rect,blank)
				if shot: save_frame(tag+"-active")
				studio.refresh_language(); await settle()
				check(is_instance_valid(field.backing) and not field.backing.visible and field.input.text=="Other draft","Recomposing does not resurrect a second copy")
				Witness.key(root,KEY_ESCAPE); await settle()
				check(ref.get_ref()==null and studio.plane.hits.has(address),"Escape releases only the edit")
		if role == "actor":
			press(studio,address); Witness.type_text(root,"Focus change"); root.gui_release_focus(); await settle()
			check(state.get_entity("actor",3).chat=="Focus change" and studio.plane.get_node_or_null("InlineField")==null,"Focus loss alone commits the actor message")
		press(studio,address); Witness.type_text(root,"Saved\nmessage")
		var target: String = {"actor":"chat:closebt","pet":"pets:chatgo.donebt","name":"narrator:starttype.donebt","narrator":"narrator:starttype.donebt"}[role]
		press(studio,target); await settle()
		var actual: String
		match role:
			"actor": actual=state.get_entity("actor",3).chat
			"pet": actual=state.get_record("pet",2).mensaje
			_: actual=state.narrator["name" if role=="name" else "message"]
		check(actual=="Saved\nmessage" and studio.plane.get_node_or_null("InlineField")==null,"Outside commit to "+role)
		if studio.panel: press(studio,studio.panel+":closebt"); await settle()
	studio.preferences.choose_animator(true); await settle()
	press(studio,"actor_slots:slotbt3"); await settle(); press(studio,"clip:assign"); await settle()
	if press(studio,"clip:offset"):
		var offset := studio.plane.get_node_or_null("InlineField") as Inline
		if check(offset != null and offset.input is LineEdit,"Bound numeric assignment editor"):
			Witness.type_text(root,"1"); Witness.key(root,KEY_ENTER); await settle()
			check(studio.selection().offset_sec==1,"Accept the Studio start offset via keyboard")
	if not press(studio,"clip:close"): return
	await settle()
	if not check(current_scene==studio and studio.panel.is_empty(),"Closing the clip assignment must return to Studio before Home"): return
	print("STUDIO_INLINE failures=",failures," roles=4 art_cases=14")


func save_frame(name: String) -> void:
	var img := root.get_texture().get_image()
	check(img.get_size() == root.size and img.save_png(captures.path_join(name+".png")) == OK,"Private physical capture: "+name)
