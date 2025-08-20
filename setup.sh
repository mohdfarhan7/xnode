#!/bin/bash

# Update system
sudo apt-get update
sudo apt-get upgrade -y

# Install required system packages
sudo apt-get install -y python3-venv python3-pip postgresql postgresql-contrib

# Create and activate virtual environment
python3 -m venv venv
source venv/bin/activate

# Install Python dependencies
pip install -r requirements.txt

# Copy service file
sudo cp xnode.service /etc/systemd/system/

# Reload systemd
sudo systemctl daemon-reload

# Enable and start service
sudo systemctl enable xnode
sudo systemctl start xnode

# Check service status
sudo systemctl status xnode 