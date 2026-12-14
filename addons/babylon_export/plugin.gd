@tool
extends EditorPlugin
## Watches the edited scene and writes <output_dir>/<scene_name>.scene.js
## every time the scene changes (debounced) or is saved.

const Exporter := preload("res://addons/babylon_export/exporter.gd")

const SETTING_DIR := "babylon_export/output_dir"
const SETTING_LIVE := "babylon_export/export_on_change"
const MENU_ITEM := "Export Scene to Babylon.js"
const MENU_BEHAVIOR := "Create JS Behavior for Selected Node"
const BEHAVIOR_DIR := "res://behaviors"
const DEBOUNCE_SEC := 0.4

var _timer: Timer


func _enter_tree() -> void:
	_add_setting(SETTING_DIR, "res://web/src/generated", TYPE_STRING, PROPERTY_HINT_DIR)
	_add_setting(SETTING_LIVE, true, TYPE_BOOL)

	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = DEBOUNCE_SEC
	_timer.timeout.connect(_on_debounce_timeout)
	add_child(_timer)

	# history_changed fires when an edit is committed (moving nodes, inspector
	# changes, adding/deleting nodes); version_changed fires on undo/redo.
	get_undo_redo().history_changed.connect(_on_scene_edited)
	get_undo_redo().version_changed.connect(_on_scene_edited)
	scene_changed.connect(_on_scene_changed)
	scene_saved.connect(_on_scene_saved)
	add_tool_menu_item(MENU_ITEM, _on_menu_export)
	add_tool_menu_item(MENU_BEHAVIOR, create_behavior_for_selected)
	EditorInterface.get_resource_filesystem().filesystem_changed.connect(write_behavior_registry)
	_allow_js_in_script_editor()
	write_behavior_registry()


func _exit_tree() -> void:
	remove_tool_menu_item(MENU_ITEM)
	remove_tool_menu_item(MENU_BEHAVIOR)
	EditorInterface.get_resource_filesystem().filesystem_changed.disconnect(write_behavior_registry)
	get_undo_redo().history_changed.disconnect(_on_scene_edited)
	get_undo_redo().version_changed.disconnect(_on_scene_edited)
	scene_changed.disconnect(_on_scene_changed)
	scene_saved.disconnect(_on_scene_saved)
	_timer.queue_free()


func _on_scene_edited() -> void:
	if ProjectSettings.get_setting(SETTING_LIVE, true):
		_timer.start()


func _on_scene_changed(_root: Node) -> void:
	_on_scene_edited()


func _on_debounce_timeout() -> void:
	export_current_scene(false)


func _on_scene_saved(_path: String) -> void:
	export_current_scene(true)


func _on_menu_export() -> void:
	export_current_scene(true)


func export_current_scene(report_warnings: bool) -> void:
	var root: Node = EditorInterface.get_edited_scene_root()
	if root == null or root.scene_file_path.is_empty():
		return  # nothing open, or a scene that has never been saved
	var out_dir: String = ProjectSettings.get_setting(SETTING_DIR, "res://web/src/generated")
	var out_path: String = out_dir.path_join(root.scene_file_path.get_file().get_basename() + ".scene.js")
	var exporter = Exporter.new()
	var err: Error = exporter.export_to_file(root, out_path)
	if err != OK:
		push_error("[babylon_export] Could not write %s (%s)" % [out_path, error_string(err)])
		return
	if report_warnings:
		for w in exporter.warnings:
			push_warning("[babylon_export] " + w)
		print("[babylon_export] Wrote ", out_path)


## Lets .js files open in Godot's script editor (as text).
func _allow_js_in_script_editor() -> void:
	var es := EditorInterface.get_editor_settings()
	var key := "docks/filesystem/textfile_extensions"
	var exts: String = es.get_setting(key)
	if not "js" in exts.split(","):
		es.set_setting(key, exts + ",js")


## Writes <output_dir>/behaviors.js, which exports every res://behaviors/*.js
## class under its file name, so behaviors never need registering by hand.
func write_behavior_registry() -> void:
	var names := PackedStringArray()
	var dir := DirAccess.open(BEHAVIOR_DIR)
	if dir != null:
		for f in dir.get_files():
			if f.get_extension() == "js":
				var behavior := f.get_basename()
				if behavior.is_valid_identifier():
					names.append(behavior)
				else:
					push_warning("[babylon_export] %s/%s: file name must be a valid JS identifier." % [BEHAVIOR_DIR, f])
	names.sort()
	var lines := PackedStringArray(["// AUTO-GENERATED from res://behaviors/*.js. Do not edit."])
	for behavior in names:
		lines.append('export { default as %s } from "@behaviors/%s.js";' % [behavior, behavior])
	var code := "\n".join(lines) + "\n"
	var out_dir: String = ProjectSettings.get_setting(SETTING_DIR, "res://web/src/generated")
	var out_path := out_dir.path_join("behaviors.js")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	if FileAccess.file_exists(out_path) and FileAccess.get_file_as_string(out_path) == code:
		return
	var file := FileAccess.open(out_path, FileAccess.WRITE)
	if file != null:
		file.store_string(code)


## Creates res://behaviors/<NodeName>.js from a template (if it doesn't exist yet)
## and sets the node's "behavior" metadata to it, as an undoable action.
func create_behavior_for_selected() -> void:
	var selected := EditorInterface.get_selection().get_selected_nodes()
	if selected.is_empty():
		push_warning("[babylon_export] Select a node first.")
		return
	var node: Node = selected[0]
	var behavior := str(node.name).to_pascal_case()
	if not behavior.is_valid_identifier():
		behavior = "Behavior" + behavior
	var path := BEHAVIOR_DIR.path_join(behavior + ".js")
	if not FileAccess.file_exists(path):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BEHAVIOR_DIR))
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(_behavior_template(behavior, node))
		file.close()

	var ur := get_undo_redo()
	ur.create_action("Attach JS behavior " + behavior)
	ur.add_do_method(node, "set_meta", "behavior", behavior)
	if node.has_meta("behavior"):
		ur.add_undo_method(node, "set_meta", "behavior", node.get_meta("behavior"))
	else:
		ur.add_undo_method(node, "remove_meta", "behavior")
	ur.commit_action()

	EditorInterface.get_resource_filesystem().update_file(path)
	write_behavior_registry()
	print("[babylon_export] %s -> %s (open it from the FileSystem dock)" % [node.name, path])


func _behavior_template(behavior: String, node: Node) -> String:
	return """import * as BABYLON from "@babylonjs/core";

// Attached to the Godot node "%s" (%s).
// props = the node's "props" metadata in Godot (Inspector > Add Metadata).
export default class %s {
  constructor(node, props, { scene, nodes }) {
    this.node = node;      // the Babylon node built from the Godot node
    this.props = props;
    this.scene = scene;
    this.nodes = nodes;    // every node in the scene, keyed by Godot path
  }

  // Called once, after every behavior in the scene has been created.
  start() {}

  // Called every frame. dt = seconds since the last frame.
  update(dt) {}
}
""" % [node.name, node.get_class(), behavior]


func _add_setting(setting: String, default_value: Variant, type: int, hint: int = PROPERTY_HINT_NONE) -> void:
	if not ProjectSettings.has_setting(setting):
		ProjectSettings.set_setting(setting, default_value)
	ProjectSettings.set_initial_value(setting, default_value)
	ProjectSettings.add_property_info({"name": setting, "type": type, "hint": hint})
