"""syncthing-member-apply: what it asks of Syncthing's REST API, against a stand-in for it.

Run it as the role does: the base URL in argv, the API key in the environment, the desired state on stdin.
"""

import http.server
import json
import os
import pathlib
import subprocess
import sys
import threading
import unittest

SCRIPT = pathlib.Path(__file__).resolve().parent.parent / "ansible-generated/roles/syncthing_member/files/syncthing-member-apply"
HUB = "AAAAAAA-BBBBBBB-CCCCCCC-DDDDDDD-EEEEEEE-FFFFFFF-GGGGGGG-HHHHHHH"
OTHER = "ZZZZZZZ-YYYYYYY-XXXXXXX-WWWWWWW-VVVVVVV-UUUUUUU-TTTTTTT-SSSSSSS"
KEY = "k" * 32


class StandIn(http.server.BaseHTTPRequestHandler):
    """The few endpoints the script uses, over a configuration held on the server."""

    def log_message(self, *args):
        pass

    def answer(self, status, body=None):
        raw = b"" if body is None else json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def handle_any(self, method):
        state = self.server.state
        if self.headers.get("X-API-Key") != KEY:
            return self.answer(403, {"error": "CSRF Error"})
        length = int(self.headers.get("Content-Length") or 0)
        body = json.loads(self.rfile.read(length)) if length else None
        if method != "GET":
            state["writes"].append((method, self.path, body))
        parts = self.path.split("?")[0].strip("/").split("/")  # rest, config, <kind>[, <id>]
        kind = parts[2] if len(parts) > 2 else ""
        ident = parts[3] if len(parts) > 3 else None
        if self.path == "/rest/config/defaults/device":
            return self.answer(200, {"deviceID": "", "name": "", "addresses": ["dynamic"], "introducer": False})
        if self.path == "/rest/config/defaults/folder":
            return self.answer(200, {"id": "", "label": "", "path": "", "type": "sendreceive", "devices": [{"deviceID": "SELF"}]})
        if self.path == "/rest/config/restart-required":
            return self.answer(200, {"requiresRestart": False})
        if kind == "options":
            if method == "PATCH":
                state["options"].update(body)
            return self.answer(200, state["options"] if method == "GET" else None)
        if kind in ("devices", "folders"):
            table = state[kind]
            key = "deviceID" if kind == "devices" else "id"
            if method == "POST":
                table[body[key]] = body
                return self.answer(200)
            if method == "PATCH":
                table[ident].update(body)
                return self.answer(200)
            if ident not in table:
                return self.answer(404, {"error": "no such " + kind})
            return self.answer(200, table[ident])
        return self.answer(404)

    def do_GET(self):
        self.handle_any("GET")

    def do_POST(self):
        self.handle_any("POST")

    def do_PATCH(self):
        self.handle_any("PATCH")


class Case(unittest.TestCase):
    def setUp(self):
        self.server = http.server.HTTPServer(("127.0.0.1", 0), StandIn)
        self.server.state = {"devices": {}, "folders": {}, "options": {"urAccepted": 0}, "writes": []}
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)
        self.desired = {
            "hub": {"id": HUB, "name": "aboriginal", "addresses": ["tcp://aboriginal.example.ts.net:22000"]},
            "folders": [{"id": "local-state_yt-dlp", "label": "yt-dlp state", "path": "/srv/yt-dlp-state"}],
            "options": {"urAccepted": -1},
        }

    def run_script(self, key=KEY):
        url = "http://127.0.0.1:{}".format(self.server.server_address[1])
        return subprocess.run(
            [sys.executable, "-I", "-B", str(SCRIPT), url],
            input=json.dumps(self.desired),
            env=dict(os.environ, ST_APIKEY=key),
            capture_output=True,
            text=True,
        )

    @property
    def state(self):
        return self.server.state


class ApplyTest(Case):
    def test_a_fresh_node_gets_the_hub_as_introducer_and_the_folder_shared_with_it(self):
        result = self.run_script()

        self.assertEqual(result.returncode, 0, result.stderr)
        hub = self.state["devices"][HUB]
        self.assertEqual((hub["name"], hub["addresses"], hub["introducer"]), ("aboriginal", self.desired["hub"]["addresses"], True))
        folder = self.state["folders"]["local-state_yt-dlp"]
        self.assertEqual((folder["label"], folder["path"], folder["type"]), ("yt-dlp state", "/srv/yt-dlp-state", "sendreceive"))
        self.assertEqual([d["deviceID"] for d in folder["devices"]], ["SELF", HUB])
        self.assertEqual(self.state["options"]["urAccepted"], -1)
        self.assertEqual(result.stderr.count("notice:"), 3, result.stderr)

    def test_a_second_run_asks_for_nothing_and_says_nothing(self):
        self.run_script()
        self.state["writes"].clear()

        result = self.run_script()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.state["writes"], [])
        self.assertEqual(result.stderr, "")

    def test_a_folder_that_exists_gains_the_hub_and_keeps_its_other_devices(self):
        self.state["folders"]["local-state_yt-dlp"] = {
            "id": "local-state_yt-dlp",
            "label": "yt-dlp state",
            "path": "/srv/yt-dlp-state",
            "devices": [{"deviceID": "SELF"}, {"deviceID": OTHER}],
        }

        result = self.run_script()

        self.assertEqual(result.returncode, 0, result.stderr)
        folder = self.state["folders"]["local-state_yt-dlp"]
        self.assertEqual([d["deviceID"] for d in folder["devices"]], ["SELF", OTHER, HUB])
        self.assertIn("shared with aboriginal", result.stderr)

    def test_a_folder_at_another_path_keeps_it_and_warns(self):
        self.state["folders"]["local-state_yt-dlp"] = {
            "id": "local-state_yt-dlp",
            "label": "yt-dlp state",
            "path": "/elsewhere",
            "devices": [{"deviceID": "SELF"}, {"deviceID": HUB}],
        }

        result = self.run_script()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.state["folders"]["local-state_yt-dlp"]["path"], "/elsewhere")
        self.assertIn("warning:", result.stderr)

    def test_a_hub_with_the_wrong_address_is_corrected_not_duplicated(self):
        self.state["devices"][HUB] = {"deviceID": HUB, "name": "aboriginal", "addresses": ["dynamic"], "introducer": False}

        self.run_script()

        self.assertEqual(list(self.state["devices"]), [HUB])
        self.assertEqual(self.state["devices"][HUB]["addresses"], self.desired["hub"]["addresses"])
        self.assertTrue(self.state["devices"][HUB]["introducer"])

    def test_a_wrong_api_key_fails_and_writes_nothing(self):
        result = self.run_script(key="wrong")

        self.assertEqual(result.returncode, 1)
        self.assertIn("HTTP 403", result.stderr)
        self.assertEqual(self.state["writes"], [])


if __name__ == "__main__":
    unittest.main()
