FROM ghcr.io/antoncuranz/uosserver:afd1c817e292

LABEL org.opencontainers.image.source="https://github.com/antoncuranz/unifi-os-server"

ENV container="docker"
ENV APP_VERSION="6.0.24"
ENV APP_MODEL="UOSSERVER"
ENV PRODUCT_NAME="UniFi OS Server"

STOPSIGNAL SIGRTMIN+3

RUN ["systemctl", "mask", "getty.target", "getty@.service", "serial-getty@.service", "console-getty.service", "container-getty@.service"]

COPY uos-setup.sh /usr/local/sbin/uos-setup

RUN ["chmod", "+x", "/usr/local/sbin/uos-setup"]

# Prepare state before the UniFi services start.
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
PassEnvironment=UOS_SYSTEM_IP UOS_UUID APP_VERSION APP_MODEL PRODUCT_NAME
ExecStart=/usr/local/sbin/uos-setup

[Install]
WantedBy=sysinit.target
EOF

RUN ["systemctl", "enable", "uos-setup.service"]

# systemd runs as PID 1. Podman recognises /sbin/init and runs the container
# in systemd mode: a private writable cgroup and the tmpfs mounts systemd
# needs, without extra privileges. Docker needs the host cgroup instead; see
# docker-compose.yaml.
ENTRYPOINT ["/sbin/init"]
