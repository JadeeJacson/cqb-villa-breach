shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
// On the real lens plane. Parallel local-axis ray approximation, not a HUD dot.
// Imported glTF UV V increases with optic-local +Y; keep eye offsets in metres.
uniform vec2 half_size_m = vec2(0.015,0.013);
uniform float corner_radius_m = 0.0015;
uniform vec2 dot_center_m = vec2(0.0);
uniform float dot_radius_m = 0.00011;
uniform bool eye_behind_lens = false;
float aperture_sd(vec2 p) {
    vec2 q=abs(p)-(half_size_m-vec2(corner_radius_m));
    return length(max(q,vec2(0.0)))+min(max(q.x,q.y),0.0)-corner_radius_m;
}
void fragment() {
    vec2 p=vec2((UV.x*2.0-1.0)*half_size_m.x,(UV.y*2.0-1.0)*half_size_m.y);
    if(aperture_sd(p)>0.0){discard;}
    float px=max(length(dFdx(p)),length(dFdy(p)));
    // Documented readability floor, not a claim of exact physical MOA at all resolutions.
    float r=max(dot_radius_m,1.75*px);
    float d=length(p-dot_center_m);
    float dot=eye_behind_lens ? 1.0-smoothstep(r-0.35*px,r+0.35*px,d) : 0.0;
    ALBEDO=vec3(1.0,0.015,0.005);
    EMISSION=vec3(1.0,0.0,0.0)*dot;
    ALPHA=dot;
}
