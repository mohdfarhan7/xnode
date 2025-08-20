#!/bin/bash

# Create database and user
sudo -u postgres psql << EOF
-- Create database if not exists
SELECT 'CREATE DATABASE xnodedatabase'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'xnodedatabase')\gexec

-- Create user if not exists
DO \$\$
BEGIN
  IF NOT EXISTS (SELECT FROM pg_user WHERE usename = 'aitechnotech') THEN
    CREATE USER aitechnotech WITH PASSWORD 'TECH@#aitechnotech2020';
  END IF;
END
\$\$;

-- Grant privileges
GRANT ALL PRIVILEGES ON DATABASE xnodedatabase TO aitechnotech;

-- Connect to the database and grant schema privileges
\c xnodedatabase
GRANT ALL ON SCHEMA public TO aitechnotech;
GRANT ALL ON ALL TABLES IN SCHEMA public TO aitechnotech;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO aitechnotech;
GRANT ALL ON ALL FUNCTIONS IN SCHEMA public TO aitechnotech;

-- Set up extensions if needed
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
EOF

# Verify database creation
echo "Verifying database setup..."
sudo -u postgres psql -c "\l" | grep xnodedatabase
sudo -u postgres psql -c "\du" | grep aitechnotech

echo "Database setup completed!"
echo "Database Name: xnodedatabase"
echo "Database User: aitechnotech"
echo "Database Password: TECH@#aitechnotech2020"
echo "Host: localhost"
echo "Port: 5432" 