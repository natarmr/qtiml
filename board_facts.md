
## Probe run: 2026-12-09T07:50:18Z

### Connection & identity
uid=1000(arduino) gid=1000(arduino) groups=1000(arduino),4(adm),20(dialout),27(sudo),29(audio),44(video),100(users),101(netdev),102(bluetooth),103(docker),987(sysupgrade),991(render),995(input),1001(gpiod)

uno-q

Linux uno-q 6.16.7-g0dd6551ae96b #1 SMP PREEMPT Wed Dec 10 14:36:39 UTC 2025 aarch64 GNU/Linux

PRETTY_NAME="Debian GNU/Linux 13 (trixie)"
NAME="Debian GNU/Linux"
VERSION_ID="13"
VERSION="13 (trixie)"

### CPU (/proc/cpuinfo)
processor	: 0
BogoMIPS	: 38.40
Features	: fp asimd evtstrm aes pmull sha1 sha2 crc32 cpuid
CPU implementer	: 0x51
CPU architecture: 8
CPU variant	: 0xa
CPU part	: 0x801
CPU revision	: 4
processor	: 1
BogoMIPS	: 38.40
Features	: fp asimd evtstrm aes pmull sha1 sha2 crc32 cpuid
CPU implementer	: 0x51
CPU architecture: 8
CPU variant	: 0xa
CPU part	: 0x801
CPU revision	: 4
processor	: 2
BogoMIPS	: 38.40
Features	: fp asimd evtstrm aes pmull sha1 sha2 crc32 cpuid
CPU implementer	: 0x51
CPU architecture: 8
CPU variant	: 0xa
CPU part	: 0x801
CPU revision	: 4
processor	: 3
BogoMIPS	: 38.40
Features	: fp asimd evtstrm aes pmull sha1 sha2 crc32 cpuid
CPU implementer	: 0x51
CPU architecture: 8
CPU variant	: 0xa
CPU part	: 0x801
CPU revision	: 4

### Memory
MemTotal:        3757952 kB
MemFree:         2927996 kB
MemAvailable:    3294464 kB

initrd=\a3cfdcbfa9ad463e89f8a1f9bd9a5dd4\6.16.7-g0dd6551ae96b\initrd.img-6.16.7-g0dd6551ae96b root=UUID=c48ab2f0-e34d-47ec-ac1f-ce52371e661f clk_ignore_unused pd_ignore_unused audit=0 deferred_probe_timeout=30 systemd.machine_id=a3cfdcbfa9ad463e89f8a1f9bd9a5dd4

### DRAM layout (device tree memory nodes)
/proc/device-tree/memory@40000000:
 0000004000000000 0000a03d00000000
 0000008000000000 0000004000000000
 000000c000000000 0000008000000000

### /proc/iomem (System RAM lines)
00000000-00000000 : System RAM
00000000-00000000 : reserved
00000000-00000000 : System RAM
00000000-00000000 : reserved
00000000-00000000 : System RAM
00000000-00000000 : reserved
00000000-00000000 : System RAM
00000000-00000000 : reserved
00000000-00000000 : System RAM
00000000-00000000 : reserved
00000000-00000000 : System RAM
00000000-00000000 : reserved
00000000-00000000 : System RAM
00000000-00000000 : System RAM
00000000-00000000 : reserved
00000000-00000000 : System RAM
  00000000-00000000 : reserved
  00000000-00000000 : reserved
  00000000-00000000 : reserved
  00000000-00000000 : reserved

### Device tree: board, PSCI, CPUs, console
model: Arduino SA,Imola
compatible: arduino,imola qcom,qcm2290 qcom,qrb2210 
psci compatible: arm,psci-1.0
psci method: smc
stdout-path: serial0:115200n8
u-boot version: 2026.01-rc3-g572d34ccadb9
/proc/device-tree/cpus/cpu@0: arm,cortex-a53 
/proc/device-tree/cpus/cpu@1: arm,cortex-a53 
/proc/device-tree/cpus/cpu@2: arm,cortex-a53 
/proc/device-tree/cpus/cpu@3: arm,cortex-a53 

### UART / serial nodes in the device tree

### CPU frequency
/sys/devices/system/cpu/cpu0/cpufreq cur=1612800 min=300000 max=2016000 gov=schedutil
/sys/devices/system/cpu/cpu1/cpufreq cur=2016000 min=300000 max=2016000 gov=schedutil
/sys/devices/system/cpu/cpu2/cpufreq cur=1420800 min=300000 max=2016000 gov=schedutil
/sys/devices/system/cpu/cpu3/cpufreq cur=1420800 min=300000 max=2016000 gov=schedutil

### Thermal zones (current / trips)
/sys/class/thermal/thermal_zone0 mapss-thermal temp=35100
    trip_point_0_temp=90000
    trip_point_1_temp=95000
    trip_point_2_temp=110000
/sys/class/thermal/thermal_zone1 video-thermal temp=35500
    trip_point_0_temp=90000
    trip_point_1_temp=95000
    trip_point_2_temp=110000
/sys/class/thermal/thermal_zone2 wlan-thermal temp=35500
    trip_point_0_temp=90000
    trip_point_1_temp=95000
    trip_point_2_temp=110000
/sys/class/thermal/thermal_zone3 cpuss0-thermal temp=37300
    trip_point_0_temp=90000
    trip_point_1_temp=95000
    trip_point_2_temp=110000
/sys/class/thermal/thermal_zone4 cpuss1-thermal temp=37300
    trip_point_0_temp=90000
    trip_point_1_temp=95000
    trip_point_2_temp=110000
/sys/class/thermal/thermal_zone5 mdm0-thermal temp=35800
    trip_point_0_temp=90000
    trip_point_1_temp=95000
    trip_point_2_temp=110000
/sys/class/thermal/thermal_zone6 mdm1-thermal temp=35800
    trip_point_0_temp=90000
    trip_point_1_temp=95000
    trip_point_2_temp=110000
/sys/class/thermal/thermal_zone7 gpu-thermal temp=36100
    trip_point_0_temp=90000
    trip_point_1_temp=95000
    trip_point_2_temp=110000
/sys/class/thermal/thermal_zone8 hm-center-thermal temp=36100
    trip_point_0_temp=90000
    trip_point_1_temp=95000
    trip_point_2_temp=110000
/sys/class/thermal/thermal_zone9 camera-thermal temp=36100
    trip_point_0_temp=90000
    trip_point_1_temp=95000
    trip_point_2_temp=110000

### Storage / partitions
NAME              SIZE TYPE FSTYPE MOUNTPOINTS
mmcblk0          29.1G disk        
├─mmcblk0p1       3.5M part        
├─mmcblk0p2       3.5M part        
├─mmcblk0p3       128K part        
├─mmcblk0p4       128K part        
├─mmcblk0p5         4M part        
├─mmcblk0p6         4M part        
├─mmcblk0p7       512K part        
├─mmcblk0p8       512K part        
├─mmcblk0p9       512K part        
├─mmcblk0p10      512K part        
├─mmcblk0p11        4M part        
├─mmcblk0p12        4M part        
├─mmcblk0p13        8M part        
├─mmcblk0p14        8M part        
├─mmcblk0p15        1M part        
├─mmcblk0p16        1M part        
├─mmcblk0p17        4K part        
├─mmcblk0p18      512K part        
├─mmcblk0p19      512K part        
├─mmcblk0p20        4M part        
├─mmcblk0p21        4M part        
├─mmcblk0p22       32M part        
├─mmcblk0p23       32M part        
├─mmcblk0p24        1M part        
├─mmcblk0p25        1M part        
├─mmcblk0p26        1M part        
├─mmcblk0p27        1M part        
├─mmcblk0p28        8K part        
├─mmcblk0p29        2M part        
├─mmcblk0p30        2M part        
├─mmcblk0p31        2M part        
├─mmcblk0p32        2M part        
├─mmcblk0p33       32M part        
├─mmcblk0p34        1M part        
├─mmcblk0p35        1M part        
├─mmcblk0p36      512K part        
├─mmcblk0p37      128K part        
├─mmcblk0p38      128K part        
├─mmcblk0p39      128K part        
├─mmcblk0p40      128K part        
├─mmcblk0p41       64K part        
├─mmcblk0p42       64K part        
├─mmcblk0p43      512K part        
├─mmcblk0p44      128M part        
├─mmcblk0p45        4K part        
├─mmcblk0p46        1M part        
├─mmcblk0p47      256K part        
├─mmcblk0p48        8M part        
├─mmcblk0p49     32.6M part        
├─mmcblk0p50        4K part        
├─mmcblk0p51        1M part        
├─mmcblk0p52        8M part        
├─mmcblk0p53        2M part        
├─mmcblk0p54       64M part        
├─mmcblk0p55      128K part        
├─mmcblk0p56       32K part        
├─mmcblk0p57       32K part        
├─mmcblk0p58       32K part        
├─mmcblk0p59       25K part        
├─mmcblk0p60      512K part        
├─mmcblk0p61        1M part        
├─mmcblk0p62      512K part        
├─mmcblk0p63        2M part        
├─mmcblk0p64        2M part        
├─mmcblk0p65        2M part        
├─mmcblk0p66      128K part        
├─mmcblk0p67      512M part vfat   /boot/efi
├─mmcblk0p68       10G part ext4   /
└─mmcblk0p69     18.2G part ext4   /home/arduino
mmcblk0boot0        4M disk        
├─mmcblk0boot0p1    4K part        
├─mmcblk0boot0p2    4K part        
└─mmcblk0boot0p3    4M part        
mmcblk0boot1        4M disk        
├─mmcblk0boot1p1    2K part        
└─mmcblk0boot1p2    4M part        
zram0             1.8G disk swap   [SWAP]

abl_a abl_b apdp bdaddr boot_a boot_b catecontentfv catefv cateloader CDT ddr_a ddr_b devcfg_a devcfg_b devinfo dip efi featenabler_a featenabler_b frp fsc fsg hyp_a hyp_b imagefv_a imagefv_b keymaster_a keymaster_b keystore last_grow limits logdump logfs mdtp_a mdtp_b mdtpsecapp_a mdtpsecapp_b misc misc_boot modemst1 modemst2 multiimgoem_a multiimgoem_b multiimgqti persist qupfw_a qupfw_b rawdump recoveryinfo rootfs rpm_a rpm_b secdata splash spunvm ssd storsec toolsfv tz_a tz_b uefi_a uefi_b uefi_dtb_a uefi_dtb_b uefisecapp_a uefisecapp_b uefivarstore userdata wlanaddr xbl_a xbl_b xbl_config_a xbl_config_b 

### Boot
total 38236
drwxr-xr-x  3 root root     4096 Dec 10 14:42 .
drwxr-xr-x 18 root root     4096 Dec 10 15:09 ..
-rw-r--r--  1 root root   310703 Dec 10 14:18 config-6.16.7-g0dd6551ae96b
drwxr-xr-x  6 root root     4096 Jan  1  1970 efi
-rw-r--r--  1 root root 16394729 Dec 10 14:42 initrd.img-6.16.7-g0dd6551ae96b
-rw-r--r--  1 root root  7873440 Dec 10 14:18 System.map-6.16.7-g0dd6551ae96b
-rwxr-xr-x  1 root root 14553600 Dec 10 14:18 vmlinuz-6.16.7-g0dd6551ae96b

ttyMSM0              -W- (EC  p  )  239:0
tty0                 -WU (E   p  )    4:7

root         555  0.0  0.0   7712  2216 tty1     Ss+  15:09   0:00 /sbin/agetty -o -- \u --noreset --noclear - linux
root         557  0.0  0.0   7324  2396 ttyMSM0  Ss+  15:09   0:00 /sbin/agetty -o -- \u --noreset --noclear --keep-baud 115200,57600,38400,9600 - vt220
[    0.000000] efi: EFI v2.11 by Das U-Boot
[    0.000000] efi: ESRT=0x12ed04040 RTPROP=0x12ed06040 SMBIOS 3.0=0x12fe0f000 RNG=0x12ecac040 INITRD=0x12ecad040 MEMRESERVE=0x12ecf0040 
[    0.000000] OF: reserved mem: 0x0000000045700000..0x0000000045cfffff (6144 KiB) nomap non-reusable hyp@45700000
[    0.000000] OF: reserved mem: 0x0000000045e00000..0x0000000045f3ffff (1280 KiB) nomap non-reusable xbl-aop@45e00000
[    0.000000] OF: reserved mem: 0x0000000045fff000..0x0000000045ffffff (4 KiB) nomap non-reusable sec-apps@45fff000
[    0.000000] OF: reserved mem: 0x0000000046000000..0x00000000461fffff (2048 KiB) nomap non-reusable smem@46000000
[    0.000000] OF: reserved mem: 0x000000004ab00000..0x00000000513fffff (107520 KiB) nomap non-reusable modem@4ab00000
[    0.000000] OF: reserved mem: 0x0000000051400000..0x00000000518fffff (5120 KiB) nomap non-reusable video@51400000
[    0.000000] OF: reserved mem: 0x0000000051900000..0x00000000519fffff (1024 KiB) nomap non-reusable wlan-msa@51900000
[    0.000000] OF: reserved mem: 0x0000000051a00000..0x00000000535fffff (28672 KiB) nomap non-reusable adsp@51a00000
[    0.000000] OF: reserved mem: 0x0000000053600000..0x000000005360ffff (64 KiB) nomap non-reusable ipa-fw@53600000
[    0.000000] OF: reserved mem: 0x0000000053610000..0x0000000053614fff (20 KiB) nomap non-reusable ipa-gsi@53610000
[    0.000000] Reserved memory: created DMA memory pool at 0x0000000053615000, size 0 MiB
[    0.000000] OF: reserved mem: initialized node zap@53615000, compatible id shared-dma-pool
[    0.000000] OF: reserved mem: 0x0000000053615000..0x0000000053616fff (8 KiB) nomap non-reusable zap@53615000
[    0.000000] OF: reserved mem: 0x000000005cf00000..0x000000005cffffff (1024 KiB) nomap non-reusable dpfs-data@5cf00000
[    0.000000] OF: reserved mem: 0x0000000060000000..0x00000000638fffff (58368 KiB) nomap non-reusable reserved@60000000
[    0.000000] OF: reserved mem: 0x0000000089b01000..0x0000000089d00fff (2048 KiB) nomap non-reusable memory@89b01000
[    0.000000] cma: Reserved 32 MiB at 0x00000000fe000000
[    0.000000] psci: probing for conduit method from DT.
[    0.000000] psci: PSCIv1.0 detected in firmware.
[    0.000000] psci: Using standard PSCI v0.2 function IDs
[    0.000000] psci: MIGRATE_INFO_TYPE not supported.
[    0.000000] psci: SMC Calling Convention v1.1
[    0.000000] psci: OSI mode supported.
[    0.000000] psci: [Firmware Bug]: failed to set PC mode: -3
[    0.006303] Remapping and enabling EFI services.
[    0.010630] Memory: 3701420K/4155392K available (18240K kernel code, 5334K rwdata, 12648K rodata, 3200K init, 751K bss, 416648K reserved, 32768K cma-reserved)
[    0.030701] Serial: AMBA PL011 UART driver
[    0.033366] CPUidle PSCI: Initialized CPU PM domain topology using OSI mode
[    0.040941] /soc@0/phy@1615000: Fixed dependency cycle(s) with /soc@0/geniqup@4ac0000/i2c@4a84000/encoder@58/connector
[    0.041135] /soc@0/geniqup@4ac0000/i2c@4a84000/encoder@58: Fixed dependency cycle(s) with /soc@0/display-subsystem@5e00000/dsi@5e94000
[    0.041187] /soc@0/geniqup@4ac0000/i2c@4a84000/encoder@58/connector: Fixed dependency cycle(s) with /soc@0/phy@1615000
[    0.041227] /soc@0/geniqup@4ac0000/i2c@4a84000/encoder@58/connector: Fixed dependency cycle(s) with /soc@0/usb@4ef8800/usb@4e00000
[    0.041333] /soc@0/usb@4ef8800/usb@4e00000: Fixed dependency cycle(s) with /soc@0/geniqup@4ac0000/i2c@4a84000/encoder@58/connector
[    0.041575] /soc@0/display-subsystem@5e00000/dsi@5e94000: Fixed dependency cycle(s) with /soc@0/geniqup@4ac0000/i2c@4a84000/encoder@58
[    0.046466] /soc@0/phy@1615000: Fixed dependency cycle(s) with /soc@0/geniqup@4ac0000/i2c@4a84000/encoder@58/connector
[    0.051413] /soc@0/geniqup@4ac0000/i2c@4a84000/encoder@58: Fixed dependency cycle(s) with /soc@0/display-subsystem@5e00000/dsi@5e94000
[    0.051520] /soc@0/geniqup@4ac0000/i2c@4a84000/encoder@58/connector: Fixed dependency cycle(s) with /soc@0/phy@1615000
[    0.051593] /soc@0/geniqup@4ac0000/i2c@4a84000/encoder@58/connector: Fixed dependency cycle(s) with /soc@0/usb@4ef8800/usb@4e00000
[    0.052156] /soc@0/usb@4ef8800/usb@4e00000: Fixed dependency cycle(s) with /soc@0/geniqup@4ac0000/i2c@4a84000/encoder@58/connector
[    0.054747] /soc@0/display-subsystem@5e00000/dsi@5e94000: Fixed dependency cycle(s) with /soc@0/geniqup@4ac0000/i2c@4a84000/encoder@58
[    0.061129] HugeTLB: 0 KiB vmemmap can be freed for a 1.00 GiB page
[    0.061149] HugeTLB: 0 KiB vmemmap can be freed for a 32.0 MiB page
[    0.061169] HugeTLB: 0 KiB vmemmap can be freed for a 2.00 MiB page

### USB gadget / UDC
4e00000.usb
configured
g1

### Memory bandwidth (measured, Phase 0-C)
`a64/membw.s` - streaming 128-bit read pass over a pre-faulted anonymous
mapping, total footprint 512 MiB split across N processes pinned to distinct
cores (taskset), 3 runs each, 2026-12-09:

| procs | per-run aggregate GB/s |
|---:|---|
| 1 | 5.27 - 5.32 |
| 2 | 8.12 - 8.69 |
| 3 | 9.66 - 9.88 |
| 4 | 8.70 - 9.78 |

Ceiling ~9.8 GB/s aggregate. Q8_0 Qwen3-0.6B is ~614 MB read per token, so the
theoretical decode ceiling is ~16 tok/s at 4 cores, ~8.6 tok/s at 1 core
before any kernel inefficiency.

### Open / unverified
- `/proc/iomem` real addresses: hidden from non-root (all zeros). DRAM base
  0x40000000 from device tree; detailed reserved map from dmesg.
- fastboot availability: U-Boot 2026.01 is the bootloader, but fastboot
  support is untested (would require rebooting the board).
- boot_a/boot_b image format: partitions exist (Android-style GPT), but block
  devices are root-only, so not inspectable yet.
- Board sudo requires a password; adb shell is user `arduino`.
- Debug UART: /soc@0/geniqup@4ac0000/serial@4a90000 ("qcom,geni-debug-uart",
  0x04a90000, console ttyMSM0, 115200n8). Physical access is via the JCTL
  header pins (1.8 V logic level per Arduino's pinout warning).
