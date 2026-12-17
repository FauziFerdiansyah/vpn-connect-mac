#!/bin/bash
# OpenVPN --dns-updown hook for VPN Connect; openvpn runs it as root on tunnel up and down.
# OpenVPN's default macOS hook puts the original DNS back on whichever service is primary when the tunnel goes
# down, so after a move from Wi-Fi to Ethernet the VPN DNS stayed on Wi-Fi for good. This one records the
# service it changed and restores exactly that one.
[ -z "${dns_vars_file}" ] || . "${dns_vars_file}"

scutil=/usr/sbin/scutil
backup=State:/Network/VPNConnect/DnsBackup
split=State:/Network/Service/vpnconnect/DNS

# Joins numbered variables: list dns_search_domain -> "$dns_search_domain_1 $dns_search_domain_2 ..."
list() {
    local i=1 v out=""
    while v="${1}_${i}"; [ -n "${!v}" ]; do out+="${!v} "; i=$((i+1)); done
    echo "${out}"
}

# First server profile macOS can use: plain DNS on port 53 without DNSSEC.
profile() {
    local n=1 i v t d p ok
    while v="dns_server_${n}_address_1"; [ -n "${!v}" ]; do
        t="dns_server_${n}_transport"; d="dns_server_${n}_dnssec"; ok=1
        [ -z "${!t}" ] || [ "${!t}" = plain ] || ok=""
        [ -z "${!d}" ] || [ "${!d}" = no ] || ok=""
        i=1
        while v="dns_server_${n}_address_${i}"; [ -n "${!v}" ]; do
            p="dns_server_${n}_port_${i}"
            [ -z "${!p}" ] || [ "${!p}" = 53 ] || ok=""
            i=$((i+1))
        done
        [ -n "${ok}" ] && { echo "${n}"; return; }
        n=$((n+1))
    done
}

restore() {
    local saved svc key
    saved=$(echo "show ${backup}" | ${scutil})
    svc=$(echo "${saved}" | awk '$1 == "VPNConnectService" {print $3}')
    if [ -n "${svc}" ]; then
        key="Setup:/Network/Service/${svc}/DNS"
        # The marker is the only entry when the service had no DNS of its own (plain DHCP).
        if [ "$(echo "${saved}" | grep -c ' : ')" -gt 1 ]; then
            printf 'get %s\nd.remove VPNConnectService\nset %s\n' "${backup}" "${key}" | ${scutil}
        else
            echo "remove ${key}" | ${scutil}
        fi
        echo "remove ${backup}" | ${scutil}
    fi
    echo "remove ${split}" | ${scutil}
}

# Also clears what a session killed before its down hook left behind.
restore
if [ "${script_type}" = dns-up ]; then
    n=$(profile)
    [ -n "${n}" ] || { echo "VPN Connect DNS: no usable DNS server was pushed"; exit 0; }
    servers=$(list "dns_server_${n}_address")
    match=$(list "dns_server_${n}_resolve_domain")
    if [ -n "${match}" ]; then
        printf 'd.init\nd.add ServerAddresses * %s\nd.add SupplementalMatchDomains * %s\nd.add SupplementalMatchDomainsNoSearch # 1\nset %s\n' \
            "${servers}" "${match}" "${split}" | ${scutil}
    else
        # Right after a network switch macOS may not have picked a primary service yet.
        svc=""
        for _ in 1 2 3 4 5 6 7 8 9 10; do
            svc=$(echo "show State:/Network/Global/IPv4" | ${scutil} | awk '$1 == "PrimaryService" {print $3}')
            [ -n "${svc}" ] && break
            sleep 0.5
        done
        [ -n "${svc}" ] || { echo "VPN Connect DNS: no primary network service"; exit 1; }
        key="Setup:/Network/Service/${svc}/DNS"
        printf 'd.init\nget %s\nd.add VPNConnectService %s\nset %s\nd.init\nd.add ServerAddresses * %s\nd.add SearchDomains * %s\nd.add SearchOrder # 5000\nset %s\n' \
            "${key}" "${svc}" "${backup}" "${servers}" "$(list dns_search_domain)" "${key}" | ${scutil}
    fi
fi
/usr/bin/dscacheutil -flushcache
