shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
// Camera/optic ray intersection is solved in optic-local metres by the presentation adapter.
// This surface belongs to the real lens mesh, not a screen-space Canvas/HUD.
uniform vec2 dot_center = vec2(0.0);
uniform float dot_radius_aperture = 0.015;
uniform bool eye_behind_lens = true;
void fragment() {
    vec2 p=UV*2.0-1.0;
    if(length(p)>1.0){discard;}
    float d=length(p-dot_center);
    // Vector derivatives avoid the zero radial fwidth at the four central pixels.
    float pixel=max(length(dFdx(p)),length(dFdy(p)));
    float radius=max(dot_radius_aperture,1.75*pixel);
    float core=1.0-smoothstep(radius-0.35*pixel,radius+0.35*pixel,d);
    float glow=eye_behind_lens ? core : 0.0;
    ALBEDO=mix(vec3(0.10,0.28,0.29),vec3(1.0,0.0,0.0),glow);
    EMISSION=vec3(1.0,0.0,0.0)*glow;
    ALPHA=max(0.035,glow);
}
