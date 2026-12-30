shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Motel-only authored colours/band + scanned plaster, carpet and concrete.
// The tiled floor keeps its original authored grout shader. A floor covering
// is never sampled on the underside, which is painted plaster.
uniform vec4 base_color : source_color = vec4(.65,.64,.60,1.0);
uniform vec4 lower_color : source_color = vec4(.2,.3,.27,1.0);
uniform int finish_kind = 0;
uniform float module = .6;
uniform bool wall_band = false;
uniform sampler2D scan_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 scan_mean = vec3(.680,.654,.629);
uniform float scan_metres = 1.0;
uniform float scan_strength = .55;
uniform float normal_strength = .3;
varying vec3 world_point;
varying vec3 world_normal;
void vertex(){
    world_point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    world_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
    vec3 p=world_point;
    vec3 n=normalize(world_normal);
    vec3 t;
    vec3 b;
    vec2 coord;
    if(abs(n.y)>.7){
        t=vec3(1.0,0.0,0.0);
        b=vec3(0.0,0.0,-sign(n.y));
        coord=vec2(p.x,-sign(n.y)*p.z);
    }else if(abs(n.x)>abs(n.z)){
        t=vec3(0.0,0.0,-sign(n.x));
        b=vec3(0.0,1.0,0.0);
        coord=vec2(-sign(n.x)*p.z,p.y);
    }else{
        t=vec3(sign(n.z),0.0,0.0);
        b=vec3(0.0,1.0,0.0);
        coord=vec2(sign(n.z)*p.x,p.y);
    }
    vec3 color=base_color.rgb;
    vec3 albedo;
    vec3 normal_tex;
    vec3 orm;
    vec3 mean=scan_mean;
    float strength=scan_strength;
    float normal_amount=normal_strength;
    bool plaster_face=finish_kind!=0 && n.y<.7;
    if(plaster_face){
        albedo=texture(plaster_albedo,coord).rgb;
        normal_tex=texture(plaster_normal,coord).rgb;
        orm=texture(plaster_orm,coord).rgb;
        mean=vec3(.680,.654,.629);
        strength=.55;
        normal_amount=.30;
        // Preserve the previous underside palette, including neutral edge faces.
        if(n.y<-.5){color=vec3(.74,.73,.67);}
    }else{
        vec2 uv=coord/max(scan_metres,.01);
        albedo=texture(scan_albedo,uv).rgb;
        normal_tex=texture(scan_normal,uv).rgb;
        orm=texture(scan_orm,uv).rgb;
    }
    color*=mix(vec3(1.0),clamp(albedo/max(mean,vec3(.01)),vec3(.48),vec3(1.55)),strength);
    if(wall_band){
        float h=mod(max(p.y,0.0),3.3);
        color=mix(lower_color.rgb*mix(vec3(1.0),clamp(albedo/mean,vec3(.48),vec3(1.55)),strength),color,smoothstep(1.04,1.06,h));
        float stripe=step(1.06,h)*step(h,1.10);
        color=mix(color,vec3(.65,.52,.33),stripe);
    }
    if(finish_kind==3 && n.y>.7){
        vec2 edge=abs(fract(p.xz/module)-.5);
        float width=max(fwidth(p.x),fwidth(p.z))/max(module,.01);
        color*=1.0-.14*smoothstep(.494-min(width,.05),.499,max(edge.x,edge.y));
    }
    vec2 xy=(normal_tex.rg*2.0-1.0)*normal_amount;
    float z=sqrt(max(.001,1.0-dot(xy,xy)));
    NORMAL=normalize((VIEW_MATRIX*vec4(normalize(t*xy.x+b*xy.y+n*z),0.0)).xyz);
    ALBEDO=color;
    ROUGHNESS=clamp(.88+(orm.g-.5)*.14,.76,.98);
    AO=mix(1.0,orm.r,.35);
    METALLIC=0.0;
    SPECULAR=.35;
}
