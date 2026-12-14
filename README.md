# Linux on the MacBookPro13,3 (15-inch, late 2016, A1707)

Fixes for suspend, USB-C, idle power and 5 GHz Wi-Fi on the 15-inch 2016 MacBook Pro with Touch Bar.
Worked out over about six days of testing on one machine; the dead ends are listed under
[Things that did not work](#things-that-did-not-work) so you don't have to repeat them. Each fix lives in
its own folder with an `install.sh` and an `uninstall.sh`, and each section below says what was wrong,
why, how to check it worked and how to undo it.

The headline finding is the Wi-Fi one: **the BCM43602 loses 5 GHz after every suspend because Apple's
EFI sets up the card's 5 GHz front-end pins at cold boot, and nothing on Linux does.** Putting those
pins back after a wake fixes it. The symptom has been reported before (for example Launchpad bug 1872252),
but we did not find this cause described anywhere.

## Status

| Area | Before | After | Folder |
|---|---|---|---|
| 5 GHz Wi-Fi after wake | 2.4 GHz only until a reboot | 5 GHz after every wake | `wifi-5ghz-resume/` |
| Suspend (S3), USB-C after wake | All USB-C ports dead after wake | Both controllers come back | `suspend/` |
| Sound after wake | "Dummy Output" | Speakers work | `sound-after-suspend/` + `suspend/` |
| USB-C hotplug | A device plugged in after boot is not seen | Detected on every plug | `usb-c-hotplug/` |
| Idle power | 14.3 W (panel on the Radeon) | 8.2 W (panel on Intel, Radeon off) | `radeon-off/` |
| Thunderbolt link power saving | ASPM off on the Thunderbolt links | L1 on, about 1.4 W less CPU package power | `thunderbolt-aspm-l1/` (testing) |
| Touch Bar, speakers | Not working | Working | existing projects, see [Prerequisites](#prerequisites) |

Not solved: with the charger plugged in, the machine wakes 3 to 4 seconds after suspending (harmless on
AC; lid-close suspend is set to ignore AC). External displays over USB-C were not tested; they probably
need the Radeon, so use the "Radeon on" boot entry for them.

## Tested on

- MacBookPro13,3 (A1707), Core i7 Skylake, Radeon Pro 455, Intel HD 530, T1 chip, BCM43602 rev 2 Wi-Fi
- Omarchy (Arch Linux), kernel `linux-omarchy` 7.2.15, Limine boot loader, LUKS on btrfs, Hyprland
- macOS 12 still installed on its own partition (useful for recovery, and for the NVRAM command)
- Kernel command line additions: `acpi_osi=Darwin pcie_port_pm=force` (all suspend testing used them;
  `suspend/install.sh` adds them), `apple_gmux.force_igd=1` (section 5) and the Touch Bar guide's
  module blacklist

Nothing here has been tried on other models. The 15-inch 2017 (MacBookPro14,3) is very similar and the
13-inch 2016/2017 Touch Bar models share the Wi-Fi chip, but PCI addresses, GPIO pads and register values
may differ. The install scripts refuse to run on anything that does not report `MacBookPro13,3` unless you
set `FORCE=1`. Most of these scripts write to hardware registers; read each one before running it.

## Prerequisites

- **Touch Bar:** [nohzafk/omarchy-macbookpro-t1](https://github.com/nohzafk/omarchy-macbookpro-t1)
  (Omarchy guide for T1 Macs; its `touchbar.service` loads the iBridge driver after boot).
  Keep the T1 firmware: never let an installer reformat the EFI partition.
- **Speakers:** [davidjo/snd_hda_macbookpro](https://github.com/davidjo/snd_hda_macbookpro), installed with
  `sudo ./install.cirrus.driver.sh -i` (DKMS). Keep the cloned folder; DKMS builds from it.
- **Wi-Fi NVRAM file:** without one the BCM43602 only does 2.4 GHz. We use the `brcmfmac43602-pcie.txt`
  from the guide above, installed in `/lib/firmware/brcm/`.
- Packages: `acpi_call-dkms` (suspend hook), `pciutils` (`setpci`), `python3`.

---

## 1. 5 GHz Wi-Fi after wake

**Symptom.** After a cold boot the card connects on 5 GHz. After any suspend it falls back to 2.4 GHz:
5 GHz networks still show up in a scan at full strength, but every join attempt times out
(`ASSOC-REJECT status_code=16`). Only a reboot brings 5 GHz back.

**What it is not.** All of these were tried after a wake and none helped: reloading the driver, a PCIe
bus reset, unloading the driver before suspend, removing the card from the PCI bus, regulatory domain
changes, `feature_disable=0x82000`, Wake-on-WLAN, and Broadcom's `wl` driver (which does not support this
chip). Reloading the driver *without* a power loss keeps 5 GHz; cutting the card's
power through its ACPI methods (`APPD`/`APPU`) breaks it exactly like a suspend.

**Cause.** At cold boot, Apple's EFI configures the BCM43602's front-end control pins. The Linux firmware
never does this. The setting survives the driver's own chip reset, but not a power loss. We compared the
chip's registers after a fresh boot and after a suspend, with the driver detached both times:

| Register (ChipCommon) | Fresh boot | After suspend |
|---|---|---|
| chipcontrol (0x28) | `01400090` | `01000000` |
| gpioout (0x64) | `00006006` | `00000006` |
| gpioouten (0x68) | `00007007` | `00000007` |
| PMU chipcontrol[2] (0x650/0x654) | `903aaa2a` | `d032aa2a` |

So at boot GPIO 12 to 14 are outputs (12 low, 13 and 14 high) and three extra pin-mux bits are set in
chipcontrol (bits 4, 7 and 22). After a suspend those pins are plain inputs. They almost certainly drive
the external 5 GHz power amplifier, which fits a card that can still receive on 5 GHz but cannot transmit.

**Fix.** `wifi-fem` runs after every wake. It waits for brcmfmac to finish its own post-resume restart,
detaches the driver, writes the four fresh-boot values back through the card's BAR0 window, and reattaches
the driver. Wi-Fi drops for about 3 seconds after each wake while this happens.

```
sudo wifi-5ghz-resume/install.sh
```

Installs `/usr/local/sbin/wifi-fem` and the wake hook `/usr/lib/systemd/system-sleep/wifi-fem`. The hook
starts the fix as a background job so the wake itself is not delayed.

**Check** after a suspend and wake:

```
journalctl -b -t wifi-fem          # before: chipcontrol=01000000 ... after: chipcontrol=01400090 ... brcmfmac rebound
iw dev wlp3s0 link | grep freq     # above 5000 on a 5 GHz network
```

**Undo:** `sudo wifi-5ghz-resume/uninstall.sh`.

**Other Macs with a BCM43602** (2015 15-inch MacBook Pro, the 13-inch and 2017 Touch Bar models) may have
the same problem with different pins. `tools/wifi-regs.py` measures it: run `sudo tools/wifi-regs.py good`
after a fresh boot, suspend and wake, then `sudo tools/wifi-regs.py bad`; it prints the registers that
changed. Counters (0x614, 0x66c, 0x674, 0x6c8, 0x6cc) always differ and can be ignored. If your values
differ from the table above, change the constants in `wifi-fem` before installing.

### Why the NVRAM file cannot fix this

We also tried the obvious alternative, giving the firmware the card's real calibration:

- The Linux firmware (7.35.177.61 from 2015, the only full-MAC build for this chip) never reads the card's
  calibration storage. Its reported permanent MAC address is Broadcom's placeholder `00:90:4c:0d:f4:3e`
  from the firmware's built-in reference-board settings, in every state.
- The calibration is on an external 16 kbit SROM (format revision 12, 1024 words, CRC valid).
  `tools/wifi-srom.py` dumps it: words 0 to 511 come from the ChipCommon shadow at 0x800, and the rest are
  read one word at a time through the SROM controller, the same way the macOS driver does it.
- Decoded into NVRAM variables, it makes this firmware fail to start. Testing groups of variables showed
  that the 5 GHz power-amplifier tables (`pa5ga*`, `pa5g40a*`, `pa5g80a*`) and the max-power values
  (`maxp2ga*`, `maxp5gb*a*`) are what it rejects. Everything else, including `sromrev=12` and `pa2ga*`,
  is accepted.
- The NVRAM file from the guide turns out to be another 2016/2017 MacBook Pro's SROM dump (most values
  match ours exactly) with exactly those lines removed and the board identity swapped for Broadcom's
  reference board, probably for the same reason.

So the firmware runs on generic amplifier values no matter what, and the front-end pin setup is the part
that actually decides whether 5 GHz transmits.

---

## 2. Suspend (S3) and USB-C after wake

**Symptom.** After a wake every USB-C port is dead: no Thunderbolt USB controllers and PCIe links at x0.

**Cause.** The two Alpine Ridge (JHL6540) Thunderbolt chips expect to be told before power goes away.
macOS sends a Go2Sx handshake to each chip's upstream bridge and then calls the ACPI method `SXFP(0)`.
Linux does neither, so the chips come back in a state the PCI core cannot use.

**Fix.** A systemd sleep hook:

- **Before suspend (inline):** unbind the `thunderbolt` driver from both NHIs (06:00.0, 7c:00.0); on each
  upstream bridge (04:00.0, 7a:00.0) write 0x5 to config register 0x54c, poll 0x548 until its low byte is
  5, then write 0; call `\_SB.PCI0.PEG{1,2}.UPSB.DSB0.NHI0.SXFP 0` through `acpi_call`; set
  `d3cold_allowed=0` on every PCI device.
- **After wake (background, up to about 12 s):** drive the four power pads (PCH GPIO 0x01070004/05/07/08)
  low, release the two NHI pads, wait for each root port's link to train (up to three attempts), release
  the USB pads, then remove and rescan the bridges whose link came up. If neither link is up the rescan
  is skipped, because rescanning a dead link deadlocked the kernel once.

```
sudo pacman -S --needed acpi_call-dkms pciutils
sudo suspend/install.sh
sudo limine-update
```

The installer copies the hook and the two helper scripts, the lid-close setting, and a Limine drop-in
that adds `acpi_osi=Darwin pcie_port_pm=force` to the kernel command line. Reboot afterwards.

**Check:** `journalctl -b | grep TBSTEP` shows the Go2Sx acknowledgements, the link widths and
`resume-done usb ctrls 2`.

**Known issue:** on some wakes one of the two controllers stays down (`widths 0 4`) until a reboot.
The wakes after the USB-C hotplug fix brought both back, but that is only a handful of wakes.

**Boot requirement.** S3 resume also needs the Radeon out of the way: when booted through the EFI stub
(Omarchy's default), amdgpu cannot restore the Radeon Pro 455 after S3. With the Radeon powered off
(section 5) resume works through the normal boot. The alternative is a boot where Limine loads the kernel
itself (`ENABLE_UKI=no` in `/etc/default/limine`, then `sudo limine-mkinitcpio`), which also resumes but
keeps the Radeon driving the panel. Use it only with `gpu-power-prefs` left at the Radeon: without the EFI
stub the Intel GPU stays hidden, so a panel switched to Intel would stay dark.

**Lid close.** `suspend/zz-lid-suspend.conf` goes in `/etc/systemd/logind.conf.d/` (the installer puts it
there). It suspends on lid close on battery and ignores lid close on AC, because of the charger early wake.

---

## 3. Sound after wake

**Symptom.** After a wake there is no sound and PipeWire shows "Dummy Output".

**Cause.** The CS8409 codec loses the subsystem ID (0x106b3900 becomes the default 0x10138409) and the
pin defaults that the firmware programs at boot, so the davidjo driver no longer recognises the machine
and finds no outputs. A plain rebind fails with `-EINVAL`.

**Fix.** Two parts:

1. `sound-after-suspend/sound.patch` for davidjo's driver: when the codec reports 0x10138409 it is treated
   as 0x106b3900 and gets the good-boot pin defaults (speakers 0x24/0x25, headphone 0x2c, headset mic 0x3c,
   internal mic 0x44, every other pin "not connected").
2. `tb-audio` (installed by `suspend/install.sh`, run by the sleep hook after wake): unbind
   `snd_hda_intel` from 00:1f.3, reload `snd_hda_codec_cs8409`, bind again.

The patch applies cleanly to the upstream driver as of commit `1931615` (14 November 2026). Apply it in
your clone of the driver and rebuild. `dkms install --force` reuses the old build, so remove it first:

```
cd ~/snd_hda_macbookpro        # wherever you cloned it
git apply /path/to/sound-after-suspend/sound.patch
sudo dkms remove snd_hda_macbookpro/0.1 --all
sudo bash dkms.sh
```

A warning about `libcrypto.so.4` from module signing is harmless. Keep the clone: DKMS rebuilds from it
on kernel updates.

---

## 4. USB-C hotplug

**Symptom.** A USB device plugged into a USB-C port (directly or through an adapter) after boot is not
detected. It shows up only if it was plugged in at boot, or after a suspend and wake.

**Cause.** The Alpine Ridge USB controllers (8086:15d4) runtime-suspend when idle, and the PCI core then
also puts their parent bridge into D3, which takes the link down. A plug can no longer wake the controller.
Keeping the controllers fully awake fixes it but costs about 9.5 W.

**Fix.** A udev rule sets `d3cold_allowed=0` on those controllers. They still runtime-suspend (D3hot),
but the bridge stays up and the plug gets through. No measurable power cost.

```
sudo usb-c-hotplug/install.sh
```

**Check:** plug a USB stick into a USB-C adapter after boot; it should appear in `lsblk`.

---

## 5. Idle power: panel on Intel, Radeon off

**Symptom.** About 14 W at idle on battery. The firmware connects the internal panel to the Radeon, so the
Radeon is always powered, and amdgpu has no runtime power management for this GPU.

**Fix.** Three pieces:

1. **Apple NVRAM `gpu-power-prefs` = 1**, so the firmware connects the panel to the Intel GPU at power-on.
   The mainline `apple_gmux` driver has no `force_igd` option, so this is the only way to get the panel on
   Intel. The kernel's EFI stub already calls `apple_set_os` on this model, which makes the Intel GPU
   visible. `radeon-off/gpu-power-prefs.sh intel` sets it and saves the original value first.
2. **`radeon-off.service`** switches the Radeon off through `vga_switcheroo` (the gmux cuts its power)
   early in boot, before the desktop starts. Switching it off while the compositor has it open ends the
   session.
3. **The marker `apple_gmux.force_igd=1`** on the kernel command line. The kernel ignores it; the service
   only runs on boots that carry it, which is what makes a "Radeon on" fallback entry possible.

```
sudo radeon-off/install.sh
sudo limine-update
sudo radeon-off/gpu-power-prefs.sh intel
reboot
```

**Check:** `sudo cat /sys/kernel/debug/vgaswitcheroo/switch` shows `IGD:+:Pwr` and `DIS: :Off`.
Measured on battery at idle: 8.21 W, down from 14.31 W with the Radeon powered. Suspend and resume work
with the Radeon off. A few visual artifacts appear during boot.

**Fallback entry with the Radeon on** (for external displays, or anything that needs the dGPU). Add to
`/boot/limine.conf`; Limine's tools keep hand-made entries:

```
/Omarchy Radeon on
    protocol: efi
    path: boot():/EFI/Linux/omarchy_linux-omarchy.efi
    cmdline: <your default entry's command line from /proc/cmdline, without apple_gmux.force_igd=1>
```

systemd-stub accepts the loader's command line because Secure Boot is off. On that entry the switch shows
`DIS: :Pwr`; the panel stays on Intel either way, since the NVRAM setting picks the panel's GPU before the
boot menu.

**Undo:** `sudo radeon-off/uninstall.sh`, `sudo limine-update`, `sudo radeon-off/gpu-power-prefs.sh restore`,
reboot. From macOS: `sudo nvram fa4ce28d-b62f-4c99-9cc3-6815686e30f9:gpu-power-prefs=%00%00%00%00`.

---

## 6. Thunderbolt link ASPM L1 (testing)

The firmware's ACPI tables declare that the OS may not manage PCIe ASPM, so the kernel leaves it off on the
Thunderbolt links even though both ends support L1. `tb-aspm-l1` sets L1 directly with `setpci` on each CPU
root port and its Alpine Ridge upstream bridge, at boot and again after every wake (udev rule on 8086:1578).
CPU package power at idle dropped from 4.64 W to 3.26 W (RAPL). USB-C hotplug, charging and
suspend/resume still worked in the first checks; it has only been in use for a short time.

```
sudo thunderbolt-aspm-l1/install.sh
```

**Check:** `journalctl -b -t tb-aspm` shows `LnkCtl 0c42 0042` for both links. **Undo:** the uninstall
script, then reboot.

---

## Things that did not work

- Keeping the Thunderbolt USB controllers awake for hotplug: +9.5 W.
- Powering the Thunderbolt chips off at runtime: hung the machine.
- Radeon memory clock or power level tweaks: no saving.
- Switching the Radeon off while the compositor is running: ends the session.
- `pmc_core` package C-state counters always read 0% on this machine, even at 1.3 W package power;
  don't trust them here. The PCH LTR registers read as all ones.
- Broadcom's `wl` driver: loads but cannot attach to the BCM43602.
- macOS's Wi-Fi firmware: it is a split-MAC image, which brcmfmac cannot use.

## Upstream ideas

- **brcmfmac:** on Apple boards, save the chip's front-end pin setup at first probe and restore it after a
  power loss. That would fix 5 GHz after wake on every Mac with this card, without per-model values.
- **thunderbolt:** send the Go2Sx handshake and call `SXFP` for Alpine Ridge on Apple hardware before S3.
- **amdgpu:** resume of the Radeon Pro 455 after S3 when booted through the EFI stub.
- **snd_hda_macbookpro:** the sound patch, since the driver's own notes list suspend/resume as still open.

## Credits

- [davidjo/snd_hda_macbookpro](https://github.com/davidjo/snd_hda_macbookpro): the CS8409 sound driver.
- [nohzafk/omarchy-macbookpro-t1](https://github.com/nohzafk/omarchy-macbookpro-t1): Touch Bar on Omarchy and
  the NVRAM file.
- [Dunedan/mbp-2016-linux](https://github.com/Dunedan/mbp-2016-linux): years of shared state for these models.
- [Kernel bug 193121](https://bugzilla.kernel.org/show_bug.cgi?id=193121): the BCM43602 MacBook thread.
- The t2linux hybrid-graphics guide, for the `vga_switcheroo` approach to powering off the dGPU.

## License

The scripts are MIT licensed (see `LICENSE`). `sound-after-suspend/sound.patch` changes davidjo's driver,
which is GPL-2.0, so the patch is GPL-2.0 as well.

## Disclaimer

These scripts write to PCI configuration space, chip registers, ACPI methods and firmware NVRAM. They
worked on one machine. Read them before running, keep macOS or a live USB around for recovery, and use at
your own risk.
