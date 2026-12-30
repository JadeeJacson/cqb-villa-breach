shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Original authored colour + normalized local scan detail; don't multiply
// a dark wood or fabric scan directly onto an already tinted base.
uniform vec4 base_color : source_color = vec4(1.0);
uniform sampler2D scan_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 scan_mean = vec3(.122,.089,.071);
uniform float metres = .6;
uniform float albedo_strength = .65;
uniform float normal_strength = .45;
uniform float base_roughness = .75;
varying vec3 local_point;
varying vec3 local_normal;
varying vec3 world_axis_x;
varying vec3 world_axis_y;
varying vec3 world_axis_z;
void vertex(){
    local_point=VERTEX;
    local_normal=NORMAL;
    world_axis_x=MODEL_NORMAL_MATRIX*vec3(1.0,0.0,0.0);
    world_axis_y=MODEL_NORMAL_MATRIX*vec3(0.0,1.0,0.0);
    world_axis_z=MODEL_NORMAL_MATRIX*vec3(0.0,0.0,1.0);
}
void fragment(){
    vec3 n=normalize(local_normal);
    vec3 t;
    vec3 b;
    vec2 coord;
    if(abs(n.y)>.7){
        t=vec3(1.0,0.0,0.0);
        b=vec3(0.0,0.0,-sign(n.y));
        coord=vec2(local_point.x,-sign(n.y)*local_point.z);
    }else if(abs(n.x)>abs(n.z)){
        t=vec3(0.0,0.0,-sign(n.x));
        b=vec3(0.0,1.0,0.0);
        coord=vec2(-sign(n.x)*local_point.z,local_point.y);
    }else{
        t=vec3(sign(n.z),0.0,0.0);
        b=vec3(0.0,1.0,0.0);
        coord=vec2(sign(n.z)*local_point.x,local_point.y);
    }
    vec2 uv=coord/max(metres,.01);
    vec3 albedo=texture(scan_albedo,uv).rgb;
    vec3 normal_tex=texture(scan_normal,uv).rgb;
    vec3 orm=texture(scan_orm,uv).rgb;
    vec3 relative=clamp(albedo/max(scan_mean,vec3(.01)),vec3(.45),vec3(1.75));
    ALBEDO=base_color.rgb*mix(vec3(1.0),relative,albedo_strength);
    // On bevel/mixed normals keep the chosen mapping basis orthogonal to
    // the actual surface; no change to the underlying mesh normals.
    t=normalize(t-n*dot(t,n));
    b=normalize(cross(n,t));
    vec2 xy=(normal_tex.rg*2.0-1.0)*normal_strength;
    float z=sqrt(max(.001,1.0-dot(xy,xy)));
    vec3 adjusted=normalize(t*xy.x+b*xy.y+n*z);
    vec3 world_adjusted=world_axis_x*adjusted.x+world_axis_y*adjusted.y+world_axis_z*adjusted.z;
    NORMAL=normalize((VIEW_MATRIX*vec4(world_adjusted,0.0)).xyz);
    ROUGHNESS=clamp(base_roughness+(orm.g-.5)*.18,.56,.98);
    AO=mix(1.0,orm.r,.35);
    METALLIC=0.0;
    SPECULAR=.38;
}
