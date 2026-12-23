extends Node
## One local process per request; the drawing never leaves the machine.
signal progress(message: String)
signal finished(bytes: PackedByteArray, message: String)

const Asset := preload("res://scripts/workshop_asset.gd")
const PYTHON := "res://.hunyuan3d/venv/Scripts/pythonw.exe"
const WORKER := "res://tools/hunyuan/generate.py"
const JOBS := "user://hunyuan_jobs"
var pid := -1
var directory := ""
var elapsed := 0.0
var last_message := ""


func start(front: Image, source := PackedByteArray()) -> String:
	if pid > 0:
		return "A shape is already generating."
	if source.is_empty() and (not front or front.is_empty()):
		return "Choose a front drawing first."
	var required := [PYTHON, WORKER]
	if source.is_empty():
		required.append_array(["res://.hunyuan3d/model/config.yaml", "res://.hunyuan3d/model/model.fp16.safetensors"])
	for path in required:
		if not FileAccess.file_exists(path):
			return "Local engine missing. Run tools/hunyuan/setup.ps1 first."
	directory = JOBS.path_join(Crypto.new().generate_random_bytes(12).hex_encode())
	if DirAccess.make_dir_recursive_absolute(directory) != OK or (front and front.save_png(directory.path_join("front.png")) != OK):
		_cleanup()
		return "Could not write the input image."
	var args := PackedStringArray([ProjectSettings.globalize_path(WORKER), ProjectSettings.globalize_path(directory), "--parent", str(OS.get_process_id())])
	if not source.is_empty():
		var file := FileAccess.open(directory.path_join("source.glb"), FileAccess.WRITE)
		if not file or not file.store_buffer(source):
			file = null
			_cleanup()
			return "Could not write the source mesh."
		file.close()
		args.append("--rig")
	pid = OS.create_process(ProjectSettings.globalize_path(PYTHON), args, false)
	if pid <= 0:
		_cleanup()
		return "Could not start the local Python environment."
	last_message = ""
	elapsed = 0
	progress.emit("Starting Hunyuan3D on the local GPU..." if source.is_empty() else "Preparing the tactical T-pose...")
	return ""


func _process(delta: float) -> void:
	if pid <= 0:
		return
	elapsed += delta
	if elapsed < 0.5:
		return
	elapsed = 0.0
	# Read after sampling liveness so a freshly committed result cannot be lost.
	var running := OS.is_process_running(pid)
	var path := directory.path_join("status.json")
	var report: Variant = null
	if FileAccess.file_exists(path):
		report = JSON.parse_string(FileAccess.get_file_as_string(path))
	if report is Dictionary:
		var message := str(report.get("message", ""))
		match report.get("state"):
			"done":
				if running:
					return
				var bytes := Asset.read_glb(directory.path_join("shape.glb"))
				pid = -1
				if bytes.is_empty():
					finished.emit(bytes, "Worker returned no mesh.")
				else:
					_cleanup()
					finished.emit(bytes, message)
				return
			"error":
				if running:
					return
				pid = -1
				finished.emit(PackedByteArray(), message + "  Log: " + ProjectSettings.globalize_path(directory.path_join("worker.log")))
				return
			"running":
				if last_message != message:
					last_message = message
					progress.emit(message)
	if not running:
		pid = -1
		finished.emit(PackedByteArray(), "Local process stopped. Check " + ProjectSettings.globalize_path(directory))


func _cleanup() -> void:
	if directory.is_empty():
		return
	for file in ["front.png", "source.glb", "shape.glb", "shape.part", "worker.log", "status.tmp", "status.json"]:
		var path := directory.path_join(file)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(directory)
	directory = ""


func cancel() -> void:
	if pid > 0:
		var marker := FileAccess.open(directory.path_join("cancel"), FileAccess.WRITE)
		if marker:
			marker.close()
		pid = -1
		directory = ""


func _exit_tree() -> void:
	cancel()
