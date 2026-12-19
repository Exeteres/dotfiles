"""One verified OpenSSH master per account. No local or remote task registry."""

import fcntl
import hashlib
import ipaddress
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
import time
import urllib.request
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.hazmat.primitives.serialization import (
    Encoding,
    PrivateFormat,
    PublicFormat,
    NoEncryption,
)


def ensure(config):
    deadline = time.monotonic() + 300
    phase = None
    while time.monotonic() < deadline:
        try:
            call = subprocess.run(
                [
                    "yc",
                    "serverless",
                    "function",
                    "invoke",
                    "--id",
                    config["functionId"],
                    "--data-stdin",
                ],
                input=b'{"httpMethod":"POST","path":"/ensure"}',
                capture_output=True,
                timeout=35,
            )
            if call.returncode:
                if re.search(rb"PermissionDenied|Unauthenticated", call.stderr):
                    sys.exit(
                        "Workshop: check YC login and function invocation permission"
                    )
                result = {"phase": "controller unavailable"}
            else:
                envelope = json.loads(call.stdout)
                result = json.loads(envelope["body"])
                if envelope["statusCode"] == 200 and result.get("state") == "ready":
                    return result
                if envelope["statusCode"] in (403, 404):
                    sys.exit("Workshop: /ensure denied or unavailable")
        except subprocess.TimeoutExpired:
            result = {"phase": "controller timeout"}
        current = result.get("phase", result.get("code"))
        if current != phase:
            print("Workshop:", current, file=sys.stderr)
            phase = current
        time.sleep(min(10, max(1, result.get("retryAfter", 2))))
    sys.exit("Workshop did not become ready in five minutes")


def memory_file(value):
    fd = os.memfd_create("workshop")
    os.fchmod(fd, 0o600)
    with os.fdopen(fd, "wb", closefd=False) as stream:
        stream.write(value)
    return f"/proc/{os.getpid()}/fd/{fd}"


def start(config, target, ssh, forward=None):
    host = str(ipaddress.IPv4Address(target["address"]))
    keytype, blob = target["hostKey"].split()[:2]
    if keytype != "ssh-ed25519" or not re.fullmatch("[A-Za-z0-9+/]+=*", blob):
        sys.exit("Invalid Workshop host key")
    key = rsa.generate_private_key(65537, 2048)
    public = (
        key.public_key().public_bytes(Encoding.OpenSSH, PublicFormat.OpenSSH).decode()
    )
    token = (
        subprocess.check_output(["yc", "iam", "create-token"], timeout=30)
        .decode()
        .strip()
    )
    request = urllib.request.Request(
        "https://organization-manager.api.cloud.yandex.net/organization-manager/v1/sshCertificates:generate",
        data=json.dumps(
            dict(
                publicKey=public + " workshop",
                organizationId=config["organizationId"],
                osLogin=config["login"],
            )
        ).encode(),
        headers={
            "Authorization": "Bearer " + token,
            "Content-Type": "application/json",
        },
    )
    with urllib.request.urlopen(request, timeout=20) as response:
        certificate = json.load(response)["signedCertificate"]
    identity = memory_file(
        key.private_bytes(Encoding.PEM, PrivateFormat.OpenSSH, NoEncryption())
    )
    cert = memory_file((certificate + "\n").encode())
    known = memory_file(f"{host} {keytype} {blob}\n".encode())
    options = (
        ["-N", "-o", "ExitOnForwardFailure=yes", "-L", "127.0.0.1:" + forward]
        if forward
        else ["-MNf", "-o", "ControlPersist=120"]
    )
    try:
        return subprocess.run(
            [
                *ssh,
                *options,
                "-o",
                "ServerAliveInterval=10",
                "-o",
                "ServerAliveCountMax=2",
                "-o",
                "ConnectTimeout=10",
                "-o",
                "BatchMode=yes",
                "-o",
                "IdentitiesOnly=yes",
                "-o",
                "IdentityAgent=none",
                "-o",
                "StrictHostKeyChecking=yes",
                "-o",
                "GlobalKnownHostsFile=/dev/null",
                "-o",
                "UpdateHostKeys=no",
                "-o",
                "UserKnownHostsFile=" + known,
                "-o",
                "CertificateFile=" + cert,
                "-i",
                identity,
                host,
            ],
            check=not forward,
            timeout=None if forward else 30,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
        ).returncode
    finally:
        for path in (identity, cert, known):
            os.close(int(path.rsplit("/", 1)[1]))


def connect(config):
    name = hashlib.sha256(json.dumps(config, sort_keys=True).encode()).hexdigest()[:16]
    root = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")) / (
        "workshop-" + name
    )
    root.mkdir(mode=0o700, exist_ok=True)
    ssh = ["ssh", "-F", "/dev/null", "-S", str(root / "master"), "-l", config["login"]]
    channel = [*ssh, "-o", "ProxyCommand=false"]
    with (root / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        try:
            check = subprocess.run(
                [*channel, "-O", "check", "workshop"], capture_output=True, timeout=3
            )
            if not check.returncode:
                return channel
        except subprocess.TimeoutExpired:
            pass
        (root / "master").unlink(missing_ok=True)
        for attempt in range(3):
            try:
                start(config, ensure(config), ssh)
                return channel
            except (subprocess.SubprocessError, OSError):
                if attempt == 2:
                    sys.exit("Could not establish verified Workshop SSH connection")


def main(args):
    if args and args[0] in ("-h", "--help"):
        print(
            "workshop [command ... | run NAME program ... | wait NAME | rsync-up SRC DEST | rsync-down SRC DEST | forward PORT:HOST:PORT | ssh workshop ...]"
        )
        return 0
    config = json.loads(Path(os.environ["WORKSHOP_CONFIG"]).read_text())
    action = args[0] if args else ""
    if action in ("rsync-up", "rsync-down"):
        if len(args) != 3:
            sys.exit("Expected source and destination")
        paths = args[1:]
        index = 1 if action == "rsync-up" else 0
        paths[index] = "workshop:" + paths[index].removeprefix("~/")
        os.execvp(
            "rsync",
            [
                "rsync",
                "-a",
                "--no-owner",
                "--no-group",
                "--partial-dir=.rsync-partial",
                "-s",
                "-e",
                "workshop ssh",
                "--",
                *paths,
            ],
        )
    if action in ("run", "wait"):
        if len(args) < 2 or not re.fullmatch(
            "[a-zA-Z0-9][a-zA-Z0-9_.-]{0,100}", args[1]
        ):
            sys.exit("Expected a unique service name")
        if action == "run":
            if len(args) < 3:
                sys.exit("Expected a program")
            launch = [
                "systemd-run",
                "--user",
                "--quiet",
                "--remain-after-exit",
                "--slice=workshop-active.slice",
                "--unit=" + args[1],
                "--",
                *args[2:],
            ]
            rc = subprocess.call([*connect(config), "workshop", shlex.join(launch)])
            if rc:
                if rc == 255:
                    print(
                        "Launch uncertain. Use workshop wait " + args[1],
                        file=sys.stderr,
                    )
                return rc
        args = ["workshop-wait", args[1]]
    for attempt in range(4):
        if action == "forward":
            if len(args) != 2 or not re.fullmatch(r"\d+:[a-zA-Z0-9.-]+:\d+", args[1]):
                sys.exit("Expected PORT:HOST:PORT")
            # A dedicated connection keeps the lifetime of the listener tied to this process.
            rc = start(
                config,
                ensure(config),
                ["ssh", "-F", "/dev/null", "-l", config["login"]],
                args[1],
            )
        else:
            ssh = connect(config)
            if action == "ssh":
                if args[1:2] != ["workshop"]:
                    sys.exit("Expected workshop host")
                os.execvp("ssh", [*ssh, *args[1:]])
            command = args if len(args) <= 1 else [shlex.join(args)]
            rc = subprocess.call([*ssh, "workshop", *command])
        if rc != 255 or action not in ("wait", "run", "forward"):
            return rc
        time.sleep(2)
    return rc


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
