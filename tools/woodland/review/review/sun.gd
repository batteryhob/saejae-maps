extends RefCounted

static func setup(stage, id: String, settings: Dictionary):
    var azimuth := deg_to_rad(settings.angle)
    var elevation := deg_to_rad(settings.alt)
    var light := Vector3(sin(azimuth)*cos(elevation), sin(elevation), -cos(azimuth)*cos(elevation))
    var values := {
        "SJ_L": light, "SJ_TINT": settings.tint, "SJ_SHADE": settings.shadow,
        "SJ_FOG": settings.fog, "SJ_KEY": settings.key, "SJ_EDGE": settings.horizon,
        "SJ_SKY": settings.sky, "SJ_CLOUD": settings.cloud, "SJ_DISC": settings.disc,
        "SJ_RIM": settings.rim, "SJ_WEIGHT": settings.weight, "SJ_STARS": settings.stars,
        "SJ_MIX": settings.sky_mix, "SJ_BEND": .68 if id in ["a","d","e"] else .43,
        "SJ_WATER": .62 if id in ["a","d"] else 1.
    }
    for key in values:
        var value = values[key]
        if value is Array:
            value = Vector3(value[0],value[1],value[2])
        RenderingServer.global_shader_parameter_set(key,value)

    for node in stage.get_node("Sky").get_children():
        if node is WorldEnvironment:
            var env = node.environment
            env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
            env.ambient_light_color = Color(settings.ambient)
            env.ambient_light_energy = settings.env
            var hue: Array = settings.fog
            env.fog_light_color = Color(hue[0],hue[1],hue[2])
        if node is DirectionalLight3D:
            if node.shadow_enabled:
                node.rotation_degrees = Vector3(-settings.alt,180.-settings.angle,0.)
                node.light_energy = settings.energy
                node.light_color = Color(settings.lamp)
                node.shadow_opacity = .72 if id in ["b","c"] else .84
            else:
                node.rotation_degrees = Vector3(-27.,20.-settings.angle,0.)
                node.light_color = Color(settings.bounce)
                node.light_energy = settings.fill
    print("HOUR ",settings.clock," sky ",settings.angle," ",settings.alt)
