extends "spring.gd"

# Push the project's own joypad axis/button bindings. Check raw strengths each tick.
var pad_axes := [0.0,0.0,0.0,0.0]
var pad_buttons := {}
func _input_actions(actions: Dictionary) -> void:
    var values := [0.0,0.0,0.0,0.0]
    var buttons := {}
    for action: String in actions:
        var value := float(actions[action])
        if action not in ALLOWED or value <= 0 or value > 1:
            _fail("invalid control "+action)
            return
        var assigned := false
        for binding: InputEvent in InputMap.action_get_events(action):
            if binding is InputEventJoypadMotion:
                values[binding.axis] += signf(binding.axis_value) * value
                assigned = true
            elif binding is InputEventJoypadButton:
                buttons[binding.button_index] = true
                assigned = true
        if not assigned:
            _fail("missing joypad binding "+action)
            return
    var reset := pad_buttons.duplicate()
    for b in buttons:
        reset[b] = true
    for b in reset:
        if pad_buttons.has(b) != buttons.has(b):
            var e := InputEventJoypadButton.new()
            e.device = 0
            e.button_index = b
            e.pressed = buttons.has(b)
            Input.parse_input_event(e)
            _note("button",{"at_tick":tick+1,"button":b,"pressed":e.pressed})
    for i in values.size():
        if values[i] != pad_axes[i]:
            var e := InputEventJoypadMotion.new()
            e.device = 0
            e.axis = i
            e.axis_value = values[i]
            Input.parse_input_event(e)
    Input.flush_buffered_events()
    pad_axes = values
    pad_buttons = buttons
    for a in ALLOWED:
        if absf(Input.get_action_raw_strength(a)-float(actions.get(a,0.0))) > 0.001:
            _fail("joypad mismatch "+a+" got "+str(Input.get_action_raw_strength(a))+" expected "+str(actions.get(a,0.0)))
            return
    held=actions.duplicate()
