#!/usr/bin/env python3
import msvcrt
import os
import sys
import threading
import time
import serial
import serial.tools.list_ports

msvcrt.setmode(sys.stdin.fileno(), os.O_BINARY)
msvcrt.setmode(sys.stdout.fileno(), os.O_BINARY)

def main():
    target_serial = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1] else None
    timeout = float(sys.argv[2]) if len(sys.argv) > 2 else 120.0

    deadline = time.monotonic() + timeout
    port_dev = None
    while time.monotonic() < deadline:
        ports = [
            p for p in serial.tools.list_ports.comports()
            if (p.vid, p.pid) == (0x1D6B, 0x0104)
        ]
        if target_serial:
            matched = [
                p for p in ports
                if (p.serial_number or "").upper() == target_serial.upper()
            ]
            if matched:
                ports = matched
        if len(ports) == 1:
            port_dev = ports[0].device
            break
        time.sleep(0.5)

    if not port_dev:
        sys.stderr.write("TIMEOUT: Installer USB serial (1d6b:0104) did not appear\n")
        sys.stderr.flush()
        sys.exit(2)

    ser = serial.Serial(port_dev, 115200, timeout=0.05, write_timeout=120)
    ser.set_buffer_size(rx_size=4 * 1024 * 1024, tx_size=262144)

    sys.stderr.write(f"BRIDGE_READY {port_dev}\n")
    sys.stderr.flush()

    stop = threading.Event()

    def com_to_stdout():
        out = os.fdopen(sys.stdout.fileno(), "wb", buffering=0, closefd=False)
        try:
            while not stop.is_set():
                waiting = ser.in_waiting
                data = ser.read(max(1, min(waiting, 65536)))
                if data:
                    out.write(data)
        except Exception:
            pass
        finally:
            stop.set()

    t = threading.Thread(target=com_to_stdout, daemon=True)
    t.start()

    inp = os.fdopen(sys.stdin.fileno(), "rb", buffering=0, closefd=False)
    try:
        while not stop.is_set():
            data = inp.read(65536)
            if not data:
                break
            view = memoryview(data)
            while view:
                chunk = view[:65536]
                written = ser.write(chunk)
                if not written:
                    raise OSError("short serial write")
                view = view[written:]
            ser.flush()
    except Exception:
        pass
    finally:
        stop.set()
        try:
            ser.close()
        except Exception:
            pass
        t.join(timeout=2)

if __name__ == "__main__":
    main()
