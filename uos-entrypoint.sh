#!/bin/bash

# Prepare the container before systemd starts. Everything that only needs
# state runs later in uos-setup.service, so a container started with
# /sbin/init as its command (Podman systemd mode) skips only these steps.

# Home Assistant detection
if [ -f /data/options.json ]; then
    echo "Home Assistant detected, applying setup..."

    # Map app options to environment variables (read before /data is replaced below)
    HA_SYSTEM_IP=$(jq -r '.UOS_SYSTEM_IP // empty' /data/options.json)

    # Fall back to the IP of Home Assistant's primary network interface
    if [ -z "$HA_SYSTEM_IP" ] && [ -n "${SUPERVISOR_TOKEN:-}" ]; then
        HA_SYSTEM_IP=$(curl -fsS -H "Authorization: Bearer $SUPERVISOR_TOKEN" http://supervisor/network/info \
            | jq -r '[.data.interfaces[] | select(.primary)][0].ipv4.address[0] // empty | split("/")[0]')
    fi

    if [ -n "$HA_SYSTEM_IP" ]; then
        export UOS_SYSTEM_IP="$HA_SYSTEM_IP"
    fi

    # Mount read-only cgroup v2
    mount -o remount,rw /sys/fs/cgroup

    # Setup tmpfs mounts
    mount -t tmpfs -o exec tmpfs /tmp
    mkdir -p /var/lib/journal /var/opt/unifi/tmp
    mount -t tmpfs tmpfs /var/lib/journal
    mount -t tmpfs -o size=64m tmpfs /var/opt/unifi/tmp

    # Keep all persistent volumes, including /data, in the app config folder so
    # uninstalling the app keeps or removes them together
    for dir in /data /persistent /var/log /srv /var/lib/unifi /var/lib/mongodb /etc/rabbitmq/ssl; do
        mkdir -p "/config$dir" "$dir"
        mount --bind "/config$dir" "$dir"
    done
    
    echo "Home Assistant setup applied!"
fi

# Apply Synology patches
SYS_VENDOR="/sys/class/dmi/id/sys_vendor"
if { [ -f "$SYS_VENDOR" ] && grep -q "Synology" "$SYS_VENDOR"; } \
    || [ "${HARDWARE_PLATFORM:-}" = "synology" ]; then

    if [ -n "${HARDWARE_PLATFORM+1}" ]; then
        echo "Setting HARDWARE_PLATFORM to $HARDWARE_PLATFORM"
    else
        echo "Synology hardware found, applying patches..."
    fi

    # Set postgresql overrides
    mkdir -p /etc/systemd/system/postgresql@14-main.service.d
    {
        echo "[Service]"
        echo "PIDFile="
    } > /etc/systemd/system/postgresql@14-main.service.d/override.conf

    # Set rabbitmq overrides
    mkdir -p /etc/systemd/system/rabbitmq-server.service.d
    {
        echo "[Service]"
        echo "Type=simple"
    } > /etc/systemd/system/rabbitmq-server.service.d/override.conf

    # Set ulp-go overrides
    mkdir -p /etc/systemd/system/ulp-go.service.d
    {
        echo "[Service]"
        echo "Type=simple"
    } > /etc/systemd/system/ulp-go.service.d/override.conf

    echo "Synology patches applied!"
fi

# Start systemd
exec /sbin/init
