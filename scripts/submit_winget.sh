#!/usr/bin/env bash
# Submit the Windows release binary to microsoft/winget-pkgs.
#
# winget-releaser can only update a package that already exists. The first
# AIDashboard.FlutterSkill submission was closed before it merged, so every
# later release failed with "package does not exist". This script writes the
# current multi-file portable manifests and opens the pull request itself.
#
# Usage:
#   scripts/submit_winget.sh <version> [--dry-run]
#
# Environment:
#   WINGET_TOKEN or GITHUB_TOKEN  classic PAT with public_repo, required unless --dry-run

set -euo pipefail

VERSION="${1:-}"
DRY_RUN=0
if [[ "${2:-}" == "--dry-run" || "${1:-}" == "--dry-run" ]]; then
  DRY_RUN=1
fi
if [[ "$VERSION" == "--dry-run" ]]; then
  VERSION="${2:-}"
fi

if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Usage: scripts/submit_winget.sh <version> [--dry-run]" >&2
  exit 1
fi

IDENTIFIER="AIDashboard.FlutterSkill"
INSTALLER_URL="https://github.com/ai-dashboad/flutter-skill/releases/download/v${VERSION}/flutter-skill-windows-x64.exe"
WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

echo "Downloading ${INSTALLER_URL}"
curl -fsSL -o "$WORKDIR/flutter-skill-windows-x64.exe" "$INSTALLER_URL"
SHA256="$(python3 -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest().upper())' "$WORKDIR/flutter-skill-windows-x64.exe")"
echo "SHA256 ${SHA256}"

MANIFEST_DIR="$WORKDIR/manifests"
mkdir -p "$MANIFEST_DIR"

cat > "$MANIFEST_DIR/${IDENTIFIER}.yaml" <<EOF
# yaml-language-server: \$schema=https://aka.ms/winget-manifest.version.1.28.0.schema.json
PackageIdentifier: ${IDENTIFIER}
PackageVersion: ${VERSION}
DefaultLocale: en-US
ManifestType: version
ManifestVersion: 1.28.0
EOF

cat > "$MANIFEST_DIR/${IDENTIFIER}.installer.yaml" <<EOF
# yaml-language-server: \$schema=https://aka.ms/winget-manifest.installer.1.28.0.schema.json
PackageIdentifier: ${IDENTIFIER}
PackageVersion: ${VERSION}
InstallerType: portable
Commands:
- flutter-skill
Installers:
- Architecture: x64
  InstallerUrl: ${INSTALLER_URL}
  InstallerSha256: ${SHA256}
ManifestType: installer
ManifestVersion: 1.28.0
EOF

cat > "$MANIFEST_DIR/${IDENTIFIER}.locale.en-US.yaml" <<EOF
# yaml-language-server: \$schema=https://aka.ms/winget-manifest.defaultLocale.1.28.0.schema.json
PackageIdentifier: ${IDENTIFIER}
PackageVersion: ${VERSION}
PackageLocale: en-US
Publisher: AI Dashboard
PublisherUrl: https://github.com/ai-dashboad
PublisherSupportUrl: https://github.com/ai-dashboad/flutter-skill/issues
PackageName: Flutter Skill
PackageUrl: https://github.com/ai-dashboad/flutter-skill
License: MIT
LicenseUrl: https://github.com/ai-dashboad/flutter-skill/blob/main/LICENSE
ShortDescription: MCP server for AI-powered end-to-end testing of Flutter apps.
Description: |-
  Flutter Skill connects AI agents to running Flutter applications.
  Agents can inspect the UI, tap controls, and verify behavior.
Moniker: flutter-skill
ReleaseNotesUrl: https://github.com/ai-dashboad/flutter-skill/releases/tag/v${VERSION}
Tags:
- flutter
- dart
- mcp
- testing
- cli
ManifestType: defaultLocale
ManifestVersion: 1.28.0
EOF

echo "Wrote manifests:"
find "$MANIFEST_DIR" -type f -print

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "Dry run: manifests were not submitted."
  if [[ -n "${WINGET_OUTPUT_DIR:-}" ]]; then
    mkdir -p "$WINGET_OUTPUT_DIR"
    cp "$MANIFEST_DIR/"* "$WINGET_OUTPUT_DIR/"
  fi
  exit 0
fi

TOKEN="${WINGET_TOKEN:-${GITHUB_TOKEN:-}}"
if [[ -z "$TOKEN" ]]; then
  echo "WINGET_TOKEN is required to open the winget-pkgs pull request." >&2
  exit 1
fi

export WINGET_TOKEN="$TOKEN"
export WINGET_VERSION="$VERSION"
export WINGET_IDENTIFIER="$IDENTIFIER"
export WINGET_MANIFEST_DIR="$MANIFEST_DIR"

python3 - <<'PY'
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

token = os.environ["WINGET_TOKEN"]
version = os.environ["WINGET_VERSION"]
identifier = os.environ["WINGET_IDENTIFIER"]
manifest_dir = os.environ["WINGET_MANIFEST_DIR"]
upstream = "microsoft/winget-pkgs"
package_path = f"manifests/a/AIDashboard/FlutterSkill/{version}"


def request(method, url, body=None, ok=(200, 201)):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Authorization", f"Bearer {token}")
    req.add_header("Accept", "application/vnd.github+json")
    req.add_header("X-GitHub-Api-Version", "2022-11-28")
    req.add_header("User-Agent", "flutter-skill-winget-submit")
    if data is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req) as resp:
            raw = resp.read()
            payload = json.loads(raw) if raw else {}
            return resp.status, payload
    except urllib.error.HTTPError as err:
        raw = err.read()
        try:
            payload = json.loads(raw) if raw else {}
        except json.JSONDecodeError:
            payload = {"message": raw.decode("utf-8", "replace")}
        if err.code in ok:
            return err.code, payload
        message = payload.get("message", raw.decode("utf-8", "replace"))
        raise SystemExit(f"GitHub API {method} {url} failed: {err.code} {message}")


def get_optional(url):
    req = urllib.request.Request(url, method="GET")
    req.add_header("Authorization", f"Bearer {token}")
    req.add_header("Accept", "application/vnd.github+json")
    req.add_header("X-GitHub-Api-Version", "2022-11-28")
    req.add_header("User-Agent", "flutter-skill-winget-submit")
    try:
        with urllib.request.urlopen(req) as resp:
            raw = resp.read()
            return resp.status, json.loads(raw) if raw else {}
    except urllib.error.HTTPError as err:
        if err.code == 404:
            return 404, {}
        raw = err.read().decode("utf-8", "replace")
        raise SystemExit(f"GitHub API GET {url} failed: {err.code} {raw}")


status, existing = get_optional(
    f"https://api.github.com/repos/{upstream}/contents/{package_path}"
)
if status == 200:
    print(f"{identifier} {version} is already in {upstream}.")
    sys.exit(0)

query = urllib.parse.quote(
    f"repo:{upstream} is:pr is:open {identifier} {version}"
)
_, search = request(
    "GET", f"https://api.github.com/search/issues?q={query}"
)
for item in search.get("items", []):
    title = item.get("title", "")
    if identifier in title and version in title:
        print(f"An open WinGet pull request already covers {version}: {item.get('html_url')}")
        sys.exit(0)

_, user = request("GET", "https://api.github.com/user")
owner = user["login"]
fork = f"{owner}/winget-pkgs"
print(f"Submitting as {owner}")

status, _ = get_optional(f"https://api.github.com/repos/{fork}")
if status == 404:
    print(f"Forking {upstream} to {fork}")
    request("POST", f"https://api.github.com/repos/{upstream}/forks", {})
    for _ in range(30):
        time.sleep(2)
        status, _ = get_optional(f"https://api.github.com/repos/{fork}")
        if status == 200:
            break
    else:
        raise SystemExit(f"Fork {fork} was not ready")

# Keep the fork current so the new branch starts from upstream master.
try:
    request(
        "POST",
        f"https://api.github.com/repos/{fork}/merge-upstream",
        {"branch": "master"},
        ok=(200, 201, 409),
    )
except SystemExit as err:
    print(f"Fork sync skipped: {err}")

ref = None
for _ in range(15):
    status, payload = get_optional(
        f"https://api.github.com/repos/{fork}/git/ref/heads/master"
    )
    if status == 200:
        ref = payload
        break
    time.sleep(2)
if ref is None:
    raise SystemExit(f"Fork {fork} has no master branch yet")
base_sha = ref["object"]["sha"]
branch = f"flutter-skill-{version}"
try:
    request(
        "POST",
        f"https://api.github.com/repos/{fork}/git/refs",
        {"ref": f"refs/heads/{branch}", "sha": base_sha},
    )
except SystemExit as err:
    if "Reference already exists" not in str(err) and "422" not in str(err):
        raise
    print(f"Branch {branch} already exists; updating it")

for name in sorted(os.listdir(manifest_dir)):
    path = f"{package_path}/{name}"
    with open(os.path.join(manifest_dir, name), "rb") as handle:
        content = base64.b64encode(handle.read()).decode()
    status, current = get_optional(
        f"https://api.github.com/repos/{fork}/contents/{path}?ref={branch}"
    )
    body = {
        "message": f"Add {identifier} {version}",
        "content": content,
        "branch": branch,
    }
    if status == 200 and isinstance(current, dict) and current.get("sha"):
        body["sha"] = current["sha"]
    request(
        "PUT",
        f"https://api.github.com/repos/{fork}/contents/{path}",
        body,
    )
    print(f"Uploaded {path}")

package_status, _ = get_optional(
    f"https://api.github.com/repos/{upstream}/contents/manifests/a/AIDashboard/FlutterSkill"
)
title = (
    f"New package: {identifier} version {version}"
    if package_status == 404
    else f"New version: {identifier} version {version}"
)
_, pulls = request(
    "GET",
    "https://api.github.com/repos/"
    f"{upstream}/pulls?state=open&head={owner}:{branch}",
)
if pulls:
    print(f"Pull request already open: {pulls[0].get('html_url')}")
    sys.exit(0)

_, pr = request(
    "POST",
    f"https://api.github.com/repos/{upstream}/pulls",
    {
        "title": title,
        "head": f"{owner}:{branch}",
        "base": "master",
        "body": (
            f"Adds {identifier} {version}.\n\n"
            f"Installer: https://github.com/ai-dashboad/flutter-skill/releases/download/v{version}/flutter-skill-windows-x64.exe\n\n"
            "This is a portable CLI. Running `flutter-skill` with no arguments prints help and exits 1. "
            "Validation should run `flutter-skill --version`.\n\n"
            "@wingetbot installationmetadata exe add flutter-skill --version\n"
        ),
    },
)
print(f"Opened {pr.get('html_url')}")
PY
