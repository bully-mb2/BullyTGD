"""CurseForge upload for BullyTGD.

Uploads a release zip as a release file to the CurseForge project in the TOC's
## X-Curse-Project-ID, for the Forever game version the TOC's ## Interface names (16001 is 1.60.1).
The file is named after the TOC's ## Title and ## Version, and its changelog is read from a
Markdown file. The API token comes from the CF_API_TOKEN environment variable, and CURSEFORGE_API
replaces the API address, for tests.

Usage: python -P upload_curseforge.py <zip> <toc> <changelog>
"""
import json
import os
import sys
import urllib.error
import urllib.request
import uuid
from pathlib import Path

API = os.environ.get("CURSEFORGE_API", "https://wow.curseforge.com/api")
FOREVER_VERSION_TYPE = 88568
TIMEOUT_SECONDS = 300


class UploadError(Exception):
    pass


def toc_fields(toc):
    fields = {}
    for line in toc.read_text(encoding="utf-8-sig").splitlines():
        if line.startswith("##"):
            key, _, value = line[2:].partition(":")
            fields.setdefault(key.strip(), value.strip())
    return fields


def required_field(fields, toc, key):
    value = fields.get(key, "")
    if not value:
        raise UploadError(f"{toc.name} has no ## {key}")
    return value


def game_version_name(interface):
    first = interface.split(",")[0].strip()
    if not (len(first) == 5 and first.isdigit() and first.startswith("16")):
        raise UploadError(f"## Interface {interface} is not a Forever interface (16xxx)")
    number = int(first)
    return f"{number // 10000}.{number // 100 % 100}.{number % 100}"


def call(url, token, body=None, content_type=None):
    headers = {"x-api-token": token}
    if content_type is not None:
        headers["Content-Type"] = content_type
    try:
        with urllib.request.urlopen(urllib.request.Request(url, data=body, headers=headers), timeout=TIMEOUT_SECONDS) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        raise UploadError(f"{url} answered HTTP {error.code}: {error.read().decode('utf-8', 'replace')}") from None
    except urllib.error.URLError as error:
        raise UploadError(f"{url} could not be reached: {error.reason}") from None
    except ValueError:
        raise UploadError(f"{url} did not answer with JSON") from None


def game_version_id(token, name):
    versions = call(f"{API}/game/wow/versions", token)
    ids = [v["id"] for v in versions if v.get("gameVersionTypeID") == FOREVER_VERSION_TYPE and v.get("name") == name]
    if not ids:
        raise UploadError(f"CurseForge has no Forever game version {name}")
    return ids[0]


def multipart(metadata, archive):
    boundary = uuid.uuid4().hex
    head = (
        f"--{boundary}\r\n"
        'Content-Disposition: form-data; name="metadata"\r\n'
        "Content-Type: application/json\r\n\r\n"
        f"{json.dumps(metadata)}\r\n"
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="file"; filename="{archive.name}"\r\n'
        "Content-Type: application/zip\r\n\r\n"
    ).encode("utf-8")
    tail = f"\r\n--{boundary}--\r\n".encode("utf-8")
    return head + archive.read_bytes() + tail, f"multipart/form-data; boundary={boundary}"


def upload(archive, toc, changelog, token):
    if not token:
        raise UploadError("CF_API_TOKEN is empty")
    fields = toc_fields(toc)
    project = required_field(fields, toc, "X-Curse-Project-ID")
    if not project.isdigit():
        raise UploadError(f"## X-Curse-Project-ID {project} is not a number")
    version_name = game_version_name(required_field(fields, toc, "Interface"))
    metadata = {
        "displayName": f"{required_field(fields, toc, 'Title')} {required_field(fields, toc, 'Version')}",
        "gameVersions": [game_version_id(token, version_name)],
        "releaseType": "release",
        "changelog": changelog.read_text(encoding="utf-8"),
        "changelogType": "markdown",
    }
    body, content_type = multipart(metadata, archive)
    result = call(f"{API}/projects/{project}/upload-file", token, body, content_type)
    return f"uploaded {archive.name} to project {project} for Forever {version_name} as file {result.get('id')}"


def main():
    archive, toc, changelog = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
    try:
        print("curseforge:", upload(archive, toc, changelog, os.environ.get("CF_API_TOKEN", "")))
    except UploadError as error:
        print("CURSEFORGE", error)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
