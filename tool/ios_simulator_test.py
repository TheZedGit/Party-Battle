"""Runs an integration test on an iPhone simulator, without waiting forever.

Flutter learns where the app listens from one line in the simulator log and has
no time limit. When that line is lost, no test ever starts. Only such a launch
is stopped and tried again. A failed build or test keeps its own result.

ios_simulator_test.py DEVICE TEST_FILE
"""

import os
import queue
import signal
import subprocess
import sys
import threading
import time

WAITING = "Waiting for VM Service port"
CONNECTED = "VM Service URL on device"
APP = "gr.partybattle.app"


def _stop(process):
    """Ends the tool and everything it started, such as its log readers."""
    try:
        if os.name == "posix":
            os.killpg(process.pid, signal.SIGKILL)
        else:
            process.kill()
    except ProcessLookupError:
        pass
    process.wait()


def _launch(command, patience, output):
    """Returns the exit code, or None when the app was never reached."""
    process = subprocess.Popen(
        command,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        encoding="utf-8",
        errors="replace",
        start_new_session=os.name == "posix",
    )
    lines = queue.Queue()

    def read():
        for line in process.stdout:
            lines.put(line)
        lines.put(None)

    threading.Thread(target=read, daemon=True).start()
    deadline = None
    while True:
        try:
            left = None if deadline is None else max(0, deadline - time.monotonic())
            line = lines.get(timeout=left)
        except queue.Empty:
            _stop(process)
            return None
        if line is None:
            return process.wait()
        output.write(line)
        output.flush()
        if WAITING in line:
            deadline = time.monotonic() + patience
        elif CONNECTED in line:
            deadline = None


def run(command, *, patience, attempts, on_hang, output):
    for attempt in range(1, attempts + 1):
        code = _launch(command, patience, output)
        if code is not None:
            return code
        output.write(
            f"Lost connection: launch {attempt} of {attempts} was not reached "
            f"within {patience} s and no test started.\n"
        )
        output.flush()
        on_hang()
    return 1


def main():
    device, test = sys.argv[1:]

    def report():
        # Tells a lost log line from an app that never started.
        for command in (
            ["log", "show", "--last", "5m", "--style", "compact", "--predicate",
             'eventMessage CONTAINS "Dart VM service is listening"'],
            ["launchctl", "list"],
        ):
            try:
                found = subprocess.run(
                    ["xcrun", "simctl", "spawn", device, *command],
                    capture_output=True, text=True, timeout=60,
                ).stdout
            except subprocess.TimeoutExpired:
                found = ""
            wanted = [
                line for line in found.splitlines()
                if APP in line or "is listening on" in line
            ]
            for line in wanted[-5:] or ["nothing found"]:
                print(f"Lost connection, {command[0]}: {line[:300]}", flush=True)
        try:
            subprocess.run(["xcrun", "simctl", "terminate", device, APP], timeout=60)
        except subprocess.TimeoutExpired:
            pass

    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    sys.exit(
        run(
            ["flutter", "test", "-d", device, test, "--reporter", "expanded", "-v"],
            patience=120,
            attempts=3,
            on_hang=report,
            output=sys.stdout,
        )
    )


if __name__ == "__main__":
    main()
