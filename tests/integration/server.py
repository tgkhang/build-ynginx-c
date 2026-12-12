"""Starts the real ynginx program for integration tests.

    with Server() as s:
        with s.connect() as c:          # a plain TCP socket: you control every byte
            c.sendall(b"GET / HTTP/1.0\\r\\n\\r\\n")
            print(read_all(c))

Until step 6 the server is started with `--port N`. In step 6, change `_arguments`
to write a config file and pass `-c FILE` instead; the tests themselves stay the same.
"""

import os
import signal
import socket
import subprocess
import time

BIN = os.environ.get("YNGINX_BIN", "build/debug/ynginx")


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def read_all(sock):
    """Read until the server closes the connection."""
    data = b""
    while chunk := sock.recv(65536):
        data += chunk
    return data


class Server:
    def __init__(self, *extra_arguments):
        self.port = free_port()
        self.extra_arguments = extra_arguments
        self.process = None

    def _arguments(self):
        return ["--port", str(self.port), *self.extra_arguments]

    def __enter__(self):
        # a new session, so that workers (step 8) can be stopped together with the master
        self.process = subprocess.Popen([BIN, *self._arguments()], start_new_session=True)
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            if self.process.poll() is not None:
                raise RuntimeError(f"ynginx exited at startup with code {self.process.returncode}")
            try:
                # This connection sends nothing: the server must survive that (AC-1.3).
                self.connect().close()
                return self
            except ConnectionRefusedError:
                time.sleep(0.02)
        self._stop()
        raise RuntimeError("ynginx did not open its port within 5 seconds")

    def __exit__(self, exc_type, exc, traceback):
        code = self.process.poll()
        self._stop()
        # Don't hide the test's own failure behind this one.
        if code is not None and exc_type is None:
            raise AssertionError(f"ynginx stopped during the test with code {code}")

    def _stop(self):
        try:
            os.killpg(self.process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        self.process.wait()

    def connect(self, timeout=5):
        return socket.create_connection(("127.0.0.1", self.port), timeout=timeout)
