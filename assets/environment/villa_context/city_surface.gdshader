shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 base_color : source_color = vec4(0.5,0.5,0.5,1.0);
uniform vec4 glass_color : source_color = vec4(0.18,0.25,0.32,1.0);
uniform float roughness_value = 0.9;
uniform float metal_value = 0.0;
uniform bool has_windows = false;
uniform float floor_height = 3.0;
uniform float window_spacing = 3.6;
uniform float window_ratio = 0.45;
uniform float window_start = 0.8;
uniform float night_amount : hint_range(0.0,1.0) = 1.0;
uniform bool pavement = false;
varying vec3 world_position;
varying vec3 world_normal;
float hash21(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
void vertex() {
 world_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
 world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
 vec3 color = base_color.rgb;
 float rough = roughness_value;
 float glass = 0.0;
 if (has_windows && abs(world_normal.y)<0.2 && world_position.y>window_start) {
  // Mirrors procedural-city's metre-based window grid: 18–82% width,
  // 22% sill and palette-defined height/spacing. UV.x is ring perimeter.
  vec2 grid = vec2(UV.x/window_spacing,(world_position.y-window_start)/floor_height);
  vec2 f = fract(grid);
  vec2 aa = max(fwidth(grid),vec2(0.0001));
  glass = smoothstep(0.18-aa.x,0.18+aa.x,f.x)*(1.0-smoothstep(0.82-aa.x,0.82+aa.x,f.x));
  glass *= smoothstep(0.22-aa.y,0.22+aa.y,f.y)*(1.0-smoothstep(0.22+window_ratio-aa.y,0.22+window_ratio+aa.y,f.y));
  float room = hash21(floor(grid)+floor(world_position.xz*0.007));
  float lit = step(0.72,room)*night_amount;
  color = mix(color,glass_color.rgb,glass);
  rough = mix(rough,0.23,glass);
  EMISSION = mix(vec3(1.0,0.66,0.32),vec3(0.59,0.73,1.0),step(0.9,room))*lit*glass*0.65;
 }
 if (pavement) {
  float grain = hash21(floor(world_position.xz*32.0));
  color *= 0.94+grain*0.12;
 }
 ALBEDO = color;
 ROUGHNESS = rough;
 METALLIC = metal_value;
}
