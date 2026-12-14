extends RefCounted

const Visuals = preload("res://customizer/item_visuals.gd")
const Labels = preload("res://customizer/control_labels.gd")
const TextLeaf = preload("res://scripts/swf_text.gd")
const Spanish = preload("res://common/i18n_es.gd")

# Paths are text recipients, not the corresponding pointer targets or art banks.
const SLOT := {
	6:{"txt0.iconxx":13,"txt0.heightxx":15,"txt0.headsizexx":78,"posemore.headflipxx":79,"posemore.handleftxx":82,"posemore.handrightxx":83,"posemore.shadowxx":19,"posemore.rotationxx":17,"posemore.flipxx":18},
	11:{"txt1.rearhairxx":23,"txt1.fronthairxx":22,"txt1.backhairxx":24,"txt1.ponytailxx":25,"txt1.ahogexx":26},
	16:{"txt2.eyesxx":27,"txt2.righteyexx":28,"txt2.eyebrowsxx":29,"txt2.righteyebrowsxx":30,"txt2.pupilsxx":31,"txt2.rightpupilsxx":32},
	21:{"txt3.mouthxx":33,"txt3.nosexx":75,"txt3.blushxx":76,"txt3.blushposxx":80,"txt3.eyeviewxx":72,"txt3.eyelightxx":73,"txt3.headshapexx":74,"txt3.highlightxx":204,"txt3.faceshadowxx":94},
	39:{"txt6.hatxx":38,"txt6.glassesxx":34,"txt6.other1xx":39,"txt6.other2xx":40,"txt6.other3xx":41,"txt6.other4xx":42},
	44:{"txt7.acc1xx":35,"txt7.acc2xx":36,"txt7.acc3xx":37,"txt7.scarfxx":60,"txt7.scarf2xx":61,"txt7.logoxx":92,"logoposxx":93},
	49:{"txt8.shirtxx":43,"txt8.shirtexxx":44,"txt8.sleevesxx":45,"txt8.rightsleevexx":46,"txt8.beltxx1":53,"txt8.beltxx2":54},
	54:{"txt9.pantsxx":47,"txt9.rightpantsxx":48,"txt9.socksxx":49,"txt9.rightsocksxx":50,"txt9.shoesxx":51,"txt9.rightshoesxx":52},
	59:{"txt10.capexx":59,"txt10.tailxx":64,"txt10.wingsxx":62,"txt10.rightwingsxx":63,"txt10.glovesxx":55,"txt10.rightglovesxx":56},
	64:{"txt11.shoulderxx":65,"txt11.rightshoulderxx":66,"txt11.wristsxx":57,"txt11.rightwristsxx":58,"txt11.kneexx":90,"txt11.rightkneexx":91},
	77:{"txt14.weaponxx":67,"txt14.rightweaponxx":68,"txt14.shieldxx":71,
		"propadjust1.sizex":84,"propadjust1.rotx":86,"propadjust1.xpos":271,"propadjust1.ypos":272,
		"propadjust2.sizex":85,"propadjust2.rotx":87,"propadjust2.xpos":273,"propadjust2.ypos":274,
		"propadjust3.sizex":88,"propadjust3.rotx":89,"propadjust3.xpos":275,"propadjust3.ypos":276},
	82:{"txt15.tintxx":95,"txt15.blinkxx":103,"txt15.wingsanixx":104,"txt15.capeanixx":105,"txt15.tailanixx":106,"txt15.fhairanixx":277,"txt15.bhairanixx":278},
	90:{"namefontxx":235,"chatfontxx":236,"bubbletypexx":237,"emotexx":238,"chatstylexx":239},
	97:{"petshadowxx":216,"petadjustx.posx":218,"petadjustx.posy":219,"petadjustx.sizex":220,"petadjustx.sizey":221,"petadjustx.rotx":222},
}
const POSE_STARTS := [1,7,9,11,13,15,18,20,24,26,32,36,43,45]
const CHAT := {"petpopupchat.namefontxx":["fuente del nombre",235],"petpopupchat.chatfontxx":["fuente del mensaje",236],"petpopupchat.bubbletypexx":["bocadillo",237],"petpopupchat.chatstylexx":["estilo de diálogo",239]}
const FX := ["specialxx","specialadjust.posx","specialadjust.posy","specialadjust.sizex","specialadjust.sizey","specialadjust.rotx","tintspecialxx"]
const DEGREES := [17,86,87,89,222,269,270]
const PERCENT := [95,100,268]
const SIGNED := [218,219,261,262,264,265]
# Only strip decoration to recover an authored caption. Never parse a domain or value from it.
var decoration := RegEx.create_from_string(r"(?:\s*:[^\n]*|\s*[+−-]?\d+(?:\s*/\s*\d+)?[°%\-]?(?:\s*\([^)]*\))?)\s*$")


static func pose_family(page: int) -> int:
	return POSE_STARTS.bsearch(page,false) - 1


func caption(panel, path: String, fallback: String) -> String:
	var at := Visuals.locate(panel.tree,panel.section,path)
	var id := int(at.get("id",0))
	var row: Dictionary = panel.editor.bundle.texts.entries.get(id,{})
	if row.get("tag") != "DefineEditText" or row.initial_text == null: return fallback
	var base := decoration.sub(TextLeaf.plain(row.initial_text,row.html).strip_edges(), "").strip_edges()
	if TranslationServer.get_locale().get_slice("_",0) == "es":
		if panel.editor.bundle.source_hash == Visuals.Bundle.FontBank.SOURCE and Spanish.SWF_COUNTERS.has(id): return Spanish.SWF_COUNTERS[id]
		return tr(base) if tr(base) != base else fallback
	return base if not base.is_empty() else fallback


static func ratio(n: int, maximum: int) -> String:
	return "%d/%d" % [n,maximum] if maximum > 0 else str(n)


func slot(panel, out: Dictionary, path: String, index: int, kind := "", label := "") -> void:
	var n := int(panel.value(index))
	if label.is_empty():
		var field: String = panel.editor.catalog[index].name
		var fallback := Labels.title(field,[index])
		if field.ends_with("OffsetX"): fallback = "X"
		elif field.ends_with("OffsetY"): fallback = "Y"
		elif field.ends_with("ScaleStepX"): fallback = tr("Scale X")
		elif field.ends_with("ScaleStepY"): fallback = tr("Scale Y")
		elif field.ends_with("Rotation"): fallback = tr("Rotation")
		label = caption(panel,path,fallback)
	var text: String
	var scale_axis: bool = (panel.section in [35,73] and index in panel.adjust_fields().slice(2,4)) or (panel.section == 77 and index in [84,85,88])
	var pos_axis: bool = (panel.section in [35,73] and index in panel.adjust_fields().slice(0,2)) or (panel.section == 77 and index in range(271,277))
	if (scale_axis or pos_axis) and panel.original_plane() and panel.editor.session.has_method("get_adjustment"):
		var edit: Dictionary = panel.editor.session.get_adjustment(panel.active,index)
		if not edit.ok: panel.editor.panel_feedback(str(edit.error)); return
		n = edit.value.x
		text = ("%d%%" % edit.percent if edit.percent != null else str(panel.value(index))) if scale_axis else str(n)
	elif kind == "signed" or index in SIGNED: text = ("+" if n > 0 else "") + str(n)
	elif kind == "degree" or index in DEGREES: text = "%d°" % n
	elif index in PERCENT: text = "%d%%" % (5*n)
	elif index in range(271,277): text = str(n)
	elif index == 238: text = ratio(n-1,panel.limits(index).y-1)
	else: text = ratio(n,panel.limits(index).y)
	out[path] = label + " " + text


func values(panel) -> Dictionary:
	var out := {}
	for path: String in SLOT.get(panel.section,{}):
		var idx: int = SLOT[panel.section][path]
		var title := ""
		if panel.section == 77:
			# Each row already names its owner; the four adjacent counters only need the adjustment.
			if path.begins_with("txt14."): title = Labels.title(panel.editor.catalog[idx].name,[idx])
			else: title = {"xpos":"X","ypos":"Y","sizex":tr("Scale"),"rotx":tr("Rotation")}[path.get_slice(".",1)]
		slot(panel,out,path,idx,"",title)
	match panel.section:
		2: out["presetbts.pagex"] = tr("Page") + " " + ratio(panel.preset_page,8 if panel.preset_family == 1 else 1)
		6:
			out["posesx.pagex"] = ratio(panel.pose_page,50)
			out["posesx.posex"] = tr(Labels.POSES[pose_family(panel.pose_page)])
		26: out["facepagex"] = ratio(panel.expression_page,2)
		35,73:
			var head: bool = panel.section == 35
			var suffix := "" if head else "2"
			var fields: Array = panel.adjust_fields()
			var target: Array = panel.Table.RECORDS[31 if head else 69][panel.choices[panel.section]][2][0]
			out[("txt5" if head else "txt13") + ".adjname"] = tr("Adjust") + " · " + Labels.title(target[panel.TITLE],[])
			var paths := ["adjxpos","adjypos","adjscalex","adjscaley","adjrot"]
			var labels := ["X","Y",tr("Scale X"),tr("Scale Y"),tr("Rotation")]
			for i in paths.size():
				var kind := "signed" if i < 2 else ("degree" if i == 4 and fields[i] != 213 else "")
				slot(panel,out,paths[i]+suffix,fields[i],kind,labels[i])
		82:
			var fields := [97,261,262,98,99,269,100] if panel.choices[82] == "frontal" else [263,264,265,266,267,270,268]
			for i in FX.size(): slot(panel,out,FX[i],fields[i])
		94:
			for i in range(1,21): out["studiopet%d.petnamex" % i] = str(panel.entities(94).get(i,{}).get("nombre",""))
		97:
			var number := ratio(panel.entity().modelo,panel.limits(-1).y)
			out["petxx"] = tr("Pet") + " " + number
			var pet: Dictionary = panel.entity()
			out["pettintxx"] = caption(panel,"pettintxx",tr("Tint strength")) + " %d%%" % (5*int(pet["intensidad del tinte"]))
			out["petposxx"] = tr("Pet order") + ": " + (tr("Front") if int(panel.value(217)) == 1 else tr("Behind"))
			for path: String in CHAT:
				var key: String = CHAT[path][0]
				out[path] = caption(panel,path,Labels.term(key)) + " " + ratio(pet[key],panel.limits(CHAT[path][1]).y)
		103:
			var obj: Dictionary = panel.entity()
			out["objectxx"] = caption(panel,"objectxx",tr("Object")) + " " + ratio(obj.modelo,panel.limits(-2).y)
			out["objposy"] = "Y %d (%s)" % [obj["desplazamiento Y"],tr("Depth")]
			out["tintobjectxx"] = caption(panel,"tintobjectxx",tr("Tint strength")) + " %d%%" % (5*int(obj["intensidad del tinte"]))
			out["objectshadowxx"] = caption(panel,"objectshadowxx",tr("Shadow")) + " " + ratio(obj.sombra,10)
		108:
			var paths: Array = panel.MAIN_TEXT
			for i in paths.size(): out[paths[i]] = str(panel.value(i))
	return out
