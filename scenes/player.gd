extends CharacterBody2D


@export var speed = 400.0  # @export 允许你在编辑器面板直接修改数值
const JUMP_VELOCITY = -400.0

@onready var animated_sprite = $AnimatedSprite2D

func  _ready() -> void:
	add_to_group("player")

func _physics_process(_delta):
	# 获取输入轴：同时处理了 WASD 和 方向键
	var direction = Input.get_vector("left", "right", "up", "down")
	
	if direction:
		velocity = direction * speed
		play_move_animation(direction)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, speed)
		animated_sprite.stop()

	move_and_slide() # 处理物理碰撞的内置函数

# 播放移动动画（8方向）
func play_move_animation(direction: Vector2):
	# 根据方向播放对应动画
	# left, up, down, leftup, leftdown 有独立动画
	# right, rightup, rightdown 使用翻转
	
	if direction.x < 0 and direction.y == 0:  # 纯左
		animated_sprite.flip_h = false
		animated_sprite.play("left")
	elif direction.x > 0 and direction.y == 0:  # 纯右
		animated_sprite.flip_h = true
		animated_sprite.play("left")
	elif direction.y < 0 and direction.x == 0:  # 纯上
		animated_sprite.flip_h = false
		animated_sprite.play("up")
	elif direction.y > 0 and direction.x == 0:  # 纯下
		animated_sprite.flip_h = false
		animated_sprite.play("down")
	elif direction.x < 0 and direction.y < 0:  # 左上
		animated_sprite.flip_h = false
		animated_sprite.play("leftup")
	elif direction.x < 0 and direction.y > 0:  # 左下
		animated_sprite.flip_h = false
		animated_sprite.play("leftdown")
	elif direction.x > 0 and direction.y < 0:  # 右上
		animated_sprite.flip_h = true
		animated_sprite.play("leftup")
	elif direction.x > 0 and direction.y > 0:  # 右下
		animated_sprite.flip_h = true
		animated_sprite.play("leftdown")
