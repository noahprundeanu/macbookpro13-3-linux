#!/usr/bin/env python3
"""wifi-regs: snapshot the BCM43602's ChipCommon, GPIO and PMU registers with
brcmfmac unbound (chip just reset by the driver), so a fresh-boot state can be
compared with an after-suspend state.  Usage: wifi-regs.py good|bad
Saves /root/wifi-regs-<tag>.txt; when both exist, prints the differences."""
import ctypes, mmap, os, struct, subprocess, sys, time

TAG = sys.argv[1] if len(sys.argv) > 1 else 'snap'
BDF = '0000:03:00.0'
D = f'/sys/bus/pci/devices/{BDF}'
DRV = '/sys/bus/pci/drivers/brcmfmac'
CC, WIN = 0x18000000, 0x80

def sysw(path, val):
    with open(path, 'w') as f:
        f.write(val)

susp = subprocess.run("journalctl -b --no-pager -o cat | grep -c 'PM: suspend entry'", shell=True,
                      capture_output=True, text=True).stdout.strip()
regs = {}
bound = os.path.exists(D + '/driver')
pc_orig = open(D + '/power/control').read().strip()
cfg = os.open(D + '/config', os.O_RDWR)
rd = lambda o: struct.unpack('<I', os.pread(cfg, 4, o))[0]
wr = lambda o, v: os.pwrite(cfg, struct.pack('<I', v), o)
win_orig = None
try:
    if bound:
        sysw(DRV + '/unbind', BDF)
        time.sleep(1)
    sysw(D + '/power/control', 'on')
    time.sleep(0.2)
    win_orig = rd(WIN)
    wr(WIN, CC)
    if rd(WIN) != CC:
        sys.exit('BAR0 window did not take; nothing read')
    fd = os.open(D + '/resource0', os.O_RDWR | os.O_SYNC)
    mm = mmap.mmap(fd, 0x1000, mmap.MAP_SHARED, mmap.PROT_READ | mmap.PROT_WRITE)
    base = ctypes.addressof(ctypes.c_char.from_buffer(mm))
    r32 = lambda o: ctypes.c_uint32.from_address(base + o).value
    def w32(o, v):
        ctypes.c_uint32.from_address(base + o).value = v
    if r32(0) & 0xffff != 0xaa52:
        sys.exit('not a BCM43602 at ChipCommon; stopping')
    # ChipCommon 0x000-0x1ff (core, GPIO, chipcontrol) and PMU 0x600-0x6ff
    for o in list(range(0x000, 0x200, 4)) + list(range(0x600, 0x700, 4)):
        regs[f'cc+{o:03x}'] = r32(o)
    # PMU indirect: chipcontrol (0x650/654), regcontrol (0x658/65c), pllcontrol (0x660/664)
    for name, a, d in (('pmu_chipctl', 0x650, 0x654), ('pmu_regctl', 0x658, 0x65c), ('pmu_pllctl', 0x660, 0x664)):
        save = r32(a)
        for i in range(16):
            w32(a, i)
            regs[f'{name}[{i:2d}]'] = r32(d)
        w32(a, save)
finally:
    if win_orig is not None:
        wr(WIN, win_orig)
    sysw(D + '/power/control', pc_orig)
    if bound:
        time.sleep(0.5)
        sysw(DRV + '/bind', BDF)

out = f'/root/wifi-regs-{TAG}.txt'
with open(out, 'w') as f:
    f.write(f'# suspends this boot: {susp}\n')
    for k, v in regs.items():
        f.write(f'{k} {v:08x}\n')
print(f'saved {len(regs)} registers to {out} (suspends this boot: {susp}); brcmfmac rebound: {bound}')

g, b = '/root/wifi-regs-good.txt', '/root/wifi-regs-bad.txt'
if os.path.exists(g) and os.path.exists(b):
    load = lambda p: dict(l.rstrip().rsplit(' ', 1) for l in open(p) if not l.startswith('#'))
    G, B = load(g), load(b)
    diff = [(k, G[k], B.get(k)) for k in G if G[k] != B.get(k)]
    print(f'differences good -> bad ({len(diff)}):')
    for k, x, y in diff:
        print(f'  {k}: {x} -> {y}')
