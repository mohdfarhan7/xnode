#!/bin/bash

# Make sure we're running as root
if [ "$EUID" -ne 0 ]
  then echo "Please run as root"
  exit
fi

# Copy service file to systemd directory
cp xnode.service /etc/systemd/system/
chmod 644 /etc/systemd/system/xnode.service

# Reload systemd to pick up the new service
systemctl daemon-reload

# Enable and start the service
systemctl enable xnode.service
systemctl start xnode.service

# Check status
systemctl status xnode.service 