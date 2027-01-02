#!/usr/bin/env python3
"""Godot 4.7.2 验收入口；退出码、完成标记、样本、引擎报错四重守门。

日常小改可用 --quick，验证出击路由、菜单、成绩和节目单，不建完整地图。
默认只跑快速六件套：compile + ui + foundation + mission_launch +
classroom_smoke + tv_station_smoke（日常门禁，两张 spec 图各一份真开局冒烟）。
完整回归用 --all（含 legacy 几何 fixtures 与威慑仪器，发布前用），
或 --suites 挑单套件；探索性地图审计需 --suites map_audit，它只检验仪器
完成情况，map_acceptance 始终是 not_assessed。日志与存档均在工程外。
"""
from __future__ import annotations
import argparse
from collections import Counter
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
SPECS = {
    "m870_action_machine": ("verify_m870_action_machine.gd", 30, 60, r"M870_ACTION_DONE checks=(\d+) failed=(\d+)"),
    "fps_vk9": ("smg/verify_vk9_fps.tscn", 120, 97, r"\[VK9-FPS\] checks=(\d+) failed=(\d+)"),
    "fps_ar": ("ar/verify_ar_fps.tscn", 120, 97, r"\[AR-FPS\] checks=(\d+) failed=(\d+)"),
    "fps_m4a1": ("m4a1/verify.tscn", 120, 2600, r"M4A1_DONE checks=(\d+) failed=(\d+)"),
    "fps_mp5": ("mp5/verify.tscn", 120, 3400, r"MP5_DONE checks=(\d+) failed=(\d+)"),
    "fps_cs01": ("cs01/verify_cs01_fps.tscn", 120, 97, r"\[CS01-FPS\] checks=(\d+) failed=(\d+)"),
    # 换弹时间轴五套（2026-11-04 包二注册进全量集；默认六件套门禁不加它们）：
    # 数据层锚点/连续性 + 导演集成 + 手指层（数据 + ar15 几何） + special 退壳。
    "ar15_timeline": ("ar/verify_ar15_timeline.tscn", 120, 4500, r"\[AR15-TIMELINE\] checks=(\d+) failed=(\d+)"),
    "ar_rollout": ("ar/verify_ar_rollout.tscn", 120, 8600, r"\[AR-ROLLOUT\] checks=(\d+) failed=(\d+)"),
    "cs01_timeline": ("cs01/verify_cs01_timeline.tscn", 120, 3400, r"\[CS01-TIMELINE\] checks=(\d+) failed=(\d+)"),
    "vk9_timeline": ("smg/verify_vk9_timeline.tscn", 120, 3400, r"\[VK9-TIMELINE\] checks=(\d+) failed=(\d+)"),
    "special_timeline": ("verify_special_timeline.tscn", 120, 2200, r"\[SPECIAL-TIMELINE\] checks=(\d+) failed=(\d+)"),
    "unified_arsenal": ("verify_unified_arsenal.tscn", 180, 48, r"UNIFIED_ARSENAL_DONE checks=(\d+) failed=(\d+)"),
    "m870_fps_arms": ("verify_m870_fps_arms.tscn", 120, 1000, r"M870_FPS_ARMS_DONE checks=(\d+) failed=(\d+)"),
    "m490_break": ("verify_m490_break.tscn", 60, 11, r"\[M490-BREAK\] checks=(\d+) failed=(\d+)"),
    "d3_attachments": ("verify_d3_attachments.tscn", 60, 16, r"\[D3-ATTACH\] checks=(\d+) failed=(\d+)"),
    "ir40_drum": ("verify_ir40_drum.tscn", 60, 8, r"\[IR40-DRUM\] checks=(\d+) failed=(\d+)"),
    "escort_tutorial": ("verify_escort_tutorial.tscn", 120, 9, r"\[ESCORT-TUT\] checks=(\d+) failed=(\d+)"),
    "hold_tutorial": ("verify_hold_tutorial.tscn", 120, 8, r"\[HOLD-TUT\] checks=(\d+) failed=(\d+)"),
    "defuse_tutorial": ("verify_defuse_tutorial.tscn", 120, 10, r"\[DEFUSE-TUT\] checks=(\d+) failed=(\d+)"),
    "villa_blackout": ("villa_blackout.tscn", 300, 24, r"\[BLACKOUT\] checks=(\d+) failed=(\d+)"),
    "door_traffic_node": ("verify_door_traffic_node.tscn", 180, 6, r"\[DOOR-TRAFFIC\] checks=(\d+) failed=(\d+)"),
    "door_hostage_shove": ("verify_door_hostage_shove.tscn", 120, 9, r"\[DOOR-HOSTAGE-SHOVE\] checks=(\d+) failed=(\d+)"),
    "door_events": ("verify_door_events.tscn", 120, 12, r"\[DOOR-EVENTS\] checks=(\d+) failed=(\d+)"),
    "stealth_a1": ("verify_stealth_a1.tscn", 300, 9, r"\[STEALTH-A1\] checks=(\d+) failed=(\d+)"),
    "stealth_b": ("verify_stealth_b.tscn", 300, 12, r"\[STEALTH-B\] checks=(\d+) failed=(\d+)"),
    "stealth_c": ("verify_stealth_c.tscn", 300, 8, r"\[STEALTH-C\] checks=(\d+) failed=(\d+)"),
    "stealth_e": ("verify_stealth_e.tscn", 300, 11, r"\[STEALTH-E\] checks=(\d+) failed=(\d+)"),
    "fire_fx": ("verify_fire_fx.tscn", 120, 15, r"\[FIRE-FX\] checks=(\d+) failed=(\d+)"),
    "adaptive": ("verify_adaptive.tscn", 300, 9, r"\[ADAPTIVE\] checks=(\d+) failed=(\d+)"),
    "telemetry": ("telemetry/verify_telemetry.tscn", 300, 16, r"\[TELEMETRY\] checks=(\d+) failed=(\d+)"),
    "defense_wiring": ("telemetry/verify_defense_wiring.tscn", 300, 24, r"\[DEFENSE-WIRING\] checks=(\d+) failed=(\d+)"),
    "bot_profile": ("telemetry/verify_bot_profile.tscn", 300, 20, r"\[BOT-PROFILE\] checks=(\d+) failed=(\d+)"),
    # 破坏技术接线契约（2026-11-11）：出厂关闭零漂移 + 爆炸入口静态白名单 + 开口边衰减。
    "breach_wiring": ("destruction/verify_breach_wiring.tscn", 120, 24, r"\[BREACH-WIRING\] checks=(\d+) failed=(\d+)"),
    "panel_wall": ("destruction/verify_panel_wall.tscn", 90, 20, r"\[PANEL-WALL\] checks=(\d+) failed=(\d+)"),
    "breach_slice": ("destruction/verify_breach_slice.tscn", 180, 16, r"\[BREACH-SLICE\] checks=(\d+) failed=(\d+)"),
    "training_ghost_shots": ("verify_training_ghost_shots.tscn", 120, 15, r"\[GHOST-SHOTS\] checks=(\d+) failed=(\d+)"),
    "achievements": ("probe_achievements.tscn", 900, 150, r"\[PROBE\] 断言 (\d+) 项，失败 (\d+) 项"),
    "ambient_layers": ("verify_ambient_layers.tscn", 90, 20, r"\[AMBIENT\] checks=(\d+) failed=(\d+)"),
    "voice_bank": ("audio_lifecycle/verify_voice_bank.tscn", 120, 120, r"\[VOICE-BANK\] checks=(\d+) failed=(\d+)"),
    "voice_arbitration": ("audio_lifecycle/verify_voice_arbitration.tscn", 120, 25, r"\[VOICE-ARBITRATION\] checks=(\d+) failed=(\d+)"),
    "breakable_props": ("verify_breakable_props.tscn", 300, 14, r"\[BREAKABLE\] checks=(\d+) failed=(\d+)"),
    "interactive_props": ("verify_interactive_props.tscn", 300, 24, r"\[INTERACTIVE\] checks=(\d+) failed=(\d+)"),
    "tactical_replay": ("villa_round2/verify_tactical_replay.tscn", 180, 90, r"\[TACTICAL-REPLAY-DONE\] checks=(\d+) failures=(\d+)"),
    "harness_contract": ("verify_harness_contract.tscn", 90, 31, r"\[HARNESS-CONTRACT\] checks=(\d+) failed=(\d+)"),
    "compile": ("compile_probe.gd", 90, 1, r"(?m)^PROBE (res://[^\r\n]+) -> OK$"),
    "villa_rug_finish": ("visuals/test_villa_rug_finish.tscn", 90, 22, r"(?m)^\[VILLA-RUG-FINISH\] checks=(\d+) failed=(\d+)$"),
    "villa_dining_glaze": ("visuals/test_villa_dining_glaze.tscn", 90, 41, r"(?m)^\[VILLA-DINING-GLAZE\] checks=(\d+) failed=(\d+)$"),
    "villa_floor_charts": ("visuals/test_villa_floor_charts.tscn", 100, 48, r"(?m)^\[VILLA-FLOOR-CHARTS\] checks=(\d+) failed=(\d+)$"),
    "villa_stone_finish": ("visuals/test_villa_stone_finish.tscn", 90, 36, r"(?m)^\[VILLA-STONE-FINISH\] checks=(\d+) failed=(\d+)$"),
    "villa_lathe_uv": ("visuals/test_villa_lathe_uv.tscn", 90, 28, r"(?m)^\[VILLA-LATHE-UV\] checks=(\d+) failed=(\d+)$"),
    "villa_spun_brass": ("visuals/test_villa_spun_brass.tscn", 90, 22, r"(?m)^\[SPUN-BRASS\] checks=(\d+) failed=(\d+)$"),
    "villa_tide_vessel": ("visuals/test_villa_tide_vessel.tscn", 100, 19, r"(?m)^\[TIDE-VESSEL\] checks=(\d+) failed=(\d+)$"),
    "villa_gallery": ("visuals/test_villa_gallery.tscn", 100, 48, r"(?m)^\[VILLA-GALLERY\] checks=(\d+) failed=(\d+)$"),
    "villa_books": ("visuals/test_villa_books.tscn", 100, 67, r"(?m)^\[VILLA-BOOKS\] checks=(\d+) failed=(\d+)$"),
    "villa_leaf_finish": ("visuals/test_villa_leaf_finish.tscn", 100, 74, r"(?m)^\[VILLA-LEAF-FINISH\] checks=(\d+) failed=(\d+)$"),
    "plate_legibility": ("visuals/test_plate_legibility.gd", 100, 33, r"(?m)^\[PLATE-LEGIBILITY\] checks=(\d+) failed=(\d+)$"),
    "mug_handle": ("props/test_mug_handle.gd", 90, 42, r"(?m)^\[MUG-HANDLE\] checks=(\d+) failed=(\d+)$"),
    "plant_wind_settle": ("visuals/test_plant_wind_settle.gd", 90, 72, r"(?m)^\[PLANT-WIND-SETTLE\] checks=(\d+) failed=(\d+)$"),
    "planter_shell": ("visuals/test_planter_shell.gd", 90, 80, r"(?m)^\[PLANTER-SHELL\] checks=(\d+) failed=(\d+)$"),
    "museum_ears": ("visuals/test_museum_ears.tscn", 90, 24, r"(?m)^\[MUSEUM-EARS\] checks=(\d+) failed=(\d+)$"),
    "museum_amphora": ("visuals/test_museum_amphora.tscn", 90, 29, r"(?m)^\[MUSEUM-AMPHORA\] checks=(\d+) failed=(\d+)$"),
    "lotus_vessel": ("visuals/test_lotus_vessel.tscn", 90, 16, r"(?m)^\[LOTUS-VESSEL\] checks=(\d+) failed=(\d+)$"),
    "lotus_jar": ("visuals/test_lotus_jar.tscn", 90, 30, r"(?m)^\[LOTUS-JAR\] checks=(\d+) failed=(\d+)$"),
    "leaf_silhouette": ("visuals/test_leaf_silhouette.gd", 45, 23, r"(?m)^\[LEAF-SILHOUETTE\] checks=(\d+) failed=(\d+)$"),
    "neutral_blink": ("visuals/test_neutral_blink.gd", 75, 28, r"(?m)^\[NEUTRAL-BLINK\] checks=(\d+) failed=(\d+)$"),
    "portrait_orbit": ("visuals/test_portrait_orbit.tscn", 100, 15, r"(?m)^\[PORTRAIT-ORBIT\] checks=(\d+) failed=(\d+)$"),
    "portrait_studio_lights": ("visuals/test_portrait_studio_lights.tscn", 100, 34, r"(?m)^\[PORTRAIT-LIGHT\] checks=(\d+) failed=(\d+)$"),
    "portrait_glance": ("visuals/test_portrait_glance.tscn", 100, 24, r"(?m)^\[PORTRAIT-GLANCE\] checks=(\d+) failed=(\d+)$"),
    "portrait_exhibit": ("visuals/test_portrait_exhibit.tscn", 95, 34, r"(?m)^\[PORTRAIT-EXHIBIT\] checks=(\d+) failed=(\d+)$"),
    "portrait_smile": ("visuals/test_portrait_smile.tscn", 95, 28, r"(?m)^\[PORTRAIT-SMILE\] checks=(\d+) failed=(\d+)$"),
    "greeting_study": ("visuals/test_greeting_study.tscn", 95, 25, r"(?m)^\[GREETING-STUDY\] checks=(\d+) failed=(\d+)$"),
    "neutral_rest": ("visuals/test_neutral_rest.tscn", 90, 31, r"(?m)^\[NEUTRAL-REST\] checks=(\d+) failed=(\d+)$"),
    "neutral_skin": ("visuals/test_neutral_skin.gd", 45, 15, r"(?m)^\[NEUTRAL-SKIN\] checks=(\d+) failed=(\d+)$"),
    "neutral_brow": ("visuals/test_neutral_brow_fit.gd", 45, 12, r"(?m)^\[NEUTRAL-BROW\] checks=(\d+) failed=(\d+)$"),
    "portrait_framing": ("visuals/test_portrait_framing.tscn", 75, 30, r"(?m)^\[PORTRAIT-FRAMING\] checks=(\d+) failed=(\d+)$"),
    "neutral_face_finish": ("visuals/test_neutral_face_finish.gd", 45, 23, r"(?m)^\[NEUTRAL-FACE-FINISH\] checks=(\d+) failed=(\d+)$"),
    "prop_mipmaps": ("visuals/test_prop_mipmaps.gd", 45, 47, r"(?m)^\[PROP-MIPMAPS\] checks=(\d+) failed=(\d+)$"),
    "prop_normals": ("visuals/test_prop_normal_channel.gd", 45, 64, r"(?m)^\[PROP-NORMAL-CHANNEL\] checks=(\d+) failed=(\d+)$"),
    "prop_cache": ("visuals/test_prop_cache_integrity.gd", 30, 18, r"(?m)^\[PROP-CACHE\] checks=(\d+) failed=(\d+)$"),
    "prop_noise_lifetime": ("visuals/test_prop_noise_lifetime.gd", 150, 38, r"(?m)^\[PROP-NOISE-LIFETIME\] checks=(\d+) failed=(\d+)$"),
    "sofa_cushions": ("visuals/test_sofa_cushions.tscn", 90, 56, r"(?m)^\[SOFA-CUSHIONS\] checks=(\d+) failed=(\d+)$"),
    "garden_canopy_banks": ("visuals/check_garden_canopy_banks.gd", 60, 18, r"(?m)^\[CANOPY-BANKS\] checks=(\d+) failed=(\d+)$"),
    "garden_canopy": ("visuals/test_garden_canopy.tscn", 100, 98, r"(?m)^\[GARDEN-CANOPY\] checks=(\d+) failed=(\d+)$"),
    "curtain_breeze": ("visuals/test_curtain_breeze.tscn", 60, 120, r"(?m)^\[CURTAIN-BREEZE\] checks=(\d+) failed=(\d+)$"),
    "interface_motion": ("ui/test_interface_motion.tscn", 80, 36, r"(?m)^\[INTERFACE-MOTION\] checks=(\d+) failed=(\d+)$"),
    "steady_fixtures": ("ui/test_steady_fixtures.tscn", 95, 43, r"(?m)^\[STEADY-FIXTURES\] checks=(\d+) failed=(\d+)$"),
    "graphics_keyboard": ("ui/test_graphics_keyboard.tscn", 65, 31, r"(?m)^\[GRAPHICS-KEYBOARD\] checks=(\d+) failed=(\d+)$"),
    "master_mute": ("ui/test_master_mute.tscn", 90, 27, r"(?m)^\[MASTER-MUTE\] checks=(\d+) failed=(\d+)$"),
    "menu_background": ("ui/test_menu_background.tscn", 45, 23, r"(?m)^\[MENU-BACKGROUND\] checks=(\d+) failed=(\d+)$"),
    "backdrop_rest": ("ui/test_backdrop_rest.tscn", 90, 18, r"(?m)^\[BACKDROP-REST\] checks=(\d+) failed=(\d+)$"),
    "cafe_print_map": ("mall_reset/cafe_print_map.tscn", 90, 4, r"(?m)^\[MALL-CAFE-MAP\] checks=(\d+) failed=(\d+)$"),
    "cafe_print": ("mall_reset/cafe_print.gd", 60, 51, r"(?m)^\[CAFE-PRINT\] checks=(\d+) failed=(\d+)$"),
    "lamp_startup": ("props/test_lamp_startup.gd", 45, 20, r"(?m)^\[LAMP-STARTUP\] checks=(\d+) failed=(\d+)$"),
    "walk_camera": ("ui/test_walk_camera_comfort.tscn", 60, 24, r"(?m)^\[WALK-CAMERA\] checks=(\d+) failed=(\d+)$"),
    "character_fall": ("character_gameplay/jump_motion_contract.tscn", 30, 40, r"(?m)^\[JUMP-MOTION-CONTRACT\] checks=(\d+) failed=(\d+)$"),
    "prop_roughness": ("visuals/test_prop_roughness.gd", 30, 23, r"(?m)^\[PROP-ROUGHNESS\] checks=(\d+) failed=(\d+)$"),
    "character_fabric": ("visuals/test_character_fabric.gd", 30, 15, r"(?m)^\[CHARACTER-FABRIC\] checks=(\d+) failed=(\d+)$"),
    "tv_timeline": ("props/test_tv_timeline.gd", 45, 19, r"(?m)^\[TV-TIMELINE\] checks=(\d+) failed=(\d+)$"),
    "archive_clock": ("visuals/test_archive_clock.tscn", 100, 38, r"(?m)^\[ARCHIVE-CLOCK\] checks=(\d+) failed=(\d+)$"),
    "clock_motion": ("props/test_clock_motion.gd", 30, 12, r"(?m)^\[CLOCK-MOTION\] checks=(\d+) failed=(\d+)$"),
    "loading_gate": ("ui/test_loading_gate.gd", 40, 42, r"(?m)^\[LOADING-GATE\] checks=(\d+) failed=(\d+)$"),
    "program_guide": ("horror/program_guide.tscn", 30, 13, r"\[PROGRAM-GUIDE\] checks=(\d+) failed=(\d+)"),
    "launch_state": ("verify_launch_state.tscn", 45, 100, r"\[LAUNCH-STATE\] checks=(\d+) failed=(\d+)"),
    "mission_launch": ("verify_mission_launch.gd", 30, 57, r"\[MISSION-LAUNCH\] checks=(\d+) failed=(\d+)"),
    "mall_loading_exit": ("mall_reset/loading_exit.tscn", 100, 1, r"(?m)^MALL_LOADING_EXIT checks=(\d+) failed=(\d+)$"),
    "mall_production_entry": ("mall_reset/production_entry.tscn", 120, 11, r"(?m)^MALL_PRODUCTION_ENTRY passed=(\d+) failed=(\d+)$"),
    "mall_scene_transition": ("mall_reset/scene_transition.tscn", 120, 5, r"(?m)^MALL_SCENE_TRANSITION passed=(\d+) failed=(\d+)$"),
    "tdm": ("tdm/verify_tdm.tscn", 180, 100, r"\[TDM\] checks=(\d+) failed=(\d+)"),
    "tdm_live": ("tdm/live_tdm.tscn", 360, 20, r"\[TDM-LIVE\] checks=(\d+) failed=(\d+)"),
    "tdm_maps": ("tdm/verify_maps.tscn", 300, 80, r"\[TDM-MAPS\] checks=(\d+) failed=(\d+)"),
    "tdm_meta": ("tdm/verify_meta.tscn", 180, 19, r"\[TDM-META\] checks=(\d+) failed=(\d+)"),
    "tdm_rules": ("tdm/verify_rules.tscn", 240, 18, r"\[TDM-RULES\] checks=(\d+) failed=(\d+)"),
    "tdm_style": ("tdm/verify_style.tscn", 180, 30, r"\[TDM-STYLE\] checks=(\d+) failed=(\d+)"),
    "tdm_classic_live": ("tdm/live_tdm_classic.tscn", 360, 20, r"\[TDM-LIVE\] checks=(\d+) failed=(\d+)"),
    "tdm_freight_live": ("tdm/live_tdm_freight.tscn", 360, 20, r"\[TDM-LIVE\] checks=(\d+) failed=(\d+)"),
    "tdm_motel_live": ("tdm/live_tdm_motel.tscn", 360, 20, r"\[TDM-LIVE\] checks=(\d+) failed=(\d+)"),
    "tdm_ffa_live": ("tdm/live_tdm_ffa.tscn", 360, 20, r"\[TDM-LIVE\] checks=(\d+) failed=(\d+)"),
    "bomb_rules": ("tdm/verify_bomb_rules.gd", 45, 35, r"\[BOMB-RULES\] checks=(\d+) failed=(\d+)"),
    "demolition_live": ("tdm/verify_demolition.tscn", 180, 20, r"\[DEMOLITION-LIVE\] checks=(\d+) failed=(\d+)"),
    "tdm_bot_weapons": ("tdm/verify_bot_weapons.tscn", 180, 100, r"\[BOT-WEAPONS\] checks=(\d+) failed=(\d+)"),
    # 5v5 手感契约（2026-12-08）：机动风格「举枪归零 + 后坐靠相机」与 bot 强度档真值表
    "tdm_feel": ("tdm/verify_feel.tscn", 240, 80, r"\[TDM-FEEL\] checks=(\d+) failed=(\d+)"),
    "tdm_style_ui": ("tdm/verify_style_ui.tscn", 180, 40000, r"\[TDM-STYLE-UI\] checks=(\d+) failed=(\d+)"),
    # FPS 倍率贯通专项（2026-11-17 接手注册）：ADS/切枪/换弹倍率经正式动作时钟、
    # 手部动画与实际提交点；Player.aim_requested() 统一 ADS 输入。784 项。
    "fps_policy": ("tdm/verify_fps_policy.tscn", 240, 700, r"\[FPS-POLICY\] checks=(\d+) failed=(\d+)"),
    "spray": ("verify_spray.tscn", 60, 16, r"\[SPRAY\] checks=(\d+) failed=(\d+)"),
    "classroom_smoke": ("classroom/mission_smoke.tscn", 120, 11, r"\[CLASSROOM-COMPLETE\] checks=(\d+) failures=(\d+)"),
    "tv_station_smoke": ("site_tv_launch_smoke.tscn", 120, 11, r"\[TVSTATION-COMPLETE\] checks=(\d+) failures=(\d+)"),
    "horror_smoke": ("horror/channel_zero_smoke.tscn", 300, 39, r"\[CHANNELZERO-COMPLETE\] checks=(\d+) failures=(\d+)"),
    "stalker_smoke": ("horror/stalker_smoke.tscn", 180, 25, r"\[STALKER-COMPLETE\] checks=(\d+) failures=(\d+)"),
    "finale_smoke": ("horror/finale_smoke.tscn", 600, 23, r"\[FINALE-COMPLETE\] checks=(\d+) failures=(\d+)"),
    "spec_ops_launch": ("verify_spec_ops_launch.tscn", 600, 54, r"\[SPEC-OPS-LAUNCH\] checks=(\d+) failed=(\d+)"),
    "audit_contract": ("verify_audit_contract.tscn", 90, 28, r"\[AUDIT-CONTRACT\] checks=(\d+) failed=(\d+)"),
    "level_definition": ("verify_level_definition.tscn", 90, 58, r"\[LEVEL-DEFINITION\] checks=(\d+) failed=(\d+)"),
    "door_space": ("verify_door_space.tscn", 90, 64, r"\[DOOR-SPACE\] checks=(\d+) failed=(\d+)"),
    "level_sample": ("verify_level_sample.tscn", 240, 94, r"\[LEVEL-SAMPLE\] checks=(\d+) failed=(\d+)"),
    "map_audit": ("probe_map_audit.tscn", 600, 1, r"(?m)^\[MAP-AUDIT\] (\{[^\n]+\})$"),
    "villa_art": ("verify_villa_art.tscn", 480, 188, r"\[VILLA-ART\] checks=(\d+) failed=(\d+)"),
    "nav_ready": ("verify_nav_ready.tscn", 90, 29, r"\[NAV-READY\] checks=(\d+) failed=(\d+)"),
    "art_entry": ("verify_art_entry.tscn", 90, 21, r"\[ART-ENTRY\] checks=(\d+) failed=(\d+)"),
    "render_layers": ("verify_render_layers.tscn", 90, 11, r"\[RENDER-LAYERS\] checks=(\d+) failed=(\d+)"),
    "spawn": ("verify_spawn.tscn", 90, 6, r"\[SPAWN\] checks=(\d+) failed=(\d+)"),
    "foundation": ("verify_foundation.tscn", 90, 108, r"\[FOUNDATION\] checks=(\d+) failed=(\d+)"),
    "blood": ("verify_blood.tscn", 90, 67, r"\[BLOOD\] checks=(\d+) failed=(\d+)"),
    "blood_baseline": ("verify_blood_baseline.tscn", 90, 4, r"\[BLOOD-BASELINE\] checks=(\d+) failed=(\d+)"),
    "fps_g17": ("verify_fps_g17.gd", 120, 7800, r"\[G17\] checks=(\d+) failed=(\d+)"),
    "fps_ak47": ("verify_fps_ak47.gd", 150, 4500, r"\[AK47\] checks=(\d+) failed=(\d+)"),
    "fps_state": ("verify_fps_state.tscn", 90, 218, r"\[FPS-STATE\] checks=(\d+) failed=(\d+)"),
    "fps_pose": ("verify_fps_pose.tscn", 90, 62, r"\[FPS-POSE\] checks=(\d+) failed=(\d+)"),
    "fps_director": ("verify_fps_director.tscn", 90, 103, r"\[FPS-DIRECTOR\] checks=(\d+) failed=(\d+)"),
    "fps_hand_action": ("verify_fps_hand_action.tscn", 120, 849, r"\[FPS-HAND\] checks=(\d+) failed=(\d+)"),
    "fps_fx": ("verify_fps_fx.tscn", 90, 76, r"\[FPS-FX\] checks=(\d+) failed=(\d+)"),
    "fps_hurt": ("verify_fps_hurt.tscn", 90, 54, r"\[FPS-HURT\] checks=(\d+) failed=(\d+)"),
    "fps_refiner": ("verify_fps_refiner.tscn", 120, 30, r"\[FPS-REFINER\] checks=(\d+) failed=(\d+)"),
    "fps_ak": ("verify_fps_ak.tscn", 600, 81127, r'FPS_AK_DONE \{"checks":(\d+),"failed":(\d+)'),
    "fps_reload": ("verify_fps_reload.gd", 300, 4172, r'FPS_RELOAD_DONE \{"checks":(\d+),"failed":(\d+)'),
    "fps_reload_v4": ("verify_fps_reload_v4.gd", 300, 4172, r'FPS_RELOAD_DONE \{"checks":(\d+),"failed":(\d+)'),
    "fps_action_motion": ("verify_fps_action_motion.gd", 300, 14646, r'FPS_ACTION_MOTION_DONE \{"checks":(\d+),"failed":(\d+)'),
    "fps_motion_clock": ("verify_fps_motion_clock.gd", 90, 83, r'FPS_MOTION_CLOCK_DONE \{"checks":(\d+),"failed":(\d+)'),
    "fps_feel": ("verify_fps_feel.gd", 90, 200, r'FPS_FEEL_DONE \{"checks":(\d+),"failed":(\d+)'),
    "fps_gdq": ("verify_fps_gdq.gd", 90, 47, r"FPS_GDQ_DONE (\d+)/(\d+)"),
    "verify": ("verify.tscn", 900, 802, r"\[TEST\] 断言 (\d+) 项，失败 (\d+) 项"),
    "ops": ("verify_ops.tscn", 600, 230, r"\[OPS\] 断言 (\d+) 项，失败 (\d+) 项"),
    "ui": ("verify_ui.tscn", 90, 21, r"\[UI-TEST\] 通过 \d+ / 共 (\d+)，失败 (\d+)"),
    "graphics_settings": ("verify_graphics_settings.tscn", 90, 60, r"\[GRAPHICS-SETTINGS\] checks=(\d+) failed=(\d+)"),
    "graphics_maps": ("verify_graphics_maps.tscn", 1200, 240, r"\[GRAPHICS-MAPS\] checks=(\d+) failed=(\d+)"),
    "buddy": ("probe_buddy.tscn", 300, 72, r"\[PROBE\] 断言 (\d+) 项，失败 (\d+) 项"),
    "intimidation": ("probe_intimidation.tscn", 1050, 10, r"(?m)^断言 (\d+) 项，失败 (\d+) 项$"),
}
# These fixtures assert the preserved legacy villa's exact geometry, routes,
# counts and PLAYER_ENTRY API. Formal/runtime suites remain on the shipped map.
LEGACY_FIXTURE_SUITES = frozenset({"verify", "ops", "buddy", "intimidation"})

def villa_mode_for(name: str, requested: str = "auto") -> str:
    if requested not in {"auto", "legacy", "runtime"}:
        raise ValueError("Unknown villa mode: " + requested)
    return ("legacy" if name in LEGACY_FIXTURE_SUITES else "runtime") if requested == "auto" else requested

def compatibility_flags_for(name: str, requested: str = "auto") -> list[str]:
    """Only historical geometry fixtures select legacy maps; runtime stays shipped."""
    if villa_mode_for(name, requested) != "legacy":
        return []
    flags = ["--legacy-villa"]
    # verify explicitly inspects mall_builder.gd and its legacy door/nav counts.
    # Main's furnished mall adapter has a separate production-entry test suite.
    # 2026-10-25 三新图转正后老图旁路：北仓槽位重定向到 depot_reset，verify/ops
    # 仍要实跑老北仓几何（depot_builder），与商场同款口径。
    if name == "verify":
        flags.append("--legacy-mall")
    if name in ("verify", "ops"):
        flags.append("--legacy-depot")
    return flags

QUICK_SUITES = ["mission_launch", "launch_state", "program_guide", "ui"]
DEFAULT_SUITES = ["compile", "ui", "foundation", "mission_launch", "classroom_smoke",
                  "tv_station_smoke"]
AUDIT_CATEGORIES = ("doors", "threshold", "navfit", "islands", "anchors", "cover", "holes", "edges", "overlap", "swing")
ENGINE_ERROR = re.compile(r"SCRIPT ERROR|Parse Error|Compile Error|(?:^|\n)ERROR:")


def assess(name: str, code: int, text: str, timed_out: bool = False, expected_maps: list[int] | None = None, expected_categories: list[str] | None = None) -> dict:
    """Pure verdict function, independently unit tested. Never accept a partial green log."""
    spec = SPECS[name]
    matches = re.findall(spec[3], text)
    problems = []
    if timed_out:
        problems.append("timeout")
    if code != 0:
        problems.append(f"exit={code}")
    audit_text = text
    if name == "map_audit":
        # islands 类检查会主动探测 nav 断链区域，引擎对无路径查询固有打印
        # "not find the most reachable polygons"——这是被测行为本身，不算错误。
        audit_text = re.sub(
            r"(?m)^ERROR: It's not expect to not find the most reachable polygons\n",
            "", text)
    engine_errors = ENGINE_ERROR.findall(audit_text)
    warnings = len(re.findall(r"(?m)^WARNING:", text))
    if engine_errors:
        problems.append(f"engine_errors={len(engine_errors)}")
    if "[FAIL]" in text or " -> FAIL" in text:
        problems.append("failure_line")
    checks, failed = 0, 0
    extra = {}
    if name == "map_audit":
        extra["map_acceptance"] = "not_assessed"
        if len(matches) != 1:
            problems.append(f"completion_markers={len(matches)}")
        else:
            try:
                payload = json.loads(matches[0])
                expected = [0, 1, 2, 3] if expected_maps is None else expected_maps
                requested, completed = payload["requested_maps"], payload["completed_maps"]
                valid_maps = lambda rows: isinstance(rows, list) and all(type(x) is int for x in rows)
                if (not valid_maps(requested) or not valid_maps(completed)
                        or sorted(requested) != sorted(expected) or sorted(completed) != sorted(expected)):
                    problems.append("map_coverage_mismatch")
                else:
                    checks = len(completed)
                categories = list(AUDIT_CATEGORIES) if expected_categories is None else expected_categories
                completed_checks = payload["completed_checks"]
                if (sorted(payload["requested_categories"]) != sorted(categories)
                        or not isinstance(completed_checks, dict)
                        or any(sorted(completed_checks.get(str(mid), [])) != sorted(categories) for mid in expected)):
                    problems.append("category_coverage_mismatch")
                if type(payload["protocol"]) is not int or payload["protocol"] != 1 or payload["map_acceptance"] != "not_assessed":
                    problems.append("invalid_audit_protocol")
                fatal = payload["fatal_errors"]
                if not isinstance(fatal, list) or fatal:
                    problems.append("audit_fixture_failures")
                groups = payload["candidate_groups"]
                if not isinstance(groups, dict) or any(type(v) is not int or v < 0 for v in groups.values()):
                    problems.append("invalid_candidate_counts")
                else:
                    extra["candidate_summary_groups"] = sum(groups.values())
                queries, samples = payload["query_counts"], payload["samples"]
                if (not isinstance(queries, dict) or any(type(v) is not int or v < 0 for v in queries.values())
                        or not isinstance(samples, dict)):
                    problems.append("invalid_measurements")
                elif any(samples.get(f"{mid}:readiness", {}).get("ready") is not True for mid in expected):
                    problems.append("missing_readiness_evidence")
            except (ValueError, TypeError, KeyError, AttributeError):
                problems.append("invalid_audit_report")
    elif name == "compile":
        target_text = (ROOT / "tests/compile_probe.gd").read_text(encoding="utf-8")
        # Count each declared path, not just the total: a repeated or unrelated OK
        # line must never stand in for an uncompiled script. Fail closed if the
        # probe's literal-array format changes rather than dropping unknown rows.
        manifest = re.search(r"(?ms)^const TARGETS := \[\s*?\n(.*?)^\]", target_text)
        expected = []
        if manifest:
            for row in manifest[1].splitlines():
                if not row.strip() or row.lstrip().startswith("#"):
                    continue
                path = re.fullmatch(r'\s*"(res://[^"\r\n]+)"\s*,?\s*(?:#.*)?', row)
                if not path:
                    problems.append("invalid_compile_manifest")
                    break
                expected.append(path[1])
        if not expected or len(set(expected)) != len(expected):
            problems.append("empty_or_duplicate_compile_targets")
        actual = Counter(matches)
        checks = len(matches)
        missing = sorted(set(expected) - actual.keys())
        unexpected = sorted(actual.keys() - set(expected))
        repeated = sorted(name for name, count in actual.items() if count > 1)
        if missing or unexpected or repeated:
            problems.append("compile_coverage_mismatch")
            extra.update(compile_missing=missing, compile_unexpected=unexpected,
                         compile_repeated=repeated)
    elif len(matches) != 1:
        problems.append(f"completion_markers={len(matches)}")
    else:
        checks, failed = map(int, matches[0])
        if failed:
            problems.append(f"assertions_failed={failed}")
        if checks < spec[2]:
            problems.append(f"checks={checks}/minimum={spec[2]}")
    if name == "level_sample":
        coverage = re.findall(r"(?m)^\[LEVEL-SAMPLE-COVERAGE\] (\[[^\n]*\])$", text)
        expected_routes = sorted(f"route.{route}.{direction}" for route in ("door", "stair", "full") for direction in ("forward", "reverse"))
        try:
            executed = json.loads(coverage[0]) if len(coverage) == 1 else None
            if not isinstance(executed, list) or not all(isinstance(x, str) for x in executed) or sorted(executed) != expected_routes:
                problems.append("traversal_coverage_mismatch")
            else:
                extra["physical_traversals_executed"] = len(executed)
        except (ValueError, TypeError):
            problems.append("invalid_traversal_coverage")
        expected_ai_routes = sorted(f"{route}.{side}" for route in expected_routes for side in ("left", "right"))
        ai_coverage = re.findall(r"(?m)^\[LEVEL-SAMPLE-AI-COVERAGE\] (\[[^\n]*\])$", text)
        try:
            ai_routes = json.loads(ai_coverage[0]) if len(ai_coverage) == 1 else None
            if not isinstance(ai_routes, list) or not all(isinstance(x, str) for x in ai_routes) or sorted(ai_routes) != expected_ai_routes:
                problems.append("ai_traversal_coverage_mismatch")
            else:
                extra["ai_motor_traversals_executed"] = len(ai_routes)
        except (ValueError, TypeError):
            problems.append("invalid_ai_traversal_coverage")
    if name == "villa_art":
        wanted = sorted(f"route.{route}.{direction}" for route in
                        ("entry", "living_dining", "table_flank", "gallery", "stair", "full")
                        for direction in ("forward", "reverse"))
        for marker, expected, label in [
            ("VILLA-PLAYER-COVERAGE", wanted, "physical_traversals_executed"),
            ("VILLA-AI-COVERAGE", sorted(f"{r}.{side}" for r in wanted for side in ("left", "right")), "ai_motor_traversals_executed")]:
            lines = re.findall(r"(?m)^\[" + marker + r"\] (\[[^\n]*\])$", text)
            try:
                values = json.loads(lines[0]) if len(lines) == 1 else None
                if not isinstance(values, list) or not all(isinstance(v, str) for v in values) or sorted(values) != expected:
                    problems.append(marker.lower() + "_mismatch")
                else:
                    extra[label] = len(values)
            except (ValueError, TypeError):
                problems.append(marker.lower() + "_invalid")
    return dict(suite=name, passed=not problems, checks=checks, failed=failed,
                exit_code=code, engine_errors=len(engine_errors), warnings=warnings, problems=problems, **extra)


def execute(name: str, args: list[str], budget: int, godot: str, output: Path, expected_maps: list[int] | None = None, expected_categories: list[str] | None = None) -> dict:
    log = output / f"{name}.log"
    env = os.environ.copy()
    env.update(GODOT_SILENCE_ROOT_WARNING="1", XDG_DATA_HOME=str(output / "user" / name))
    # Windows 隔离：user:// 走 %APPDATA%\Godot\...，XGD_DATA_HOME 在这台机器上是
    # 摆设 —— 2026-10-25 实测测试套件（d3_attachments 的 save_settings）把
    # 解锁状态写进了制作人真实存档，verify 加载后才红。Linux 口径的隔离假设
    # 在 Windows 必须补上 APPDATA 重定向，否则测试读写全是真实用户档。
    if os.name == "nt":
        env["APPDATA"] = str(output / "user" / name / "appdata")
    command = [godot, "--headless", "--path", str(ROOT), *args]
    start = time.monotonic()
    timed_out = False
    with log.open("wb") as stream:
        try:
            code = subprocess.run(command, stdout=stream, stderr=subprocess.STDOUT,
                                  timeout=budget, env=env).returncode
        except subprocess.TimeoutExpired:
            code, timed_out = 124, True
    raw = log.read_bytes()
    # Windows 下 Godot stdout 经 CRT 文本模式是 CRLF：带 $ 行尾锚的完成标记
    # 正则会全部失配（\r 挡在 \n 前）。统一归一化，LF 环境是 no-op。
    text = re.sub(r"\x1b\[[0-9;]*m", "", raw.decode("utf-8", errors="replace")).replace("\r\n", "\n")
    if name == "import":
        errors = len(ENGINE_ERROR.findall(text))
        result = dict(suite=name, passed=code == 0 and not timed_out and errors == 0,
                      exit_code=code, engine_errors=errors, warnings=len(re.findall(r"(?m)^WARNING:", text)), timeout=timed_out)
    else:
        result = assess(name, code, text, timed_out, expected_maps, expected_categories)
        if name == "map_audit":
            matches = re.findall(SPECS[name][3], text)
            if len(matches) == 1:
                try:
                    (output / "map-audit-findings.json").write_text(
                        json.dumps(json.loads(matches[0]), ensure_ascii=False, indent=2), encoding="utf-8")
                except (ValueError, TypeError):
                    pass  # The assessment above already rejects an invalid protocol payload.
    result.update(seconds=round(time.monotonic() - start, 2), log=log.name,
                  sha256=hashlib.sha256(raw).hexdigest())
    print(json.dumps(result, ensure_ascii=False), flush=True)
    return result



def duplicate_global_classes(root: Path) -> dict[str, list[str]]:
    """Mirror Godot's ignored-directory boundary before any engine process runs."""
    classes: dict[str, list[str]] = {}
    for directory, children, files in os.walk(root):
        children[:] = sorted(d for d in children if not d.startswith("."))
        if ".gdignore" in files:
            children[:] = []
            continue
        for filename in sorted(files):
            if not filename.endswith(".gd"):
                continue
            path = Path(directory) / filename
            text = path.read_text(encoding="utf-8-sig")
            for name in re.findall(r"(?m)^\s*class_name\s+([A-Za-z_][A-Za-z_0-9]*)\b", text):
                classes.setdefault(name, []).append(path.relative_to(root).as_posix())
    return {name: sorted(paths) for name, paths in sorted(classes.items()) if len(paths) > 1}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    selection = parser.add_mutually_exclusive_group()
    selection.add_argument("--quick", action="store_true", help="只验菜单、开局、成绩和节目单，不建完整地图")
    selection.add_argument("--suites", nargs="+", choices=SPECS, default=DEFAULT_SUITES)
    selection.add_argument("--all", action="store_true", help="跑除 map_audit 外的全部套件（发布前用）")
    parser.add_argument("--output", type=Path)
    # 图表已增至 6 张（2026-11-03 电视台 id=5 入列）：审计范围跟到 6；
    # 默认集仍是 0..4 —— map_audit 只在显式点名时跑，电视台单独点名 --audit-maps 5。
    parser.add_argument("--audit-maps", nargs="+", type=int, choices=range(6), default=[0, 1, 2, 3, 4])
    parser.add_argument("--audit-only", nargs="+", choices=AUDIT_CATEGORIES)
    parser.add_argument("--trace-audit-paths", action="store_true")
    parser.add_argument("--legacy-villa", action="store_true", help="Compatibility alias for --villa-mode legacy")
    parser.add_argument("--villa-mode", choices=["auto", "legacy", "runtime"], default="auto",
                        help="Default auto: geometry-specific fixtures use legacy; formal/runtime gates use the shipped map")
    parser.add_argument("--no-import", action="store_true", help="Only after a successful import")
    args = parser.parse_args()
    if args.quick:
        args.suites = QUICK_SUITES
    elif args.all:
        args.suites = [name for name in SPECS if name != "map_audit"]
    duplicates = duplicate_global_classes(ROOT)
    if duplicates:
        parser.error("Duplicate imported class_name declarations: " + json.dumps(duplicates, ensure_ascii=False))
    godot = shutil.which(args.godot)
    if not godot:
        parser.error("Godot executable not found; use --godot or GODOT")
    version = subprocess.check_output([godot, "--version"], text=True, encoding="utf-8", timeout=15).strip()
    if not version.startswith("4.7.2.stable"):
        parser.error(f"Expected Godot 4.7.2 stable; got {version}")
    output = (args.output or Path(tempfile.mkdtemp(prefix="cqb-regression-"))).resolve()
    if output.is_relative_to(ROOT):
        parser.error("--output must be outside the project (logs/saves are not source)")
    output.mkdir(parents=True, exist_ok=True)
    report = dict(engine=version, project=str(ROOT), villa_mode="legacy" if args.legacy_villa else args.villa_mode, suites=[])
    def record(result: dict) -> None:
        report["suites"].append(result)
        (output / "summary.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    if not args.no_import:
        result = execute("import", ["--editor", "--import", "--quit"], 180, godot, output)
        record(result)
        if not result["passed"]:
            return 1
    for name in args.suites:
        target, budget, _, _ = SPECS[name]
        switches = ["--script"] if target.endswith(".gd") else []
        suite_args = [*switches, f"res://tests/{target}"]
        if name in {"verify", "loading_gate", "interface_motion", "backdrop_rest", "steady_fixtures",
                    "mall_loading_exit", "mall_production_entry", "mall_scene_transition"}:
            # verify 也按 60 Hz 数帧（例如 240 帧听声窗口），同时用模拟秒限制整局。
            # 固定步长让低帧率机器上的操作、场景切换和超时计时使用同一时钟。
            suite_args = ["--fixed-fps", "60", *suite_args]
        if name == "mall_production_entry":
            suite_args += ["--", "--mall"]
        expected_maps = None
        if name == "map_audit":
            expected_maps = list(dict.fromkeys(args.audit_maps))
            suite_args += ["--", "--maps=" + ",".join(map(str, expected_maps))]
            if args.audit_only:
                suite_args.append("--only=" + ",".join(args.audit_only))
            if args.trace_audit_paths:
                suite_args.append("--trace-paths")
        mode = villa_mode_for(name, "legacy" if args.legacy_villa else args.villa_mode)
        if mode == "legacy":
            if "--" not in suite_args:suite_args.append("--")
            suite_args.extend(compatibility_flags_for(name, mode))
        result = execute(name, suite_args, budget, godot, output, expected_maps,
                         list(dict.fromkeys(args.audit_only)) if args.audit_only else None)
        result["villa_mode"] = mode
        result["mall_mode"] = "legacy" if "--legacy-mall" in suite_args else "runtime"
        record(result)
        if name == "compile" and not result["passed"]:
            break  # Dependent scenes cannot be meaningful and may hang on a parse error.
    print("PASS" if all(r["passed"] for r in report["suites"]) else "FAIL", str(output))
    return int(any(not r["passed"] for r in report["suites"]))


if __name__ == "__main__":
    sys.exit(main())
