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

# External QA only. Use player body collision flags from each simulated tick.
var count_contact := false
var air_ticks := 0
var wall_ticks := 0
var peak_slope := 0.0

func _pulse(actions: Dictionary, allow_cross := false) -> void:
    await super(actions, allow_cross)
    if count_contact and not failure:
        if not actor.is_on_floor(): air_ticks += 1
        if actor.is_on_wall(): wall_ticks += 1
        peak_slope=maxf(peak_slope,float(last_frame.slope))

func measure() -> void:
    air_ticks=0
    wall_ticks=0
    peak_slope=0.0
    count_contact=true

func report(event: String, data: Dictionary) -> void:
    count_contact=false
    data.merge({"end":tick,"air":air_ticks,"walls":wall_ticks,"slope":peak_slope})
    _note(event,data)
