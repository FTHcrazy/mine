extends ColorRect

@export var start_delay: float = 1.0   # 多少秒后开始
@export var fog_speed: float = 100.0     # 每秒上升多少像素
@export var max_height: float = -10000  # 最多蔓延到哪里（上限）

@export var player_block_offset: float = 24.0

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

	# 已被迷雾覆盖（并且地块已删除）的区域，不允许玩家再进入。
	# 迷雾覆盖区域：world_y > fog_y（屏幕向下为正）。
	var player = get_tree().get_first_node_in_group("player")
	if player:
		var max_player_y := fog_y + player_block_offset
		if player.global_position.y > max_player_y:
			player.global_position.y = max_player_y
			if player is CharacterBody2D:
				player.velocity = Vector2(player.velocity.x, min(player.velocity.y, 0.0))

	# 同步相机位置（关键）
	# shader 中 world_y = screen_y + camera_y。
	# 这里传入“视口顶部的世界 y”，避免相机移动导致迷雾产生额外偏移。
	var cam = get_viewport().get_camera_2d()
	if cam:
		var viewport_h := get_viewport_rect().size.y
		material.set_shader_parameter("camera_y", cam.global_position.y - viewport_h * 0.5)
		
	# 删除被迷雾覆盖的chunk
	if map:
		var chunk_px := float(map.chunk_height * map.tile_size_y())
		var fog_chunk_index := int(floor(fog_y / chunk_px))
		var player_chunk_index := 0
		if player:
			player_chunk_index = int(floor(player.global_position.y / chunk_px))
		print(fog_chunk_index)
		map.recycle_chunks(fog_chunk_index, player_chunk_index)


func get_world_bottom() -> float:
	if not map:
		return 0.0
	
	return map.max_chunk * map.chunk_height * map.tile_size_y()
