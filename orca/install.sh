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
codex_sha256=c354d08714521549f1b7f68de00c1eceab1672ef621f421e803ba056a7a51013
claude_release=2.1.332
claude_sha256=a2df1f41bb00250992926420d0063f89b127cb81abdd284dbefb80c50ff1d026
versions="Orca $orca_release, Codex $codex_release"

if [[ ! -e $install_dir ]]; then
  staging=$(mktemp -d /opt/orca-install.XXXXXXXX)
  trap 'rm -rf -- "$staging"' EXIT

  curl --fail --silent --show-error --location --retry 2 \
    "https://github.com/stablyai/orca/releases/download/$orca_release/orca-server-linux-x64.tar.gz" \
    --output "$staging/orca.tar.gz"
  printf '%s  %s\n' "$orca_sha256" "$staging/orca.tar.gz" | sha256sum --check

  install -d -m 0755 "$staging/release"
  tar -xzf "$staging/orca.tar.gz" -C "$staging/release" --strip-components=1 --no-same-owner
  test -x "$staging/release/bin/orca-ide"
  printf '%s\n' "$versions" > "$staging/release/.versions"
  mv -T -- "$staging/release" "$install_dir"
elif [[ ! -f $install_dir/.versions || $(cat "$install_dir/.versions") != "$versions" ]]; then
  echo "$install_dir already contains a different installation." >&2
  exit 1
fi

codex_package="$install_dir/codex-$codex_release"
if [[ ! -e $codex_package ]]; then
  (
    staging=$(mktemp -d "$install_dir/codex-install.XXXXXXXX")
    trap 'rm -rf -- "$staging"' EXIT
    curl --fail --silent --show-error --location --retry 2 \
      "https://github.com/openai/codex/releases/download/$codex_release/codex-package-x86_64-unknown-linux-musl.tar.gz" \
      --output "$staging/codex.tar.gz"
    printf '%s  %s\n' "$codex_sha256" "$staging/codex.tar.gz" | sha256sum --check
    install -d -m 0755 "$staging/release"
    tar -xzf "$staging/codex.tar.gz" -C "$staging/release" --no-same-owner
    test -x "$staging/release/bin/codex-code-mode-host"
    mv -T -- "$staging/release" "$codex_package"
  )
fi
test -x "$codex_package/bin/codex"
ln -sfnT "$codex_package/bin/codex" "$install_dir/bin/codex"

claude_bin="$install_dir/libexec/claude"
if [[ ! -e $claude_bin ]]; then
  (
    install -d -m 0755 "$install_dir/libexec"
    claude_download=$(mktemp "$install_dir/libexec/claude.XXXXXXXX")
    trap 'if [[ -f $claude_download ]]; then unlink "$claude_download"; fi' EXIT
    curl --fail --silent --show-error --location --retry 2 \
      "https://downloads.claude.ai/claude-code-releases/$claude_release/linux-x64/claude" \
      --output "$claude_download"
    printf '%s  %s\n' "$claude_sha256" "$claude_download" | sha256sum --check
    chmod 0755 "$claude_download"
    mv -T -- "$claude_download" "$claude_bin"
  )
else
  printf '%s  %s\n' "$claude_sha256" "$claude_bin" | sha256sum --check
fi
install -m 0755 "$config_dir/claude.sh" "$install_dir/bin/claude"

# Orca terminals can start a login shell that rebuilds PATH from the system defaults.
for agent in codex claude; do
  agent_link="/usr/local/bin/$agent"
  agent_path="$install_dir/bin/$agent"
  if [[ ! -e $agent_link && ! -L $agent_link ]]; then
    ln -sT "$agent_path" "$agent_link"
  elif [[ $(readlink -f "$agent_link") != "$(readlink -f "$agent_path")" ]]; then
    echo "$agent_link already points to a different installation." >&2
    exit 1
  fi
done

systemd-sysusers --inline 'u orca-server - "Orca automation" /var/lib/orca-server /usr/sbin/nologin'
install -m 0644 "$config_dir/orca-server.service" /etc/systemd/system/orca-server.service
systemd-analyze verify /etc/systemd/system/orca-server.service
systemctl daemon-reload
systemctl enable --now orca-server.service
