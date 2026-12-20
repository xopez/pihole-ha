#!/bin/bash

# ============================================================
# Pi-hole / dnscrypt-proxy Health Check for Keepalived
#
# Exit 0 = healthy
# Exit 1 = unhealthy
#
# Manual debug:
# sudo bash -x /usr/local/sbin/check-pihole.sh
# ============================================================

set -u

echo
echo "============================================================"
echo " Pi-hole / dnscrypt-proxy Health Check"
echo " Date: $(date)"
echo " Host: $(hostname)"
echo "============================================================"

# ------------------------------------------------------------
# Configuration
# ------------------------------------------------------------

LOCAL_IPV4="127.0.0.1"
LOCAL_IPV6="::1"

PIHOLE_DNS_PORT="53"
DNSCRYPT_DNS_PORT="5053"

DNSCRYPT_SOCKET="dnscrypt-proxy.socket"

DNS_TEST_DOMAIN="dns-test.moserlab.de"

DIG="/usr/bin/dig"

# ------------------------------------------------------------
# Helper function: DNS query
# ------------------------------------------------------------

check_dns() {

    local SERVER="$1"
    local PORT="$2"
    local DOMAIN="$3"
    local RECORD="$4"
    local DESCRIPTION="$5"

    echo
    echo "[CHECK] ${DESCRIPTION}"
    echo "Server: ${SERVER}:${PORT}"
    echo "Domain: ${DOMAIN} (${RECORD})"

    local OUTPUT

    OUTPUT=$("$DIG" \
        +time=2 \
        +tries=1 \
        +short \
        @"${SERVER}" \
        -p "${PORT}" \
        "${DOMAIN}" \
        "${RECORD}" 2>&1)

    local RESULT=$?

    if [[ ${RESULT} -ne 0 ]] || [[ -z "${OUTPUT}" ]]; then

        echo "[FAIL] ${DESCRIPTION} failed"
        echo "[DEBUG] dig output:"
        echo "${OUTPUT}"

        return 1
    fi

    echo "[OK] ${DESCRIPTION} is working"
    echo "Response: ${OUTPUT}"

    return 0
}

# ------------------------------------------------------------
# 1. Active network interface must be UP
# ------------------------------------------------------------

echo
echo "[CHECK 1] Checking active network interface..."

INTERFACE="$(ip route show default | awk 'NR == 1 {print $5}')"

echo "Detected interface: ${INTERFACE:-NONE}"

if [[ -z "${INTERFACE}" ]]; then
    echo "[FAIL] No default network interface found"
    exit 1
fi

if ! ip link show "${INTERFACE}" | grep -q "state UP"; then
    echo "[FAIL] Interface ${INTERFACE} is not UP"
    ip link show "${INTERFACE}"
    exit 1
fi

echo "[OK] Interface ${INTERFACE} is UP"

# ------------------------------------------------------------
# 2. Pi-hole FTL must be running
# ------------------------------------------------------------

echo
echo "[CHECK 2] Checking Pi-hole FTL service..."

if ! systemctl is-active --quiet pihole-FTL; then
    echo "[FAIL] pihole-FTL is not active"
    systemctl status pihole-FTL --no-pager
    exit 1
fi

echo "[OK] pihole-FTL is active"

# ------------------------------------------------------------
# 3. dnscrypt-proxy systemd socket must be active
# ------------------------------------------------------------

echo
echo "[CHECK 3] Checking dnscrypt-proxy socket..."

if ! systemctl is-active --quiet "${DNSCRYPT_SOCKET}"; then
    echo "[FAIL] ${DNSCRYPT_SOCKET} is not active"
    systemctl status "${DNSCRYPT_SOCKET}" --no-pager
    exit 1
fi

echo "[OK] ${DNSCRYPT_SOCKET} is active"

# ------------------------------------------------------------
# 4. dnscrypt-proxy IPv4 DNS must be working
# ------------------------------------------------------------

echo
echo "[CHECK 4] Testing dnscrypt-proxy IPv4 DNS..."

if ! check_dns \
    "${LOCAL_IPV4}" \
    "${DNSCRYPT_DNS_PORT}" \
    "${DNS_TEST_DOMAIN}" \
    "A" \
    "dnscrypt-proxy IPv4 DNS"; then

    exit 1
fi

# ------------------------------------------------------------
# 5. Pi-hole IPv4 DNS must be working
# ------------------------------------------------------------

echo
echo "[CHECK 5] Testing Pi-hole IPv4 DNS..."

if ! check_dns \
    "${LOCAL_IPV4}" \
    "${PIHOLE_DNS_PORT}" \
    "${DNS_TEST_DOMAIN}" \
    "A" \
    "Pi-hole IPv4 DNS"; then

    exit 1
fi

# ------------------------------------------------------------
# 6. Pi-hole IPv6 DNS must be working
# ------------------------------------------------------------

echo
echo "[CHECK 6] Testing Pi-hole IPv6 DNS..."

if ! check_dns \
    "${LOCAL_IPV6}" \
    "${PIHOLE_DNS_PORT}" \
    "${DNS_TEST_DOMAIN}" \
    "AAAA" \
    "Pi-hole IPv6 DNS"; then

    exit 1
fi

# ============================================================
# All checks passed
# ============================================================

echo
echo "============================================================"
echo "[SUCCESS] All health checks passed"
echo "Pi-hole / dnscrypt-proxy is HEALTHY"
echo "============================================================"
echo

exit 0
