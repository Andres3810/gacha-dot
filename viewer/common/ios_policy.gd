extends RefCounted

# Main-thread accounting. Tests inject the profile in-process, never through user data.
const MIB := 1048576
const PRESSURE := "Not enough memory. Close unused views and retry."
static var enabled := OS.has_feature("ios")
static var simulate_focus := false
static var leaf_limit := 192 * MIB
static var low_water := 144 * MIB
static var scratch := 0
static var scratch_peak := 0
static var evictions := 0
static var refusals := 0
static var _owners := {}
static var _commands: Array = []
static var _command_bytes := 0
static var _lru := {}
static var _lookup := {}


class Pool:
	var entries := {}
	var bytes := 0
	var peak := 0

	func forget(id: int) -> void:
		bytes -= entries[id][1]
		entries.erase(id)

	func reap() -> void:
		for id in entries.keys():
			if entries[id][0].get_ref() == null: forget(id)

	func charge(obj: Object, cost: int, limit: int, count := 0) -> bool:
		var id := obj.get_instance_id()
		var old: int = entries[id][1] if entries.has(id) else 0
		if bytes - old + cost > limit or (count > 0 and entries.size() >= count and not old):
			reap()
			if bytes - old + cost > limit or (count > 0 and entries.size() >= count and not old): return false
		entries[id] = [weakref(obj), cost]
		bytes += cost - old
		peak = maxi(bytes, peak)
		return true


static var leaves := Pool.new()
static var cards := Pool.new()
static var hits := Pool.new()
static var targets := Pool.new()


static func rgba(size: Vector2i, mips := true) -> int:
	var result := size.x * size.y * 4
	while mips and (size.x > 1 or size.y > 1):
		size = (size / 2).max(Vector2i.ONE)
		result += size.x * size.y * 4
	return result


# Windows can move focus between QA windows independently of the simulated
# device. Only its injected foreground/background sequence owns those events.
static func accepts(what: int) -> bool:
	return not simulate_focus or not OS.has_feature("windows") or what not in [Node.NOTIFICATION_APPLICATION_FOCUS_IN, Node.NOTIFICATION_APPLICATION_FOCUS_OUT]


static func reserve(bytes: int) -> bool:
	if bytes < 0 or bytes > 96 * MIB - scratch:
		refusals += 1
		return false
	scratch += bytes
	scratch_peak = maxi(scratch, scratch_peak)
	return true


static func release(bytes: int) -> void:
	assert(bytes >= 0 and bytes <= scratch)
	scratch -= bytes


static func watch(owner: Object) -> void:
	_owners[owner.get_instance_id()] = weakref(owner)


static func card(texture: Texture2D, bytes: int) -> bool:
	return cards.charge(texture, bytes, 24 * MIB, 20)


# A frame pins only its own items and masks. The LRU owns one extra reference;
# dropping it cannot invalidate a borrowed sprite, prepared frame or shader.
static func lookup(key: Array) -> Texture2D:
	if not _lookup.has(key): return null
	var texture: Texture2D = _lookup[key].get_ref()
	if texture == null:
		_lookup.erase(key)
		return null
	_lru.erase(key)
	_lru[key] = texture
	return texture


static func remember(key: Array, texture: Texture2D) -> void:
	_lookup[key] = weakref(texture)
	_lru[key] = texture


static func make_room(cost: int) -> bool:
	if cost <= 0 or cost > leaf_limit: return false
	if leaves.bytes + cost <= leaf_limit: return true
	leaves.reap()
	if leaves.bytes + cost <= leaf_limit: return true
	var goal := mini(low_water, leaf_limit - cost)
	for key in _lru.keys():
		var id: int = _lru[key].get_instance_id()
		_lru.erase(key)
		if _lookup[key].get_ref() == null:
			_lookup.erase(key)
			evictions += 1
			leaves.forget(id)
			if leaves.bytes <= goal: break
	if leaves.bytes + cost > leaf_limit:
		_clear_commands()
		leaves.reap()
	if leaves.bytes + cost > leaf_limit:
		refusals += 1
		return false
	return true


static func admit(texture: Texture2D, bytes: int) -> bool:
	if leaves.entries.has(texture.get_instance_id()): return true
	return make_room(bytes) and leaves.charge(texture, bytes, leaf_limit)


static func _drop(i: int) -> void:
	var record: Array = _commands.pop_at(i)
	_command_bytes -= record[4]
	var owner: Object = record[0].get_ref()
	if owner != null: owner.get(record[1]).erase(record[2])


static func _clear_commands() -> void:
	while not _commands.is_empty(): _drop(_commands.size() - 1)


# Charge reusable commands, not the active view. Slots are weak by owner so a
# cached batch never keeps a detached scene or a native session alive.
static func cache(owner: Object, field: String, key: Variant, value: Variant, family: String, limit: int) -> void:
	var cost := 256
	if value is Array: cost += value.size() * 256
	else:
		cost += value.items.size() * 1536
		for group: Array in value.masks: cost += group.size() * 1536
	if cost > 32 * MIB: return
	var count := 0
	for i in range(_commands.size() - 1, -1, -1):
		var record: Array = _commands[i]
		var target: Object = record[0].get_ref()
		if target == null or not target.get(record[1]).has(record[2]) or (target == owner and field == record[1] and key == record[2]):
			_drop(i)
		elif family == record[3]:
			count += 1
			if count >= limit: _drop(i)
	while _command_bytes + cost > 32 * MIB: _drop(0)
	owner.get(field)[key] = value
	_commands.append([weakref(owner), field, key, family, cost])
	_command_bytes += cost


static func trim() -> void:
	if not enabled: return
	_clear_commands()
	for id in _owners.keys():
		var owner: Object = _owners[id].get_ref()
		if owner == null: _owners.erase(id)
		else: owner.ios_trim()
	_lru.clear()
	for key in _lookup.keys():
		if _lookup[key].get_ref() == null: _lookup.erase(key)
	for pool: Pool in [leaves, cards, hits, targets]: pool.reap()


static func metrics() -> Dictionary:
	for pool: Pool in [leaves, cards, hits, targets]: pool.reap()
	var movies := {}
	var jobs := 0
	for ref: WeakRef in _owners.values():
		var owner: Object = ref.get_ref()
		if not owner: continue
		if "trees" in owner:
			for tree: Dictionary in owner.trees.values():
				if tree.get("engine"): movies[tree.engine.get_instance_id()] = true
		if "retired" in owner: jobs += owner.retired.size() + int(owner.loads != null) + int(owner.writer != null)
	var pinned := 0
	var cached := {}
	for texture: Texture2D in _lru.values(): cached[texture.get_instance_id()] = true
	for id in leaves.entries:
		var live: Texture2D = leaves.entries[id][0].get_ref()
		if live and (not cached.has(id) or live.get_reference_count() > 2): pinned += 1
	return {"native_movies":movies.size(), "jobs":jobs, "pinned":pinned,
		"frame_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000,
		"engine_bytes":Performance.get_monitor(Performance.MEMORY_STATIC),
		"leaves":leaves.bytes, "leaf_peak":leaves.peak, "textures":leaves.entries.size(),
		"evictions":evictions, "refusals":refusals, "cards":cards.bytes, "hit_bytes":hits.bytes,
		"targets":targets.bytes, "scratch":scratch, "scratch_peak":scratch_peak,
		"commands":_commands.size(), "command_bytes":_command_bytes}
