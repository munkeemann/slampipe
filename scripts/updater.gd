class_name Updater
extends Node
## The in-game updater: asks GitHub for the newest release, says on the front menu when it's a different build from
## this one, and on a press downloads it, checks it, puts it in place of this build's files and restarts (Windows) or
## asks to be started again from Steam (the Steam Deck). The file work is UpdateInstall's (scripts/update_install.gd).
##
## Which build is which: every build carries res://build_stamp.txt ("<commit>[+changes] <date>", PlayLog.git_head),
## and every release carries slampipe-build.json (tools/build_win.py and build_deck.py write it beside the archives)
## with the same commit. Same commit: up to date. A different one: an update, unless the release is dated before this
## build (a build of your own, ahead of the release). A release without the file falls back to the commit it was
## tagged at (its target_commitish, when that's a commit hash); with neither, nothing is offered.
## A dev run (from the editor: no build stamp) never offers an update and never touches a file.
##
## Asked once at the start (2 s in, on threads: the menu never waits, and a failure says nothing) and again by the
## front menu's CHECK FOR UPDATES and the join screen's UPDATE (after "Update your game"). Sends nothing about the
## player: one GET to the GitHub API with the User-Agent "Slampipe-updater", then the downloads.
##
## state: "off" (a dev run, or a system it can't update), "idle", "checking", "available", "none" (up to date),
## "older" (this build is newer than the release), "unknown" (the release doesn't say which build it is), "error"
## (the check failed: message says why), "downloading", "installing", "done", "failed" (message says why; the game
## is as it was). `changed` fires on every change of state.
##
## Command line (after --), for tests (tools/update_check.py):
##   --update-url=URL        the release to ask about (default: GitHub's latest for munkeemann/slampipe)
##   --update-check          headless: print this build, the release and the verdict, then quit (0, or 1 if the
##                           check failed); deletes what an update left first, waiting for the old game to close
##   --update-now            headless: check, download and install without asking (exit 0 when installed, 1 when it
##                           failed, 2 when there was nothing to install); on Windows it then starts the new build
##                           headless with --update-check, which cleans up after it
##   --update-platform=windows|linux, --update-target=PATH   install as on that system onto that file (testing the
##                           Steam Deck's install on Windows, in a fake folder)
##   --update-curl           fetch with Windows' curl.exe from the start (as after a failed secure connection)
##   --updated               this start follows an update (the front menu says so)

signal changed

const API_URL := "https://api.github.com/repos/munkeemann/slampipe/releases/latest"
const RELEASES := "https://github.com/munkeemann/slampipe/releases"
const AGENT := "Slampipe-updater"
const INFO_NAME := "slampipe-build.json"
const ASSETS := {"windows": ["Slampipe-windows-", ".zip"], "linux": ["Slampipe-steamdeck-", ".tar.gz"]}
const START_DELAY := 2.0       # s after the start before the first check
const API_TIMEOUT := 20.0      # s
const STALL := 30.0            # s without a byte: the download has stalled
const RESTART_DELAY := 1.0     # s showing "Updated. Restarting ..." before the new build starts
const CLEANUP_AT := [1.0, 3.0, 6.0, 12.0, 20.0]   # s: tries again while the old game is still closing
const NOTE_LINES := 5          # the release notes' lines on the update screen

var state := "off"
var mine := {}                 # this build: PlayLog.git_head() {commit, build}
var release := {}              # parse_release(), with slampipe-build.json's commit and date
var message := ""              # plain words: why it failed, or what to do now
var api_url := API_URL
var platform := ""             # "windows" / "linux" ("": can't update here)
var target := ""               # the file the new build goes onto: this build's own program
var downloaded := 0            # bytes so far
var total := 0                 # bytes in all
var updated := false           # --updated: this start follows an update
var headless_mode := ""        # "check" / "now" (the command line's) or ""
var quiet := false             # this check is the start's own: a failure stays quiet
## Fetch with Windows' own curl.exe instead of Godot's HTTPRequest: after Godot's secure connection fails on Windows
## (an antivirus that checks HTTPS, like Avast's Web Shield, signs GitHub's pages with its own root certificate, which
## Windows trusts and Godot's TLS can't read), after a download dropped half way, or with --update-curl. Its TLS is
## Windows' own (Schannel).
var use_curl := false

var _http: HTTPRequest
var _step := ""                # what's being fetched: "api", "info", "download"
var _url := ""
var _file := ""                # (a download's file)
var _curl_pid := -1
var _curl_out := ""            # where curl writes the body
var _curl_head := ""           # and the headers (the status line)
var _poll_t := 0.0
var _thread: Thread
var _stall_t := 0.0
var _last_bytes := 0
var _restart_t := -1.0
var _t := 0.0
var _cleaned := true
var _cleanup_i := 0
var _said := -1                # headless: the last progress quarter printed


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.max_redirects = 8
	_http.request_completed.connect(_on_done)
	add_child(_http)


## At the start: this build, the command line's overrides, and what's left from an update. A dev run stays "off".
func begin(args: PackedStringArray) -> void:
	mine = PlayLog.git_head() if FileAccess.file_exists("res://build_stamp.txt") else {}
	platform = "windows" if OS.get_name() == "Windows" else ("linux" if OS.get_name() == "Linux" else "")
	target = OS.get_executable_path()
	for a in args:
		if a.begins_with("--update-url="):
			api_url = a.substr(13)
		elif a.begins_with("--update-platform="):
			platform = a.substr(18)
		elif a.begins_with("--update-target="):
			target = a.substr(16).replace("\\", "/")
		elif a == "--updated":
			updated = true
		elif a == "--update-check":
			headless_mode = "check"
		elif a == "--update-now":
			headless_mode = "now"
		elif a == "--update-curl":
			use_curl = curl_path() != ""
	_set_state("idle" if enabled() else "off")
	if enabled():
		_cleaned = UpdateInstall.cleanup(OS.get_executable_path())


## Tools and tests: act as a build with this stamp, installing onto `onto` (never this program).
func setup(stamp: Dictionary, onto: String, system: String = "windows") -> void:
	mine = stamp.duplicate()
	target = onto
	platform = system
	release = {}
	message = ""
	_set_state("idle" if enabled() else "off")


func enabled() -> bool:
	return not mine.is_empty() and String(mine.get("commit", "")) != "" and platform in ASSETS and target != ""


func busy() -> bool:
	return state in ["checking", "downloading", "installing"]


## The start's check: later, quietly.
func check_soon() -> void:
	if enabled() and DisplayServer.get_name() != "headless":
		get_tree().create_timer(START_DELAY).timeout.connect(check.bind(true))


## Asks for the newest release. quiet_: the start's own check (a failure leaves the menu as it was).
func check(quiet_: bool = false) -> void:
	if busy():
		return
	if not enabled() and headless_mode == "":
		return
	quiet = quiet_
	message = ""
	_set_state("checking")
	_fetch(api_url, "api")


## The asset this system downloads ({} if the release has none).
func asset() -> Dictionary:
	return (release.get("assets", {}) as Dictionary).get(platform, {})


## Download and install the release (after the person said yes on the update screen).
func install() -> void:
	if not (state in ["available", "failed"]) or asset().is_empty() or not enabled():
		return
	var a := asset()
	var why := UpdateInstall.prepare(target, int(a.size))
	if why != "":
		_failed(why)
		return
	message = ""
	downloaded = 0
	total = int(a.size)
	_stall_t = 0.0
	_last_bytes = 0
	_said = -1
	_set_state("downloading")
	_fetch(String(a.url), "download", UpdateInstall.stage_dir(target).path_join(UpdateInstall.PART))


func cancel() -> void:
	if state != "downloading":
		return
	_stop_fetch()
	UpdateInstall.clear_stage(UpdateInstall.stage_dir(target))
	message = "Download stopped. Nothing was changed."
	_set_state("available")


## After an update on Windows: start the new build and quit. Linux (the Deck) doesn't: started from inside the game it
## would run outside Steam's view of it, and could lose the Deck's Gamepad layout, so the person quits and starts it
## from Steam (the update screen's QUIT).
func restart() -> void:
	var args := ["--", "--updated"]
	if DisplayServer.get_name() == "headless":
		args = ["--headless", "--", "--update-check", "--updated", "--update-url=" + api_url]
	var pid := OS.create_process(target, args)
	if pid <= 0:
		message = "Updated. Start Slampipe again to play the new build."
		_restart_t = -1.0
		changed.emit()
		return
	get_tree().quit()


func _set_state(s: String) -> void:
	state = s
	changed.emit()


## GET url (into `file` when given), then _on_done. The only headers: User-Agent and Accept.
func _fetch(url: String, step: String, file: String = "") -> void:
	_step = step
	_url = url
	_file = file
	_stop_fetch()
	var accept := "application/vnd.github+json" if step == "api" else "application/octet-stream"
	if use_curl:
		_curl_fetch(url, file, accept)
		return
	_http.download_file = file
	_http.accept_gzip = file == ""
	_http.body_size_limit = -1 if file != "" else 1 << 20
	_http.timeout = 0.0 if file != "" else API_TIMEOUT
	var err := _http.request(url, PackedStringArray(["User-Agent: " + AGENT, "Accept: " + accept]))
	if err != OK:
		_on_done(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())


func _stop_fetch() -> void:
	_http.cancel_request()
	if _curl_pid > 0:
		OS.kill(_curl_pid)
		_curl_pid = -1


## Windows' curl.exe ("" where there's none).
static func curl_path() -> String:
	if OS.get_name() != "Windows":
		return ""
	var p := OS.get_environment("SystemRoot").replace("\\", "/").path_join("System32/curl.exe")
	return p if FileAccess.file_exists(p) else ""


## The same GET through curl.exe, in the background (no window): _process sees it finish.
func _curl_fetch(url: String, file: String, accept: String) -> void:
	var tmp := OS.get_temp_dir().replace("\\", "/").path_join("slampipe-update-%d" % OS.get_process_id())
	_curl_out = file if file != "" else tmp + ".json"
	_curl_head = tmp + ".head"
	DirAccess.remove_absolute(_curl_head)
	if file == "":
		DirAccess.remove_absolute(_curl_out)
	var args := ["-sS", "-L", "--max-redirs", "8", "-A", AGENT, "-H", "Accept: " + accept, "-D", _curl_head,
			"-o", _curl_out, "--connect-timeout", str(int(API_TIMEOUT))]
	if file == "":
		args.append_array(["--max-time", str(int(API_TIMEOUT)), "--max-filesize", str(1 << 20)])
	args.append(url)
	_curl_pid = OS.create_process(curl_path(), args)
	if _curl_pid <= 0:
		_curl_pid = -1
		_on_done(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())


## curl.exe finished: its exit code as an HTTPRequest result, the last status line, the body.
func _curl_done() -> void:
	var code := OS.get_process_exit_code(_curl_pid)
	_curl_pid = -1
	var status := 0
	for line in FileAccess.get_file_as_string(_curl_head).split("\n"):
		if line.begins_with("HTTP/"):
			status = line.get_slice(" ", 1).to_int()   # (the last one: after the redirects)
	DirAccess.remove_absolute(_curl_head)
	var body := PackedByteArray()
	if _file == "":
		body = FileAccess.get_file_as_bytes(_curl_out)
		DirAccess.remove_absolute(_curl_out)
	var result: int = {0: HTTPRequest.RESULT_SUCCESS, 6: HTTPRequest.RESULT_CANT_RESOLVE,
			7: HTTPRequest.RESULT_CANT_CONNECT, 28: HTTPRequest.RESULT_TIMEOUT, 35: HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR,
			60: HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR, 18: HTTPRequest.RESULT_CHUNKED_BODY_SIZE_MISMATCH,
			23: HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR, 47: HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED,
			52: HTTPRequest.RESULT_NO_RESPONSE, 56: HTTPRequest.RESULT_CONNECTION_ERROR,
			63: HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED}.get(code, HTTPRequest.RESULT_CONNECTION_ERROR)
	_on_done(result, status, PackedStringArray(), body)


func _file_size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var n := f.get_length()
	f.close()
	return n


func _on_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var dropped := _step == "download" and result in [HTTPRequest.RESULT_CONNECTION_ERROR, HTTPRequest.RESULT_NO_RESPONSE]
	if (result == HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR or dropped) and not use_curl and curl_path() != "":
		# Godot's TLS can't read this PC's root certificate (Windows' own can), or the download dropped (Godot's
		# HTTPClient on Windows can lose the last bytes when a server hangs up straight after them): once more,
		# through curl.exe.
		use_curl = true
		_fetch(_url, _step, _file)
		return
	match _step:
		"api":
			if result != HTTPRequest.RESULT_SUCCESS:
				_check_failed(net_words(result))
			elif code == 404:
				_check_failed("There's no release on GitHub yet.")
			elif code == 403 or code == 429:
				_check_failed("GitHub says too many checks came from this network. Try again in an hour.")
			elif code != 200:
				_check_failed("GitHub answered with an error (%d). Try again later." % code)
			else:
				var rel := parse_release(body.get_string_from_utf8())
				if not rel.ok:
					_check_failed(String(rel.why))
					return
				release = rel
				if String(rel.info_url) != "":
					_fetch(String(rel.info_url), "info")
				else:
					_judge()
		"info":
			if result == HTTPRequest.RESULT_SUCCESS and code == 200:
				apply_info(release, parse_info(body.get_string_from_utf8()))
			_judge()   # (without it: the release's own target commit, if it has one)
		"download":
			_downloaded(result, code)


func _check_failed(why: String) -> void:
	message = why
	_set_state("error")


func _judge() -> void:
	var v := verdict(mine, release)
	message = ""
	if v == "dev":
		_set_state("off")
	elif v == "newer" and asset().is_empty():
		message = "The newest release (%s) has no %s download." % [release.title,
				"Windows" if platform == "windows" else "Steam Deck"]
		_set_state("error")
	else:
		_set_state({"same": "none", "newer": "available", "older": "older", "unknown": "unknown"}[v])


func _downloaded(result: int, code: int) -> void:
	var part := UpdateInstall.stage_dir(target).path_join(UpdateInstall.PART)
	if result != HTTPRequest.RESULT_SUCCESS:
		_failed(net_words(result))
		return
	if code != 200:
		_failed("The download failed: the server answered %d." % code)
		return
	var got := 0
	var f := FileAccess.open(part, FileAccess.READ)
	if f != null:
		got = f.get_length()
		f.close()
	downloaded = got
	var want := int(asset().size)
	if got != want:
		var sizes := [size_text(got), size_text(want)]
		if sizes[0] == sizes[1]:   # (close: in bytes, so the two don't read the same)
			sizes = ["%d bytes" % got, "%d" % want]
		_failed("The download came out the wrong size (%s, not %s)%s. Try again." % [sizes[0], sizes[1],
				": it was cut short" if got < want else ""])
		return
	_set_state("installing")
	_thread = Thread.new()
	_thread.start(_install_job.bind(part, String(asset().get("sha256", "")), String(asset().name), platform, target))


## On a thread: check the download, unpack it, put it in place. Returns {ok, why}.
static func _install_job(part: String, sha: String, name: String, system: String, onto: String) -> Dictionary:
	var stage := UpdateInstall.stage_dir(onto)
	if sha != "" and UpdateInstall.sha256_file(part) != sha.to_lower():
		return {"ok": false, "why": "The download is damaged (its checksum doesn't match). Try again."}
	var unpacked := stage.path_join(UpdateInstall.NEW)
	UpdateInstall.remove_tree(unpacked)
	DirAccess.make_dir_recursive_absolute(unpacked)
	var u := UpdateInstall.unpack_zip(part, unpacked) if name.ends_with(".zip") \
			else UpdateInstall.unpack_tar_gz(part, unpacked)
	if not u.ok:
		return u
	DirAccess.remove_absolute(part)   # (room on the disk)
	var p := UpdateInstall.plan(system, unpacked, onto)
	if not p.ok:
		return p
	return UpdateInstall.swap(p.moves, system == "windows", stage)


func _installed(res: Dictionary) -> void:
	UpdateInstall.clear_stage(UpdateInstall.stage_dir(target))
	if not res.ok:
		_failed(String(res.why))
		return
	if platform == "windows":
		message = "Updated. Restarting ..."
		_restart_t = RESTART_DELAY
	else:
		message = "Updated. Quit, then start Slampipe again from Steam to play the new build."
	_set_state("done")


func _failed(why: String) -> void:
	UpdateInstall.clear_stage(UpdateInstall.stage_dir(target))
	message = why
	_set_state("failed")


func _process(dt: float) -> void:
	_t += dt
	if not _cleaned and _cleanup_i < CLEANUP_AT.size() and _t >= CLEANUP_AT[_cleanup_i]:
		_cleanup_i += 1
		_cleaned = UpdateInstall.cleanup(OS.get_executable_path())
	if _curl_pid > 0 and not OS.is_process_running(_curl_pid):
		_curl_done()
	if state == "downloading":
		var b := _http.get_downloaded_bytes()
		if use_curl:
			_poll_t += dt
			b = downloaded
			if _poll_t >= 0.2:
				_poll_t = 0.0
				b = _file_size(_curl_out)
		downloaded = b
		if b != _last_bytes:
			_last_bytes = b
			_stall_t = 0.0
		else:
			_stall_t += dt
			if _stall_t > STALL:
				_stop_fetch()
				_failed("The download stopped (nothing came for %d s). Check the internet connection and try again." \
						% int(STALL))
				return
		if headless_mode != "" and total > 0 and b * 4 / total > _said:
			_said = b * 4 / total
			print("update: downloading %d%% (%s of %s)" % [_said * 25, size_text(b), size_text(total)])
	elif state == "installing" and _thread != null and not _thread.is_alive():
		var res: Dictionary = _thread.wait_to_finish()
		_thread = null
		_installed(res)
	if _restart_t > 0.0:
		_restart_t -= dt
		if _restart_t <= 0.0:
			restart()


func _exit_tree() -> void:
	if _curl_pid > 0:
		OS.kill(_curl_pid)
		_curl_pid = -1
	if _thread != null:
		_thread.wait_to_finish()


# --- headless (tests) ---

## --update-check / --update-now: runs it, prints what happens, quits.
func run_headless() -> void:
	print("update: this build %s (%s)" % [stamp_text(mine), platform if platform != "" else "no install here"])
	if enabled() and headless_mode == "check":
		var waited := 0.0
		while not _cleaned and waited < 20.0:   # the old game may still be closing
			await get_tree().create_timer(0.25).timeout
			waited += 0.25
			_cleaned = UpdateInstall.cleanup(OS.get_executable_path())
		print("update: cleanup %s" % ("done" if _cleaned else "left files in use"))
	check()
	while state == "checking":
		await changed
	if not release.is_empty():
		var a := asset()
		print("update: release %s \"%s\" commit %s date %s, %s %s" % [release.tag, release.title,
				release.commit if release.commit != "" else "?", release.date if release.date != "" else "?",
				a.get("name", "no asset for " + platform), size_text(int(a.get("size", 0))) if not a.is_empty() else ""])
	var v := verdict(mine, release) if not release.is_empty() else "-"
	print("update: verdict %s, state %s%s" % [v, state, (": " + message) if message != "" else ""])
	if headless_mode == "check":
		get_tree().quit(1 if state == "error" else 0)
		return
	if state != "available":
		get_tree().quit(2 if state in ["none", "older", "unknown"] else 1)
		return
	install()
	while state in ["downloading", "installing"]:
		await changed
	print("update: %s%s" % ["installed" if state == "done" else "failed", (": " + message) if message != "" else ""])
	if state != "done":
		get_tree().quit(1)
		return
	if platform == "windows" and target == OS.get_executable_path():
		_restart_t = -1.0
		restart()   # (quits)
		return
	get_tree().quit(0)


# --- reading releases (static: tests call these) ---

## JSON text -> its value, or null (quietly: a web page instead of JSON is an answer, not an engine error).
static func _json(text: String) -> Variant:
	var j := JSON.new()
	return j.data if j.parse(text) == OK else null


static func _s(d: Dictionary, key: String) -> String:
	var v = d.get(key)
	return "" if v == null else str(v)


static func is_sha(s: String) -> bool:
	if s.length() < 7 or s.length() > 40:
		return false
	for c in s.to_lower():
		if not (c in "0123456789abcdef"):
			return false
	return true


## GitHub's "latest release" JSON -> {ok, tag, title, notes, page, published, assets: {windows, linux}, info_url,
## commit, date}, each asset {name, size, url, sha256}; commit and date are the release's target commit and day for
## now (slampipe-build.json's replace them: apply_info). {ok: false, why} when it isn't a release.
static func parse_release(text: String) -> Dictionary:
	var d = _json(text)
	if not (d is Dictionary) or not d.has("tag_name") or not (d.get("assets") is Array):
		return {"ok": false, "why": "GitHub's answer wasn't a release Slampipe understands."}
	var rel := {"ok": true, "tag": _s(d, "tag_name"), "title": _s(d, "name"), "notes": _s(d, "body"),
			"page": _s(d, "html_url"), "published": _s(d, "published_at"), "assets": {}, "info_url": "",
			"commit": "", "date": ""}
	if String(rel.title).strip_edges() == "":
		rel.title = rel.tag
	for a in d.assets:
		if not (a is Dictionary):
			continue
		var name := _s(a, "name")
		var digest := _s(a, "digest")
		var item := {"name": name, "size": int(a.get("size", 0)) if a.get("size") != null else 0,
				"url": _s(a, "browser_download_url"),
				"sha256": digest.substr(7).to_lower() if digest.begins_with("sha256:") else ""}
		if name == INFO_NAME:
			rel.info_url = item.url
			continue
		for sys in ASSETS:
			if name.begins_with(ASSETS[sys][0]) and name.ends_with(ASSETS[sys][1]) and not rel.assets.has(sys):
				rel.assets[sys] = item
	var tc := _s(d, "target_commitish")
	if is_sha(tc):
		rel.commit = tc.to_lower()
		rel.date = String(rel.published).left(10)
	return rel


## slampipe-build.json -> {ok, commit, date, files: {windows: {size, sha256}, linux: ...}}.
static func parse_info(text: String) -> Dictionary:
	var d = _json(text)
	if not (d is Dictionary) or _s(d, "commit") == "":
		return {"ok": false}
	return {"ok": true, "commit": _s(d, "commit"), "date": _s(d, "date"),
			"files": d.get("files") if d.get("files") is Dictionary else {}}


## The build file's commit and date go on the release; its checksums fill in where GitHub gave none.
static func apply_info(rel: Dictionary, info: Dictionary) -> void:
	if not info.get("ok", false):
		return
	rel.commit = info.commit
	rel.date = info.date
	for sys in (rel.get("assets", {}) as Dictionary):
		var f = (info.files as Dictionary).get(sys)
		if f is Dictionary and String(rel.assets[sys].sha256) == "" and _s(f, "sha256") != "":
			rel.assets[sys].sha256 = _s(f, "sha256").to_lower()


## This build against a release: "dev" (no stamp: never updates), "unknown" (the release doesn't say which build it
## is), "same", "older" (a different commit, but the release is from an earlier day: a build of your own ahead of
## it), or "newer". The commit decides; the day only which way a difference goes.
static func verdict(this_build: Dictionary, rel: Dictionary) -> String:
	var a := String(this_build.get("commit", ""))
	if a == "":
		return "dev"
	var b := String(rel.get("commit", ""))
	if b == "":
		return "unknown"
	if same_commit(a, b):
		return "same"
	var da := String(this_build.get("build", ""))
	var db := String(rel.get("date", ""))
	if da.length() == 10 and db.length() == 10 and db < da:
		return "older"
	return "newer"


## Two commits the same: equal, or one a short form of the other ("+changes" builds only match themselves).
static func same_commit(a: String, b: String) -> bool:
	a = a.to_lower()
	b = b.to_lower()
	if a == b:
		return true
	return is_sha(a) and is_sha(b) and (a.begins_with(b) or b.begins_with(a))


## "90a5b1f (2026-12-12)" for a build or a release.
static func stamp_text(b: Dictionary) -> String:
	var c := String(b.get("commit", ""))
	if c == "":
		return "dev run (no build stamp)"
	var d := String(b.get("build", b.get("date", "")))
	var short := c.left(7) + ("+changes" if c.ends_with("+changes") else "")
	return short + (" (%s)" % d if d != "" else "")


static func size_text(bytes: int) -> String:
	var mb := bytes / 1e6
	return ("%.1f MB" % mb) if mb < 9.95 else ("%d MB" % roundi(mb))


## The release notes' first lines, as plain text for the update screen: from the "New ..." part when there is one
## (the top of a release's notes is how to download it), the markdown taken out, each line cut to `width` letters.
static func notes(body: String, n: int = NOTE_LINES, width: int = 110) -> Array[String]:
	var lines: Array[String] = []
	for raw in body.replace("\r", "").split("\n"):
		var l := _plain(raw)
		if l != "":
			lines.append(l)
	for i in lines.size():
		if lines[i].begins_with("New "):
			lines = lines.slice(i)
			break
	var out: Array[String] = []
	for l in lines.slice(0, n):
		if l.length() > width:
			var cut: String = l.left(width)
			var sp: int = cut.rfind(" ")
			l = (cut.left(sp) if sp > width / 2 else cut).rstrip(" ,;:") + " ..."
		out.append(l)
	return out


static func _plain(line: String) -> String:
	var l := line.strip_edges()
	while l.begins_with("#"):
		l = l.substr(1)
	l = l.strip_edges()
	if l.begins_with("- ") or l.begins_with("* "):
		l = "- " + l.substr(2).strip_edges()
	var link := RegEx.create_from_string("\\[([^\\]]*)\\]\\([^)]*\\)")
	l = link.sub(l, "$1", true)
	return l.replace("**", "").replace("__", "").replace("`", "").strip_edges()


## Plain words for an HTTPRequest result.
static func net_words(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "No internet connection: couldn't find GitHub."
		HTTPRequest.RESULT_CANT_CONNECT:
			return "Couldn't connect to GitHub. Is the internet connected?"
		HTTPRequest.RESULT_CONNECTION_ERROR, HTTPRequest.RESULT_NO_RESPONSE:
			return "The connection dropped. Try again."
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "Couldn't make a secure connection to GitHub (an antivirus or network filter may be in the way)."
		HTTPRequest.RESULT_TIMEOUT:
			return "GitHub didn't answer in time. Try again."
		HTTPRequest.RESULT_CHUNKED_BODY_SIZE_MISMATCH, HTTPRequest.RESULT_BODY_DECOMPRESS_FAILED:
			return "The download was cut short. Try again."
		HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
			return "GitHub sent far more than expected."
		HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN, HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR:
			return "Couldn't save the download: is the disk full?"
		HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED:
			return "The download kept being sent elsewhere. Try again later."
	return "The connection failed (error %d). Try again." % result
