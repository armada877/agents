#!/bin/sh
set -eu
nft -f /etc/hc-sandbox/egress.nft
case "${RX_SANDBOX_DNS:-}" in
  "") ;;
  *:*) nft add element inet hc_sandbox dns6 "{ $RX_SANDBOX_DNS }" ;;
  *) nft add element inet hc_sandbox dns4 "{ $RX_SANDBOX_DNS }" ;;
esac
for address in "$@"; do
  case "$address" in
    *:*) nft add element inet hc_sandbox host6 "{ $address }" ;;
    *) nft add element inet hc_sandbox host4 "{ $address }" ;;
  esac
done
