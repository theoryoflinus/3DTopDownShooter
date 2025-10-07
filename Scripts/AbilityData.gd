# AbilityData.gd
extends Resource
class_name AbilityData

@export var ability_name: String = "Fireball"
@export var description: String = "Shoots a fireball."
@export var icon: Texture2D
@export var base_cooldown: float = 6.0
@export var mana_cost: int = 40
@export var hotkey_label: String = "Q"
@export var animation_state_name: StringName = &"" 
@export var cast_duration: float = 0.6    