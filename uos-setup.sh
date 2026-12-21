#!/bin/bash

# Prepare UniFi OS Server state. Runs as uos-setup.service before the UniFi
# services start.

# Expected by /usr/sbin/bootup-invoker
if [ ! -d "/persistent/.config" ]; then
    mkdir -p "/persistent/.config"
fi

# Persist UOS_UUID env var
if [ ! -f /data/uos_uuid ]; then
    if [ -n "${UOS_UUID+1}" ]; then
        echo "Setting UOS_UUID to $UOS_UUID"
        echo "$UOS_UUID" > /data/uos_uuid
    else
        echo "No UOS_UUID present, generating..."
        UUID=$(cat /proc/sys/kernel/random/uuid)

        # Spoof a v5 UUID
        UOS_UUID=$(echo $UUID | sed s/./5/15)
        echo "Setting UOS_UUID to $UOS_UUID"
        echo "$UOS_UUID" > /data/uos_uuid
    fi
fi

# The image is built for amd64 only
FIRMWARE_PLATFORM=linux-x64

echo "Setting FIRMWARE_PLATFORM to $FIRMWARE_PLATFORM"
echo "Setting PRODUCT_NAME to $PRODUCT_NAME"
echo "Setting APP_MODEL to $APP_MODEL"
echo "Setting APP_VERSION to $APP_VERSION"

# Platform, product and version files that UniFi OS reads
echo "$FIRMWARE_PLATFORM" > /usr/lib/platform
echo "$PRODUCT_NAME" > /usr/lib/product_name
echo "$APP_MODEL" > /usr/lib/app_model

echo "$APP_MODEL.0000000.v$APP_VERSION.0000000.000000.0000" > /usr/lib/version

# Fix PostgreSQL permissions, bind mounts can come up owned by another user
# /data/postgresql, the version dir, and .configured stay owned by root
for PG_CLUSTER_DIR in /data/postgresql/*/*/; do
    PG_CLUSTER_DIR="${PG_CLUSTER_DIR%/}"
    PG_DATA_DIR="$PG_CLUSTER_DIR/data"
    [ -d "$PG_DATA_DIR" ] || continue

    PG_MODE=$(stat -c %a "$PG_DATA_DIR")
    if [[ "$PG_MODE" != "700" && "$PG_MODE" != "750" ]] \
        || [ -n "$(find "$PG_CLUSTER_DIR" -path "$PG_CLUSTER_DIR/.configured" -prune -o ! -user postgres -print -quit)" ]; then
        echo "Fixing PostgreSQL permissions for $PG_CLUSTER_DIR..."
        chown postgres:postgres "$PG_CLUSTER_DIR"
        find "$PG_CLUSTER_DIR" -mindepth 1 -maxdepth 1 ! -name .configured -exec chown -hR postgres:postgres {} +
        chmod 700 "$PG_DATA_DIR"
    fi
done

# Initialize nginx log dirs
NGINX_LOG_DIR="/var/log/nginx"
if [ ! -d "$NGINX_LOG_DIR" ]; then
    mkdir -p "$NGINX_LOG_DIR"
    chown nginx:nginx "$NGINX_LOG_DIR"
    chmod 755 "$NGINX_LOG_DIR"
fi

# Initialize rabbitmq log dirs
RABBITMQ_LOG_DIR="/var/log/rabbitmq"
if [ ! -d "$RABBITMQ_LOG_DIR" ]; then
    mkdir -p "$RABBITMQ_LOG_DIR"
    chown rabbitmq:rabbitmq "$RABBITMQ_LOG_DIR"
    chmod 755 "$RABBITMQ_LOG_DIR"
fi

# Set UOS_SYSTEM_IP
UNIFI_DATA_DIR="/data/unifi/data"
UNIFI_SYSTEM_PROPERTIES="$UNIFI_DATA_DIR/system.properties"
if [ -n "${UOS_SYSTEM_IP+1}" ]; then
    echo "Setting UOS_SYSTEM_IP to $UOS_SYSTEM_IP"
    if [ ! -d "$UNIFI_DATA_DIR" ]; then
        install -d -o unifi -g unifi /data/unifi "$UNIFI_DATA_DIR"
    fi
    if [ ! -f "$UNIFI_SYSTEM_PROPERTIES" ]; then
        echo "system_ip=$UOS_SYSTEM_IP" >> "$UNIFI_SYSTEM_PROPERTIES"
    else
        if grep -q "^system_ip=.*" "$UNIFI_SYSTEM_PROPERTIES"; then
            sed -i 's/^system_ip=.*/system_ip='"$UOS_SYSTEM_IP"'/' "$UNIFI_SYSTEM_PROPERTIES"
        else
            echo "system_ip=$UOS_SYSTEM_IP" >> "$UNIFI_SYSTEM_PROPERTIES"
        fi
    fi
    chown unifi:unifi "$UNIFI_SYSTEM_PROPERTIES"
fi
