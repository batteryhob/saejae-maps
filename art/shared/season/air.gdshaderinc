// Two cool glazes. Use the same height and world-space drift on every
// material so that neighbouring crowns and cliff faces share one ridge.
#include "res://art/shared/season/depth.gdshaderinc"
vec3 air_wash(vec3 rgb, vec3 point_ws, float metres){
    if(wash_air>0)return chae_depth(rgb,point_ws,metres);
    if(look_air==0)return rgb;
    float depth=smoothstep(18.,71.,metres);
    float distance_veil=smoothstep(66.,187.,metres);
    float y=dot(rgb,vec3(.255,.641,.104));
    vec3 blue=mix(vec3(.045,.209,.362),vec3(.451,.808,.939),smoothstep(.096,.736,y));
    blue=mix(blue,vec3(.88,.947,.976),smoothstep(.645,.96,y));
    vec3 pigment=mix(rgb,blue,depth*(.33+.15*distance_veil));
    if(look_air==2){
        float drift=sin(.11*point_ws.z+.08*point_ws.x)+.58*sin(.198*point_ws.x-.122*point_ws.z);
        float h=point_ws.y+2.9*drift;
        // Mist pools along the lower saddles. Keep branches, paths and
        // the first thirty metres clear enough to retain their local colour.
        float vapour=1.-smoothstep(.9,11.,abs(h-24.));
        vapour=max(vapour,.84*(1.-smoothstep(1.,13.,abs(h-71.))));
        float bank=vapour*smoothstep(35.,93.,metres);
        vec3 pearl=mix(vec3(.542,.79,.904),vec3(.989,.976,.91),y);
        pigment=mix(pigment,pearl,.47*bank);
    }
    return pigment;
}
