extends SceneTree

## 回归测试(窗口模式):素材库演员条目真实拖放到舞台。
## 背景:SubViewportContainer.mouse_target 默认 false 时 drop 静默失效
## (viewport.cpp 仅在其启用时把容器注册为 target_control)。
## 修复:stage_drop_target.gd _ready() 调用 set_mouse_target(true)。
## 本测试用真实 InputEvent 序列:按下条目 → 分步移动(超拖拽阈值)→ 松手,
## 验证 stage.actors 增加且 drop 状态被清理。
## 必须窗口模式运行(GUI exe),headless 下无真实窗口坐标;不计入 21 套常规测试。

const TMP_ACTOR_IMAGE := "user://smoke_drag_actor.png"
const ACTORS_INNER := "RootLayout/RootVBox/MainSplit/LeftLibrary/LibraryVBox/LibraryScroll/SectionActors/SectionActorsBody/SectionActorsInner"

var _failures := 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("ok: ", msg)
	else:
		_failures += 1
		print("FAIL: ", msg)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var image := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.6, 0.3, 0.5))
	image.save_png(TMP_ACTOR_IMAGE)

	var scene: Control = load("res://addons/manju_director/ui/main_screen.tscn").instantiate()
	root.add_child(scene)
	scene.visible = true
	await process_frame
	await process_frame

	var definition := ActorDefinition.new()
	definition.actor_name = "拖拽冒烟演员"
	definition.texture = ImageTexture.create_from_image(image)
	scene.episode.actor_definitions.append(definition)
	scene.refresh_actor_list()
	await process_frame
	await process_frame

	var actors_list: Control = scene.get_node(ACTORS_INNER + "/ActorList")
	_check(actors_list.get_child_count() == 1, "actor entry created in list")
	var entry: Control = actors_list.get_child(0)
	var stage_container: Control = scene.stage_viewport_container
	_check(entry != null and entry.is_visible_in_tree(), "entry visible in tree")
	_check(stage_container.is_visible_in_tree(), "stage container visible in tree")
	_check(stage_container.is_mouse_target_enabled(),
		"stage container mouse_target enabled (drop detection prerequisite)")

	var press_pos := entry.get_global_rect().get_center()
	var drop_pos := stage_container.get_global_rect().get_center()

	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = press_pos
	Input.parse_input_event(press)
	await process_frame

	for i in range(1, 21):
		var motion := InputEventMouseMotion.new()
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.position = press_pos.lerp(drop_pos, float(i) / 20.0)
		motion.relative = (press_pos.lerp(drop_pos, float(i) / 20.0) - press_pos.lerp(drop_pos, float(i - 1) / 20.0))
		Input.parse_input_event(motion)
		await process_frame
	_check(root.gui_is_dragging(), "drag active during motion sequence")

	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = drop_pos
	Input.parse_input_event(release)
	await process_frame
	await process_frame

	_check(scene.stage.actors.size() == 1, "drop created 1 actor instance (real input path)")
	_check(not root.gui_is_dragging(), "drag state cleared after release")
	_check(root.gui_get_drag_data() == null, "drag data cleared after release")

	DirAccess.remove_absolute(TMP_ACTOR_IMAGE)
	if _failures == 0:
		print("PASS: smoke drag all assertions passed")
		quit(0)
	else:
		print("FAIL: %d assertion(s) failed" % _failures)
		quit(1)
