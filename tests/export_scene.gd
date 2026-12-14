extends SceneTree
## Exports one scene to a Babylon module without opening the editor.
##
##   godot --headless --path <project> -s res://tests/export_scene.gd -- <scene.tscn> <out.js>
##
## Exits with code 1 if the scene can't be loaded or the file can't be written.

const Exporter := preload("res://addons/babylon_export/exporter.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		printerr("usage: -- <res://scene.tscn> <res://out.js>")
		quit(1)
		return
	var packed := load(args[0]) as PackedScene
	if packed == null:
		printerr("Could not load scene: ", args[0])
		quit(1)
		return
	var root := packed.instantiate()
	var exporter = Exporter.new()
	var err: Error = exporter.export_to_file(root, args[1])
	for w in exporter.warnings:
		print("WARNING: ", w)
	root.free()
	if err != OK:
		printerr("Could not write %s (%s)" % [args[1], error_string(err)])
		quit(1)
		return
	print("Wrote ", args[1])
	quit(0)
