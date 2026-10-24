shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// World-metre surface detail survives static mesh batching without UV stretching.
uniform vec4 tint : source_color = vec4(1.0);
uniform float base_roughness = 0.83;
uniform float base_metallic = 0.0;
uniform int surface_kind = 0; // concrete, painted wall, carton, steel, timber
varying vec3 world_point;
varying vec3 world_normal;
float hash31(vec3 p) {
    p = fract(p * 0.1031);
    p += dot(p,p.yzx+33.33);
    return fract((p.x+p.y)*p.z);
}
float grain(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f*f*(3.0-2.0*f);
    return mix(mix(mix(hash31(i),hash31(i+vec3(1,0,0)),f.x),
                   mix(hash31(i+vec3(0,1,0)),hash31(i+vec3(1,1,0)),f.x),f.y),
               mix(mix(hash31(i+vec3(0,0,1)),hash31(i+vec3(1,0,1)),f.x),
                   mix(hash31(i+vec3(0,1,1)),hash31(i+vec3(1,1,1)),f.x),f.y),f.z);
}
void vertex() {
    world_point = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    world_normal = normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
    vec3 p = world_point;
    float broad = grain(p*1.4);
    float fine = grain(p*65.0);
    vec3 color = tint.rgb*(0.91+0.075*broad+0.03*fine);
    float rough = base_roughness+(fine-0.5)*0.08;
    if (surface_kind==0) {
        // Saw-cut floor joints: decorative only, no trip geometry.
        vec2 slab = abs(fract(p.xz/4.0+0.5)-0.5)*4.0;
        float seam = 1.0-smoothstep(0.006,0.018,min(slab.x,slab.y));
        if (abs(world_normal.y)>0.7) {
            color *= 1.0-seam*0.24;
        }
        color *= 0.94+0.06*grain(p*vec3(0.25,0.3,2.0));
    } else if (surface_kind==1) {
        // Washable lower-wall paint, upper wall remains a light navigation aid.
        float lower = 1.0-smoothstep(1.12,1.15,p.y);
        color = mix(color,color*vec3(0.59,0.68,0.68),lower*0.65);
        rough = 0.88;
    } else if (surface_kind==2) {
        // Kraft fibre variation, never glossy cardboard.
        color *= 0.97+0.03*grain(p*vec3(100.0,8.0,100.0));
        rough = 0.97;
    } else if (surface_kind==3) {
        rough = clamp(base_roughness+(grain(p*vec3(2,120,2))-0.5)*0.12,0.38,0.92);
    } else if (surface_kind==4) {
        color *= 0.88+0.12*grain(p*vec3(1.5,80.0,5.0));
        rough = 0.85;
    }
    ALBEDO = color;
    ROUGHNESS = rough;
    METALLIC = base_metallic;
}
