# Launch copy — developer preview / interest check

Historical draft. Not the current install guide or a release announcement. Use [INSTALL.md](../../INSTALL.md).



## Suggested title
UTR Enhanced — local web administration and custom LCD screens for the UniFi Travel Router (stock firmware)

## Community / Reddit post
I've been working on a side project called **UTR Enhanced** for the UniFi Travel Router. I like the idea of taking my home network and Teleport with me, but I also wanted a more traditional local router dashboard — the kind of visibility and control you get from OpenWrt-style administration, without replacing Ubiquiti's firmware.

The result is a browser-based interface that runs directly on the router alongside its original software. It shows uplink and VPN status, Wi-Fi clients, CPU and memory, traffic graphs, radio and network diagnostics, and travel-specific controls. It also has a Display Studio that reads the actual LCD framebuffer and can render custom screens on the physical router.

The display has been particularly fun to develop. I've been able to capture the original screen, render my own graphics on the 135 × 240 LCD, and build a configurable playlist with selectable screens, rotation timing and custom backgrounds. The newer 7.9 build adds continuous custom display mode, router-side playlist storage, a recovery watchdog, password rotation and an automated integration test runner. Those new features are undergoing hardware testing now.

**A few important distinctions:** This is not OpenWrt or a replacement firmware image. It does not replace the UniFi app or provide its own VPN service. It uses native firmware facilities where possible, retains the original kernel and bootloader, and does modify persistent configuration storage. It is completely unofficial and currently only being developed against my standard UTR on firmware BZ.6.6.118. It isn't ready for general installation, and UTR-LR compatibility hasn't been tested.

I'm sharing this as a development preview because I'd love to hear what other UTR owners would actually find useful. Would you want a local dashboard? Custom LCD layouts? Better travel diagnostics? More control over DNS, DHCP or wireless settings?

The project has a GitHub repository, which is currently private while I finish testing and prepare a clean public release. I'll share the public link and installation instructions once the safety checks, license and recovery documentation are ready.

I'd especially welcome feedback from people who know embedded Linux, Ubiquiti firmware and router security. This is a personal project, not a commercial product or an official Ubiquiti release.

## After the repository is public (replace the private-repo paragraph only)
Source, screenshots, known limitations and test instructions: https://github.com/Wnt2Fly/utr-enhanced

Please read the developer-preview warning first. The current installer upgrades an existing compatible UTR Enhanced setup; it is not yet a supported installer for a stock router. Do not install it on your primary travel device.

## Short social post
I've been building UTR Enhanced: an unofficial local dashboard and customizable physical LCD for the UniFi Travel Router, without replacing its original firmware. Native VPN, live network stats, display playlists and travel diagnostics. Early developer preview — looking for feedback, not recommending general installation yet.

## GitHub release description
### UTR Enhanced

Historical draft. Not the current install guide or a release announcement. Use [INSTALL.md](../../INSTALL.md).

 7.9 — Control Preview
Developer milestone for the standard UTR running BZ.6.6.118. Adds continuous custom LCD operation, router-side playlist storage, a heartbeat watchdog, web password rotation and a local integration test harness. Builds on the refined dashboard and antialiased display renderer. Custom mode returns to stock on reboot. This is an upgrade-only preview; initial hardware and browser checks passed, including renderer crash recovery; WAN security, reboot testing and a fresh-stock installer remain outstanding. See README for compatibility and test instructions. Do not label as stable.
