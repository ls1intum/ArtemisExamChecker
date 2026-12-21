#!/usr/bin/env python3
"""Downloads Artemis.jar from the Docker image of Artemis, without Docker.

    download-artemis.py TARGET_DIRECTORY [IMAGE_TAG]     (default tag: develop)

The image ghcr.io/ls1intum/artemis contains a JDK and the Spring Boot jar /opt/artemis/app/Artemis.jar, which runs on
macOS as well. The script reads the image from the registry, extracts only the jar to TARGET_DIRECTORY/Artemis.jar
and writes the digest of the image to TARGET_DIRECTORY/Artemis.digest. If the jar of that digest is already there, it
downloads nothing. Only the standard library is used.
"""

import json
import pathlib
import sys
import tarfile
import urllib.request

REGISTRY = "https://ghcr.io"
REPOSITORY = "ls1intum/artemis"
JAR_PATH = "opt/artemis/app/Artemis.jar"
INDEX_TYPES = "application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json"
MANIFEST_TYPES = "application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json"


def fetch(url, token, accept=None):
    headers = {"Authorization": f"Bearer {token}", "User-Agent": "artemis-examchecker-e2e"}
    if accept:
        headers["Accept"] = accept
    return urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=120)


def main():
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    target = pathlib.Path(sys.argv[1])
    tag = sys.argv[2] if len(sys.argv) == 3 else "develop"
    target.mkdir(parents=True, exist_ok=True)
    jar = target / "Artemis.jar"
    digest_file = target / "Artemis.digest"

    with urllib.request.urlopen(f"{REGISTRY}/token?scope=repository:{REPOSITORY}:pull", timeout=60) as response:
        token = json.load(response)["token"]
    with fetch(f"{REGISTRY}/v2/{REPOSITORY}/manifests/{tag}", token, INDEX_TYPES) as response:
        digest = response.headers["Docker-Content-Digest"]
        index = json.load(response)
    print(f"Artemis image ghcr.io/{REPOSITORY}:{tag} is {digest}.")
    if jar.is_file() and digest_file.is_file() and digest_file.read_text().strip() == digest:
        print(f"{jar} is up to date.")
        return

    # The jar is the same on every platform, so any Linux image of the index will do.
    manifests = [m for m in index.get("manifests", []) if m.get("platform", {}).get("os") == "linux"]
    if manifests:
        with fetch(f"{REGISTRY}/v2/{REPOSITORY}/manifests/{manifests[0]['digest']}", token, MANIFEST_TYPES) as response:
            manifest = json.load(response)
    else:
        manifest = index

    # The jar is in one of the last layers, so they are read first.
    partial = target / "Artemis.jar.download"
    for layer in reversed(manifest["layers"]):
        with fetch(f"{REGISTRY}/v2/{REPOSITORY}/blobs/{layer['digest']}", token) as response:
            with tarfile.open(fileobj=response, mode="r|*") as archive:
                for member in archive:
                    if member.name.lstrip("./") == JAR_PATH and member.isfile():
                        with archive.extractfile(member) as source, partial.open("wb") as destination:
                            while chunk := source.read(1 << 20):
                                destination.write(chunk)
                        partial.replace(jar)
                        digest_file.write_text(digest + "\n")
                        print(f"Extracted {JAR_PATH} ({member.size // 1_000_000} MB) to {jar}.")
                        return
    sys.exit(f"error: The image ghcr.io/{REPOSITORY}:{tag} contains no {JAR_PATH}.")


if __name__ == "__main__":
    main()
