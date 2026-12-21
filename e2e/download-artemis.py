#!/usr/bin/env python3
"""Downloads the application of Artemis from its Docker image, without Docker.

    download-artemis.py TARGET_DIRECTORY [IMAGE_TAG]     (default tag: develop)

The image ghcr.io/ls1intum/artemis contains a JDK and the folder /opt/artemis/app, which holds Artemis.jar and the
libraries in lib/ that its manifest names. Java runs it on macOS as well. The script reads the image from the
registry, extracts only that folder to TARGET_DIRECTORY/app and writes the digest of the image to
TARGET_DIRECTORY/app.digest. If the folder of that digest is already there, it downloads nothing. Only the standard
library is used.
"""

import json
import pathlib
import shutil
import sys
import tarfile
import urllib.request

REGISTRY = "https://ghcr.io"
REPOSITORY = "ls1intum/artemis"
APP_FOLDER = "opt/artemis/app/"
JAR_NAME = "Artemis.jar"
INDEX_TYPES = "application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json"
MANIFEST_TYPES = "application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json"


def fetch(url, token, accept=None):
    headers = {"Authorization": f"Bearer {token}", "User-Agent": "artemis-examchecker-e2e"}
    if accept:
        headers["Accept"] = accept
    return urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=120)


def extract_app(archive, destination):
    """Extracts the regular files below APP_FOLDER and returns whether Artemis.jar was among them."""
    found_jar = False
    for member in archive:
        name = member.name.lstrip("./")
        if not name.startswith(APP_FOLDER) or not member.isfile():
            continue
        relative = pathlib.PurePosixPath(name[len(APP_FOLDER):])
        # Only plain paths below the folder, so that the archive cannot write anywhere else.
        if relative.is_absolute() or ".." in relative.parts or not relative.parts:
            sys.exit(f"error: Unexpected path in the image: {member.name}")
        path = destination.joinpath(*relative.parts)
        path.parent.mkdir(parents=True, exist_ok=True)
        with archive.extractfile(member) as source, path.open("wb") as target:
            shutil.copyfileobj(source, target, 1 << 20)
        found_jar = found_jar or relative.as_posix() == JAR_NAME
    return found_jar


def main():
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    target = pathlib.Path(sys.argv[1])
    tag = sys.argv[2] if len(sys.argv) == 3 else "develop"
    target.mkdir(parents=True, exist_ok=True)
    app = target / "app"
    digest_file = target / "app.digest"

    with urllib.request.urlopen(f"{REGISTRY}/token?scope=repository:{REPOSITORY}:pull", timeout=60) as response:
        token = json.load(response)["token"]
    with fetch(f"{REGISTRY}/v2/{REPOSITORY}/manifests/{tag}", token, INDEX_TYPES) as response:
        digest = response.headers["Docker-Content-Digest"]
        index = json.load(response)
    print(f"Artemis image ghcr.io/{REPOSITORY}:{tag} is {digest}.")
    if (app / JAR_NAME).is_file() and digest_file.is_file() and digest_file.read_text().strip() == digest:
        print(f"{app} is up to date.")
        return

    # The application is the same on every platform, so any Linux image of the index will do.
    manifests = [m for m in index.get("manifests", []) if m.get("platform", {}).get("os") == "linux"]
    if manifests:
        with fetch(f"{REGISTRY}/v2/{REPOSITORY}/manifests/{manifests[0]['digest']}", token, MANIFEST_TYPES) as response:
            manifest = json.load(response)
    else:
        manifest = index

    # The image copies the whole folder in one layer, one of the last ones, so they are read first.
    partial = target / "app.download"
    for layer in reversed(manifest["layers"]):
        shutil.rmtree(partial, ignore_errors=True)
        with fetch(f"{REGISTRY}/v2/{REPOSITORY}/blobs/{layer['digest']}", token) as response:
            with tarfile.open(fileobj=response, mode="r|*") as archive:
                found_jar = extract_app(archive, partial)
        if found_jar:
            shutil.rmtree(app, ignore_errors=True)
            partial.rename(app)
            digest_file.write_text(digest + "\n")
            libraries = len(list((app / "lib").glob("*.jar")))
            print(f"Extracted {APP_FOLDER} with {JAR_NAME} and {libraries} libraries to {app}.")
            return
    shutil.rmtree(partial, ignore_errors=True)
    sys.exit(f"error: The image ghcr.io/{REPOSITORY}:{tag} contains no {APP_FOLDER}{JAR_NAME}.")


if __name__ == "__main__":
    main()
