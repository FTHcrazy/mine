extends Node2D

# --- 配置 ---
@export var chunk_height: int = 20       # 区块高度（瓦片数，纵向生成）
@export var map_width: int = 100         # 地图宽度（瓦片数，横向限制）
@export var noise_seed: int = 12345
@export var player_start_x: int = 50
@export var player_start_y: int = 0
@export var max_chunk: int = 0   # 底部（最大值）

# --- LOD 配置 ---
@export var lod_close_dist: int = 5      # 近处区块距离（显示所有细节）
@export var lod_far_dist: int = 15       # 远处区块距离（仅显示地形）

# --- 引用所有图层 ---
# 假设层级结构：Water(底层) -> Sand -> Grass -> Soil(顶层)
@onready var layers = {
	"water": $WaterLayer,
	"sand": $SandLayer,
	"grass": $GrassLayer,
	"soil": $SoilLayer
}
@onready var miwu = $"../Fog".get_node("ColorRect")
@onready var map = $"."

# 地形常量（对应 TileSet 中 Terrain 的索引）
const TERRAIN_WATER = 0
const TERRAIN_SAND = 1
const TERRAIN_GRASS = 2
const TERRAIN_SOIL = 3

var noise = FastNoiseLite.new()
var loaded_chunks = {} # 记录已加载的区块索引 -> 区块数据(可选)
var generation_queue = [] # 待生成的区块队列
var is_generating = false

var pending_chunk_removals := {}

var max_rows_per_frame = 4


func _ready():
	noise.seed = noise_seed
	noise.frequency = 0.05
	noise.fractal_octaves = 2
	
	await get_tree().process_frame
	miwu.setup(map)
	
	var start_chunk = int(player_start_y / chunk_height)
	
	# ⭐ 关键：生成出生点附近（上下都要）
	for i in range(-2, 3):
		var chunk = start_chunk + i
		if chunk > max_chunk:
			continue
		_generate_chunk(chunk, true)
		loaded_chunks[chunk] = true
	
	setup_player_position()

func setup_player_position():
	# 增强查找逻辑
	var player = get_tree().get_first_node_in_group("player")
	
	if player:
		var target_tile_coord = Vector2i(player_start_x, player_start_y)
		
		# --- 关键调试信息 ---
		print("--- 开始调试 setup_player_position ---")
		print("目标瓦片坐标: ", target_tile_coord)
		print("WaterLayer 节点是否存在: ", $WaterLayer != null)
		if $WaterLayer:
			print("WaterLayer 的 tile_set 是否存在: ", $WaterLayer.tile_set != null)
			print("WaterLayer 的 tile_size: ", $WaterLayer.tile_set.tile_size if $WaterLayer.tile_set else "NULL")
			
			var calculated_pos = $WaterLayer.map_to_local(target_tile_coord)
			print("map_to_local 计算出的世界坐标: ", calculated_pos)
			
			# --- 应用位置 ---
			# 站在瓦片底部（通常是我们想要的站立位置）
			var tile_size = $WaterLayer.tile_set.tile_size
			var final_pos = calculated_pos + Vector2(0, tile_size.y)
			
			player.position = final_pos
			print("最终设置的玩家位置: ", player.position)
			print("--- 调试结束 ---")
	else:
		push_warning("未找到玩家节点")

func _process(_delta):
	var player =  get_tree().get_first_node_in_group("player")
	if not player: return
	
	var max_y = max_chunk * chunk_height * tile_size_y()

	if player.position.y > max_y:
		player.position.y = max_y

	# 1. 计算当前玩家所在的区块索引
	var current_chunk = int(player.position.y / (chunk_height * tile_size_y()))

	# 2. 队列管理：加载前方，卸载后方
	_queue_chunks_for_generation(current_chunk)
	_unload_distant_chunks(current_chunk)
	
	# 3. 更新 LOD：根据距离调整可见性
	_update_chunk_visibility(player.position.y)

	# 4. 执行生成（分帧）
	_process_generation_queue()

func tile_size_y() -> int:
	return layers["water"].tile_set.tile_size.y

# --- 核心逻辑：队列与卸载 ---

func _queue_chunks_for_generation(player_chunk_index: int):

	# ⭐ 上方（无限）
	for i in range(1, 6):
		var target = player_chunk_index - i

		# 上方不限制 ✅
		if not loaded_chunks.has(target) and target not in generation_queue:
			generation_queue.append(target)

	# ⭐ 下方（有限）
	for i in range(0, 3):
		var target = player_chunk_index + i

		# ❗ 超过底部限制，禁止
		if target > max_chunk:
			continue

		if not loaded_chunks.has(target) and target not in generation_queue:
			generation_queue.append(target)

func _unload_distant_chunks(player_chunk_index: int):
	for chunk_idx in loaded_chunks.keys():
		if abs(chunk_idx - player_chunk_index) > 10:
			_remove_chunk(chunk_idx)

# --- 核心逻辑：生成与 LOD ---

func _process_generation_queue():
	if is_generating or generation_queue.is_empty():
		return
	
	is_generating = true
	var chunk_index = generation_queue.pop_front()
	
	await _generate_chunk(chunk_index)  # ⭐ 等待生成完成
	
	loaded_chunks[chunk_index] = true
	is_generating = false

func _generate_chunk(chunk_index: int, instant := false) -> void:
	var start_y = chunk_index * chunk_height
	var count = 0
	var batch_size = 4
	var water_tiles = []
	var sand_tiles = []
	var grass_tiles = []
	var soil_tiles = []
	
	for y in range(chunk_height):
		for x in range(map_width):
			var world_pos = Vector2i(x, start_y + y)
			var n_val = noise.get_noise_2d(x * 0.1, (start_y + y) * 0.1)

			if n_val < -0.2:
				water_tiles.append(world_pos)
				sand_tiles.append(world_pos)
			elif n_val < 0.1:
				sand_tiles.append(world_pos)
			elif n_val < 0.4:
				grass_tiles.append(world_pos)
			else:
				soil_tiles.append(world_pos)

		count += 1

	# ⭐ 每 batch 提交一次
		if count >= batch_size:
			_apply_tiles(water_tiles, sand_tiles, grass_tiles, soil_tiles)
		
			water_tiles.clear()
			sand_tiles.clear()
			grass_tiles.clear()
			soil_tiles.clear()
		
			count = 0
			# ⭐ 只有非首屏才分帧
			if not instant:
				await get_tree().process_frame

# 最后一批
	_apply_tiles(water_tiles, sand_tiles, grass_tiles, soil_tiles)

func _apply_tiles(water_tiles, sand_tiles, grass_tiles, soil_tiles):
	if not water_tiles.is_empty():
		layers["water"].set_cells_terrain_connect(water_tiles, TERRAIN_WATER, 0)

	if not sand_tiles.is_empty():
		layers["sand"].set_cells_terrain_connect(sand_tiles, TERRAIN_SAND, 0)

	if not grass_tiles.is_empty():
		layers["grass"].set_cells_terrain_connect(grass_tiles, TERRAIN_GRASS, 0)

	if not soil_tiles.is_empty():
		layers["soil"].set_cells_terrain_connect(soil_tiles, TERRAIN_SOIL, 0)

func _remove_chunk(chunk_index: int):
	var start_y = chunk_index * chunk_height
	var end_y = start_y + chunk_height
	
	# 清除该区域所有图层的数据
	for y in range(start_y, end_y):
		for x in range(map_width):
			var pos = Vector2i(x, y)
			layers["water"].set_cell(pos, -1)
			layers["sand"].set_cell(pos, -1)
			layers["grass"].set_cell(pos, -1)
			layers["soil"].set_cell(pos, -1)
	
	loaded_chunks.erase(chunk_index)


func recycle_chunks(fog_chunk_index: int, player_chunk_index: int):
	var keep_max = fog_chunk_index + 1
	var protected_min := player_chunk_index
	var protected_max := player_chunk_index + 1
	var to_remove: Array[int] = []

	for index in loaded_chunks.keys():
		if index <= keep_max:
			continue
		if index >= protected_min and index <= protected_max:
			pending_chunk_removals[index] = true
			continue
		to_remove.append(index)

	for index in pending_chunk_removals.keys():
		if not loaded_chunks.has(index):
			pending_chunk_removals.erase(index)
			continue
		if index <= keep_max:
			continue
		if index >= protected_min and index <= protected_max:
			continue
		to_remove.append(index)
		pending_chunk_removals.erase(index)

	for index in to_remove:
		_remove_chunk(index)


# --- LOD 可视化优化 ---
func _update_chunk_visibility(player_y: float):
	var player_chunk = int(player_y / (chunk_height * tile_size_y()))
	
	for chunk_idx in loaded_chunks.keys():
		var dist = abs(chunk_idx - player_chunk)
		var chunk_node_y = chunk_idx * chunk_height * tile_size_y()
		var dist_pixels = abs(chunk_node_y - player_y)
		
		# 这里简单处理：遍历所有图层设置可见性
		# 注意：在 Godot 中，TileMapLayer 本身没有直接的"LOD"属性，
		# 我们通过显示/隐藏整个节点来实现，或者清除远处区块的装饰层数据。
		
		# 方案 A: 如果每个地形是一个单独的节点
		if dist > lod_far_dist:
			# 极远处：可以考虑完全隐藏整个区块（但这需要把区块封装成节点）
			# 在这里我们只能控制全局图层，所以采用方案 B
			pass
			
	# 方案 B: 清除远处区块的“昂贵”图层数据（装饰物等）
	# 如果你有装饰物图层，可以在这里遍历 loaded_chunks 并清除远处的装饰物
