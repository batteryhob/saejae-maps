// D. The handoff's own masks under the same brush as the other valleys.
// paper = greyscale hanji.png as linear data. site = R path, G water, B light.
// path_bounds = Vector4(x_min, z_min, width, depth) in metres, +Z down the image.
// wall = true keeps the shelves of climbable rock distinct from meadow.
// Paint only, no displacement. fog_disabled keeps the world's fog off the mist.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
uniform sampler2D root_mask : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec4 path_bounds = vec4(0.0);
uniform bool wall = false;
varying vec3 position_ws;
varying vec3 normal_ws;
varying float brow_np; // 정점의 법선·자리(수평). 벼랑 턱과 발치를 가른다(ss_brow)
varying vec3 sunlight;
varying float press;

float dab(vec2 at_) {
    return clamp((texture(paper, at_).r - .57) * 3.9, -1.05, 1.05);
}
#include "res://art/shared/season/sansu_land.gdshaderinc"
#include "res://art/shared/season/ground_wear.gdshaderinc"
#include "res://art/d/site/brook.gdshaderinc"
#include "res://art/d/fall/wet.gdshaderinc"
#include "res://art/d/trail/yard.gdshaderinc"
#include "res://art/shared/hydro/shoal.gdshaderinc"

void vertex() {
    position_ws = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
    normal_ws = normalize(MODEL_NORMAL_MATRIX * NORMAL);
    brow_np = dot(normal_ws.xz,position_ws.xz);
    if (wall) NORMAL = ss_swell(COLOR, NORMAL);
}

void fragment() {
    vec3 p = position_ws;
    vec3 px = dFdx(p);
    vec3 py = dFdy(p);
    vec3 n = normalize(normal_ws);
    float d = length(VERTEX);
    if (!wall) {
        // 벼랑 턱은 다른 맵과 같은 식으로 고친다(hill_surface.gdshaderinc). 봄볕은 NORMAL을 읽는다.
        vec3 brow = ss_brow(n,px,py,dFdx(normal_ws),dFdy(normal_ws),COLOR.r,brow_np-dot(normal_ws.xz,p.xz),d);
        if (brow!=n) NORMAL = normalize((VIEW_MATRIX*vec4(brow,0.)).xyz);
        n = brow;
    }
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

    // 너럭여울은 길 중심에서 4.5 m까지의 거리를 site.r에 담는다.
    float dry_ground = wall?0.:1.-wet;
    TrailSample route = trail_at(p,path_bounds.xy,n.y,d,meta.r,contact,brushmap.a,dry_ground);
    float track = 0.;
    if (!wall || route.foot>0.) {
        float crown = .16*wash+.49*stroke+.35*tooth;
        float reach = 4.5*(1.-route.lane);
        float tread = 1.34+.42*wash+.19*stroke+.22*tooth+.079*sin(.79*p.z+.84*p.x)-reach;
        track = smoothstep(-.48,.21,tread+.28*crown)*inside*smoothstep(.52,.79,n.y);
    }
    // The walkable crest above the fall. The route follows one curved line.
    float ledge = 0.;
    if (wall && p.y>119. && p.y<124. && p.z< -144. && p.z> -161. && abs(p.x-4.)<16.) {
        ledge = smoothstep(.72,.93,n.y);
        track = max(track,ledge*(1.-smoothstep(.36,1.45,abs(p.x-3.85+.80*sin((p.z+152.)*.72))+.24*tooth+.19*stroke)));
    }
    float slope = n.y+.104*massif+.051*stroke+.036*tooth;
    float soil = wall ? max(max(ledge,route.foot),.46*smoothstep(.55,.67,slope)) : smoothstep(.738,.798,slope)*COLOR.a;

    vec3 eye = normalize(INV_VIEW_MATRIX[3].xyz-p);
    vec3 lit;
    vec3 shade;
    float nib;
    ss_land(p,px,py,n,eye,d,COLOR.r,soil,track,0.,0.,0.,0.,
            trail_shadow(brushmap.b,dry_ground,track),route.root,
            lit,shade,nib);
    press = nib*2.-1.;

    // The river edge, the wet rock around the fall and the floor of the shelter.
    sh_shore(p,px,py,n,d,COLOR.r,0.,track,wall?0.:smoothstep(.30,.56,meta.g),lit,shade);
    lit = yeoul_wet(lit,p,n,massif,stroke,tooth,freeze);
    if (!wall) lit = shelter_ground(lit,p,wash,stroke,tooth,freeze);
    shade = ss_shade(lit,0.);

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
