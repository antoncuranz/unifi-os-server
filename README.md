# UniFi OS Server

<a href="https://github.com/antoncuranz/unifi-os-server/pkgs/container/unifi-os-server"><img src="https://img.shields.io/badge/dynamic/regex?url=https%3A%2F%2Fgithub.com%2Fantoncuranz%2Funifi-os-server%2Fpkgs%2Fcontainer%2Funifi-os-server&search=(%3Fs)%3Cspan%5B%5E%3E%5D*%3E%5Cs*Total%5Cs%2Bdownloads%5Cs*%3C%2Fspan%3E.*%3F%3Ch3%5B%5E%3E%5D*%3E%5Cs*(%5B0-9%5D%5B0-9.%2C%5D*%5Cs*%5BKM%5D%3F)%5Cs*%3C%2Fh3%3E&replace=%241&logo=github&label=Downloads&cacheSeconds=3600"></a>
<a href="https://github.com/antoncuranz/unifi-os-server/actions/workflows/build-image.yaml"><img src="https://img.shields.io/github/actions/workflow/status/antoncuranz/unifi-os-server/build-image.yaml?logo=githubactions&logoColor=white&label=Actions"></a>

Run [UniFi OS Server](https://blog.ui.com/article/introducing-unifi-os-server) directly in Docker, Podman or Kubernetes.

This is a fork of [lemker/unifi-os-server](https://github.com/lemker/unifi-os-server). It differs in two ways:

- It runs under Podman without privileges, for example as a [VyOS](#vyos) container. See [Podman](#podman).
- It extracts the `uosserver` base image from Ubiquiti's installer itself instead of using lemker's. See [What is the difference between images?](#what-is-the-difference-between-images)

> The **UniFi OS Server is the new standard for self-hosting UniFi**, replacing the legacy UniFi Network Server. While the Network Server provided basic hosting functionality, it lacked support for key UniFi OS features like Organizations, IdP Integration, or Site Magic SD-WAN. With a fully unified operating system, UniFi OS Server now delivers the same management experience as UniFi-native–including CloudKeys, Cloud Gateways, and Official UniFi Hosting–and is fully compatible with Site Manager for centralized, multi-site control.
>
> <https://help.ui.com/hc/en-us/articles/34210126298775-Self-Hosting-UniFi>

# Installation

## Docker Compose

See [docker-compose.yaml](https://github.com/antoncuranz/unifi-os-server/blob/main/docker-compose.yaml)

## Podman

Run systemd as the container's init. Podman then gives the container its own writable cgroup, mounts tmpfs on `/run`, `/run/lock`, `/tmp` and `/var/log/journal`, and stops it with the signal systemd expects. No `--privileged`, added capabilities or host cgroup mount are needed:

```sh
podman run -d --name unifi-os-server \
  --systemd=always \
  --pids-limit 65536 \
  --tmpfs /var/opt/unifi/tmp:size=64m \
  -e UOS_SYSTEM_IP=unifi.example.com \
  -v /path/to/unifi-os-server/persistent:/persistent \
  -v /path/to/unifi-os-server/var-log:/var/log \
  -v /path/to/unifi-os-server/data:/data \
  -v /path/to/unifi-os-server/srv:/srv \
  -v /path/to/unifi-os-server/etc-rabbitmq-ssl:/etc/rabbitmq/ssl \
  -p 11443:443 -p 8080:8080 -p 3478:3478/udp -p 10001:10002/udp \
  ghcr.io/antoncuranz/unifi-os-server:latest
```

Add further ports from the [port table](#ports) as needed. Stop the container with a timeout long enough for systemd to shut its databases down cleanly, which takes about 30–45 seconds: `podman stop -t 120 unifi-os-server`.

With `--entrypoint /sbin/init` instead of `--systemd=always`, Podman detects systemd itself and the image's entrypoint script is skipped. Only the script's Home Assistant mounts and Synology overrides (`HARDWARE_PLATFORM`) depend on it; the rest of the setup runs as `uos-setup.service` either way.

### VyOS

VyOS manages Podman containers but has no `--systemd` option, so set the entrypoint:

```text
set container name unifi-os-server image ghcr.io/antoncuranz/unifi-os-server:latest
set container name unifi-os-server entrypoint /sbin/init
set container name unifi-os-server memory 2048
set container name unifi-os-server environment UOS_SYSTEM_IP value unifi.example.com
set container name unifi-os-server network <network> address <address>
set container name unifi-os-server tmpfs unifi-tmp destination /var/opt/unifi/tmp
set container name unifi-os-server tmpfs unifi-tmp size 64
set container name unifi-os-server volume persistent source /config/containers/unifi-os-server/persistent
set container name unifi-os-server volume persistent destination /persistent
```

Add volumes for `/data`, `/var/log`, `/srv` and `/etc/rabbitmq/ssl` the same way, and `port` entries as needed. The default memory limit of 512 MB is too small; idle, UniFi OS Server uses about 1.5 GB.

VyOS stops containers with `podman stop -t 5`, which kills PostgreSQL and MongoDB before they shut down. Raise the timeout with a systemd drop-in, for example `/etc/systemd/system/vyos-container-unifi-os-server.service.d/stop-timeout.conf`:

```ini
[Service]
ExecStop=
ExecStop=/usr/bin/podman stop --ignore --cidfile %t/%n.cid -t 120
TimeoutStopSec=150
```

## Home Assistant

1. In Home Assistant, go to **[Settings → Apps → App store](https://my.home-assistant.io/redirect/supervisor_store/)**, click **⋮ → Repositories**, fill in `https://github.com/antoncuranz/unifi-os-server`, and click **Add → Close**. Or click the **Add repository** button below, then click **Add → Close**.

   [![Open your Home Assistant instance and show the add app repository dialog with a specific repository URL pre-filled.](https://my.home-assistant.io/badges/supervisor_add_addon_repository.svg)](https://my.home-assistant.io/redirect/supervisor_add_addon_repository/?repository_url=https%3A%2F%2Fgithub.com%2Fantoncuranz%2Funifi-os-server)

1. Click the **UniFi OS Server** app, click **Install**, and wait until it's installed.
1. Optionally, set **UOS_SYSTEM_IP** on the **Configuration** tab. If left empty, the app uses Home Assistant's IP address.
1. On the **Info** tab, click **Start**, wait a few minutes, and click **Open Web UI**.

For storage, ports, and security notes, see [ha-app/DOCS.md](ha-app/DOCS.md).

## Kubernetes

See [kubernetes](https://github.com/antoncuranz/unifi-os-server/tree/main/kubernetes)

Deployment example uses [ingress-nginx](https://github.com/kubernetes/ingress-nginx) for the ingress and [longhorn](https://github.com/longhorn/longhorn) for storage.

Your ingress controller must be modified to accept extra ports. For example, `ingress-nginx` Helm values:

```yaml
tcp:
  9543: "unifi/unifi-os-server-id-hub-svc:9543" # Optional
  6789: "unifi/unifi-os-server-mobile-speedtest-svc:6789" # Optional
  8080: "unifi/unifi-os-server-communication-svc:8080"
  8444: "unifi/unifi-os-server-hotspot-secured-svc:8444" # Optional
  28082: "unifi/unifi-os-server-support-files-svc:28082" # Optional
  5671: "unifi/unifi-os-server-aqmps-svc:5671" # Optional
  8880: "unifi/unifi-os-server-hotspot-redirect-0-svc:8880" # Optional
  8881: "unifi/unifi-os-server-hotspot-redirect-1-svc:8881" # Optional
  8882: "unifi/unifi-os-server-hotspot-redirect-2-svc:8882" # Optional
udp:
  3478: "unifi/unifi-os-server-stun-svc:3478" # Optional
  5514: "unifi/unifi-os-server-syslog-svc:5514" # Optional
  10001: "unifi/unifi-os-server-discovery-svc:10001"
```

# Parameters

## Environment Variables

| Environment | Description |
|----|----|
| UOS_SYSTEM_IP | Hostname or IP for UniFi OS Server |
| HARDWARE_PLATFORM | Manually set hardware platform |

### UOS_SYSTEM_IP

Set UniFi OS Server hostname (recommended) or IP address for inform. To adopt device:

1. SSH into device with username/password: `ubnt`/`ubnt`
2. Set inform address:

   ```bash
   set-inform http://$UOS_SYSTEM_IP:8080/inform
   ```

### HARDWARE_PLATFORM

Overrides your detected hardware platform. Accepted values are: `synology`.

## Ports

| Protocol | Port | Direction | Usage |
|----|----|----|----|
| TCP | 11443 | Ingress | UniFi OS Server GUI/API |
| TCP | 9543 | Ingress | UniFi Identity Hub |
| TCP | 6789 | Ingress | UniFi mobile speed test |
| TCP | 8080 | Ingress | Device and application communication |
| TCP | 8444 | Ingress | Secure Portal for Hotspot |
| UDP | 3478 | Both | STUN for device adoption and communication *(also required for Remote Management)* |
| UDP | 5514 | Ingress | Remote syslog capture |
| UDP | 10001 | Ingress | Device discovery during adoption |
| TCP | 28082 | Ingress | Device support files download |
| TCP | 5671 | Ingress | AQMPS |
| TCP | 8880 | Ingress | Hotspot portal redirection (HTTP) |
| TCP | 8881 | Ingress | Hotspot portal redirection (HTTP) |
| TCP | 8882 | Ingress | Hotspot portal redirection (HTTP) |

# Frequently Asked Questions

## What is the difference between images?

Ubiquiti does not publish a container image. Its Linux installer is an executable with a ZIP archive appended, and that archive contains the image Ubiquiti runs, as `image.tar` in OCI layout. The [release check](.github/workflows/release-check.yaml) verifies the installer against the SHA-256 from Ubiquiti's firmware API, unpacks `image.tar` without running the installer and copies it unchanged to `ghcr.io/antoncuranz/uosserver`. Its manifest digest is the one in the installer.

The `unifi-os-server` image builds on it with directory fixes, configuration through environment variables, migrations, and the setup that lets it run under Docker, Podman, Kubernetes and Home Assistant.

## Why does the container need specific settings for cgroup and tmpfs?

UniFi OS Server runs every component as a systemd service, with systemd as the container's init. systemd needs a writable cgroup to create a group per service and apply its memory limits, and expects tmpfs on `/run` and `/tmp`.

Podman provides both when systemd is the container's command; see [Podman](#podman). Docker cannot give a container its own writable cgroup, so the Docker Compose example mounts the host's `/sys/fs/cgroup` read-write instead.

# Legal

This project is not affiliated with, endorsed by, or supported by Ubiquiti Inc.
UniFi, the UniFi logo, and UniFi OS are trademarks of Ubiquiti Inc. and are used here only to identify the software this project runs.

This project is licensed under the [GNU Affero General Public License v3.0](LICENSE). UniFi OS Server itself is proprietary software owned by Ubiquiti Inc. and is subject to its own license terms.
