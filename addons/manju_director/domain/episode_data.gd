class_name EpisodeData
extends Resource

## 剧集数据:剧集名称 + 分镜列表 + 演员素材库 + 当前舞台。保存/加载以本资源为核心。
## @export 使字段可被 ResourceSaver 序列化。

@export var episode_name: String = ""
@export var shots: Array[ShotData] = []
## 演员素材库(跨分镜):演员定义列表。 起从 StageData 上移至此——
## 素材库条目跨分镜共用,「新建舞台」只清空演员实例、不清空素材库。
@export var actor_definitions: Array[ActorDefinition] = []
## 当前舞台(分镜级内容:尺寸/图层/瓦片集元数据/演员实例)。
## 为单舞台模型;若 起每分镜需要独立舞台,再调整归属。
@export var stage: StageData
