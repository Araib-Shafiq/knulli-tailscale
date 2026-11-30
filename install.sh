#!/bin/bash

tailscale_ver="1.104.7"

echo "Running Tailscale install script."

knulli-services stop tailscale
echo "Stopping existing tailscale..."
knulli-services disable tailscale
echo "Disabling existing tailscale..."
pkill -TERM -f '/userdata/tailscale/tailscaled'
pkill -TERM -f '/userdata/tailscale/tailscale'
sleep 2

echo "Cleaning up previous install (if any)..."
rm -rf /userdata/temp
rm -rf /userdata/tailscale
rm -rf /userdata/system/services/tailscale
rm -rf /dev/net

if [[ "$(uname -m)" == "x86_64" ]]; then
        arch="386"
fi
if [[ "$(uname -m)" == "aarch64" ]]; then
        arch="arm64"
fi
if [[ "$(uname -m)" == "aarch32" ]]; then
        arch="arm"
fi
if [[ "$(uname -m)" == "amd64" ]]; then
        arch="amd64"
fi
if [[ "$(uname -m)" == "riscv64" ]]; then
        arch="riscv64"
fi
if [[ "$(uname -m)" == "x86" ]]; then
        arch="386"
fi
if [[ "$(uname -m)" == "armv7l" ]]; then
        arch="arm"
fi

# Finding Architecture.

case ${arch} in
  386)
    arch="386"
    echo "Supported Tailscale platform $arch"
    ;;
  arm64)
    arch="arm64"
    echo "Supported Tailscale platform $arch"
    ;;
  arm)
    arch="arm"
    echo "Supported Tailscale platform $arch"
    ;;
  amd64)
    arch="amd64"
    echo "Supported Tailscale platform $arch"
    ;;
  riscv64)
    arch="riscv64"
    echo "Supported Tailscale platform $arch"
    ;;
  386)
    arch="386"
    echo "Supported Tailscale platform $arch"
    ;;
esac

# Creating temp files
echo "Creating temp files........"
mkdir -p /userdata/temp
cd /userdata/temp || exit 1

# Dowload tailscale zip as per architecture
echo "Downloading tailscale for your system........"
wget -q https://pkgs.tailscale.com/stable/tailscale_${tailscale_ver}_$arch.tgz

# Exctrating Zip Files
echo "Extracting Files and Creating Tailscale Folders........"
gunzip tailscale_${tailscale_ver}_$arch.tgz
tar -xf tailscale_${tailscale_ver}_$arch.tar
cd tailscale_${tailscale_ver}_$arch || exit 1

mkdir /userdata/tailscale
mv systemd /userdata/tailscale/systemd
mv tailscale /userdata/tailscale/tailscale
mv tailscaled /userdata/tailscale/tailscaled
cd /userdata || exit 1

rm -rf /userdata/temp

echo "Configuring Tailscale service..."
mkdir -p /userdata/system/services
cat << 'EOF' > /userdata/system/services/tailscale
#!/bin/bash

TAILSCALE_DIR="/userdata/tailscale"
DAEMON="$TAILSCALE_DIR/tailscaled"
CLI="$TAILSCALE_DIR/tailscale"
STATE="$TAILSCALE_DIR/state"
LOG="$TAILSCALE_DIR/tailscaled.log"

if [[ "$1" != "start" ]]; then
    exit 0
fi

if ! pgrep -f "$DAEMON.*-state" > /dev/null; then
    "$DAEMON" -state "$STATE" >> "$LOG" 2>&1 &
fi

for i in {1..30}; do
    if "$CLI" status >/dev/null 2>&1; then
        break
    fi
    sleep 1
done

"$CLI" up >> "$LOG" 2>&1
EOF
echo "Creating tun, forwarding ip and saving knulli-overlay....."
mkdir -p /dev/net
mknod /dev/net/tun c 10 200
chmod 600 /dev/net/tun
cp /etc/sysctl.conf /etc/sysctl.conf.bak
cat <<EOL > "/etc/sysctl.conf"
net.ipv4.ip_forward = 1
net.ipv6.conf.all.forwarding = 1
EOL

knulli-save-overlay
echo "Saving Knulli Overlay"
sysctl -p /etc/sysctl.conf
echo "IP Forwarded Successfully"
# Start Tailscale daemon
echo "Starting Tailscale"
/userdata/tailscale/tailscaled -state /userdata/tailscale/state > /userdata/tailscale/tailscaled.log 2>&1 &/userdata/tailscale/tailscale up

NETDEV=$(ip -o route get 8.8.8.8 | cut -f 5 -d " ")
if dmesg | grep -q "UDP GRO forwarding is suboptimally configured"; then
    # Disable Generic Receive Offload (GRO) on eth0
    ethtool -K $NETDEV rx-udp-gro-forwarding on rx-gro-list off
    ethtool -K $NETDEV gro off
    knulli-save-overlay
    echo "Fixed UDP GRO forwarding issue on $NETDEV....."
    sleep 5
    /userdata/tailscale/tailscaled -state /userdata/tailscale/state > /userdata/tailscale/tailscaled.log 2>&1 &/userdata/tailscale/tailscale up
    echo "Starting Tailscale Again..."
    sleep 5
fi
echo "DONE"

knulli-services enable tailscale
echo "Knulli services of tailscale enabled."
knulli-services start tailscale
knulli-save-overlay
echo "Knulli Started Successfully."

echo "Check Tailscale interface and connected ip using command 'ip a'."
echo "Running 'ip a' command for you..."
ip a
sleep 2
echo "Above you will see tailscale interface (example: 'tailscale0') below '$NETDEV' and 'tailscale ip'"
sleep 5
echo "if 'Yes' then you have successfully configured tailscale in your knulli machine."
echo "if 'No' then reboot your machine and run the script again."
sleep 5
echo "Go back to tailscale admin console page and 'Disable Key Expiry' and you are done."
echo "Enjoy"
