class_name FakeAiProvider
extends RefCounted

## 本地假数据 AI Provider( ):不联网、不产生费用。
## 按剧本句子数生成候选分镜 JSON,结构与 OpenAI 返回体一致,用于
## 测试与离线演示完整流程(JSON → 校验 → 预览 → 确认)。
## 鸭子类型实现 AiProvider 接口:generate_shots/cancel/display_name。
const MAX_SHOTS := 5
const ANIM_NAME := "挥手"

var cancelled := false


func display_name() -> String:
	return "本地演示"


func cancel() -> void:
	cancelled = true


func generate_shots(script_text: String, context: Dictionary) -> Dictionary:
	if cancelled:
		return {"ok": false, "raw_json": "", "error": "已取消"}
	var actor_names: Array = context.get("actor_names", [])
	if actor_names.is_empty():
		return {"ok": false, "raw_json": "", "error": "素材库没有演员,请先导入演员再生成"}
	var sentences := _split_sentences(script_text)
	if sentences.is_empty():
		return {"ok": false, "raw_json": "", "error": "剧本内容为空,请先输入剧本"}
	var stage_size: Vector2 = context.get("stage_size", Vector2(1920, 1080))
	var shots := []
	var count := mini(sentences.size(), MAX_SHOTS)
	for i in count:
		var speaker: String = actor_names[i % actor_names.size()]
		var cmds := []
		var t := 0.0
		cmds.append({"type": "say", "actor": speaker, "time": t, "duration": 2.0, "text": sentences[i]})
		t += 2.0
		cmds.append({"type": "wait", "time": t, "duration": 0.5})
		t += 0.5
		cmds.append({"type": "move_to", "actor": speaker, "time": t, "duration": 1.5,
			"position": [stage_size.x / 2.0, stage_size.y / 2.0]})
		t += 1.5
		cmds.append({"type": "play_animation", "actor": speaker, "time": t,
			"duration": 1.0, "animation": ANIM_NAME})
		t += 1.0
		shots.append({"name": "分镜 %d" % (i + 1), "duration": ceili(t), "commands": cmds})
	return {"ok": true, "raw_json": JSON.stringify({"shots": shots}), "error": ""}


## 按句子切分(保留句末标点,便于台词回显),过滤空白片段。
## 逐字符扫描:遇到句末标点(。!?；;)即收尾;结尾无标点的残余也作为一句。
func _split_sentences(text: String) -> Array:
	var sents := []
	var cur := ""
	for ch in text:
		cur += ch
		if ch in "。!?；;":
			var trimmed := cur.strip_edges()
			if not trimmed.is_empty():
				sents.append(trimmed)
			cur = ""
	var rest := cur.strip_edges()
	if not rest.is_empty():
		sents.append(rest)
	return sents
