#!/usr/bin/env bash
export DISABLE_AUTOUPDATER=1
exec /opt/orca-server/libexec/claude "$@"
