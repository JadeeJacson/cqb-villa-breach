shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Warehouse-only structural scan. Keep floor joints, wear marks, washable
// lower paint and masonry cue from the authored industrial style. One
// metre-space axis projection; exactly one albedo/GL normal/ORM triplet.
uniform sampler2D surface_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_orm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 scan_linear_mean = vec3(0.312,0.306,0.241);
uniform float metres = 1.8;
uniform float base_roughness = 0.83;
uniform int surface_kind = 0; // concrete, painted wall only
varying vec3 world_point;
varying vec3 world_normal;

void vertex() {
    world_point = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    world_normal = normalize(MODEL_NORMAL_MATRIX*NORMAL);
}

void fragment() {
    vec3 p = world_point;
    vec3 n = normalize(world_normal);
    vec3 t;
    vec3 b;
    vec2 projection;
    if (abs(n.y)>0.7) {
        t=vec3(1.0,0.0,0.0);
        b=vec3(0.0,0.0,-sign(n.y));
        projection=vec2(p.x,-sign(n.y)*p.z);
    } else if (abs(n.x)>abs(n.z)) {
        t=vec3(0.0,0.0,-sign(n.x));
        b=vec3(0.0,1.0,0.0);
        projection=vec2(-sign(n.x)*p.z,p.y);
    } else {
        t=vec3(sign(n.z),0.0,0.0);
        b=vec3(0.0,1.0,0.0);
        projection=vec2(sign(n.z)*p.x,p.y);
    }
    vec2 uv=projection/max(metres,0.01);
    vec3 albedo=texture(surface_albedo,uv).rgb;
    vec3 normal_tex=texture(surface_normal,uv).rgb;
    vec3 orm=texture(surface_orm,uv).rgb;
    // Use measured mean of the existing scan in linear RGB, so the
    // texture adds real variation without wholesale changing the style.
    vec3 relative=clamp(albedo/max(scan_linear_mean,vec3(.01)),vec3(.46),vec3(1.55));
    vec3 color=tint.rgb*mix(vec3(.95),relative,surface_kind==0?.53:.68);
    float rough=base_roughness+(orm.g-.5)*.18;
    if (surface_kind==0) {
        // Original 4m slab saw cuts, edge filtered in screen space.
        vec2 slab=abs(fract(p.xz/4.0+0.5)-0.5)*4.0;
        float width=max(fwidth(p.x),fwidth(p.z));
        float seam=1.0-smoothstep(.006,.018+width,min(slab.x,slab.y));
        if (abs(n.y)>.7) {
            color *= 1.0-seam*.24;
            // Preserve the old warehouse visual wear location and subtlety.
            float lane=min(abs(abs(p.x+8.0)-.47),abs(abs(p.x-1.8)-.47));
            float track=(1.0-smoothstep(.10,.22,lane))*smoothstep(-14.0,-10.0,p.z)*(1.0-smoothstep(9.0,13.0,p.z));
            color *= 1.0-track*.12;
            rough -= track*.05;
        }
    } else {
        float lower=1.0-smoothstep(1.12,1.15,p.y);
        color=mix(color,color*vec3(.47,.57,.59),lower*.82);
        if (p.x<10.0 && p.y>1.16 && abs(n.y)<.4) {
            float horiz=abs(fract(p.y/.25)-.5);
            float axis=abs(n.x)>.6?p.z:p.x;
            float offset=mod(floor(p.y/.25),2.0)*.5;
            float vert=abs(fract(axis/.60+offset)-.5);
            float mortar=max(smoothstep(.475,.49,horiz),smoothstep(.486,.497,vert));
            color *= 1.0-mortar*.13;
        }
        rough=.88+(orm.g-.5)*.12;
    }
    vec2 xy=(normal_tex.rg*2.0-1.0)*(surface_kind==0?.48:.28);
    float z=sqrt(max(.001,1.0-dot(xy,xy)));
    NORMAL=normalize((VIEW_MATRIX*vec4(normalize(t*xy.x+b*xy.y+n*z),0.0)).xyz);
    ALBEDO=color;
    ROUGHNESS=clamp(rough,.66,.98);
    AO=mix(1.0,orm.r,.45);
    METALLIC=0.0;
    SPECULAR=.36;
}
