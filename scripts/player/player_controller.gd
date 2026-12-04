class_name PlayerController
extends CharacterBody3D

@export var walk_speed: float = 4.5
@export var sprint_speed: float = 6.8
@export var jump_velocity: float = 4.2
@export var mouse_sensitivity: float = 0.0022

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var interact_ray: RayCast3D = $Head/Camera3D/InteractRay
@onready var placement: PlacementController = $PlacementController

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var bob_time: float = 0.0
var base_cam_y: float = 0.0
var current_target: Node = null
var current_prompt: String = ""
var secondary_prompt: String = ""


func _ready() -> void:
	add_to_group("player")
	base_cam_y = camera.position.y
	placement.setup(self, camera, interact_ray)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_ui_open:
		if event.is_action_pressed("ui_cancel"):
			EventBus.operator_os_requested.emit(false)
		return

	if event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if event.button_index == MOUSE_BUTTON_LEFT and placement.is_placing:
			placement.confirm_placement()
			return

	if event.is_action_pressed("ui_cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return

	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * mouse_sensitivity)
		head.rotate_x(-event.relative.y * mouse_sensitivity)
		head.rotation.x = clampf(head.rotation.x, deg_to_rad(-82.0), deg_to_rad(82.0))

	if placement.is_placing:
		if event.is_action_pressed("rotate_item"):
			placement.rotate_90()
		elif event.is_action_pressed("interact"):
			placement.confirm_placement()
		elif event.is_action_pressed("cancel_action"):
			placement.cancel_placement()
		return

	if event.is_action_pressed("interact") and is_instance_valid(current_target):
		current_target.interact(self)
	elif event.is_action_pressed("relocate") and is_instance_valid(current_target):
		if current_target.has_method("can_relocate") and current_target.can_relocate():
			placement.start_relocating(current_target as Node3D, current_target.item_id)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta

	if GameState.is_ui_open or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
		move_and_slide()
		return

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction: Vector3 = (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var speed: float = sprint_speed if Input.is_action_pressed("sprint") else walk_speed

	if direction.length() > 0.01:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
		if is_on_floor():
			bob_time += delta * (speed * 2.1)
			camera.position.y = base_cam_y + sin(bob_time) * 0.032
	else:
		velocity.x = move_toward(velocity.x, 0.0, speed * 9.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, speed * 9.0 * delta)
		camera.position.y = lerpf(camera.position.y, base_cam_y, 10.0 * delta)

	move_and_slide()
	_update_interaction_ray()


func _update_interaction_ray() -> void:
	if placement.is_placing:
		current_target = null
		current_prompt = placement.get_placement_prompt()
		secondary_prompt = ""
		return

	current_target = null
	current_prompt = ""
	secondary_prompt = ""

	if interact_ray.is_colliding():
		var collider: Object = interact_ray.get_collider()
		if collider is Node:
			var target: Node = _find_interactable(collider as Node)
			if target != null:
				current_target = target
				if target.has_method("get_interact_prompt"):
					current_prompt = target.get_interact_prompt()
				else:
					current_prompt = "[E] Interaksi"
				if target.has_method("can_relocate") and target.can_relocate():
					secondary_prompt = "[G] Pindahkan Posisi"


func _find_interactable(node: Node) -> Node:
	var curr: Node = node
	for _i in range(4):
		if curr == null:
			return null
		if curr.has_method("interact"):
			return curr
		curr = curr.get_parent()
	return null
