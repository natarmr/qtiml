# Arduino Uno Q — recovery / restore procedure (official docs)

Source: https://docs.arduino.cc/software/app-lab/configure/flash/ (last revised 2026-10-19)
and https://docs.arduino.cc/tutorials/uno-q/user-manual/

## Two supported ways to restore / flash the Linux OS

Flashing replaces the entire Linux OS and all stored data. Process takes several
minutes and **cannot be stopped once started**. Need >=10 GB free disk for the
image, ~8 GB temp space. Image is ~1 GB.

1. **Arduino App Lab built-in flasher** (board healthy and discovered by App Lab):
   App Lab -> Settings -> Operating system -> Flash board. Preserve user data is
   on by default (keeps `/home/arduino` userdata partition); uncheck for full reset.
   The UI guides you through putting the board into EDL: unplug, short JCTL
   **GND + USB_BOOT**, replug, then remove the jumper after connection.
2. **Arduino Flasher CLI** (board unresponsive / low-level reset):
   - Unplug board and external power. Short JCTL **GND (upper row)** and
     **USB_BOOT (lower row)** with a female-female jumper or jumper cap.
   - Connect USB-C **with jumper in place** (otherwise tool hangs "Waiting for EDL
     device"). Remove short after connecting; board stays in EDL until restart.
   - `./arduino-flasher-cli flash unoq [--preserve-user] [--version V] [--serial S]`
     (Linux/macOS) or `arduino-flasher-cli.exe flash unoq` (Windows, auto drivers).
   - `--preserve-user` keeps userdata (`/home/arduino`); not supported for VENTUNO Q.
   - After success: unplug, remove jumper, replug to boot.

## EDL details
- In EDL the board enumerates with Qualcomm USB VID **0x05c6**; Linux hosts need
  udev rules / group permissions for that VID or the flasher hangs.
- Troubleshooting: use a native USB port (not hub), different cable; if "No space
  left on device", use `--temp-dir /path/to/larger/disk`.

## Debug UART (for observing boot)
- Connector: **JCTL**. Logic level **1.8 V** — requires a compatible USB-TTL
  converter (a 3.3/5 V adapter can damage the board).
- Parameters: **115200 bps, 8N1**.
- Shows SPL/U-Boot/Kernel logs before SSH/ADB; can log in with Linux credentials.

## Consequences for our port
- We must NOT flash or modify bootloader/firmware partitions (safety rule 2).
- EDL jumper + Flasher CLI is the documented recovery if something goes wrong.
- Before any real-board boot test: back up existing partitions to the laptop and
  confirm the user has jumper wire + Flasher CLI/image available.
- Prefer `fastboot boot <img>` (RAM-only) over flashing. Whether U-Boot 2026.01
  on this board exposes fastboot is **unverified**; checking requires a reboot
  into the bootloader, so we must ask the user first.
