// The visual water volume carries no camera collision. Break up only the
// segment from the lens to the player's torso when the camera enters the spray.
uniform vec3 yeoul_focus=vec3(0.,-100.,0.);
float yeoul_visible(vec3 eye,vec3 p){
    if(yeoul_focus==vec3(0.,-100.,0.))return 1.;
    vec3 arm=yeoul_focus-eye;
    vec3 ray=p-eye;
    float t=clamp(dot(ray,arm)/max(dot(arm,arm),.001),0.,1.);
    vec3 off=ray-t*arm;
    off.y*=.654;
    float width=.834+1.11*(1.-smoothstep(.05,.79,t));
    return smoothstep(width-.28,width+.68,length(off));
}
