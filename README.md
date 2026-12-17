<p align="center">
  <img src="proxmox-macmini-t2-banner.png"
       alt="Proxmox Mac mini T2 Kernel"
       width="100%">
</p>

# Proxmox Mac mini T2 Kernel

Personal kernel builds for **Mac mini 2018 (Macmini8,1)** running Proxmox on Debian Trixie.

- **Patches:** T2 Linux AppleSMC 3001–3006 + 3008, for sensors and fan support.
- **Builds:** upstream checks every 6 hours; automatic prereleases after successful compilation.

Builds from main are published only as prereleases. The scheduled job never changes Latest. After testing a candidate on a spare Macmini8,1, use **Promote existing T2 release** with its exact tag and hardware confirmation. A checksum verifies file integrity, not bootability or authenticity. Never install a candidate unattended on a production host.

Run `bash tests/build-guards.sh` on Linux with Git, Python 3 and dpkg to exercise the source and package checks.

## Install
Download both `.deb` files and `SHA256SUMS` from [Releases](https://github.com/barzag/proxmox-macmini-t2-kernel/releases). In a new empty directory containing only those three files, as root:

    sha256sum --strict -c SHA256SUMS && \
      apt install ./*.deb

Reboot and check `uname -r`. Keep a working kernel and local console access: builds are not hardware-validated or Secure Boot signed.

## Recovery
If boot fails, select the previous kernel from the boot menu.

Thanks to [Proxmox](https://www.proxmox.com/) and [T2 Linux](https://github.com/t2linux/linux-t2-patches).
