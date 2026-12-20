extends RefCounted

const IOS = preload("res://common/ios_policy.gd")
const Files = preload("res://common/ios_files.gd")
const SPACE_ERROR := "Not enough space in Files."
const MIB := 1048576
const RESERVE := 32 * MIB
static var busy := false
static var prefetch: WeakRef
var scratch := 0
var folder := ""
var extent := Vector2i.ZERO
var owned := {}


# Allow for filter bytes, incompressible data, per-file allocation, the
# manifest and free-space headroom. Never budget from a sample PNG ratio.
static func estimate(size: Vector2i, count: int) -> int:
	return (ceili(IOS.rgba(size,false)*1.1)+65536)*count + RESERVE


static func incomplete_count() -> int:
	if not Files.safe(Files.EXPORTS): return 0
	var dir := DirAccess.open(Files.EXPORTS)
	if not dir: return 0
	var count := 0
	for name in dir.get_directories()+dir.get_files():
		if name.ends_with(".partial") and not dir.is_link(name): count += 1
	return count


func has_space(count: int) -> bool:
	if not Files.safe(folder): return false
	var dir := DirAccess.open(ProjectSettings.globalize_path(folder))
	return dir != null and dir.get_space_left() >= estimate(extent,count)


func acquire(size: Vector2i, count: int, sequence := "") -> String:
	if busy: return TranslationServer.translate("Exporter is not ready.")
	folder = Files.EXPORTS; extent = size
	if not Files.ensure(folder) or not has_space(count): return TranslationServer.translate(SPACE_ERROR)
	busy = true
	if prefetch:
		var owner: Object = prefetch.get_ref()
		if owner:
			owner.ios_trim()
			owner.ios_resume() # The latest page will wait until the writer releases its slot.
	var cost := IOS.rgba(size,false)*5 + MIB
	if not IOS.reserve(cost): busy = false; return TranslationServer.translate("Not enough memory.")
	scratch = cost
	if sequence != "":
		var child := ("studio" if sequence == "studio" else "actor")+"_"+Crypto.new().generate_random_bytes(8).hex_encode()
		var path := folder.path_join(child)
		if not Files.vacant(path) or not Files.vacant(path+".partial") or DirAccess.make_dir_absolute(path+".partial") != OK:
			release(false); return TranslationServer.translate("Could not create the export folder.")
		folder = path+".partial"
	return ""


func write(path: String, bytes: PackedByteArray) -> Error:
	if not scratch or path.get_base_dir() != folder or not has_space(1): return ERR_FILE_CANT_WRITE
	var err := Files.write_new(path,bytes)
	if err == OK: owned[path] = Files.digest(bytes)
	return err


func commit(manifest: Dictionary) -> Error:
	var final := folder.trim_suffix(".partial")
	if final == folder or not Files.vacant(final) or owned.size() != manifest.frame_count: return ERR_FILE_CANT_WRITE
	var err := write(folder.path_join("export_manifest.json"),JSON.stringify(manifest,"\t").to_utf8_buffer())
	if err == OK and Files.safe(folder) and Files.vacant(final):
		err = DirAccess.rename_absolute(folder,final)
		if err == OK: folder = final
		return err
	return ERR_FILE_CANT_WRITE


func release(discard: bool) -> void:
	if not scratch: return
	if discard and folder.ends_with(".partial") and Files.safe(folder):
		for path: String in owned: Files.remove_owned(path,owned[path])
		# Never recurse. Foreign files and modified frames keep the .partial name.
		if Files.safe(folder): DirAccess.remove_absolute(folder)
	owned.clear(); IOS.release(scratch); scratch = 0; busy = false
