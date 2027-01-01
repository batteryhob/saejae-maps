shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
// RGB stores brush pressure, split bristles and broad colour masses. Linear data.
uniform sampler2D bristle : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float paint_load = 1.;
uniform int pigment = 0;
uniform float edge_ink = 1.;
uniform float relief = 0.;
uniform float dry = 1.;
uniform bool post = false;
uniform bool cairn = false;
// Only the three granite surfaces touching the pass receive a terrain profile.
// XY convert model XZ to texel centres. Z is metres per model unit.
uniform sampler2D gate_grade : filter_linear,repeat_disable;
uniform vec3 gate_grid = vec3(0.);
// xyz is the wick in building coordinates. w selects the housing in grotto/candles.gd.
uniform vec4 candle = vec4(0.);
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/shared/season/sansu_bark.gdshaderinc"
#include "res://gwan/signboard.gdshaderinc"
varying vec3 world_p;
varying vec3 world_n;
varying vec3 direct;
varying vec3 local_p;
void vertex(){
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    local_p=VERTEX;
}
void fragment(){
    vec3 n=normalize(world_n);
    vec3 sight=normalize(CAMERA_POSITION_WORLD-world_p);
    float d=length(VERTEX);
    vec3 timber=texture(grain,UV,.36).rgb;
    float value=dot(timber,vec3(.27,.61,.12));
    float load=sqrt(max(.001,COLOR.r));
    float hand=ss_stroke(UV,dFdx(UV),dFdy(UV),clamp(d,5.,24.),.96);
    float splash=ss_wash(world_p.xy+.4*world_p.zy,dFdx(world_p.xy+.4*world_p.zy),dFdy(world_p.xy+.4*world_p.zy),d,1.1);
    float tilt=dot(n,SS_SUN);
    vec3 lo,mid,hi;
    float ref;
    if(pigment == 2){
        lo=vec3(.107,.168,.261);mid=vec3(.205,.298,.413);hi=vec3(.349,.476,.594);ref=.377;
    }else if(pigment==3){
        lo=vec3(.248,.319,.446);mid=vec3(.523,.624,.694);hi=vec3(.864,.810,.697);ref=.64;
    }else if(pigment==4){
        lo=vec3(.082,.235,.238);mid=vec3(.086,.346,.354);hi=vec3(.250,.580,.481);ref=.36;
    }else if(pigment==1){
        lo=vec3(.354,.185,.165);mid=vec3(.752,.408,.211);hi=vec3(.98,.737,.393);ref=.543;
    }else{
        lo=vec3(.325,.153,.151);mid=vec3(.642,.244,.124);hi=vec3(.841,.426,.198);ref=.38;
    }
    float graininess=clamp(1.38*(value-ref)+.13*hand+.12*splash,-1.,1.);
    float k=tilt+.145*graininess*dry+.46*(load-.86)+relief;
    float aa=clamp(.42*fwidth(k),.035,.13);
    float lit1=smoothstep(-.125-aa,-.125+aa,k);
    float lit2=smoothstep(.57-aa,.57+aa,k);
    vec3 colour=mix(mix(lo,mid,lit1),hi,lit2);
    colour*=.38+.69*load;
    colour+=vec3(.137,.107,.081)*graininess*dry;
    // Ground reflection on the shaded sides, held in a narrow second colour band.
    float bounce=(1.-lit1)*smoothstep(-.92,-.82,k+.15*graininess);
    if(pigment==0 || pigment==1){
        colour+=vec3(.083,.043,.019)*bounce;
        colour+=vec3(.060,.047,.034)*smoothstep(.31,.58,graininess);
    }
    // Secondary UV axis follows the timber length, boards or the fall of the roof.
    // The stone is worked with a shorter diagonal stroke on the same local surface.
    vec2 flow=UV*(post ? vec2(.60,.54) : vec2(.60,.64));
    if(pigment==3) flow=mat2(vec2(.70,.20),vec2(-.42,1.01))*UV;
    vec3 dab=texture(bristle,flow,.58).rgb*2.-1.;
    // A broad, nearly flat pool of colour. Flecks only break the edge of a pull.
    float brush=.76*dab.b+.62*dab.r+.17*dab.g+.095*hand+.18*graininess;
    float deposit=smoothstep(.20,.80,brush);
    float stain=smoothstep(.19,.84,-brush);
    float spark=smoothstep(.50,1.12,brush+.14*dab.g)*.15;
    vec3 warm=vec3(.29,.144,.045);
    vec3 cold=vec3(.16,.073,.012);
    vec3 glint=vec3(.25,.171,.098);
    if(pigment==2){
        warm=vec3(.113,.149,.158);cold=vec3(.071,.098,.124);
        glint=vec3(.173,.21,.23);
    }else if(pigment==1){
        warm=vec3(.18,.143,.092);cold=vec3(.16,.135,.071);
        glint=vec3(.216,.194,.123);
    }else if(pigment==3){
        warm=vec3(.178,.174,.123);cold=vec3(.147,.126,.086);
        glint=vec3(.164,.19,.207);
    }else if(pigment==4){
        warm=vec3(.108,.203,.127);cold=vec3(.039,.112,.081);
        glint=vec3(.16,.228,.17);
    }
    float strength=paint_load*mix(.17,1.,1.-smoothstep(15.,43.,d))*(.64+.4*load);
    // Use the D spring environment's pine and granite washes. The carpentry
    // has been planed: the age parameter excludes the bark's old scales.
    vec3 dpdx=dFdx(world_p), dpdy=dFdy(world_p);
    float pressure=ss_press(.58*brush+.48*hand,tilt);
    float scrape=ss_contour(n,sight,1.48,pressure);
    if(pigment==0){
        vec3 pine=ss_bark(UV,.065,.30*dab.b,tilt,post?1.45+local_p.y*.8:3.3,d,brush,0);
        colour=mix(colour,pine*(.38+.69*load),post?.50:.26);
        strength*=post?.79:.68;
    }else if(pigment==3){
        float jun=ss_jun(world_p,dpdx,dpdy,n,d,.92);
        float v=.465+.172*tilt+.071*jun+.053*splash+.071*brush;
        vec3 stone=ss_rock(mix(v,ss_tone(v),.52));
        colour=mix(colour,stone*(.38+.69*load),.75);
        vec3 leaf=mix(vec3(.12,.25,.19),vec3(.47,.64,.31),smoothstep(.0,.83,tilt+.25*brush));
        if(gate_grid.z>0.){
            float ground=texture(gate_grade,.5+local_p.xz*gate_grid.xy).r;
            float height=local_p.y*gate_grid.z-ground;
            // A broad fixed wash crosses individual blocks. Mortar recesses and
            // upward-facing bevels hold the finer green dabs after the stone dries.
            vec2 wall=vec2(local_p.x+.77*local_p.z,local_p.y*1.72);
            float pool=(texture(paper,wall*.056,2.).r-.57)*3.9;
            float joint=1.-smoothstep(.48,.79,load);
            float lip=smoothstep(.04,.62,n.y);
            float wet=1.-smoothstep(.06,1.52,height-.62*pool-.34*joint-.23*brush);
            wet*=1.-smoothstep(2.6,4.35,local_p.y);
            float fleck=.47*pool+.53*brush+.28*jun+.31*joint+.47*lip;
            float growth=wet*smoothstep(-.16,.33,fleck);
            colour*=mix(vec3(1.),vec3(.65,.73,.77),wet);
            colour=mix(colour,leaf*load,.86*growth*(1.-.72*ss_frost(world_p)));
        }
        if(cairn){
            // Moss catches in the lower ledges. The top shares the quartz of a wish stone.
            float cap=smoothstep(.415,.475,local_p.y);
            float bed=(1.-cap)*smoothstep(-.30,.65,n.y+.28*brush);
            float moss=bed*smoothstep(-.07,.33,.52*brush+.67*splash+.38*jun);
            colour=mix(colour,leaf*load,.90*moss);
            // Leave a bright landing for the first stone and a blue-grey lip beneath it.
            float seat=cap*smoothstep(.35,.91,n.y+.15*hand)*smoothstep(.548,.612,local_p.y);
            colour*=mix(vec3(1.),vec3(.76,.85,.93),cap-seat);
            colour+=vec3(.109,.088,.051)*seat;
            float vein=local_p.y+.108*local_p.x+.083*local_p.z+.017*splash+.006*hand;
            float width=max(.002,fwidth(vein));
            float mark=1.-smoothstep(.005,.013+width,abs(vein-.522));
            colour=mix(colour,vec3(1.,.94,.73),.57*mark*cap*(1.-smoothstep(.021,.08,width)));
        }
        strength*=.36;
    }else if(pigment==2){
        colour=mix(colour,ss_rock(.25+.094*tilt+.060*brush+.19*(load-.84)),.20);
        strength*=.49;
    }else if(pigment==1){
        strength*=.76;
    }
    colour+=(warm*deposit-cold*stain+glint*spark)*strength;
    float rim=abs(dot(n,sight));
    float near_=1.-smoothstep(15.,44.,d);
    float edge=(1.-smoothstep(.085,.245,rim))*near_;
    if(post){
        float base=1.-smoothstep(.30,.58,local_p.y);
        float lintel=smoothstep(2.47,2.88,local_p.y);
        colour*=1.-.26*max(base,lintel);
    }
    if(inscription_row>=0) colour=sign_paint(colour,UV2,COLOR.gb,hand,brush);
    colour=ss_hold(max(colour,vec3(.02)),max(.72*edge,scrape*ss_carry(d)*.69)*edge_ink);
    vec3 shade=mix(ss_shade(colour,0.),colour,.23);
    vec4 veil=ss_veil(world_p,d);
    vec3 base=mix(colour,veil.rgb,veil.a);
    shade=mix(shade,veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=ss_direct(base,shade);
    // Seasonal brushes replace EMISSION in ss_direct. Lay the candle wash over the result.
    if(candle.w > .5){
        vec3 delta = candle.xyz - local_p;
        float aperture;
        float reach;
        if(candle.w < 1.5){
            // Pair of candles inside the open front. Keep the outside of the back board cool.
            delta.x = sign(local_p.x) * candle.x - local_p.x;
            aperture = smoothstep(.815,.888,local_p.y) * (1.-smoothstep(.428,.496,abs(local_p.x)));
            aperture *= smoothstep(-.30,-.20,local_p.z);
            reach = .65;
        }else if(candle.w < 2.5){
            // Hot window reveals and reflected light on the lotus rim.
            float radius = length(local_p.xz);
            aperture = (1.-smoothstep(.26,.46,radius)) * smoothstep(1.40,1.59,local_p.y);
            reach = .55;
        }else if(candle.w < 3.5){
            // The rock facing into the chamber picks up the light, not the cliff outside.
            aperture = (1.-smoothstep(1.58,2.01,abs(local_p.x))) * smoothstep(-2.51,-1.88,local_p.z);
            aperture *= 1.-smoothstep(1.62,1.92,local_p.z);
            reach = 3.8;
        }else{
            // Three candles on the deck. A tight pool on the boards and a wider, softer wash overhead.
            if(inscription_row >= 0){
                aperture = .86 * smoothstep(.01,.13,local_p.z);
                reach = 6.85;
            }else{
                aperture = 1. - smoothstep(.76,1.18,abs(delta.y));
                reach = 1.54;
            }
        }
        float dist = length(delta);
        float face = dot(n, mat3(MODEL_MATRIX)*delta / max(.0001,dist));
        float hot = aperture * (1.-smoothstep(.07,1.,dist/reach)) * smoothstep(-.38,.49,face);
        if(candle.w == 2.){
            float sill = 1.-smoothstep(.10,.29,abs(local_p.y-1.72));
            hot += .16 * sill * (1.-smoothstep(.31,.44,length(local_p.xz)));
        }
        float phase = fract(dot(MODEL_MATRIX[3].xz, vec2(.127,.219))) * 6.283;
        float flicker = 1.+.044*sin(phase+2.1*TIME)+.024*sin(5.7*TIME+phase*2.3);
        float power = hot * flicker * (1.-smoothstep(30.,65.,d));
        vec3 honey = mix(vec3(.48,.135,.026),vec3(.99,.48,.105),hot);
        EMISSION += honey * power * clamp(.82+.21*load+.11*brush,.73,1.15);
    }
}
void light(){
    DIFFUSE_LIGHT+=direct*.195*smoothstep(.31,.77,ATTENUATION);
}
