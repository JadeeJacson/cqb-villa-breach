shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform vec4 base_color:source_color=vec4(0.65,0.64,0.6,1.0);
uniform vec4 lower_color:source_color=vec4(0.2,0.3,0.27,1.0);
uniform int finish_kind=0; // 0 plaster, 1 tile, 2 carpet, 3 concrete, 4 wood
uniform float module=0.6;
uniform bool wall_band=false;
varying vec3 world_point;
varying vec3 world_normal;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
void vertex(){world_point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;world_normal=normalize(mat3(MODEL_MATRIX)*NORMAL);}
void fragment(){
 vec3 p=world_point;
 float grain=hash(floor(p.xz*97.0)+floor(p.y*71.0));
 vec3 color=base_color.rgb;
 if(wall_band){float h=mod(max(p.y,0.0),3.3);color=mix(lower_color.rgb,color,smoothstep(1.04,1.06,h));float stripe=step(1.06,h)*step(h,1.10);color=mix(color,vec3(0.65,0.52,0.33),stripe);}
 if(finish_kind==1){vec2 uv=p.xz/module;vec2 edge=abs(fract(uv)-0.5);float grout=smoothstep(0.477,0.494,max(edge.x,edge.y));color*=0.94+hash(floor(uv))*0.10;color=mix(color,color*0.58,grout);}
 if(finish_kind==2){float weave=sin(p.x*185.0)*sin(p.z*185.0);color*=0.95+0.035*weave+0.04*grain;}
 if(finish_kind==3){vec2 edge=abs(fract(p.xz/module)-0.5);color*=1.0-0.14*smoothstep(0.494,0.499,max(edge.x,edge.y));}
 if(finish_kind==4){float line=sin(p.x*35.0+sin(p.z*2.0)*0.7);color*=0.94+0.06*line;}
 if(world_normal.y< -0.5 && finish_kind!=0){color=vec3(0.74,0.73,0.67);}
 ALBEDO=color*(0.985+grain*0.03);
 ROUGHNESS=finish_kind==1?0.64:0.88;
}
