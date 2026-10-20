import unittest
from run_character_pickup import real_toss_completed
class CompletionLineTests(unittest.TestCase):
    def test_success_followed_by_counted_warning(self):
        self.assertTrue(real_toss_completed('[PICKUP-PREVIEW] complete state=3 reason=\nWARNING: 2 ObjectDB instances were leaked at exit\n'))
    def test_plain_success(self):
        self.assertTrue(real_toss_completed('[PICKUP-PREVIEW] complete state=3 reason=\n'))
    def test_abort_is_not_completion(self):
        self.assertFalse(real_toss_completed('[PICKUP-PREVIEW] complete state=3 reason=blocked\n'))
    def test_wrong_state(self):
        self.assertFalse(real_toss_completed('[PICKUP-PREVIEW] complete state=5 reason=\n'))
    def test_missing_or_nonexact_line(self):
        self.assertFalse(real_toss_completed('incomplete\n'))
        self.assertFalse(real_toss_completed('prefix [PICKUP-PREVIEW] complete state=3 reason=\n'))
if __name__=='__main__':unittest.main()
