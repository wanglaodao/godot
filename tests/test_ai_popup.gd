extends SceneTree

## AI 剧本拆解弹窗集成测试。弹窗节点与中文文案、
## 打开弹窗 context 注入、本地演示端到端(剧本 → 候选 → 应用 → 可撤销)、
## 空剧本提示、弹窗打开时手动功能不受影响。
## 注:测试脚本 extends SceneTree,实例不是 Node,不能 add_child 到 root;
## await process_frame 直接使用 SceneTree 自带的 process_frame 信号。
## 注:Godot 4.7 的 lambda 按值捕获局部标量,故用字典 state 承载回调结果
## (与 test_ai_service.gd 同模式)。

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
	var scene: Control = (load("res://addons/manju_director/ui/main_screen.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	scene._on_new_shot_pressed()
	await process_frame
	# 1) AI 按钮与弹窗节点存在
	var ai_button := scene.get_node_or_null("RootLayout/RootVBox/Toolbar/AiButton")
	_check(ai_button != null, "ai button exists")
	_check(ai_button.text == "AI 剧本", "ai button text chinese")
	var popup := scene.get_node_or_null("AiPopup")
	_check(popup != null, "ai popup node exists")
	_check(popup.script_edit != null, "popup controls built in ready")
	# 1b) 端到端前置:创建演员(Fix round 1 移除「主角」回退后,本地演示
	#     只接受素材库真实存在的演员)。素材库放 ActorDefinition(actor_names
	#     来源),当前分镜 stage.actors 放实例(actor_ids_by_name 映射来源)。
	var act_def := ActorDefinition.new()
	act_def.actor_name = "阿青"
	scene.episode.actor_definitions.append(act_def)
	var act_inst := ActorInstanceData.new()
	act_inst.definition = act_def
	act_inst.actor_id = "a1"
	scene.episode.shots[0].stage.actors.append(act_inst)
	# 2) 打开弹窗:context 注入,界面就绪
	scene._on_ai_pressed()
	await process_frame
	_check(popup.visible, "ai popup opens")
	_check(popup.apply_button.disabled, "apply disabled initially")
	_check(popup.provider_option.get_item_text(0) == "本地演示", "provider option chinese")
	# 3) 端到端:本地演示生成 → 预览 → 应用
	popup.script_edit.text = "掌柜,住店。天色已晚。"
	popup.provider_option.selected = 0
	popup._on_generate_pressed()
	var deadline := Time.get_ticks_msec() + 10000
	while popup.candidate_list.item_count == 0 and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(popup.candidate_list.item_count == 2, "two candidates shown (got %d)" % popup.candidate_list.item_count)
	_check(not popup.apply_button.disabled, "apply enabled after generation")
	_check(str(popup.status_label.text).contains("候选"), "status mentions candidates")
	var before: int = scene.episode.shots.size()
	# lambda 对局部标量按值捕获,用字典 state 承载回调结果
	var state := {"applied": []}
	popup.apply_requested.connect(func(shots): state["applied"] = shots)
	popup._on_apply_pressed()
	await process_frame
	_check((state["applied"] as Array).size() == 2, "apply emits candidates")
	_check(scene.episode.shots.size() == before + 2, "shots appended")
	_check(scene.episode.shots[before].shot_name.begins_with("分镜"), "appended shot named")
	# 4) 应用后分镜可撤销
	scene.undo_action()
	await process_frame
	_check(scene.episode.shots.size() == before + 1, "undo removes last appended shot")
	# 5) 空剧本提示
	popup.script_edit.text = ""
	popup._on_generate_pressed()
	_check(str(popup.status_label.text).contains("剧本"), "empty script status")
	# 6) 手动功能不受影响:AI 弹窗打开时仍可新建分镜
	var count_before: int = scene.episode.shots.size()
	scene._on_new_shot_pressed()
	await process_frame
	_check(scene.episode.shots.size() == count_before + 1, "manual new shot unaffected while ai popup open")
	scene.queue_free()
	await process_frame
	if _failures == 0:
		print("PASS: all assertions passed")
		quit()
	else:
		print("FAILED: ", _failures, " assertions failed")
		quit(1)
