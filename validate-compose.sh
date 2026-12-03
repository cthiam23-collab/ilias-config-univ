#!/bin/bash
cd /mnt/h/FinancialManagement/ilias-setup
docker compose config --quiet 2>&1
echo "EXIT: $?"
