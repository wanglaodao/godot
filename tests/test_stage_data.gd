extends SceneTree

## 行为验证:StageData/MapLayerData 数据模型与序列化回环,
## 以及主界面舞台(SubViewport + 四层 TileMapLayer + 图层行 + 新建舞台弹窗)验证。

const SAVE_PATH := "user://test_stage.tres"

const STAGE_VP := "RootLayout/RootVBox/MainSplit/RightArea/RightSplit/StagePanel/StageVBox"
const MAPS_LIST := "RootLayout/RootVBox/MainSplit/LeftLibrary/LibraryVBox/LibraryScroll/SectionMaps/SectionMapsBody/SectionMapsInner/SectionMapsList"

var _failures: Array[String] = []


func _init() -> void:
	# _init 阶段场景树尚未激活,延后到主循环启动后再测。
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_domain_model()
	await _test_main_screen_stage()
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


func _test_domain_model() -> void:
	print("== stage data model ==")
	var stage := StageData.new()
	_check(stage.width == 1920.0, "default width == 1920")
	_check(stage.height == 1080.0, "default height == 1080")
	_check(stage.layers.size() == 4, "stage has 4 default layers")
	var expected := [
		[MapLayerData.TYPE_GROUND, "地面"],
		[MapLayerData.TYPE_WALL, "墙体"],
		[MapLayerData.TYPE_DECOR, "装饰"],
		[MapLayerData.TYPE_FOREGROUND, "前景"],
	]
	for i in expected.size():
		_check(stage.layers[i].layer_type == expected[i][0] and stage.layers[i].layer_name == expected[i][1],
			"layer %d: type %d name %s" % [i, expected[i][0], expected[i][1]])
	_check(stage.layers[0].visible, "layer 0 visible by default")
	_check(stage.layers[0].tile_data.is_empty(), "layer 0 tile_data empty by default")

	stage.width = 1280.0
	stage.height = 720.0
	stage.layers[1].visible = false
	stage.layers[2].tile_data = PackedByteArray([1, 2, 3])
	var err := ResourceSaver.save(stage, SAVE_PATH)
	_check(err == OK, "ResourceSaver.save returned OK (err=%d)" % err)

	var loaded: StageData = ResourceLoader.load(SAVE_PATH)
	_check(loaded != null, "ResourceLoader.load returned non-null")
	if loaded != null:
		_check(loaded.width == 1280.0 and loaded.height == 720.0, "loaded width/height match")
		_check(loaded.layers.size() == 4, "loaded has 4 layers (no duplication from _init)")
		_check(loaded.layers[1].layer_type == MapLayerData.TYPE_WALL, "loaded layer1 type == WALL")
		_check(not loaded.layers[1].visible, "loaded layer1 visible == false")
		_check(loaded.layers[2].tile_data == PackedByteArray([1, 2, 3]), "loaded layer2 tile_data matches")
		_check(loaded.layers[3].layer_name == "前景", "loaded layer3 name == 前景")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func _test_main_screen_stage() -> void:
	print("== main screen stage ==")
	var scene: Control = load("res://addons/manju_director/ui/main_screen.tscn").instantiate()
	root.add_child(scene)
	await process_frame

	var viewport_container: SubViewportContainer = scene.get_node(STAGE_VP + "/StageViewportWrap/StageViewportContainer")
	var viewport: SubViewport = scene.get_node(STAGE_VP + "/StageViewportWrap/StageViewportContainer/StageViewport")
	var stage_root: Node2D = scene.get_node(STAGE_VP + "/StageViewportWrap/StageViewportContainer/StageViewport/StageRoot")
	_check(viewport_container.stretch, "SubViewportContainer.stretch == true")
	_check(viewport.size.x > 0 and viewport.size.y > 0, "SubViewport has nonzero size (follows container)")
	_check(stage_root.scale == Vector2(viewport.size) / Vector2(1920, 1080),
		"stage root scaled to fill viewport (1920x1080)")

	var layer_names := ["LayerGround", "LayerWall", "LayerDecor", "LayerForeground"]
	for name in layer_names:
		var tilemap := scene.get_node_or_null(STAGE_VP + "/StageViewportWrap/StageViewportContainer/StageViewport/StageRoot/" + name)
		_check(tilemap != null and tilemap is TileMapLayer, "node %s exists and is TileMapLayer" % name)
	_check(scene.get_node_or_null(STAGE_VP + "/StageViewportWrap/StageViewportContainer/StageViewport/StageRoot/StageBackground") != null,
		"StageBackground ColorRect exists")

	var undo_button: Button = scene.get_node("RootLayout/RootVBox/Toolbar/UndoButton")
	var preview_button: Button = scene.get_node("RootLayout/RootVBox/Toolbar/PreviewButton")
	var export_button: Button = scene.get_node("RootLayout/RootVBox/Toolbar/ExportButton")
	_check(undo_button.disabled and preview_button.disabled,
		"撤销/预览 remain disabled")
	_check(not export_button.disabled, "导出 enabled (phase 5)")

	var maps_list: VBoxContainer = scene.get_node(MAPS_LIST)
	_check(maps_list.get_child_count() == 4, "map section has 4 layer rows")
	var ground_select: Button = maps_list.get_child(0).get_child(0)
	var ground_visible: CheckButton = maps_list.get_child(0).get_child(1)
	_check(ground_select.text == "地面", "first row select text == 地面")
	_check(ground_select.button_pressed, "ground row selected by default")
	_check(ground_visible.button_pressed, "ground visibility checked by default")

	var ground_tilemap: TileMapLayer = scene.get_node(STAGE_VP + "/StageViewportWrap/StageViewportContainer/StageViewport/StageRoot/LayerGround")
	_check(ground_tilemap.visible, "ground TileMapLayer visible")

	ground_visible.button_pressed = false
	_check(not ground_tilemap.visible, "unchecking row hides ground TileMapLayer")

	ground_visible.button_pressed = true
	_check(ground_tilemap.visible, "rechecking row shows ground TileMapLayer")

	var new_button: Button = scene.get_node(STAGE_VP + "/StageToolbar/StageNewButton")
	new_button.pressed.emit()
	var popup: Popup = scene.get_node("StageSettingsPopup")
	_check(popup.visible, "新建舞台 popup visible after click")

	var width_spin: SpinBox = scene.get_node("StageSettingsPopup/PopupVBox/WidthRow/WidthSpin")
	var height_spin: SpinBox = scene.get_node("StageSettingsPopup/PopupVBox/HeightRow/HeightSpin")
	var confirm_button: Button = scene.get_node("StageSettingsPopup/PopupVBox/PopupButtons/ConfirmButton")
	width_spin.value = 1280.0
	height_spin.value = 720.0
	confirm_button.pressed.emit()

	_check(not popup.visible, "popup hidden after confirm")
	_check(stage_root.scale == Vector2(viewport.size) / Vector2(1280, 720),
		"stage root rescaled for 1280x720 stage")
	_check(ground_tilemap.visible, "new stage layers visible by default")
	await process_frame
	_check(maps_list.get_child_count() == 4, "layer rows rebuilt after new stage")
	var size_label: Label = scene.get_node(STAGE_VP + "/StageToolbar/StageSizeLabel")
	_check(size_label.text == "1280 × 720", "size label shows 1280 × 720")

	await create_timer(1.7).timeout
	_check(new_button.text == "新建舞台", "新建舞台 button text restored after feedback")

	scene.queue_free()
