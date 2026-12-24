# Compares the running Nexus with maintenance.yml's nexus-transplant rehearsal of
# 3.76.1 on the same data: the same repositories, users and roles, and each
# repository's sampled assets downloaded from the rehearsal. Prints what differs
# and exits 1 where anything does.
#
# Environment: NEXUS_LIVE and NEXUS_REHEARSAL, the two base URLs, and
# NEXUS_USER with NEXUS_PASSWORD, which signs in to both.

import base64
import hashlib
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

LIVE = os.environ["NEXUS_LIVE"]
REHEARSAL = os.environ["NEXUS_REHEARSAL"]
CREDENTIALS = base64.b64encode(
    f"{os.environ['NEXUS_USER']}:{os.environ['NEXUS_PASSWORD']}".encode()
).decode()
# Without these, Nexus answers a Docker manifest's path with an older form.
ACCEPT = ", ".join(
    [
        "application/vnd.oci.image.manifest.v1+json",
        "application/vnd.oci.image.index.v1+json",
        "application/vnd.docker.distribution.manifest.v2+json",
        "application/vnd.docker.distribution.manifest.list.v2+json",
        "*/*",
    ]
)
# Assets sampled from the first page of each repository's, spread across it.
SAMPLES = 5


def fetch(url):
    request = urllib.request.Request(
        url, headers={"Authorization": f"Basic {CREDENTIALS}", "Accept": ACCEPT}
    )
    return urllib.request.urlopen(request, timeout=300)


def api(base, path):
    with fetch(f"{base}/service/rest/v1/{path}") as response:
        return json.load(response)


def sample(items):
    if len(items) <= SAMPLES:
        return items
    return [items[i * (len(items) - 1) // (SAMPLES - 1)] for i in range(SAMPLES)]


def main():
    failures = []

    def same(what, key, path):
        live = sorted(item[key] for item in api(LIVE, path))
        rehearsal = sorted(item[key] for item in api(REHEARSAL, path))
        if live != rehearsal:
            missing = sorted(set(live) - set(rehearsal))
            added = sorted(set(rehearsal) - set(live))
            failures.append(f"{what}: missing {missing}, only in the rehearsal {added}")
        print(f"{what}: {len(rehearsal)}")

    same("repositories", "name", "repositories")
    same("users", "userId", "security/users?source=default")
    same("roles", "id", "security/roles?source=default")

    for repository in api(LIVE, "repositories"):
        name, kind = repository["name"], repository["type"]
        if kind == "group":
            continue
        query = urllib.parse.urlencode({"repository": name})
        assets = sample(api(LIVE, f"assets?{query}")["items"])
        compared = 0
        for asset in assets:
            path = urllib.parse.quote(asset["path"].lstrip("/"), safe="/:@+~=,")
            url = f"{REHEARSAL}/repository/{urllib.parse.quote(name)}/{path}"
            try:
                # Read as a stream, as an asset can be large.
                with fetch(url) as response:
                    digest = hashlib.file_digest(response, "sha1").hexdigest()
            except (urllib.error.URLError, OSError) as error:
                failures.append(f"{name}/{asset['path']}: {error}")
                continue
            # A proxy refetches what it holds once it is old, so only its
            # answering is checked.
            sha1 = asset.get("checksum", {}).get("sha1")
            if kind == "hosted" and sha1:
                if digest != sha1:
                    failures.append(f"{name}/{asset['path']}: other content")
                compared += 1
        print(f"{name} ({kind}): fetched {len(assets)}, compared {compared}")

    for failure in failures:
        print("FAILED", failure)
    print("failures:", len(failures))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
