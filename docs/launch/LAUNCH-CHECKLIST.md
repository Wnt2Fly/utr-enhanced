# Publication plan

Historical draft. Not the current install guide. Use [INSTALL.md](../../INSTALL.md) and [RELEASE-CHECKLIST.md](../RELEASE-CHECKLIST.md).



1. First post an interest check, not an installation invitation. Primary destinations: Ubiquiti UniFi Community (https://community.ui.com/), then r/Ubiquiti (https://www.reddit.com/r/Ubiquiti/). Check current category/rules and ask moderators if necessary. Use one genuine project post per venue, disclose authorship, avoid link-only posts and do not post in firmware release threads.
2. After acceptance: publish a reviewed GitHub repository and mark 7.9 as a prerelease, not Latest stable. Suggested topics: unifi, ubiquiti, travel-router, embedded-linux, framebuffer, router-management. Repository description: Unofficial local dashboard and custom LCD renderer for the UniFi Travel Router on stock firmware.
3. Secondary audience: r/homelab (https://www.reddit.com/r/homelab/) after checking project/self-promotion rules; OpenWrt forum (https://forum.openwrt.org/) only where directly relevant to hardware/framebuffer research, clearly distinguish this from OpenWrt. Show HN (https://news.ycombinator.com/showhn.html) only after others can meaningfully try the project, with a public source link.
4. Before public visibility: audit all tracked files and full Git history for secrets, private backups, firmware, and third-party asset rights; rotate previously exposed credentials; finalize license/third-party notices; verify installer/test report, manual stock recovery, reboot, WAN/IPv6 isolation and actual password rotation; add a fresh-install and uninstall/recovery guide; review current TLS and auth security; add private security reporting instructions. Existing tags alone are not a release readiness guarantee.
5. Do not commit this planning document or announcement unless you want the drafts public. Copy README and reviewed docs/images only. Replace historical screenshots with fresh sanitized 7.9 images before launch. Include a 10–20 second video of the real LCD cycling if possible.

## Public screenshot shot list
- Overall Status with ordinary connected state; crop browser chrome.
- Overview graphs with real activity.
- Display Studio with black background, duration selectors and Save & Apply.
- Travel and VPN pages, with all names, addresses and credentials redacted.
- Physical LCD: network, traffic, VPN, system, clock and branding. Capture each real frame with the companion script and review for identifiers.

Do not use a generated concept image as evidence of working hardware. Current package contains real historical screenshots; 7.9 screenshots are pending.
