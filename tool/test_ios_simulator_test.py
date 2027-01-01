import io
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from ios_simulator_test import run

WAIT = "Waiting for VM Service port to be available..."
LINK = "VM Service URL on device: http://127.0.0.1:1/"


class RunTest(unittest.TestCase):
    def play(self, *attempts, patience=1):
        """Runs a fake tool whose n-th launch executes the n-th script."""
        with TemporaryDirectory() as folder:
            counter = Path(folder, "count")
            script = (
                "import sys, time, pathlib\n"
                "say = lambda line: print(line, flush=True)\n"
                f"path = pathlib.Path({str(counter)!r})\n"
                "turn = int(path.read_text()) if path.exists() else 0\n"
                "path.write_text(str(turn + 1))\n"
                f"exec({list(attempts)!r}[turn])\n"
            )
            output, hangs = io.StringIO(), []
            code = run(
                [sys.executable, "-c", script],
                patience=patience,
                attempts=3,
                on_hang=lambda: hangs.append(1),
                output=output,
            )
            return code, int(counter.read_text()), len(hangs), output.getvalue()

    def test_a_connected_run_is_reported_once(self):
        code, launches, hangs, output = self.play(
            f"say({WAIT!r}); say({LINK!r}); time.sleep(1.5); say('All tests passed!')"
        )
        self.assertEqual((code, launches, hangs), (0, 1, 0))
        self.assertIn("All tests passed!", output)

    def test_a_launch_that_never_connects_is_tried_again(self):
        code, launches, hangs, _ = self.play(
            f"say({WAIT!r}); time.sleep(60)",
            f"say({WAIT!r}); say({LINK!r}); say('All tests passed!')",
        )
        self.assertEqual((code, launches, hangs), (0, 2, 1))

    def test_a_failing_test_is_never_tried_again(self):
        code, launches, hangs, _ = self.play(
            f"say({WAIT!r}); say({LINK!r}); say('Some tests failed.'); sys.exit(1)"
        )
        self.assertEqual((code, launches, hangs), (1, 1, 0))

    def test_a_failed_build_is_never_tried_again(self):
        code, launches, hangs, _ = self.play("say('Error: build'); sys.exit(65)")
        self.assertEqual((code, launches, hangs), (65, 1, 0))

    def test_three_silent_launches_fail(self):
        code, launches, hangs, _ = self.play(
            *[f"say({WAIT!r}); time.sleep(60)"] * 3
        )
        self.assertNotEqual(code, 0)
        self.assertEqual((launches, hangs), (3, 3))


if __name__ == "__main__":
    unittest.main()
