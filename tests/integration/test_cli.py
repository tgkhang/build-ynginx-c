import subprocess
import unittest

from server import BIN


class CommandLine(unittest.TestCase):
    def test_prints_version(self):
        result = subprocess.run([BIN, "-v"], capture_output=True, text=True, timeout=5)
        self.assertEqual(result.returncode, 0)
        self.assertIn("ynginx/", result.stderr)


if __name__ == "__main__":
    unittest.main()
