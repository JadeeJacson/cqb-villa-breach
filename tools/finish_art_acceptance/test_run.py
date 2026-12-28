"""Synthetic validation fixtures, not measurements."""
import copy
from pathlib import Path
import unittest
from run import COLUMNS, HASH, compare_context, summarize, validate

def timing_fixture():
    return dict(schema="finish-art-acceptance-v1", mode="timing", quality="high",
                version_hash=HASH, renderer="forward_plus", texture_reuse=False,
                palette="sage", triangles=19152, mesh_groups=19, resolution=[1280,720],
                requested_warmup_s=2, requested_sample_s=1, hardware_candidate=True,
                display="windows", adapter_type=2, adapter="synthetic hardware placeholder",
                vendor="synthetic", api="synthetic", viewport_scale=1, vsync=0, max_fps=0,
                status="native_timing", screenshot=None, columns=COLUMNS,
                rows=[[50,2,1,20,100] for _ in range(20)], elapsed_s=1)

class Validation(unittest.TestCase):
    def validate_timing(self, report):
        validate(report,"timing","high",1280,720,2,1,Path("."))
    def test_synthetic_shape(self):
        self.validate_timing(timing_fixture())
    def test_headless_rejected(self):
        report=timing_fixture();report["display"]="headless"
        with self.assertRaises(ValueError):self.validate_timing(report)
    def test_software_adapter_rejected(self):
        report=timing_fixture();report["adapter"]="llvmpipe"
        with self.assertRaises(ValueError):self.validate_timing(report)
    def test_wrong_profile_rejected(self):
        report=timing_fixture();report["texture_reuse"]=True
        with self.assertRaises(ValueError):self.validate_timing(report)
    def test_wrong_version_rejected(self):
        report=timing_fixture();report["version_hash"]="other"
        with self.assertRaises(ValueError):self.validate_timing(report)
    def test_no_frame_capture_during_timing(self):
        report=timing_fixture();report["screenshot"]="result.png"
        with self.assertRaises(ValueError):self.validate_timing(report)
    def test_missing_gpu_no_percentile(self):
        report=timing_fixture();report["rows"][0][1]=None
        self.validate_timing(report)
        out=summarize(report,"fixture")
        self.assertEqual(out["viewport_gpu_ms_valid_samples"],19)
        self.assertIsNone(out["viewport_gpu_ms_p95"])
        self.assertEqual(out["wall_ms_p95"],50)
    def test_zero_gpu_rejected(self):
        report=timing_fixture();report["rows"][0][1]=0
        with self.assertRaises(ValueError):self.validate_timing(report)
    def test_duration_mismatch(self):
        report=timing_fixture();report["elapsed_s"]=2
        with self.assertRaises(ValueError):self.validate_timing(report)
    def test_disparate_context(self):
        a=timing_fixture();b=copy.deepcopy(a);b["camera_size"]=4.39
        with self.assertRaises(ValueError):compare_context(a,b)
    def test_smoke_no_claim(self):
        report=timing_fixture();report.update(mode="smoke",display="headless",hardware_candidate=False,
            rows=[],screenshot=None,gpu_viewport_ms=None,wall_frame_ms=None,status="load_only_no_native_metrics")
        validate(report,"smoke","high",1280,720,2,1,Path("."))
        report["gpu_viewport_ms"]=0
        with self.assertRaises(ValueError):validate(report,"smoke","high",1280,720,2,1,Path("."))

if __name__=="__main__":unittest.main()
