extends SceneTree

## 行为验证(演员系统):
## 1) ActorDefinition/ActorInstanceData 数据模型与默认值;
## 2) 主界面流程:导入演员(真实文件路径,名称=文件名去扩展名)→ 列表条目 →
##    模拟拖放创建实例(StageData.actors 与舞台节点同步、drop 位置正确)→
##    移动(改 position + 同步)→ 翻转(flip_h)→ 缩放(scale)→ 删除(数组与节点树同步);
## 3) Y 排序遮挡:StageActors y_sort_enabled 开启,两个不同 y 的演员重叠处
##    「最前」者(y 较大)被命中选中;
## 4) 属性面板联动:选中显示属性,SpinBox/CheckButton 修改回写实例数据并同步节点,
##    删除按钮删除;
## 5) 模式切换:默认绘制模式(不破坏 ),切到选择模式后点击行为改变;
## 6) 键盘 Delete 删除;新建舞台清空演员实例但保留素材库(素材库归属 EpisodeData)。

const TMP_ACTOR_IMAGE := "user://test_actor_source.png"

const STAGE_VP := "RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox"
const STAGE_ACTORS := "RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox/StageViewportWrap/StageViewportContainer/StageViewport/StageRoot/StageActors"
const ACTORS_INNER := "RootLayout/RootVBox/MainSplit/LeftLibrary/LibraryVBox/LibraryScroll/SectionActors/SectionActorsBody/SectionActorsInner"
const PROPS_VBOX := "RootLayout/RootVBox/MainSplit/RightArea/RightSplit/PropertiesPanel/PropertiesVBox"

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_domain_models()
	await _test_main_screen_actors()
	if _failures.is_empty():
		print("PASS: all assertions passed")
		quit(0)
	else:
		for f in _failures:
			print("FAIL: " + f)
		quit(1)


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)
	else:
		print("ok: " + msg)


func _make_actor_image() -> Image:
	var image := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.6, 0.3, 0.5))
	return image


func _test_domain_models() -> void:
	print("== actor data models ==")
	var definition := ActorDefinition.new()
	_check(definition.actor_name == "演员", "ActorDefinition default name == 演员")
	_check(definition.texture == null, "ActorDefinition default texture == null")
	_check(definition.foot_offset == Vector2.ZERO, "ActorDefinition default foot_offset == ZERO")

	var data := ActorInstanceData.new()
	_check(data.definition == null, "ActorInstanceData default definition == null")
	_check(data.position == Vector2.ZERO, "ActorInstanceData default position == ZERO")
	_check(data.scale == Vector2.ONE, "ActorInstanceData default scale == ONE")
	_check(not data.flip_h and not data.flip_v, "ActorInstanceData default flips off")
	_check(data.z_index == 0, "ActorInstanceData default z_index == 0")

	var episode := EpisodeData.new()
	_check(episode.actor_definitions.is_empty(), "new episode has no actor definitions")
	_check(episode.stage == null, "new episode has no stage yet")

	var stage := StageData.new()
	_check(stage.actors.is_empty(), "new stage has no actor instances")


func _test_main_screen_actors() -> void:
	print("== main screen actor flow ==")
	var scene: Control = load("res://addons/manju_director/ui/main_screen.tscn").instantiate()
	root.add_child(scene)
	await process_frame

	var container: SubViewportContainer = scene.get_node(STAGE_VP + "/StageViewportWrap/StageViewportContainer")
	var stage_actors: Node2D = scene.get_node(STAGE_ACTORS)
	var actors_list: VBoxContainer = scene.get_node(ACTORS_INNER + "/ActorList")
	var actors_empty: Label = scene.get_node(ACTORS_INNER + "/ActorEmptyLabel")
	var props_box: VBoxContainer = scene.get_node(PROPS_VBOX + "/ActorPropsBox")
	var placeholder: Label = scene.get_node(PROPS_VBOX + "/PropertiesPlaceholder")
	var mode_button: Button = scene.get_node(STAGE_VP + "/StageToolbar/ModeToggleButton")
	var hint_label: Label = scene.get_node(STAGE_VP + "/StageToolbar/StageHintLabel")

	_check(scene.get_node(ACTORS_INNER + "/ImportActorButton") != null, "导入演员 button exists")
	_check(scene.get_node("ActorFileDialog").title == "选择角色图片", "ActorFileDialog title == 选择角色图片")
	_check(actors_empty.visible and actors_list.get_child_count() == 0, "演员 section shows 暂无素材 initially")
	_check(not props_box.visible and placeholder.visible, "properties placeholder shown, actor props hidden")
	_check(scene._stage_mode == scene.STAGE_MODE_DRAW, "default stage mode == draw (painting preserved)")
	_check(mode_button.text == "选择模式", "mode button shows switch-to text 选择模式")
	_check(stage_actors.y_sort_enabled, "StageActors y_sort_enabled == true")

	# ---- 导入演员(真实文件路径) ----
	var image := _make_actor_image()
	var err := image.save_png(TMP_ACTOR_IMAGE)
	_check(err == OK, "save temp actor png (err=%d)" % err)
	scene._on_actor_file_selected(ProjectSettings.globalize_path(TMP_ACTOR_IMAGE))
	_check(scene.episode.actor_definitions.size() == 1, "import stores 1 actor definition")
	var definition: ActorDefinition = scene.episode.actor_definitions[0]
	_check(definition.actor_name == "test_actor_source", "actor name == filename without extension")
	_check(definition.texture != null, "actor definition has texture")
	_check(actors_list.get_child_count() == 1 and (actors_list.get_child(0) as Button).text == "test_actor_source",
		"actor list shows imported entry with name")
	_check(not actors_empty.visible, "暂无素材 placeholder hidden after import")
	_check(hint_label.text == "已导入演员:test_actor_source", "import hint shown")

	var drop_pos := container.size * Vector2(0.4, 0.35)
	var expected_stage_pos := drop_pos * Vector2(scene.stage.width, scene.stage.height) / container.size

	# ---- 拖放链路:条目拖拽数据 + 舞台容器接收 ----
	var entry: Button = actors_list.get_child(0)
	var drag_data: Dictionary = entry._get_drag_data(Vector2.ZERO)
	_check(drag_data.get("type") == "actor_definition" and drag_data.get("definition") == definition,
		"entry drag data carries actor definition")
	var drop_container: StageDropTarget = scene.stage_viewport_container
	_check(not drop_container._can_drop_data(drop_pos, {"type": "tileset"}),
		"stage container rejects non-actor drag data")
	var drop_data := {"type": "actor_definition", "definition": definition}
	_check(drop_container._can_drop_data(drop_pos, drop_data), "stage container accepts actor drag data")

	# ---- 模拟拖放创建实例(真实链路:_drop_data → signal → 创建) ----
	drop_container._drop_data(drop_pos, drop_data)
	_check(scene.stage.actors.size() == 1, "drop creates 1 actor instance")
	var data: ActorInstanceData = scene.stage.actors[0]
	var sprite: Sprite2D = scene._actor_sprite_by_data[data]
	_check(data.definition == definition, "instance references definition")
	_check(data.position.is_equal_approx(expected_stage_pos), "instance position == drop stage position")
	_check(data.scale == Vector2.ONE and not data.flip_h and not data.flip_v, "instance defaults (scale/flip)")
	_check(sprite.texture == definition.texture, "sprite texture == definition texture")
	_check(sprite.position.is_equal_approx(expected_stage_pos), "sprite position == instance position")
	_check(sprite.get_parent() == stage_actors, "sprite parent == StageActors")
	_check(sprite.z_index == 0, "sprite z_index == 0 (y-sort decides occlusion)")
	_check(scene._selected_actor == data, "dropped actor auto-selected")
	_check(props_box.visible and not placeholder.visible, "properties panel shows actor after selection")
	_check((props_box.get_node("ActorPropsName") as Label).text == "test_actor_source", "props name label == actor name")

	# ---- 移动:改 position + 同步 ----
	data.position = Vector2(300, 400)
	scene.apply_actor_transform(data)
	_check(sprite.position == Vector2(300, 400), "move: sprite follows data position")

	# ---- 属性面板回写:位置 SpinBox ----
	var pos_x_spin: SpinBox = props_box.get_node("ActorPropsPosXRow/PosXSpin")
	pos_x_spin.value = 350.0
	_check(data.position.x == 350.0 and sprite.position.x == 350.0, "props PosX spinbox writes data + sprite")

	# ---- 翻转 ----
	data.flip_h = true
	scene.apply_actor_transform(data)
	_check(sprite.flip_h, "flip_h applied to sprite")
	var flip_h_check: CheckButton = props_box.get_node("ActorPropsFlipRow/FlipHCheck")
	flip_h_check.button_pressed = true
	_check(data.flip_h and sprite.flip_h, "props 水平翻转 toggles data + sprite")
	flip_h_check.button_pressed = false
	_check(not data.flip_h and not sprite.flip_h, "props 水平翻转 untoggles")
	var flip_v_check: CheckButton = props_box.get_node("ActorPropsFlipRow/FlipVCheck")
	flip_v_check.button_pressed = true
	_check(data.flip_v and sprite.flip_v, "props 垂直翻转 toggles data + sprite")

	# ---- 缩放(SpinBox 值会按 step 网格取整,用近似比较) ----
	var scale_x_spin: SpinBox = props_box.get_node("ActorPropsScaleXRow/ScaleXSpin")
	scale_x_spin.value = 2.0
	_check(is_equal_approx(data.scale.x, 2.0) and is_equal_approx(sprite.scale.x, 2.0),
		"props ScaleX spinbox writes data + sprite")
	var scale_y_spin: SpinBox = props_box.get_node("ActorPropsScaleYRow/ScaleYSpin")
	scale_y_spin.value = 0.5
	_check(is_equal_approx(data.scale.y, 0.5) and is_equal_approx(sprite.scale.y, 0.5),
		"props ScaleY spinbox writes data + sprite")

	# ---- 选择模式点击选中/取消选中(真实事件路径) ----
	mode_button.pressed.emit()
	_check(scene._stage_mode == scene.STAGE_MODE_SELECT, "mode toggled to select")
	_check(mode_button.text == "绘制模式", "mode button text now 绘制模式")

	var click_actor := InputEventMouseButton.new()
	click_actor.button_index = MOUSE_BUTTON_LEFT
	click_actor.pressed = true
	click_actor.position = container.size * Vector2(350.0 / scene.stage.width, 400.0 / scene.stage.height)
	container.gui_input.emit(click_actor)
	_check(scene._selected_actor == data, "select-mode left click on actor selects it")

	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = click_actor.position
	container.gui_input.emit(release)

	# ---- 回归:释放事件丢失(鼠标在容器外松开)后,无左键掩码的移动不应拖拽演员 ----
	var stuck_press := InputEventMouseButton.new()
	stuck_press.button_index = MOUSE_BUTTON_LEFT
	stuck_press.pressed = true
	stuck_press.position = click_actor.position
	container.gui_input.emit(stuck_press)
	_check(scene._dragging_actor, "press over actor starts drag")
	var prev_drag_pos := data.position
	var ghost_motion := InputEventMouseMotion.new()
	ghost_motion.position = container.size * Vector2(600.0 / scene.stage.width, 600.0 / scene.stage.height)
	container.gui_input.emit(ghost_motion)
	_check(data.position == prev_drag_pos and sprite.position == prev_drag_pos,
		"motion without left button mask does not drag actor (drag state guarded)")
	var stuck_release := InputEventMouseButton.new()
	stuck_release.button_index = MOUSE_BUTTON_LEFT
	stuck_release.pressed = false
	stuck_release.position = click_actor.position
	container.gui_input.emit(stuck_release)
	_check(not scene._dragging_actor, "release clears drag state")

	var click_empty := InputEventMouseButton.new()
	click_empty.button_index = MOUSE_BUTTON_LEFT
	click_empty.pressed = true
	click_empty.position = container.size * Vector2(0.05, 0.05)
	container.gui_input.emit(click_empty)
	_check(scene._selected_actor == null, "select-mode click on empty deselects")
	_check(not props_box.visible and placeholder.visible, "props placeholder restored after deselect")

	# ---- 删除(属性面板按钮)→ 数组与节点树同步 ----
	scene.select_actor(data)
	var delete_button: Button = props_box.get_node("ActorPropsDeleteButton")
	delete_button.pressed.emit()
	await process_frame
	_check(scene.stage.actors.is_empty(), "delete removes instance from stage.actors")
	_check(scene._actor_sprite_by_data.is_empty(), "delete removes sprite mapping")
	_check(not is_instance_valid(sprite), "delete frees sprite node")
	_check(scene._selected_actor == null and not props_box.visible, "delete clears selection and props")

	# ---- Y 排序遮挡:两个演员不同 y,重叠处命中「最前」(y 较大)者 ----
	var front: ActorInstanceData = scene.create_actor_instance(definition, Vector2(500, 690))
	var back: ActorInstanceData = scene.create_actor_instance(definition, Vector2(500, 600))
	_check(scene.stage.actors.size() == 2, "two actors created for occlusion test")
	_check(scene._actor_sprite_by_data[front].get_parent() == stage_actors
		and scene._actor_sprite_by_data[back].get_parent() == stage_actors, "both sprites under StageActors")
	_check(scene._actor_at_stage_pos(Vector2(500, 650)) == front,
		"overlap point picks front actor (larger y, y-sort in front)")
	_check(scene._actor_at_stage_pos(Vector2(500, 560)) == back,
		"point only inside back actor picks back actor")

	# ---- 键盘 Delete ----
	scene.select_actor(front)
	var del_key := InputEventKey.new()
	del_key.keycode = KEY_DELETE
	del_key.pressed = true
	scene._unhandled_key_input(del_key)
	_check(scene.stage.actors.size() == 1 and scene.stage.actors[0] == back, "Delete key removes selected actor")

	# ---- 新建舞台清空实例但保留素材库(归属语义) ----
	var new_button: Button = scene.get_node(STAGE_VP + "/StageToolbar/StageNewButton")
	new_button.pressed.emit()
	var confirm_button: Button = scene.get_node("StageSettingsPopup/PopupVBox/PopupButtons/ConfirmButton")
	confirm_button.pressed.emit()
	await process_frame
	_check(scene.episode.actor_definitions.size() == 1, "new stage keeps actor library (episode-level)")
	_check(scene.stage.actors.is_empty(), "new stage clears actor instances")
	_check(actors_list.get_child_count() == 1 and not actors_empty.visible,
		"actor library entries survive new stage")
	_check(scene._selected_actor == null and not props_box.visible, "selection cleared after new stage")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_ACTOR_IMAGE))
	scene.queue_free()
	await process_frame
	await process_frame
