extends ColorRect

@export var start_delay: float = 1.0   # 多少秒后开始
@export var fog_speed: float = 100.0     # 每秒上升多少像素
@export var max_height: float = -10000  # 最多蔓延到哪里（上限）

var timer := 0.0
var active := false
var fog_y := 0.0

var map = null

func setup(map_node):
	print("guazai", map_node)
	map = map_node

func _ready():
	material.set_shader_parameter("active", 0.0)
	# 初始在地图底部
	fog_y = get_world_bottom()

func _process(delta):
	timer += delta

	if not active and timer >= start_delay:
		active = true
		material.set_shader_parameter("active", 1.0)

	if not active:
		return
	
	# 向上蔓延（Y减小）
	fog_y -= fog_speed * delta

	# 限制最大范围
	fog_y = max(fog_y, max_height)

	# 传给 shader
	material.set_shader_parameter("fog_y", fog_y)

	# 同步相机位置（关键）
	var cam = get_viewport().get_camera_2d()
	if cam:
		material.set_shader_parameter("camera_y", cam.global_position.y)
		
	# 删除被迷雾覆盖的chunk
	if map:
		var fog_chunk_index = int(fog_y / (map.chunk_height * map.tile_size_y()))
		print(fog_chunk_index)
		map.recycle_chunks(fog_chunk_index)


func get_world_bottom() -> float:
	if not map:
		return 0.0
	
	return map.max_chunk * map.chunk_height * map.tile_size_y()
