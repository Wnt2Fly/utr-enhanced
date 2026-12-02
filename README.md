# UTR Enhanced — RC4 command-line installation candidate

Unofficial, experimental add-on for the UniFi Travel Router. This is a **developer-review installer**, not a public-ready binary release. It targets only stock BZ.6.6.118, the observed cfg partition layout, and LAN 192.168.29.1/24. Do not use on a production router or an existing UTR Enhanced installation. No factory reset is required or recommended.

## Requirements

A directly connected LAN computer, Bash, Python 3, OpenSSH with legacy SCP support (`scp -O`), curl, gzip, cmp, and OpenSSL 1.1.1+ or compatible with `req -addext`. Linux and macOS are intended targets; macOS has not been tested. No ARM compiler, Zopfli, Playwright, WSL or graphical installer is needed to install an exported runtime.

Enable SSH using the router's supported configuration method. Configure an SSH key and an SSH alias, for example in `~/.ssh/config`:

```sshconfig
Host utr
    HostName 192.168.29.1
    User ui
```

Verify the router host key independently before trusting it. If the installed SSH server requires older algorithms, use narrowly scoped options for this alias only after checking the host key. Verify `ssh -o BatchMode=yes utr id -u` returns `0`. Use `export UTR_TARGET=other-alias` if necessary. Password prompting is intentionally not supported by this candidate.

## Prepare the runtime (maintainer only)

On the existing RC4 development machine, with the known-working RC4 router connected, run:

```bash
cd ~/utr-enhanced
./tools/release90.sh "$HOME/utr-release-artifacts/utr-90-rc4-cli-runtime"
```

This exports 13 allowlisted application files and SHA256SUMS, not credentials, VPN settings, certificates or native firmware. Inspect the output privately for provenance and embedded device data. Copy the exported directory next to `install.sh` as `runtime/`. The ZIP does not contain compiled binaries; the export needs to be run on Office. Before public redistribution, resolve static glibc/LGPL and all other dependency licensing/source obligations. A checksum manifest verifies integrity, not publisher identity.

## On a separate stock test router

```bash
./install.sh check
./install.sh trial runtime --confirm-stock
```

Trial creates a private backup and newly generated admin password under `~/utr-private-backups/`, starts the service, and checks the management guard and certificate-verified HTTPS. Open https://192.168.29.1:8443 and use username `admin` with the password stored in the printed backup directory. The certificate is self-signed; verify it against the backed-up certificate before trusting it. Never publish backups or passwords.

Do not click Save settings to flash, reboot, or perform native settings changes during trial. Native operations can persist the trial unexpectedly. If trial fails, inspect the error and use the owned removal command below if applicable; automatic rollback is not guaranteed. After checking operation, explicitly persist the installation:

```bash
./install.sh commit --confirm-flash
```

This writes flash and checks readback. It refuses existing cron configurations rather than overwriting them. Reboot and verify HTTPS, LCD and IPv4/IPv6 firewall rules; protection during early boot is not yet established. Do not enable experimental boot LCD mode for the initial test.

## Remove

```bash
./install.sh remove --confirm-remove
```

Only installations created by this stock installer are eligible. This does not uninstall older developer installs. It preserves unrelated cron entries or refuses conflicts. It does not automatically restore the entire native configuration or revert settings you changed while using the app. If removal fails, preserve the private backup and inspect before retrying. Do not restore another router's backup.

## Limitations

Fresh trial, commit and removal have not been validated on physical hardware. The RC4 upgrade on the development router is validated separately. There is no portable upgrade or repair command in this candidate. Existing development installs should continue using their existing upgrade tooling. The current script retains the conservative 350000-byte estimate including a 20000-byte reserve. Initial installation and removal need separate hardware testing before release. No public binary distribution is included.


## Support the project

UTR Enhanced is a free, independent, open-source project.
If you enjoy using it and would like to support continued
development, testing and documentation, consider buying me a coffee.

<a href="https://www.buymeacoffee.com/wnt2fly"><img src="https://cdn.buymeacoffee.com/buttons/default-orange.png" alt="Buy Me a Coffee" height="35"></a>

Stars, feedback, bug reports and contributions are equally appreciated.
