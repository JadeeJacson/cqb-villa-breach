shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;
uniform vec3 eye_world = vec3(0.0);
uniform vec3 optical_forward = vec3(0.0,0.0,-1.0);
uniform vec3 lens_center_world = vec3(0.0);
uniform float radius_m = 0.0215;
uniform float dot_radius_rad = 0.000872665; // nominal six-MOA diameter, no zoom.
varying vec3 hit_world;
varying vec2 aperture;
void vertex() {
    hit_world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    aperture=UV*2.0-1.0;
}
void fragment() {
    if (length(aperture)>1.0) {discard;}
    vec3 ray=normalize(hit_world-eye_world);
    vec3 axis=normalize(optical_forward);
    // Angle between pixel ray and optic axis: collimated approximation, not a HUD dot.
    float angular_distance=length(cross(ray,axis));
    // Derive pixel footprint from the ray vector, not radial distance.
    // Radial fwidth cancels across the four centre pixels and can erase a subpixel dot.
    float aa=max(max(length(dFdx(ray)),length(dFdy(ray))),0.0002);
    // Subpixel readability floor; not exact physical MOA below one pixel.
    float display_radius=max(dot_radius_rad,aa*1.25);
    float dot_core=1.0-smoothstep(display_radius-aa*0.6,display_radius+aa*0.6,angular_distance);
    float halo=(1.0-smoothstep(dot_radius_rad,3.0*dot_radius_rad+aa,angular_distance))*0.15;
    bool looking_forward=dot(ray,axis)>0.0 && dot(lens_center_world-eye_world,axis)>0.0;
    float glow=looking_forward ? max(dot_core,halo) : 0.0;
    // Light tint never fills an opaque disc. Tube depth masks the lens naturally.
    ALBEDO=mix(vec3(0.10,0.28,0.29),vec3(1.0,0.025,0.012),glow);
    EMISSION=vec3(1.0,0.015,0.005)*glow*2.0;
    ALPHA=max(0.035,min(1.0,glow*2.0));
}
