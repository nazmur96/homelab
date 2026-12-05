#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -ne 0 || $(uname -m) != x86_64 ]]; then
  echo 'Run this script as root on the x86-64 management server.' >&2
  exit 1
fi

config_dir=$(cd -- "$(dirname -- "$0")" && pwd)
install_dir=/opt/orca-server
orca_release=v1.4.291
orca_sha256=e12ddca09642f198cfcf5cfc30a96a14643a9412b7649c86b496dafd8338d633
codex_release=rust-v0.174.0
codex_sha256=f724403204e9c42ce4d4f7d4a3de15b1d7aadb267cd0dd86e1f8d6e6da54aca1
versions="Orca $orca_release, Codex $codex_release"

if [[ ! -e $install_dir ]]; then
  staging=$(mktemp -d /opt/orca-install.XXXXXXXX)
  trap 'rm -rf -- "$staging"' EXIT

  curl --fail --silent --show-error --location --retry 2 \
    "https://github.com/stablyai/orca/releases/download/$orca_release/orca-server-linux-x64.tar.gz" \
    --output "$staging/orca.tar.gz"
  curl --fail --silent --show-error --location --retry 2 \
    "https://github.com/openai/codex/releases/download/$codex_release/codex-x86_64-unknown-linux-musl.tar.gz" \
    --output "$staging/codex.tar.gz"
  printf '%s  %s\n' "$orca_sha256" "$staging/orca.tar.gz" "$codex_sha256" "$staging/codex.tar.gz" | sha256sum --check

  install -d -m 0755 "$staging/release" "$staging/codex"
  tar -xzf "$staging/orca.tar.gz" -C "$staging/release" --strip-components=1 --no-same-owner
  tar -xzf "$staging/codex.tar.gz" -C "$staging/codex" --no-same-owner
  install -m 0755 "$staging/codex/codex-x86_64-unknown-linux-musl" "$staging/release/bin/codex"
  test -x "$staging/release/bin/orca-ide"
  printf '%s\n' "$versions" > "$staging/release/.versions"
  mv -T -- "$staging/release" "$install_dir"
elif [[ ! -f $install_dir/.versions || $(cat "$install_dir/.versions") != "$versions" ]]; then
  echo "$install_dir already contains a different installation." >&2
  exit 1
fi

codex_link=/usr/local/bin/codex
# Orca terminals can start a login shell that rebuilds PATH from the system defaults.
if [[ ! -e $codex_link && ! -L $codex_link ]]; then
  ln -sT "$install_dir/bin/codex" "$codex_link"
elif [[ $(readlink -f "$codex_link") != "$install_dir/bin/codex" ]]; then
  echo "$codex_link already points to a different Codex installation." >&2
  exit 1
fi

systemd-sysusers --inline 'u orca-server - "Orca automation" /var/lib/orca-server /usr/sbin/nologin'
install -m 0644 "$config_dir/orca-server.service" /etc/systemd/system/orca-server.service
systemd-analyze verify /etc/systemd/system/orca-server.service
systemctl daemon-reload
systemctl enable --now orca-server.service
