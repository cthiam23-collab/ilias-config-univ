#!/bin/bash
# Start dockerd in rootless mode
dockerd --host=unix:///var/run/docker.sock &
DOCKERD_PID=$!
sleep 8
# Check if it's running
if kill -0 $DOCKERD_PID 2>/dev/null; then
    echo "dockerd started successfully"
    cd /mnt/h/FinancialManagement/ilias-setup
    docker compose build
else
    echo "dockerd failed to start"
    cat /tmp/dockerd-rootless.log
fi
