// D. The handoff's own masks under the same brush as the other valleys.
// paper = greyscale hanji.png as linear data. paths = R path, G water, B light.
// path_bounds = Vector4(x_min, z_min, width, depth) in metres, +Z down the image.
// wall = true keeps the shelves of climbable rock distinct from meadow.
// Paint only, no displacement. fog_disabled keeps the world's fog off the mist.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
uniform sampler2D paths : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D root_mask : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec4 path_bounds = vec4(0.0);
uniform bool autumn = false;
uniform bool wall = false;
uniform vec3 walker = vec3(0.,-9999.,0.);
varying vec3 position_ws;
varying vec3 normal_ws;
varying vec3 sunlight;
varying float press;
varying vec4 figure;
varying float figure_z;

float dab(vec2 at_) {
    return clamp((texture(paper, at_).r - .57) * 3.9, -1.05, 1.05);
}
#include "res://art/shared/season/sansu_land.gdshaderinc"
#include "res://art/d/site/brook.gdshaderinc"
#include "res://art/d/fall/wet.gdshaderinc"
#include "res://art/d/trail/yard.gdshaderinc"

void vertex() {
    position_ws = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
    normal_ws = normalize(MODEL_NORMAL_MATRIX * NORMAL);
    vec4 foot = VIEW_MATRIX * vec4(walker,1.);
    vec4 head = VIEW_MATRIX * vec4(walker+vec3(0.,1.75,0.),1.);
    figure = ss_figure(PROJECTION_MATRIX * foot, PROJECTION_MATRIX * head);
    figure_z = -foot.z;
}

void fragment() {
    vec3 p = position_ws;
    vec3 px = dFdx(p);
    vec3 py = dFdy(p);
    vec3 n = normalize(normal_ws);
    float d = length(VERTEX);
    vec2 survey = (p.xz-path_bounds.xy)/path_bounds.zw;
    vec2 frame = min(survey,vec2(1.)-survey);
    float inside = step(0.,min(frame.x,frame.y));
    vec4 meta = texture(site,survey);
    vec4 brushmap = texture(wash_field,survey);
    float contact = texture(root_mask,survey).r;
    float wet = wall?0.:smoothstep(.38,.503,meta.g);

    vec2 g = p.xz + p.y * vec2(.18,.31);
    float wash = dab(g*.046);
    float stroke = dab(g*vec2(.26,.143)+vec2(.31,.06));
    float tooth = dab(g*vec2(.59,.43)+vec2(.21,.64));
    float massif = dab(vec2(p.x+.41*p.z-.24*p.y,p.y+.13*p.z)*vec2(.021,.012));

    float track = 0.;
    if (!wall) {
        float crown = .16*wash+.49*stroke+.35*tooth;
        float reach = 4.5*(1.-meta.r);
        float tread = 1.34+.42*wash+.19*stroke+.22*tooth+.079*sin(.79*p.z+.84*p.x)-reach;
        track = smoothstep(-.48,.21,tread+.28*crown)*inside*smoothstep(.52,.79,n.y);
    }
    // The walkable crest above the fall. The route follows one curved line.
    float ledge = 0.;
    if (wall && p.y>119. && p.y<124. && p.z< -144. && p.z> -161. && abs(p.x-4.)<16.) {
        ledge = smoothstep(.72,.93,n.y);
        track = ledge*(1.-smoothstep(.36,1.45,abs(p.x-3.85+.80*sin((p.z+152.)*.72))+.24*tooth+.19*stroke));
    }
    float slope = n.y+.104*massif+.051*stroke+.036*tooth;
    float soil = wall ? max(ledge,.46*smoothstep(.55,.67,slope)) : smoothstep(.738,.798,slope)*COLOR.a;

    vec3 eye = normalize(INV_VIEW_MATRIX[3].xyz-p);
    float open = 1.-wet;
    vec3 lit;
    vec3 shade;
    float nib;
    ss_land(p,px,py,n,eye,d,COLOR.r,soil,track,0.,0.,0.,0.,
            wall?0.:brushmap.b*open*(1.-.41*track),wall?0.:max(contact,.45*brushmap.a)*open,
            lit,shade,nib);
    press = nib*2.-1.;

    // The river edge, the wet rock around the fall and the floor of the shelter.
    if (!wall && meta.g>.36 && n.y>.66) {
        lit = stream_paint(lit,p,n,d,smoothstep(.66,.83,n.y),meta,tooth,stroke);
    }
    lit = yeoul_wet(lit,p,n,massif,stroke,tooth,freeze);
    if (!wall) lit = shelter_ground(lit,p,wash,stroke,tooth,freeze);
    shade = ss_shade(lit,0.);

    float halo = ss_halo(SCREEN_UV,figure,VIEWPORT_SIZE.x/VIEWPORT_SIZE.y)*smoothstep(-.4,.8,d-figure_z);
    lit *= 1.-.17*halo;
    shade *= 1.-.17*halo;

    vec4 veil = ss_veil(p,d);
    lit = mix(lit,veil.rgb,veil.a);
    shade = mix(shade,veil.rgb,veil.a);
    ALBEDO = vec3(1.);
    EMISSION = shade;
    sunlight = ss_direct(lit,shade);
}
void light() {
    float open = ATTENUATION+.24*press*(1.-abs(2.*ATTENUATION-1.));
    DIFFUSE_LIGHT += sunlight * .195 * smoothstep(.28,.78,open);
}
