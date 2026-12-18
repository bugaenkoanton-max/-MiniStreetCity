"""Bound simulator clients without forwarding their output to the smoke log."""
import json
import os
import re
import signal
import subprocess
import sys
import time


def run(seconds, command):
    # The external GitHub wrapper owns its process group. Codemagic has no wrapper.
    own = not os.environ.get("MSC_SIM_DEVICE_STATE")
    stream = subprocess.DEVNULL if command[0] == "xcodebuild" else subprocess.PIPE
    child = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=stream, stderr=stream,
                             start_new_session=own)
    try:
        out, err = child.communicate(timeout=seconds)
    except subprocess.TimeoutExpired:
        # A descendant may still hold the pipes after the client exits.
        try:
            if own:
                os.killpg(child.pid, signal.SIGKILL)
            else:
                child.kill()
        except ProcessLookupError:
            pass
        try:
            child.wait(timeout=0.5)
        except subprocess.TimeoutExpired:
            pass
        sys.exit(124)
    return child.returncode, out or b"", err or b""


def ready(seconds, device, runtime, bundle):
    # bootstatus and Settings registration need not become visible together.
    deadline = time.monotonic() + seconds

    def query(*args):
        left = deadline - time.monotonic()
        if left <= 0:
            sys.exit(124)
        status, out, _ = run(left, ["xcrun", "simctl", *args])
        return b"" if status else out.strip()

    while True:
        registered = False
        inventory = query("list", "devices", "--json")
        if inventory:
            devices = json.loads(inventory)["devices"].get(runtime, [])
            if any(d.get("udid") == device and d.get("state") == "Booted"
                   and d.get("isAvailable") is True for d in devices):
                registered = True
                path = query("get_app_container", device, bundle, "app")
                if re.fullmatch(rb"/[^\r\n]+\.app/?", path):
                    return
        left = deadline - time.monotonic()
        # Reserve half a second for the next query after the polling delay.
        if left <= 1:
            sys.exit(1 if registered else 2)
        time.sleep(0.5)


def launch(seconds, device, bundle, previous="", pid_file=None):
    flags = []
    if previous:
        status, out, err = run(5, ["xcrun", "simctl", "help", "launch"])
        if status or not re.search(rb"(?<![\w-])--terminate-running-process(?![\w-])", out + err):
            sys.exit(3)
        flags.append("--terminate-running-process")
    status, out, err = run(seconds, ["xcrun", "simctl", "launch", *flags, device, bundle])
    if pid_file:
        sys.stdout.buffer.write(out + err)
    if status:
        sys.exit(1)
    match = re.fullmatch(re.escape(bundle.encode()) + rb": ([1-9][0-9]{0,9})", out.strip())
    if not match or match[1] == previous.encode():
        sys.exit(4)
    if pid_file:
        with open(pid_file, "wb") as file:
            file.write(match[1])


seconds, task, *args = sys.argv[1:]
if task == "ready":
    ready(float(seconds), *args)
elif task == "launch":
    launch(float(seconds), *args)
else:
    status, out, err = run(float(seconds), [task, *args])
    sys.stdout.buffer.write(out)
    sys.stderr.buffer.write(err)
    sys.exit(status)
