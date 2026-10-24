shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
uniform sampler2D leather_detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D leather_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D fabric_detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D fabric_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform bool clothing = false;
uniform vec4 textile_color : source_color = vec4(0.29,0.34,0.30,1.0);
uniform vec4 leather_color : source_color = vec4(0.12,0.13,0.125,1.0);
uniform vec4 panel_color : source_color = vec4(0.22,0.25,0.23,1.0);

// Original rest-space vertices and normals, detached from Godot linear skinning.
// CUSTOM0 is compact bind indices; CUSTOM1 preserves original weights verbatim.
uniform vec4 real_q[16];
uniform vec4 dual_q[16];
vec4 qmul(vec4 a, vec4 b) {
    return vec4(a.w*b.xyz+b.w*a.xyz+cross(a.xyz,b.xyz),a.w*b.w-dot(a.xyz,b.xyz));
}
vec3 qrot(vec4 q, vec3 v) { return v+2.0*cross(q.xyz,cross(q.xyz,v)+q.w*v); }
void vertex() {
    ivec4 ids=ivec4(CUSTOM0);
    vec4 weights=CUSTOM1;
    vec4 reference=real_q[ids.x];
    vec4 r=vec4(0.0);vec4 d=vec4(0.0);
    for (int k=0;k<4;k++) {
        vec4 qr=real_q[ids[k]];vec4 qd=dual_q[ids[k]];
        float w=weights[k]*(dot(qr,reference)<0.0?-1.0:1.0);
        r+=qr*w;d+=qd*w;
    }
    float len=max(length(r),0.000001);r/=len;d/=len;
    d-=r*dot(r,d);
    vec3 t=2.0*qmul(d,vec4(-r.xyz,r.w)).xyz;
    VERTEX=qrot(r,VERTEX)+t;
    NORMAL=qrot(r,NORMAL);
    TANGENT=qrot(r,TANGENT);BINORMAL=qrot(r,BINORMAL);
}

void fragment() {
    vec2 uv = UV * (clothing ? vec2(10.0,2.0) : vec2(1.7));
    vec4 f = texture(fabric_detail,uv);
    vec4 l = texture(leather_detail,uv);
    vec3 fn = texture(fabric_normal,uv).rgb;
    vec3 ln = texture(leather_normal,uv).rgb;
    if (clothing) {
        float cuff = COLOR.r;
        float seam = exp(-pow(sin(UV.x*6.2831853-0.6)/0.024,2.0));
        float stitch = seam*smoothstep(0.18,0.29,fract(UV.y*12.0));
        float rib = sin(UV.y*160.0)*0.028*cuff;
        vec3 base = mix(textile_color.rgb,textile_color.rgb*0.65,cuff);
        ALBEDO = base*(0.80+0.40*f.r+rib) + stitch*vec3(0.026,0.029,0.024);
        ROUGHNESS = clamp(f.g+0.02,0.72,0.98);
        NORMAL_MAP = fn;
        NORMAL_MAP_DEPTH = 0.75;
    } else {
        float panel = smoothstep(0.12,0.82,COLOR.r);
        float knuckle = smoothstep(0.25,0.9,COLOR.g);
        vec3 base = mix(leather_color.rgb,panel_color.rgb,panel);
        base = mix(base,leather_color.rgb*0.68,knuckle);
        float grain = mix(l.r,f.r,panel);
        ALBEDO = base*(0.82+0.36*grain);
        ROUGHNESS = clamp(mix(l.g,f.g,panel)+knuckle*0.06,0.48,0.92);
        NORMAL_MAP = mix(ln,fn,panel);
        NORMAL_MAP_DEPTH = 0.65;
    }
    METALLIC = 0.0;
    SPECULAR = 0.32;
}
