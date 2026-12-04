#!/usr/bin/env python3
"""Run every test: the server and sender tests, then the app's unit and UI tests.

    python3 scripts/test.py                 everything
    python3 scripts/test.py --skip-server   app tests only
    python3 scripts/test.py -only-testing:SINotifyTests     extra arguments go to xcodebuild

The app tests run on their own simulator, "SI Notify Tests" (created the first time), against throwaway
copies of the server with made-up secrets. Your simulator, real server and phones are not touched.
The server repo is expected next to this one; set SI_SERVER_DIR if it is somewhere else.
"""

import json
import os
import signal
import subprocess
import sys

APP = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SERVER = os.path.abspath(os.environ.get("SI_SERVER_DIR") or os.path.join(APP, "..", "si-notify-server"))
DEVICE, MODEL = "SI Notify Tests", "iPhone 17 Pro"


def test_device():
    listing = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))
    for devices in listing["devices"].values():
        for device in devices:
            if device["name"] == DEVICE:
                return device["udid"]
    return subprocess.check_output(["xcrun", "simctl", "create", DEVICE, MODEL], text=True).strip()


def main():
    # Being stopped still cleans up the throwaway servers and the simulator.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit("Stopped."))
    extra = sys.argv[1:]
    if not os.path.exists(os.path.join(SERVER, "sender", "harness.py")):
        sys.exit("Server repo not found at {}. Set SI_SERVER_DIR.".format(SERVER))
    failed = []
    if "--skip-server" in extra:
        extra.remove("--skip-server")
    else:
        print("== Server and sender tests", flush=True)
        if subprocess.call([sys.executable, "-m", "unittest", "discover", "-s", "sender"], cwd=SERVER):
            failed.append("server")

    print("== Translations", flush=True)
    if subprocess.call([sys.executable, os.path.join(APP, "scripts", "strings.py"), "--audit"]):
        failed.append("translations")

    print("== App tests", flush=True)
    sys.path.insert(0, os.path.join(SERVER, "sender"))
    import fake_tunnel
    from harness import PAIR, TOKEN, ServerCase

    mailbox = fake_tunnel.Mailbox()

    class Main(ServerCase):  # With a pretend tunnel and mailbox, so health and the finder can be tried.
        @classmethod
        def start_server(cls):
            super().start_server(TUNNEL="quick", CLOUDFLARED=fake_tunnel.install(cls.dir),
                                 TUNNEL_PATTERN=fake_tunnel.PATTERN, CHECK_SECONDS="2",
                                 CHECK_CONTROL=cls.url + "/api/health", FINDER_MAILBOX=mailbox.url,
                                 FAKE_TUNNEL_STATE=os.path.join(cls.dir, "tunnel-runs.json"))

    class Lock(ServerCase):  # Its own server, so blocking an address there affects nothing else.
        pass

    device = test_device()
    subprocess.call(["xcrun", "simctl", "bootstatus", device, "-b"], stdout=subprocess.DEVNULL)
    started = []
    try:
        for case in (Main, Lock):
            case.setUpClass()
            started.append(case)
        # xcodebuild hands variables starting TEST_RUNNER_ to the tests, without the prefix.
        env = dict(os.environ, TEST_RUNNER_SI_TEST_URL=Main.url, TEST_RUNNER_SI_TEST_LOCK_URL=Lock.url,
                   TEST_RUNNER_SI_TEST_PAIR=PAIR, TEST_RUNNER_SI_TEST_TOKEN=TOKEN)
        command = ["xcodebuild", "test", "-project", "SINotify.xcodeproj",
                   "-scheme", "SINotify", "-destination", "id=" + device,
                   "-derivedDataPath", "build/test", "-parallel-testing-enabled", "NO"] + extra
        os.makedirs(os.path.join(APP, "build"), exist_ok=True)
        log = os.path.join(APP, "build", "test.log")
        with open(log, "w") as out:
            code = subprocess.call(command, cwd=APP, env=env, stdout=out, stderr=subprocess.STDOUT)
        with open(log, errors="replace") as out:
            for line in out:
                if any(mark in line for mark in ("Test Case '", "error:", "Executed ", "** TEST", "BUILD FAILED")) \
                        and " started." not in line:
                    print(line.rstrip())
        print("Full log:", log)
        if code:
            failed.append("app")
    finally:
        for case in started:
            case.tearDownClass()
        mailbox.close()
        subprocess.call(["xcrun", "simctl", "shutdown", device], stderr=subprocess.DEVNULL)
    sys.exit("FAILED: " + ", ".join(failed) if failed else 0)


if __name__ == "__main__":
    main()
