extends Node


@onready var click_sfx = $ClickSFX


func _ready() -> void:
	_connect_all_buttons(get_parent())


func _connect_all_buttons(node: Node) -> void:
	if node is Button:
		node.pressed.connect(_on_button_pressed)
	for child in node.get_children():
		_connect_all_buttons(child)


func _on_button_pressed():
	var start_time = Time.get_ticks_usec()
	click_sfx.play()
	var response_time = Time.get_ticks_usec() - start_time
	print("Response time: %d μs" % response_time)
