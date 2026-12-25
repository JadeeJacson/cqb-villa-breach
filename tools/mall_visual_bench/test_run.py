"""Offline output contract; synthetic inputs are never benchmark measurements."""
from __future__ import annotations

import copy
import struct
import sys
from pathlib import Path
import tempfile
import unittest
import zlib

import run


def tiny_png(path: Path, width: int, height: int) -> None:
    def chunk(kind: bytes, data: bytes) -> bytes:
        payload = kind + data
        return struct.pack(">I", len(data)) + payload + struct.pack(">I", zlib.crc32(payload))
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    data = zlib.compress((b"\x00" + b"\x80\x60\x40" * width) * height)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", data) + chunk(b"IEND", b""))


class OutputContract(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.folder = Path(self.tmp.name)
        self.user = self.folder / "isolated"
        self.user.mkdir()
        self.size = (16, 9)
        self.report = {
            "schema":"mall-visual-bench-v1","arm":"m2","version":"4.7.2-stable (official)",
            "version_hash":"test-only","renderer":"forward_plus","adapter":"Test adapter",
            "vendor":"Test vendor","resolution":list(self.size),"viewport_scale":1.0,
            "engine_max_fps":0,"vsync":0,"user_dir":str(self.user / "Godot"),
            "visual_profile":"mall-pbr-v1","foliage_profile":"legacy-spheres","greenery":{},"lights":{"omni":41,"spot":7},"fittings":{"rooms":7},
            "columns":list(run.COLUMNS),"gpu_frame_ms":None,"warmup_s":2.0,"sample_s":5.0,
            "settings":{"vsync":0,"max_fps":5},"views":[]
        }
        for name in run.VIEWS:
            image = name.replace(".", "_") + ".png"
            tiny_png(self.folder/image,*self.size)
            self.report["views"].append({"id":name,"eye":[0,1.65,0],"target":[1,1.9,0],
              "screenshot":image,"elapsed_s":5.0,"frames":[[100,4,2,150,2000,40] for _ in range(50)]})

    def validate(self, report=None):
        run.validate_result(self.report if report is None else report,"m2",self.folder,self.user,self.size,2,5)

    def test_correct_report_and_metrics(self):
        self.validate()
        summary = run.summarize(self.report)
        self.assertEqual(len(summary),3)
        self.assertEqual(summary[0]["wall_p99_ms"],100)
        self.assertEqual(summary[0]["mean_fps"],10)
        self.assertIsNone(summary[0]["gpu_frame_ms"])

    def test_percentile_interpolates_sorted_input(self):
        self.assertEqual(run.percentile([40,10,30,20],.5),25)
        self.assertAlmostEqual(run.percentile([40,10,30,20],.95),38.5)
        self.assertAlmostEqual(run.percentile([40,10,30,20],.99),39.7)
        with self.assertRaises(ValueError):
            run.percentile([], .5)

    def test_reject_wrong_arm_renderer_cap_or_resolution(self):
        for field,value in [("arm","m1"),("renderer","gl_compatibility"),("engine_max_fps",60),("vsync",1),
                            ("resolution",[99,99]),("adapter","llvmpipe"),("gpu_frame_ms",4)]:
            with self.subTest(field=field):
                bad = copy.deepcopy(self.report)
                bad[field] = value
                with self.assertRaises(ValueError):
                    self.validate(bad)

    def test_reject_unisolated_user_dir(self):
        self.report["user_dir"] = str(self.folder / "real")
        with self.assertRaises(ValueError):
            self.validate()

    def test_reject_wrong_runtime_profile(self):
        self.report["lights"]["spot"] = 0
        with self.assertRaises(ValueError):
            self.validate()

    def test_reject_missing_view(self):
        self.report["views"].pop()
        with self.assertRaises(ValueError):
            self.validate()

    def test_reject_empty_renderer_counters(self):
        for row in self.report["views"][0]["frames"]:
            row[3] = row[5] = 0
        with self.assertRaises(ValueError):
            self.validate()

    def test_reject_invalid_frame_or_duration(self):
        for value in (float("nan"), 0, -1):
            with self.subTest(value=value):
                bad = copy.deepcopy(self.report)
                bad["views"][0]["frames"][0][0] = value
                with self.assertRaises(ValueError):
                    self.validate(bad)
        self.report["views"][0]["elapsed_s"] = 5.5
        with self.assertRaises(ValueError):
            self.validate()

    def test_reject_truncated_png(self):
        (self.folder/self.report["views"][0]["screenshot"]).write_bytes(b"\x89PNG\r\n\x1a\n")
        with self.assertRaises(ValueError):
            self.validate()

    def test_reject_different_hardware_camera_settings(self):
        for field,value in [("adapter","Different adapter"),("settings",{"vsync":1}),("resolution",[8,8])]:
            bad=copy.deepcopy(self.report)
            bad[field]=value
            with self.assertRaises(ValueError):
                run.compare_context(self.report,bad)
        bad=copy.deepcopy(self.report)
        bad["views"][1]["eye"]=[1,2,3]
        with self.assertRaises(ValueError):
            run.compare_context(self.report,bad)

    def test_zero_exit_with_engine_error_is_rejected(self):
        log = self.folder / "engine.log"
        with self.assertRaises(ValueError):
            run.run_logged([sys.executable, "-c", "print('SCRIPT ERROR: fixture error')"],
                           run.child_env(self.user), log, 10)
        self.assertIn("SCRIPT ERROR", log.read_text(encoding="utf-8"))

    def test_m4_candidate_identified_separately(self):
        report = copy.deepcopy(self.report)
        report["arm"] = "m4"
        report["visual_profile"] = "mall-pbr-v2"
        run.validate_result(report, "m4", self.folder, self.user, self.size, 2, 5)
        report["visual_profile"] = "mall-pbr-v1"
        with self.assertRaises(ValueError):
            run.validate_result(report, "m4", self.folder, self.user, self.size, 2, 5)

    def test_m5_rooted_foliage_is_distinct(self):
        report=copy.deepcopy(self.report)
        report.update(arm="m5",visual_profile="mall-pbr-v2",foliage_profile="mall-rooted-foliage-v1",greenery={"pots":20})
        run.validate_result(report,"m5",self.folder,self.user,self.size,2,5)
        report["greenery"]={}
        with self.assertRaises(ValueError):
            run.validate_result(report,"m5",self.folder,self.user,self.size,2,5)

    def test_m6_commercial_faces_are_distinct(self):
        report=copy.deepcopy(self.report)
        report.update(arm="m6",visual_profile="mall-pbr-v2",foliage_profile="mall-rooted-foliage-v1",greenery={"pots":24},commercial_walls={"profile":"mall-commercial-walls-v1","walls":60})
        run.validate_result(report,"m6",self.folder,self.user,self.size,2,5)
        report["commercial_walls"]={}
        with self.assertRaises(ValueError):
            run.validate_result(report,"m6",self.folder,self.user,self.size,2,5)

    def test_m7_batch_profile_is_distinct(self):
        report=copy.deepcopy(self.report)
        report.update(arm="m7",visual_profile="mall-pbr-v2",foliage_profile="mall-rooted-foliage-v1",greenery={"pots":24},commercial_walls={"profile":"mall-commercial-walls-v1","walls":60},unit_box_batches={"profile":"mall-unit-box-batches-v1","exact_size_groups":529,"groups":314,"unit_instances":1758})
        run.validate_result(report,"m7",self.folder,self.user,self.size,2,5)
        report["arm"]="m6"
        with self.assertRaises(ValueError):
            run.validate_result(report,"m6",self.folder,self.user,self.size,2,5)
        report["arm"]="m7"
        report["unit_box_batches"]["groups"]=529
        with self.assertRaises(ValueError):
            run.validate_result(report,"m7",self.folder,self.user,self.size,2,5)

    def test_profile_env_does_not_inherit_conflicting_switches(self):
        for arm,legacy,m1,finish,foliage,wall in [("legacy","1","0","0","0","0"),("m1","0","1","0","0","0"),("m2","0","0","0","0","0"),("m4","0","0","1","0","0"),("m5","0","0","1","1","0"),("m6","0","0","1","1","1"),("m7","0","0","1","1","1")]:
            env=run.child_env(self.user,arm)
            self.assertEqual(env["CQB_MALL_LEGACY_LOOK"],legacy)
            self.assertEqual(env["CQB_MALL_M1_LIGHTING"],m1)
            self.assertEqual(env["CQB_MALL_FINISH_V2"],finish)
            self.assertEqual(env["CQB_MALL_ROOTED_FOLIAGE"],foliage)
            self.assertEqual(env["CQB_MALL_COMMERCIAL_WALLS"],wall)
            self.assertEqual(env["CQB_MALL_UNIT_BOX_BATCHES"],"1" if arm=="m7" else "0")
            self.assertTrue(Path(env["APPDATA"]).is_relative_to(self.user))
            self.assertTrue(Path(env["XDG_DATA_HOME"]).is_relative_to(self.user))


if __name__ == "__main__":
    unittest.main()
