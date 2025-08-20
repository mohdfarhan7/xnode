#!/bin/bash

# Update system packages
sudo apt-get update
sudo apt-get upgrade -y

# Install Python and pip
sudo apt-get install -y python3 python3-pip python3-venv

# Install PostgreSQL
sudo apt-get install -y postgresql postgresql-contrib

# Install Nginx
sudo apt-get install -y nginx

# Start PostgreSQL service
sudo systemctl start postgresql
sudo systemctl enable postgresql

# Create database and user
sudo -u postgres psql -c "CREATE DATABASE xnodedatabase;"
sudo -u postgres psql -c "CREATE USER aitechnotech WITH PASSWORD 'TECH@#aitechnotech2020';"
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE xnodedatabase TO aitechnotech;"

# Create virtual environment
python3 -m venv venv
source venv/bin/activate

# Install requirements
pip install -r requirements.txt

# Set up environment variables
export DATABASE_URL="postgresql://aitechnotech:TECH@#aitechnotech2020@localhost:5432/xnodedatabase"
export SECRET_KEY="xnode_auth_secret_key_2024"
export ACCESS_TOKEN_EXPIRE_MINUTES=30

# Configure Nginx
sudo tee /etc/nginx/sites-available/xnode << EOF
server {
    listen 80;
    server_name aitechnotech.in;

    location /xnode/ {
        proxy_pass http://localhost:8003/;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
}
EOF

# Enable the Nginx configuration
sudo ln -sf /etc/nginx/sites-available/xnode /etc/nginx/sites-enabled/
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t
sudo systemctl restart nginx

# Run the application
uvicorn app:app --host 0.0.0.0 --port 8003 