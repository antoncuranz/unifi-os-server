FROM ghcr.io/antoncuranz/uosserver:afd1c817e292-multiarch

LABEL org.opencontainers.image.source="https://github.com/antoncuranz/unifi-os-server"

ENV container="docker"
ENV APP_VERSION="6.0.24"
ENV APP_MODEL="UOSSERVER"
ENV PRODUCT_NAME="UniFi OS Server"

STOPSIGNAL SIGRTMIN+3

RUN ["systemctl", "mask", "getty.target", "getty@.service", "serial-getty@.service", "console-getty.service", "container-getty@.service"]

COPY uos-patch-ui.sh /tmp/uos-patch-ui.sh
RUN ["bash", "-c", "bash /tmp/uos-patch-ui.sh && rm /tmp/uos-patch-ui.sh"]

COPY uos-discovery-forwarder.pl /usr/local/sbin/uos-discovery-forwarder
COPY uos-setup.sh /usr/local/sbin/uos-setup
COPY uos-entrypoint.sh /root/uos-entrypoint.sh

RUN ["chmod", "+x", "/usr/local/sbin/uos-discovery-forwarder", "/usr/local/sbin/uos-setup", "/root/uos-entrypoint.sh"]

# Prepare state before the UniFi services start. A unit rather than the
# entrypoint, so the container can also start with /sbin/init as its command.
RUN cat > /etc/systemd/system/uos-setup.service <<'EOF'
[Unit]
Description=Prepare UniFi OS Server state
DefaultDependencies=no
After=local-fs.target
Before=sysinit.target

[Service]
Type=oneshot
RemainAfterExit=yes
# Units only see the container environment that is passed on explicitly.
PassEnvironment=UOS_SYSTEM_IP UOS_UUID HARDWARE_PLATFORM APP_VERSION APP_MODEL PRODUCT_NAME SUPERVISOR_TOKEN
ExecStart=/usr/local/sbin/uos-setup

[Install]
WantedBy=sysinit.target
EOF

# Forward device discovery to uos-discovery-client
RUN cat > /etc/systemd/system/uos-discovery-forwarder.service <<'EOF'
[Unit]
Description=Forward UniFi device discovery to the UniFi OS discovery client
After=uos-discovery-client.service

[Service]
ExecStart=/usr/local/sbin/uos-discovery-forwarder
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

# Reinstall apps that uos-setup recorded during the migration to Debian 13
RUN cat > /etc/systemd/system/uos-reinstall-apps.service <<'EOF'
[Unit]
Description=Reinstall UniFi OS apps after migration to Debian 13
ConditionPathExists=/persistent/.migrated60-apps
After=unifi-core.service uos-agent.service
Wants=network-online.target

[Service]
Type=oneshot
TimeoutStartSec=30min
ExecStart=/bin/bash -c 'rm -f /persistent/.migrated60-apps.failed; while read -r app; do uos runnable install "$$app" || echo "$$app" >> /persistent/.migrated60-apps.failed; done < /persistent/.migrated60-apps; if [ -f /persistent/.migrated60-apps.failed ]; then mv -f /persistent/.migrated60-apps.failed /persistent/.migrated60-apps; exit 1; fi; rm -f /persistent/.migrated60-apps'

[Install]
WantedBy=multi-user.target
EOF

RUN ["systemctl", "enable", "uos-setup.service", "uos-discovery-forwarder.service", "uos-reinstall-apps.service"]

# Docker, Kubernetes and Home Assistant start here. With Podman, use
# --systemd=always or set the entrypoint to /sbin/init: Podman then provides
# a private writable cgroup and the tmpfs mounts itself, so the container
# needs no extra privileges.
ENTRYPOINT ["/root/uos-entrypoint.sh"]
