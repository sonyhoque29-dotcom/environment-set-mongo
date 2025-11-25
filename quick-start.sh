#!/bin/bash
# Quick start script for MongoDB Replica Set Cluster

set -e

echo "=== MongoDB 8 Replica Set Cluster - Quick Start ==="
echo ""

# Check if replica.key exists
if [ ! -f "replica.key" ]; then
    echo "⚠️  replica.key not found. Generating..."
    openssl rand -base64 756 > replica.key
    chmod 400 replica.key
    echo "✓ replica.key generated"
else
    echo "✓ replica.key exists"
fi

echo ""
echo "Building custom MongoDB image..."
docker-compose build

echo ""
echo "Starting MongoDB cluster..."
docker-compose up -d

echo ""
echo "Waiting for initialization to complete..."
echo "(This may take 1-2 minutes)"
echo ""

# Wait for mongo-init to complete
docker-compose logs -f mongo-init &
LOG_PID=$!

# Wait for mongo-init container to exit
while [ "$(docker inspect -f '{{.State.Status}}' mongo-init 2>/dev/null)" != "exited" ]; do
    sleep 2
done

# Stop following logs
kill $LOG_PID 2>/dev/null || true

echo ""
echo "=== Cluster Ready ==="
echo ""
echo "Verify replica set status:"
echo "  docker exec -it mongo1 mongosh -u admin -p secureRootPassword123 --authenticationDatabase admin --eval \"rs.status()\""
echo ""
echo "Check seeded data:"
echo "  docker exec -it mongo1 mongosh -u appuser -p secureAppPassword456 --authenticationDatabase myappdb myappdb --eval \"db.users.find().pretty()\""
echo ""
echo "Connection string:"
echo "  mongodb://appuser:secureAppPassword456@mongo1:27017,mongo2:27017,mongo3:27017/myappdb?replicaSet=rs0&authSource=myappdb"
echo ""
