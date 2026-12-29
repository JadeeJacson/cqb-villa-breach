shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Generic architectural slab: metre-space projection, one selected texture
// triplet per fragment. The underside is plaster, not the floor covering.
uniform sampler2D top_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D top_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D top_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D underside_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D underside_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D underside_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 top_tint = vec3(0.80,0.81,0.82);
uniform vec3 underside_tint = vec3(0.88,0.88,0.87);
uniform float top_metres = 1.6;
uniform float underside_metres = 1.0;
varying vec3 world_position;
varying vec3 world_normal;
void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
    world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
    vec3 n = normalize(world_normal);
    vec3 t;
    vec3 b;
    vec2 uv;
    if (abs(n.y) > 0.7) {
        t = vec3(1.0,0.0,0.0);
        b = vec3(0.0,0.0,-sign(n.y));
        uv = vec2(world_position.x,-sign(n.y)*world_position.z);
    } else if (abs(n.x) > abs(n.z)) {
        t = vec3(0.0,0.0,-sign(n.x));
        b = vec3(0.0,1.0,0.0);
        uv = vec2(-sign(n.x)*world_position.z,world_position.y);
    } else {
        t = vec3(sign(n.z),0.0,0.0);
        b = vec3(0.0,1.0,0.0);
        uv = vec2(sign(n.z)*world_position.x,world_position.y);
    }
    vec3 normal_map;
    vec3 orm;
    if (n.y > 0.7) {
        uv /= max(top_metres,0.01);
        ALBEDO = texture(top_albedo,uv).rgb * top_tint;
        normal_map = texture(top_normal,uv).rgb;
        orm = texture(top_orm,uv).rgb;
        ROUGHNESS = clamp(orm.g,0.62,0.96);
    } else {
        uv /= max(underside_metres,0.01);
        ALBEDO = texture(underside_albedo,uv).rgb * underside_tint;
        normal_map = texture(underside_normal,uv).rgb;
        orm = texture(underside_orm,uv).rgb;
        ROUGHNESS = clamp(orm.g,0.78,0.98);
    }
    vec2 xy = (normal_map.rg*2.0-1.0)*0.45;
    float z = sqrt(max(0.001,1.0-dot(xy,xy)));
    NORMAL = normalize((VIEW_MATRIX*vec4(normalize(t*xy.x+b*xy.y+n*z),0.0)).xyz);
    AO = orm.r;
    METALLIC = 0.0;
    SPECULAR = 0.35;
}
