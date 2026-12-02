extends Node

func _ready() -> void:
	GameState.flag_changed.connect(func(f, v): print("flag ", f, " = ", v))
	GameState.new_game()
	GameState.set_flag(&"world.water_contaminated")
	GameState.add_to_flag(&"patient.rossi.trust", 2)
	GameState.learn_fact(GameState.Character.DOCTOR, &"water_tastes_bitter")
	GameState.add_item(&"antibiotic", 3)
	GameState.save_game()

	GameState.new_game()  # azzera tutto
	print("load ok: ", GameState.load_game())
	print(GameState.get_flag(&"patient.rossi.trust"))                                 # 2 (int)
	print(GameState.knows_fact(GameState.Character.DOCTOR, &"water_tastes_bitter"))   # true
	print(GameState.knows_fact(GameState.Character.INSPECTOR, &"water_tastes_bitter"))# false
	print(GameState.consume_item(&"antibiotic", 5))                                   # false, ne ha 3
	GameState.set_flag(&"typo_flag")                                                  # warning in debug
