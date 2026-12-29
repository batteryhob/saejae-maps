const int wash_air = 1;
// Distance no longer tints a surface blue on its own. ss_veil() in
// sansu.gdshaderinc lifts lit and shaded colour together towards the paper,
// from the floor of each valley. Kept so that older callers still compile.
vec3 chae_depth(vec3 base, vec3 point_ws, float d){
    return base;
}
