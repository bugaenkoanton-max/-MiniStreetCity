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


def walking_stack(seconds, device, pid):
    # Only the simulator app we launched. Never forward or save the sample.
    if not re.fullmatch(r"[1-9][0-9]{0,9}", pid):
        return
    status, path, _ = run(1, ["/bin/ps", "-ww", "-p", pid, "-o", "comm="])
    prefix = b"/CoreSimulator/Devices/" + device.encode() + b"/data/Containers/Bundle/Application/"
    if status or not re.search(re.escape(prefix) + rb"[^/]+/MiniStreetCity\.app/MiniStreetCity$", path.strip()):
        return
    status, data, _ = run(seconds, ["/usr/bin/sample", pid, "1", "10", "-file", "/dev/stdout"])
    graph = data.partition(b"Call graph:")[2]
    main = re.search(rb"(?m)^\s*(\d+)\s+Thread_[^\n]*[ \t]com\.apple\.main-thread(?=\s|$)", graph)
    if status or not main or not int(main[1]):
        return
    # Stop at the next thread or summary. Require a frame in >=80% of main samples.
    body = re.split(rb"(?m)^\s*\d+\s+Thread_|^[A-Za-z]", graph[main.end():].partition(b"\n")[2], 1)[0]
    frames = b"\n".join(frame for count, frame in re.findall(rb"(?m)^[ +!:|]*([0-9]+) +(.+)", body)
                        if 5 * int(count) >= 4 * int(main[1]))
    kinds = {
        "drawable": rb"nextDrawable|next_drawable",
        "command-wait": rb"waitUntilCompleted|waitUntilScheduled",
        "metal": rb"Metal|IOGPU|AGX|IOAccel",
        "commit": rb"CA::Transaction::commit",
        "reality": rb"RealityKit|RealityFoundation|RealityRenderer|CoreRE\b",
        "animation": rb"Animation|Animator",
        "sync": rb"semaphore_wait|__psynch_|ulock_wait|_dispatch_sync|unfair_lock",
    }
    print(" ".join(key for key, pattern in kinds.items() if re.search(pattern, frames)) or "other")


seconds, task, *args = sys.argv[1:]
if task == "ready":
    ready(float(seconds), *args)
elif task == "launch":
    launch(float(seconds), *args)
elif task == "walking-stack":
    walking_stack(float(seconds), *args)
else:
    status, out, err = run(float(seconds), [task, *args])
    sys.stdout.buffer.write(out)
    sys.stderr.buffer.write(err)
    sys.exit(status)
