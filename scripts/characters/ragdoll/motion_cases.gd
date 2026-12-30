extends RefCounted
## V2 visual forward = local -Z. Speeds m/s, bullet impulse N.s.
## These are isolated acceptance stimuli, NOT production weapon balance.
static func samples()->Array:
 return [
  {"id":"front_stationary","clip":"ready_idle","height":.015,"yaw":0.0,"part":"chest","local_velocity":Vector3.ZERO,"local_impulse":Vector3(0,0,2.4),"stairs":false},
  {"id":"backpedal_front_hit","clip":"walk_ready","height":.015,"yaw":0.0,"part":"chest","local_velocity":Vector3(0,0,1.4),"local_impulse":Vector3(0,0,2.4),"stairs":false},
  {"id":"strafe_left_front_hit","clip":"walk_ready","height":.015,"yaw":0.0,"part":"chest","local_velocity":Vector3(-1.8,0,0),"local_impulse":Vector3(0,0,2.4),"stairs":false},
  {"id":"strafe_right_front_hit","clip":"walk_ready","height":.015,"yaw":0.0,"part":"chest","local_velocity":Vector3(1.8,0,0),"local_impulse":Vector3(0,0,2.4),"stairs":false},
  {"id":"stairs_facing_down_rear_hit","clip":"walk_ready","height":1.205,"yaw":0.0,"part":"chest","local_velocity":Vector3(0,0,-1.0),"local_impulse":Vector3(0,0,-2.4),"stairs":true},
  {"id":"stairs_back_to_descent_front_hit","clip":"walk_ready","height":1.205,"yaw":PI,"part":"chest","local_velocity":Vector3(0,0,1.0),"local_impulse":Vector3(0,0,2.4),"stairs":true},
  {"id":"stairs_oblique_front_hit","clip":"walk_ready","height":1.205,"yaw":PI*.75,"part":"chest","local_velocity":Vector3(-.55,0,.85),"local_impulse":Vector3(0,0,2.4),"stairs":true}
 ]
static func world_velocity(row:Dictionary)->Vector3:return Basis(Vector3.UP,row.yaw)*row.local_velocity
static func world_impulse(row:Dictionary)->Vector3:return Basis(Vector3.UP,row.yaw)*row.local_impulse
