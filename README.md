# UTR Enhanced

An independent local administration and enhancement
platform for the UniFi Travel Router.

Current development version: v0.9

## Features

- Persistent hidden SSID configuration
- Native ARM administration server
- Authenticated HTTPS dashboard
- LAN-only administration firewall
- Live CPU, memory and network monitoring
- Ethernet GRO optimization
- Teleport monitoring and controls
- Wireless client information
- Connection diagnostics
- Network performance monitoring
- Automatic service recovery
- Persistent configuration storage
- Installation and rollback scripts

## Platform

- UniFi Travel Router
- ARMv7 Cortex-A7
- Linux 4.4.60
- Stock Ubiquiti firmware 6.6.118
- Native musl and OpenSSL libraries

## Architecture

UTR Enhanced operates alongside the original firmware.
It does not replace the signed kernel or bootloader.

## Development

Build environment: Ubuntu 24.04 LTS under WSL2.

## Security

Never commit device credentials, private keys,
configuration backups or authentication tokens.

## Status

Experimental development software.
UTR-LR compatibility and complete security validation
remain pending.

Not affiliated with or endorsed by Ubiquiti.
