class_name UpdateInstall
extends RefCounted
## The file side of the in-game updater (scripts/updater.gd): unpacking a downloaded build, putting its files in place
## of this build's, and tidying up after. Plain static functions on paths, no network and no scene, so the Updater can
## run them on a thread and tests can run them on a fake folder.
##
## Everything happens in one staging folder next to the game (STAGE), so the files land on the same disk as the game
## and a rename puts them in place:
##   download.part   the archive as it downloads
##   new/            the archive unpacked
##   old.txt         after a Windows update: the .old files the next start deletes
##
## Windows: a running .exe (and the .dll it loaded) can't be overwritten but can be renamed. Each file being replaced
## is renamed to <name>.old, the new one moved in, and if any step fails every step so far is undone. The next start
## deletes the .old files (cleanup).
## Linux (the Steam Deck): rename() swaps the new file in over the old in one go, even over the running program (it
## keeps running from the old copy until it quits), so there's nothing to undo or delete after.

const STAGE := ".slampipe-update"     # the staging folder, next to the game's executable
const PART := "download.part"
const NEW := "new"
const OLD_LIST := "old.txt"
const MAX_UNPACKED := 1 << 30        # 1 GB: a download that unpacks to more than this is refused
const BINARY := {"windows": "Slampipe.exe", "linux": "Slampipe.x86_64"}
const MAGIC := {"windows": [0x4D, 0x5A], "linux": [0x7F, 0x45, 0x4C, 0x46]}   # "MZ", "\x7fELF"
const RENAME_TRIES := 12             # an antivirus may hold a fresh file for a moment: try again for about 2 s
const RENAME_WAIT_MS := 180
const PERMS := 511                   # 0777: the permission bits of a tar entry
const RUNNABLE := 493                # 0755: rwxr-xr-x, the game itself


static func stage_dir(target: String) -> String:
	return target.get_base_dir().path_join(STAGE)


static func _err(why: String) -> Dictionary:
	return {"ok": false, "why": why}


## Before a download: the staging folder can be made and written to, and the disk has room (about four times the
## download: the archive, what it unpacks to, and the old files kept until the next start). "" or what's wrong.
static func prepare(target: String, download_size: int) -> String:
	var dir := target.get_base_dir()
	var no_write := no_write_words(dir)
	var stage := dir.path_join(STAGE)
	if not DirAccess.dir_exists_absolute(dir) or DirAccess.make_dir_recursive_absolute(stage) != OK \
			or not DirAccess.dir_exists_absolute(stage):
		return no_write
	var probe := stage.path_join("write-test")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		clear_stage(stage)
		return no_write
	f.store_string("ok")
	f.close()
	DirAccess.remove_absolute(probe)
	var d := DirAccess.open(dir)
	if d != null and download_size > 0:
		var left := d.get_space_left()
		if left > 0 and left < download_size * 4:
			clear_stage(stage)
			return "There isn't enough free space on the disk: the update needs about %d MB and there's %d MB free." \
					% [ceili(download_size * 4 / 1e6), floori(left / 1e6)]
	return ""


## What to say when the game's folder can't be written in (Program Files, or a folder of someone else's).
static func no_write_words(dir: String) -> String:
	var where := dir.replace("/", "\\") if OS.get_name() == "Windows" else dir
	var hint := "Move the Slampipe folder somewhere of yours (like Documents or the Desktop) and update from there."
	return ("Slampipe can't change its own files in Program Files (%s). %s" if "program files" in dir.to_lower()
			else "Slampipe isn't allowed to write in its folder (%s). %s") % [where, hint]


## The SHA-256 of a file as lowercase hex ("" if it can't be read).
static func sha256_file(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	while f.get_position() < f.get_length():
		h.update(f.get_buffer(1 << 20))
	f.close()
	return h.finish().hex_encode()


## A path from inside an archive, made safe: forward slashes, no leading "./", nothing absolute and no "..".
## "" when it can't be used.
static func safe_rel(name: String) -> String:
	var p := name.replace("\\", "/")
	while p.begins_with("./"):
		p = p.substr(2)
	if p.begins_with("/") or p.contains(":"):
		return ""
	var parts := []
	for s in p.split("/", false):
		if s == "..":
			return ""
		if s != ".":
			parts.append(s)
	return "/".join(parts)


static func _write(path: String, data: PackedByteArray) -> String:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "Couldn't write %s while unpacking: is the disk full?" % path.get_file()
	f.store_buffer(data)
	var bad := f.get_error() != OK
	f.close()
	if bad:
		return "Couldn't write %s while unpacking: is the disk full?" % path.get_file()
	return ""


## Unpacks a .zip (the Windows build) into out_dir. {ok, files: [{path, size}]} or {ok: false, why}.
static func unpack_zip(path: String, out_dir: String) -> Dictionary:
	var z := ZIPReader.new()
	if z.open(path) != OK:
		return _err("The download is damaged: it isn't a zip file Slampipe can open.")
	var files := []
	var total := 0
	for name in z.get_files():
		var rel := safe_rel(name)
		if rel == "":
			z.close()
			return _err("The download has a file with a bad name in it (%s)." % name)
		if name.ends_with("/"):
			DirAccess.make_dir_recursive_absolute(out_dir.path_join(rel))
			continue
		var data := z.read_file(name)
		total += data.size()
		if total > MAX_UNPACKED:
			z.close()
			return _err("The download unpacks to far more than a game build: it isn't one.")
		var why := _write(out_dir.path_join(rel), data)
		if why != "":
			z.close()
			return _err(why)
		files.append({"path": rel, "size": data.size()})
	z.close()
	if files.is_empty():
		return _err("The download is empty.")
	return {"ok": true, "files": files}


## Unpacks a .tar.gz (the Steam Deck build) into out_dir: a small tar reader (ustar with pax and GNU long names, as
## Python's tarfile writes them), so it needs no tar program and runs the same on every system. The "may run" bit
## comes along where the system has one. {ok, files: [{path, size, mode}]} or {ok: false, why}.
static func unpack_tar_gz(path: String, out_dir: String) -> Dictionary:
	var gz := FileAccess.get_file_as_bytes(path)
	if gz.size() < 18 or gz[0] != 0x1F or gz[1] != 0x8B:
		return _err("The download is damaged: it isn't a .tar.gz file.")
	var tar := gz.decompress_dynamic(MAX_UNPACKED, FileAccess.COMPRESSION_GZIP)
	if tar.size() < 512:
		return _err("The download is damaged: it doesn't unpack.")
	return unpack_tar(tar, out_dir)


static func unpack_tar(tar: PackedByteArray, out_dir: String) -> Dictionary:
	var files := []
	var pos := 0
	var pax := {}
	var long_name := ""
	while pos + 512 <= tar.size():
		var h := tar.slice(pos, pos + 512)
		if h.count(0) == 512:
			break   # the end-of-archive blocks
		var sum := 0
		for i in 512:
			sum += 32 if (i >= 148 and i < 156) else h[i]
		if sum != _octal(h, 148, 8):
			return _err("The download is damaged: its contents don't add up.")
		var name := _cstr(h, 0, 100)
		var mode := _octal(h, 100, 8)
		var size := _octal(h, 124, 12)
		var type := 48 if h[156] == 0 else h[156]   # "0": a plain file
		if _cstr(h, 257, 5) == "ustar":
			var prefix := _cstr(h, 345, 155)
			if prefix != "":
				name = prefix + "/" + name
		pos += 512
		if size < 0 or pos + size > tar.size():
			return _err("The download is cut short.")
		var body := tar.slice(pos, pos + size)
		pos += (size + 511) / 512 * 512
		match type:
			120:   # "x": pax header for the next entry
				pax = _pax(body)
				continue
			103:   # "g": global pax header
				continue
			76:    # "L": GNU long name for the next entry
				long_name = _cstr(body, 0, body.size())
				continue
		if pax.has("path"):
			name = String(pax.path)
		elif long_name != "":
			name = long_name
		pax = {}
		long_name = ""
		var rel := safe_rel(name)
		if rel == "":
			return _err("The download has a file with a bad name in it (%s)." % name)
		if type == 53:   # "5": a folder
			DirAccess.make_dir_recursive_absolute(out_dir.path_join(rel))
		elif type == 48 or type == 55:   # "0" / "7": a file
			var to := out_dir.path_join(rel)
			var why := _write(to, body)
			if why != "":
				return _err(why)
			if OS.get_name() != "Windows":
				FileAccess.set_unix_permissions(to, mode & PERMS)
			files.append({"path": rel, "size": size, "mode": mode & PERMS})
		# links and the like: a game build has none, so they're left out
	if files.is_empty():
		return _err("The download is empty.")
	return {"ok": true, "files": files}


static func _cstr(b: PackedByteArray, off: int, n: int) -> String:
	var end := off
	while end < off + n and end < b.size() and b[end] != 0:
		end += 1
	return b.slice(off, end).get_string_from_utf8()


static func _octal(b: PackedByteArray, off: int, n: int) -> int:
	var v := 0
	var seen := false
	for i in range(off, off + n):
		var c := b[i]
		if c >= 48 and c <= 55:
			v = v * 8 + (c - 48)
			seen = true
		elif c == 0 or c == 32:
			if seen:
				break
		else:
			return -1
	return v


## pax records ("<length> <key>=<value>\n") -> {key: value}.
static func _pax(b: PackedByteArray) -> Dictionary:
	var out := {}
	var pos := 0
	while pos < b.size():
		var sp := pos
		while sp < b.size() and b[sp] != 32:
			sp += 1
		var n := b.slice(pos, sp).get_string_from_ascii().to_int()
		if n <= 0 or pos + n > b.size():
			break
		var rec := b.slice(sp + 1, pos + n - 1).get_string_from_utf8()   # (without the newline)
		var eq := rec.find("=")
		if eq > 0:
			out[rec.left(eq)] = rec.substr(eq + 1)
		pos += n
	return out


## Where each unpacked file goes: the build's program (Slampipe.exe / Slampipe.x86_64) onto `target` (this game's own
## executable, whatever it's called), everything else beside it under its own name. The archive's top folder
## ("Slampipe/") is left off. {ok, moves: [[from, to], ...] (the program first)} or {ok: false, why}.
static func plan(platform: String, unpacked: String, target: String) -> Dictionary:
	var bin: String = BINARY.get(platform, "")
	if bin == "":
		return _err("Slampipe can't update itself on this system.")
	var root := ""
	for cand in [unpacked, unpacked.path_join("Slampipe")]:
		if FileAccess.file_exists(cand.path_join(bin)):
			root = cand
			break
	if root == "" and DirAccess.dir_exists_absolute(unpacked):
		for d in DirAccess.get_directories_at(unpacked):
			if FileAccess.file_exists(unpacked.path_join(d).path_join(bin)):
				root = unpacked.path_join(d)
				break
	if root == "":
		return _err("The download doesn't have %s in it: it isn't the right build for this system." % bin)
	var head := FileAccess.open(root.path_join(bin), FileAccess.READ)
	var magic: Array = MAGIC[platform]
	var got := head.get_buffer(magic.size()) if head != null else PackedByteArray()
	if head != null:
		head.close()
	if Array(got) != magic:
		return _err("The download's %s isn't a %s program: it isn't the right build for this system." % [bin,
				"Windows" if platform == "windows" else "Linux"])
	var moves := [[root.path_join(bin), target]]
	var dir := target.get_base_dir()
	for rel in _walk(root, ""):
		if rel != bin:
			moves.append([root.path_join(rel), dir.path_join(rel)])
	return {"ok": true, "moves": moves}


static func _walk(base: String, rel: String) -> Array:
	var out := []
	var here := base.path_join(rel) if rel != "" else base
	for f in DirAccess.get_files_at(here):
		out.append(f if rel == "" else rel.path_join(f))
	for d in DirAccess.get_directories_at(here):
		out.append_array(_walk(base, d if rel == "" else rel.path_join(d)))
	return out


static func _rename(from: String, to: String) -> bool:
	for i in RENAME_TRIES:
		if DirAccess.rename_absolute(from, to) == OK:
			return true
		OS.delay_msec(RENAME_WAIT_MS)
	return false


## Puts the new files in place (plan()'s moves). keep_old (Windows): each file being replaced becomes <name>.old,
## listed in the staging folder's old.txt for the next start to delete, and a failure undoes every step so far, so the
## game is exactly as it was. Without (Linux): each new file is renamed over the old one, the program first; if that
## first one fails nothing has changed. {ok, olds: [...]} or {ok: false, why}.
static func swap(moves: Array, keep_old: bool, stage: String) -> Dictionary:
	var done := []   # [{to, old}]
	var olds := []
	for i in moves.size():
		var from: String = moves[i][0]
		var to: String = moves[i][1]
		var name := to.get_file()
		DirAccess.make_dir_recursive_absolute(to.get_base_dir())
		if not keep_old:
			if i == 0 and OS.get_name() != "Windows":
				FileAccess.set_unix_permissions(from, RUNNABLE)   # (the tar's own bit, made sure of)
			if not _rename(from, to):
				if i == 0:
					return _err("Couldn't put the new %s in place. The game is as it was." % name)
				return {"ok": true, "olds": [], "note": "%s wasn't updated." % name}
			continue
		var old := ""
		if FileAccess.file_exists(to) or DirAccess.dir_exists_absolute(to):
			old = to + ".old"
			if (FileAccess.file_exists(old) and DirAccess.remove_absolute(old) != OK) or DirAccess.dir_exists_absolute(old):
				_undo(done)
				return _err("An old copy of %s from the last update is still in use. Restart Slampipe and try again." % name)
			if not _rename(to, old):
				_undo(done)
				return _err("Couldn't move the old %s aside (another program may have it open). The game is as it was." % name)
		if not _rename(from, to):
			if old != "":
				_rename(old, to)
			_undo(done)
			return _err("Couldn't put the new %s in place (an antivirus may be checking it). The game is as it was." % name)
		done.append({"to": to, "old": old})
		if old != "":
			olds.append(old)
	if keep_old and not olds.is_empty():
		DirAccess.make_dir_recursive_absolute(stage)
		var f := FileAccess.open(stage.path_join(OLD_LIST), FileAccess.WRITE)
		if f != null:
			for o in olds:
				f.store_line(String(o).trim_prefix(stage.get_base_dir() + "/"))   # relative to the game's folder
			f.close()
	return {"ok": true, "olds": olds}


static func _undo(done: Array) -> void:
	for i in range(done.size() - 1, -1, -1):
		var d: Dictionary = done[i]
		DirAccess.remove_absolute(d.to)
		if d.old != "":
			_rename(d.old, d.to)


## Empties the staging folder of a download and its unpacked files (after an update, a failure or a cancel), keeping
## old.txt for the next start; the folder goes too when nothing is left in it.
static func clear_stage(stage: String) -> void:
	if not DirAccess.dir_exists_absolute(stage):
		return
	DirAccess.remove_absolute(stage.path_join(PART))
	DirAccess.remove_absolute(stage.path_join("write-test"))
	remove_tree(stage.path_join(NEW))
	if DirAccess.get_files_at(stage).is_empty() and DirAccess.get_directories_at(stage).is_empty():
		DirAccess.remove_absolute(stage)


static func remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		remove_tree(path.path_join(d))
	DirAccess.remove_absolute(path)


## At every start of a build: deletes what the last update left (the .old files old.txt lists, and <this program>.old
## in any case) and the staging folder. Returns true when everything is gone; false when something is still in use
## (the old game is still closing: try again in a moment).
static func cleanup(target: String) -> bool:
	var dir := target.get_base_dir()
	var stage := dir.path_join(STAGE)
	var olds := [target + ".old"]
	if FileAccess.file_exists(stage.path_join(OLD_LIST)):
		for line in FileAccess.get_file_as_string(stage.path_join(OLD_LIST)).split("\n", false):
			var rel := safe_rel(line.strip_edges())
			if rel != "" and rel.ends_with(".old"):
				olds.append(dir.path_join(rel))
	var gone := true
	for o in olds:
		if FileAccess.file_exists(o) and DirAccess.remove_absolute(o) != OK:
			gone = false
	if gone and DirAccess.dir_exists_absolute(stage):
		DirAccess.remove_absolute(stage.path_join(OLD_LIST))
		DirAccess.remove_absolute(stage.path_join(PART))
		DirAccess.remove_absolute(stage.path_join("write-test"))
		remove_tree(stage.path_join(NEW))
		if DirAccess.get_files_at(stage).is_empty() and DirAccess.get_directories_at(stage).is_empty():
			DirAccess.remove_absolute(stage)
	return gone
