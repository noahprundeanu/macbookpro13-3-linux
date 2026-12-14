#!/usr/bin/env python3
"""wifi-srom: dump the BCM43602's external calibration SROM (1024 words).

Unbinds brcmfmac for a few seconds (the chip is then reset and idle), points the
BAR0 window at ChipCommon, prints the ID and SROM/OTP status registers, reads
words 0-511 from the SROM shadow at 0x800 and words 512-1023 through the SROM
controller (as the macOS driver does), then restores everything and rebinds.
Full dump goes to /root/wifi-srom.txt. The CRC-8 over all 1024 words should
give Broadcom's good value 0x9f.
"""
import ctypes, mmap, os, struct, sys, time

BDF = '0000:03:00.0'
D = f'/sys/bus/pci/devices/{BDF}'
DRV = '/sys/bus/pci/drivers/brcmfmac'
OUT = '/root/wifi-srom.txt'
CC = 0x18000000   # ChipCommon backplane address
WIN = 0x80        # BAR0 window register (PCI config space)

log = []
def p(s=''):
    print(s); log.append(s)

def sysw(path, val):
    with open(path, 'w') as f:
        f.write(val)

bound = os.path.exists(D + '/driver')
pc_orig = open(D + '/power/control').read().strip()
cfg = os.open(D + '/config', os.O_RDWR)
rd = lambda o: struct.unpack('<I', os.pread(cfg, 4, o))[0]
wr = lambda o, v: os.pwrite(cfg, struct.pack('<I', v), o)
win_orig = None
enabled_here = False
try:
    if bound:
        sysw(DRV + '/unbind', BDF)
        time.sleep(1)
    sysw(D + '/power/control', 'on')
    time.sleep(0.2)
    if not rd(4) & 2:
        sysw(D + '/enable', '1'); enabled_here = True
    cap = rd(0x34) & 0xff
    while cap:
        if rd(cap) & 0xff == 1:
            pmcsr = rd(cap + 4) & 3
            break
        cap = (rd(cap) >> 8) & 0xff
    else:
        pmcsr = 0
    if pmcsr:
        sys.exit(f'device is in D{pmcsr}, not D0; nothing read')

    win_orig = rd(WIN)
    wr(WIN, CC)
    if rd(WIN) != CC:
        sys.exit('BAR0 window did not take; nothing read')
    fd = os.open(D + '/resource0', os.O_RDWR | os.O_SYNC)
    mm = mmap.mmap(fd, 0x1000, mmap.MAP_SHARED, mmap.PROT_READ | mmap.PROT_WRITE)
    base = ctypes.addressof(ctypes.c_char.from_buffer(mm))
    r32 = lambda o: ctypes.c_uint32.from_address(base + o).value
    r16 = lambda o: ctypes.c_uint16.from_address(base + o).value
    def w32(o, v):
        ctypes.c_uint32.from_address(base + o).value = v

    chipid = r32(0)
    p(f'chipid 0x{chipid:08x} (chip 0x{chipid & 0xffff:x} = {chipid & 0xffff}, rev {(chipid >> 16) & 0xf})')
    if chipid & 0xffff != 0xaa52:
        sys.exit('not a BCM43602 at ChipCommon; stopping')
    regs = {'capabilities': 0x04, 'otpstatus': 0x10, 'otpcontrol': 0x14, 'otplayout': 0x1c,
            'chipcontrol': 0x28, 'chipstatus': 0x2c, 'cap_ext': 0xac, 'sromcontrol': 0x190}
    v = {k: r32(o) for k, o in regs.items()}
    p(' '.join(f'{k}=0x{x:08x}' for k, x in v.items()))
    sc = v['sromcontrol']
    p(f'external SROM present: {bool(sc & 1)}  OTP present: {bool(sc & 0x20)}  OTP selected: {bool(sc & 0x10)}'
      f'  chipstatus bit1 (SROM strap): {bool(v["chipstatus"] & 2)}')

    def dump(tag):
        # words 0-511 come from the shadow; macOS (sprom_read_pci) reads words
        # above 511 through the SROM controller: sromaddress = byte address,
        # sromcontrol = START|READ, wait for BUSY to clear, read sromdata.
        w = [r16(0x800 + 2 * i) for i in range(512)]
        for i in range(512, 1024):
            w32(0x194, 2 * i)
            w32(0x190, 0x80000000)
            for _ in range(1000):
                if not r32(0x190) & 0x80000000:
                    break
            else:
                p(f'SROM controller timed out at word {i}; stopping there')
                break
            w.append(r32(0x198) & 0xffff)
        b = b''.join(struct.pack('<H', x) for x in w)
        log.append(f'== {tag}')
        for i in range(0, len(b), 32):
            log.append(f'{i // 2:04x}w: {b[i:i + 32].hex()}')
        used = sum(1 for x in b if x not in (0, 0xff))
        mac = ':'.join(f'{x:02x}' for i in (72, 73, 74) for x in (w[i] >> 8, w[i] & 0xff))
        p(f'{tag}: {len(w)} words, {used} non-blank bytes, last word 0x{w[-1]:04x} '
          f'(low byte = SROM revision); MAC in words 72-74 (rev 12 layout): {mac}')
        p(f'  first bytes: {b[:48].hex()}')

    dump('srom')
    p(f'sromcontrol after: 0x{r32(0x190):08x}')
    del r32, r16, w32
finally:
    if win_orig is not None:
        wr(WIN, win_orig)
    if enabled_here:
        sysw(D + '/enable', '0')
    sysw(D + '/power/control', pc_orig)
    if bound:
        time.sleep(0.5)
        sysw(DRV + '/bind', BDF)
    with open(OUT, 'w') as f:
        f.write('\n'.join(log) + '\n')
    print(f'full dump: {OUT}; brcmfmac rebound: {bound}')
