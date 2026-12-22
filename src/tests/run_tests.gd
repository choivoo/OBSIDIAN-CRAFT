extends SceneTree
## godot --headless --path . --script src/tests/run_tests.gd [-- --only=content,craft]
func _init() -> void: process_frame.connect(go, CONNECT_ONE_SHOT)
func go() -> void:
	var sc: GDScript = load("res://src/tests/suite.gd")
	if sc == null or not sc.can_instantiate(): print("FAIL suite did not compile"); quit(2)
	else: root.add_child(sc.new())
