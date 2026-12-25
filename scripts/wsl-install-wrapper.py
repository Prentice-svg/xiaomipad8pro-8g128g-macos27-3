#!/usr/bin/env python3
"""WSL2 installer wrapper using a Windows stdio USB-serial COM bridge."""
import base64
import binascii
from collections import deque
import gzip
import os
from pathlib import Path
import select
import shutil
import subprocess
import sys
import time
import zlib

REPO = Path(os.environ.get("UPSTREAM_REPO", "/root/piano-macos/xiaomipad-8pro-macos-linux"))


def _resolve_win_python():
    return os.environ.get("WIN_PYTHON") or shutil.which("python.exe") or "python.exe"


def _resolve_win_bridge():
    override = os.environ.get("WIN_STDIO_BRIDGE_PY")
    if override:
        return override
    bridge_posix = Path(__file__).resolve().with_name("win-stdio-com-bridge.py")
    res = subprocess.run(
        ["wslpath", "-w", str(bridge_posix)],
        capture_output=True,
        text=True,
        check=True,
    )
    return res.stdout.strip()


sys.path.insert(0, str(REPO / "tools/installer"))
import transport


class WinStdioSerial(transport.Serial):
    def __init__(self, path=None, timeout=120, serial=None):
        win_py = _resolve_win_python()
        win_bridge = _resolve_win_bridge()
        self.proc = subprocess.Popen(
            [win_py, "-u", win_bridge, serial or "", str(timeout)],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            bufsize=0,
        )
        ready = self.proc.stderr.readline().decode(errors="replace").strip()
        if not ready.startswith("BRIDGE_READY "):
            rest = self.proc.stderr.read().decode(errors="replace").strip()
            self.proc.wait()
            raise TimeoutError(f"Windows stdio serial bridge failed: {ready} {rest}".strip())
        _, com_dev = ready.split()[:2]
        print(f"HOST BRIDGE_READY {com_dev} (stdio)", flush=True)
        self.rfd = self.proc.stdout.fileno()
        self.wfd = self.proc.stdin.fileno()
        os.set_blocking(self.rfd, False)
        os.set_blocking(self.wfd, False)
        self.partial = b""
        self.lines = deque()
        self.sequence = 0

    def close(self):
        if getattr(self, "proc", None) is not None:
            for stream in (self.proc.stdin, self.proc.stdout, self.proc.stderr):
                try:
                    if stream:
                        stream.close()
                except Exception:
                    pass
            try:
                self.proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                self.proc.kill()
                self.proc.wait()
            self.proc = None

    def write(self, data, deadline):
        view = memoryview(data)
        while view:
            rem = deadline - time.monotonic()
            if rem <= 0 or not select.select([], [self.wfd], [], rem)[1]:
                raise TimeoutError("Serial write timed out")
            try:
                written = os.write(self.wfd, view)
            except BlockingIOError:
                continue
            if not written:
                raise ConnectionError("Bridge stdin closed")
            view = view[written:]

    def line(self, deadline):
        while not self.lines:
            rem = deadline - time.monotonic()
            if rem <= 0 or not select.select([self.rfd], [], [], rem)[0]:
                raise TimeoutError("Serial response timed out")
            try:
                chunk = os.read(self.rfd, 1 << 20)
            except BlockingIOError:
                continue
            if not chunk:
                raise ConnectionError("Installer serial disconnected")
            *complete, self.partial = (self.partial + chunk).split(b"\n")
            self.lines.extend(complete)
        return self.lines.popleft().rstrip(b"\r")

    def download(self, remote, local):
        """Chunked download (256 KiB) with gzip CRC verification + retries for Windows usbser.sys."""
        q = transport.quote(remote)
        size_out = self.run(
            f"if [ -b {q} ]; then blockdev --getsize64 {q}; else stat -c %s {q}; fi",
            quiet=True,
        )
        total = int(size_out.strip())
        chunk_bytes = 256 * 1024
        bs = 4096
        print(f"SERIAL download {remote} -> {local} ({total} bytes, chunked)", flush=True)
        out = bytearray()
        offset = 0
        while offset < total:
            want = min(chunk_bytes, total - offset)
            skip_blocks = offset // bs
            cnt = (want + bs - 1) // bs
            for attempt in range(6):
                try:
                    encoded = self.run(
                        f"dd if={q} bs={bs} skip={skip_blocks} count={cnt} 2>/dev/null "
                        f"| head -c {want} | gzip -c | base64",
                        timeout=120,
                        quiet=True,
                    )
                    piece = gzip.decompress(base64.b64decode(encoded))
                    if len(piece) != want:
                        raise OSError(f"short piece {len(piece)} != {want}")
                    out.extend(piece)
                    break
                except (binascii.Error, EOFError, OSError, zlib.error, RuntimeError) as exc:
                    if attempt == 5:
                        raise RuntimeError(f"Download of {remote} failed at offset {offset}: {exc}") from None
                    time.sleep(0.2)
            offset += want
        with Path(local).open("xb") as stream:
            stream.write(out)
            stream.flush()
            os.fsync(stream.fileno())


def main():
    transport.preflight = lambda: None
    transport.Serial = WinStdioSerial

    import main as installer_main
    installer_main.Serial = WinStdioSerial

    orig_read_macos = installer_main.Installer.read_macos

    def chunked_read_macos(self, blocks):
        blocks = sorted(set(blocks))
        result = {}
        batch_size = 32
        for i in range(0, len(blocks), batch_size):
            batch = blocks[i : i + batch_size]
            for attempt in range(6):
                try:
                    result.update(orig_read_macos(self, batch))
                    break
                except RuntimeError as exc:
                    if "Reading the macos partition failed" not in str(exc) or attempt == 5:
                        raise
                    time.sleep(0.2)
        return result

    installer_main.Installer.read_macos = chunked_read_macos
    sys.exit(installer_main.cli())


if __name__ == "__main__":
    main()
