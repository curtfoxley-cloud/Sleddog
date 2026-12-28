class_name CrashReport
extends RefCounted
## Explains why the game closed by itself. It joins Android's own record of the
## exit with a short log of the race. Nothing leaves the phone unless the player
## copies it.

const LOG := "user://race_log.json"
const SEEN := "user://crash_report_seen"
## Values of android.app.ApplicationExitInfo.REASON_*.
const REASONS := {
	1: "the game quit", 2: "killed by a signal", 3: "out of memory", 4: "crash in Java", 5: "crash in native code",
	6: "stopped responding", 7: "failed to start", 9: "used too much of the phone", 10: "closed by the player",
	11: "stopped by the player", 13: "closed by the system", 14: "frozen", 16: "updated",
}
const TROUBLE := [2, 3, 4, 5, 6, 7, 9, 13]
const MAX_TRACE := 4_000_000


## Notes where the race is. The file goes away when the race stops in a normal way,
## so a file that is still here means that the last race was cut short.
static func note(state: Dictionary, path := LOG) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(state))


static func clear_note() -> void:
	if FileAccess.file_exists(LOG):
		DirAccess.remove_absolute(LOG)


## Moves the log of a race that never ended out of the way of the next one.
static func keep_last() -> void:
	if FileAccess.file_exists(LOG):
		DirAccess.rename_absolute(LOG, LOG + ".crash")
		if FileAccess.file_exists(SEEN):
			DirAccess.remove_absolute(SEEN)


## True after a crash, and once on a phone that has never shown a report.
static func waiting() -> bool:
	return OS.has_feature("android") and not FileAccess.file_exists(SEEN)


static func dismiss() -> void:
	note({}, SEEN)
	if FileAccess.file_exists(LOG + ".crash"):
		DirAccess.remove_absolute(LOG + ".crash")


static func read() -> String:
	var lines := PackedStringArray()
	lines.append("Northwind %s on %s, Android %s" % [ProjectSettings.get_setting("application/config/version"), OS.get_model_name(), OS.get_version()])
	lines.append("Graphics: %s, %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version()])
	if FileAccess.file_exists(LOG + ".crash"):
		lines.append("Race: " + FileAccess.get_file_as_string(LOG + ".crash"))
	lines.append_array(_exits())
	return "\n".join(lines)


static func _exits() -> PackedStringArray:
	var out := PackedStringArray()
	if not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"):
		return out
	var sdk := int(OS.get_version_alias()) if OS.get_version_alias().is_valid_int() else 0
	var java := Engine.get_singleton("JavaClassWrapper")
	var build: Variant = java.wrap("android.os.Build$VERSION")
	if build:
		sdk = int(build.SDK_INT)
	if sdk < 30:
		out.append("This Android version keeps no exit records.")
		return out
	var context: Variant = Engine.get_singleton("AndroidRuntime").getApplicationContext()
	var manager: Variant = context.getSystemService("activity") if context else null
	var records: Variant = manager.getHistoricalProcessExitReasons(context.getPackageName(), 0, 12) if manager else null
	if java.get_exception() or records == null:
		out.append("Android would not share its exit records.")
		return out
	var traced := 0
	for record: Variant in records.toArray():
		var reason := int(record.getReason())
		if reason not in TROUBLE:
			continue
		out.append("")
		out.append("%s UTC: %s (status %d, memory %d MB)" % [
			Time.get_datetime_string_from_unix_time(int(record.getTimestamp()) / 1000, true),
			REASONS.get(reason, "reason %d" % reason), int(record.getStatus()), int(record.getRss()) / 1024])
		var words: Variant = record.getDescription()
		if words:
			out.append(str(words).left(300))
		if reason == 5 and sdk >= 31 and traced < 2:
			traced += 1
			var bytes := _drain(record.getTraceInputStream(), sdk)
			out.append(tombstone(bytes) if bytes else "Android kept no trace.")
	if out.is_empty():
		out.append("Android has no record of a crash.")
	return out


static func _drain(stream: Variant, sdk: int) -> PackedByteArray:
	var out := PackedByteArray()
	if stream == null:
		return out
	if sdk >= 33:
		var all: Variant = stream.readAllBytes()
		if all is PackedByteArray:
			out = all
	else:
		while out.size() < MAX_TRACE:
			var byte := int(stream.read())
			if byte < 0:
				break
			out.append(byte)
	stream.close()
	return out


# --- Tombstones -------------------------------------------------------------

## The useful part of an Android tombstone: the signal, the reason, and the calls on
## the thread that failed. The format is a protobuf, described by tombstone.proto in
## Android's debuggerd.
static func tombstone(bytes: PackedByteArray) -> String:
	var lines := PackedStringArray()
	var top := _fields(bytes)
	var tid := int(_first(top, 6, 0))
	var signal_info := _fields(_first(top, 10, PackedByteArray()))
	lines.append("%s %s at 0x%x, after %d s" % [_words(signal_info, 2), _words(signal_info, 4), int(_first(signal_info, 9, 0)), int(_first(top, 20, 0))])
	if top.has(14):
		lines.append("Message: " + _words(top, 14).left(300))
	for cause: Variant in top.get(15, []):
		if cause is PackedByteArray:
			lines.append("Cause: " + _words(_fields(cause), 1).left(300))
	for entry: Variant in top.get(16, []):
		if entry is not PackedByteArray:
			continue
		var pair := _fields(entry)
		if int(_first(pair, 1, 0)) != tid:
			continue
		var thread := _fields(_first(pair, 2, PackedByteArray()))
		lines.append("Thread: " + _words(thread, 2))
		for frame: Variant in thread.get(4, []).slice(0, 24):
			var call := _fields(frame)
			lines.append("  %s +0x%x %s" % [_words(call, 6).get_file(), int(_first(call, 1, 0)), _words(call, 4).left(110)])
	return "\n".join(lines)


## Field number to a list of values. Numbers stay numbers. Everything else is bytes.
static func _fields(bytes: PackedByteArray) -> Dictionary:
	var out := {}
	var at := 0
	while at < bytes.size():
		var key := _varint(bytes, at)
		at = key[1]
		var value: Variant
		match int(key[0]) & 7:
			0:
				var number := _varint(bytes, at)
				value = number[0]
				at = number[1]
			1:
				if at + 8 > bytes.size():
					return out
				value = bytes.decode_s64(at)
				at += 8
			2:
				var length := _varint(bytes, at)
				var size: int = length[0]
				var start: int = length[1]
				if size < 0 or start + size > bytes.size():
					return out
				value = bytes.slice(start, start + size)
				at = start + size
			5:
				if at + 4 > bytes.size():
					return out
				value = bytes.decode_u32(at)
				at += 4
			_:
				return out
		var number_of: int = int(key[0]) >> 3
		if not out.has(number_of):
			out[number_of] = []
		out[number_of].append(value)
	return out


## The number at `at`, and where the next one starts.
static func _varint(bytes: PackedByteArray, at: int) -> Array:
	var value := 0
	var shift := 0
	while at < bytes.size() and shift < 64:
		var byte := bytes[at]
		at += 1
		value |= (byte & 0x7f) << shift
		shift += 7
		if byte < 0x80:
			break
	return [value, at]


static func _first(fields: Dictionary, number: int, fallback: Variant) -> Variant:
	var value: Variant = fields[number][0] if fields.has(number) else fallback
	return value if typeof(value) == typeof(fallback) else fallback


static func _words(fields: Dictionary, number: int) -> String:
	return _first(fields, number, PackedByteArray()).get_string_from_utf8()
