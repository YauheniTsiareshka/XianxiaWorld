extends RefCounted

static func capture(source: Object, fields: Array) -> Dictionary:
	var state := {}
	for field in fields:
		var value: Variant = source.get(field)
		if value is Dictionary or value is Array:
			value = value.duplicate(true)
		elif value is PackedInt32Array or value is PackedFloat64Array or value is PackedVector2Array:
			value = value.duplicate()
		state[field] = value
	return state

static func valid(destination: Object, state: Variant, fields: Array) -> bool:
	if not state is Dictionary:
		return false
	for field in fields:
		if not state.has(field):
			return false
		var value: Variant = state[field]
		var expected: Variant = destination.get(field)
		if typeof(value) != typeof(expected):
			return false
		if value is float and (is_nan(value) or (is_finite(expected) and not is_finite(value))):
			return false
		if value is Vector2 and (is_nan(value.x) or is_nan(value.y) or (expected.is_finite() and not value.is_finite())):
			return false
		if value is PackedInt32Array or value is PackedFloat64Array:
			if value.size() != expected.size():
				return false
	return true

static func apply(destination: Object, state: Dictionary, fields: Array) -> void:
	for field in fields:
		var value: Variant = state[field]
		if value is Dictionary or value is Array:
			value = value.duplicate(true)
		elif value is PackedInt32Array or value is PackedFloat64Array or value is PackedVector2Array:
			value = value.duplicate()
		destination.set(field, value)
