#!/bin/bash
set -e

echo "=== MongoDB Replica Set Initialization (Phase 1) ==="
echo ""

# Wait for all MongoDB nodes to be healthy (retry loop, no sleep)
echo "Waiting for MongoDB nodes to be ready..."

check_mongo_ready() {
  mongosh --host "$1" --quiet --eval "db.adminCommand('ping')" > /dev/null 2>&1
}

# Retry loop for mongo1
until check_mongo_ready "mongo1:27017"; do
  echo "Waiting for mongo1..."
  sleep 1
done
echo "✓ mongo1 is ready"

# Retry loop for mongo2
until check_mongo_ready "mongo2:27017"; do
  echo "Waiting for mongo2..."
  sleep 1
done
echo "✓ mongo2 is ready"

# Retry loop for mongo3
until check_mongo_ready "mongo3:27017"; do
  echo "Waiting for mongo3..."
  sleep 1
done
echo "✓ mongo3 is ready"

echo ""
echo "All MongoDB nodes are ready. Initializing replica set..."
echo ""

# Initialize the replica set (no auth required in Phase 1)
mongosh --host mongo1:27017 <<EOF
try {
  // Check if replica set is already initialized
  var status = rs.status();
  print("Replica set already initialized");
  print("Current status: " + status.ok);
} catch (e) {
  // Initialize replica set
  print("Initializing replica set...");
  var result = rs.initiate({
    _id: "${MONGO_REPLICA_SET_NAME}",
    members: [
      { _id: 0, host: "mongo1:27017", priority: 2 },
      { _id: 1, host: "mongo2:27017", priority: 1 },
      { _id: 2, host: "mongo3:27017", priority: 1 }
    ]
  });
  
  if (result.ok === 1) {
    print("✓ Replica set initialized successfully");
  } else {
    print("❌ Failed to initialize replica set");
    print(JSON.stringify(result));
    quit(1);
  }
}
EOF

echo ""
echo "Waiting for primary election..."
sleep 15

# Wait for primary to be elected
MAX_WAIT=60
WAITED=0
until mongosh --host mongo1:27017 --quiet --eval "
  try {
    var status = rs.status();
    var primary = status.members.find(m => m.stateStr === 'PRIMARY');
    if (primary) {
      print('PRIMARY');
    }
  } catch (e) {
    print('WAITING');
  }
" | grep -q "PRIMARY"; do
  echo "Waiting for primary election... ($WAITED/$MAX_WAIT seconds)"
  sleep 2
  WAITED=$((WAITED + 2))
  if [ $WAITED -ge $MAX_WAIT ]; then
    echo "❌ Timeout waiting for primary election"
    exit 1
  fi
done

echo "✓ Primary elected"
echo ""

# Create admin user and application user
echo "Creating users..."
echo ""

mongosh --host mongo1:27017 <<EOF
// Wait and verify we're connected to primary
var maxRetries = 30;
var retries = 0;
var isPrimary = false;

while (retries < maxRetries && !isPrimary) {
  try {
    var status = rs.status();
    var me = status.members.find(m => m.self === true);
    if (me && me.stateStr === 'PRIMARY') {
      isPrimary = true;
      print("✓ Connected to PRIMARY: " + me.name);
    } else {
      print("Not primary yet, waiting... (" + retries + "/" + maxRetries + ")");
      sleep(1000);
      retries++;
    }
  } catch (e) {
    print("Error checking status: " + e);
    sleep(1000);
    retries++;
  }
}

if (!isPrimary) {
  print("❌ Failed to connect to primary");
  quit(1);
}

// Create admin user
use admin;
try {
  db.createUser({
    user: "${MONGO_INITDB_ROOT_USERNAME}",
    pwd: "${MONGO_INITDB_ROOT_PASSWORD}",
    roles: [
      { role: "root", db: "admin" }
    ]
  });
  print("✓ Admin user '${MONGO_INITDB_ROOT_USERNAME}' created");
} catch (e) {
  if (e.code === 51003) {
    print("✓ Admin user '${MONGO_INITDB_ROOT_USERNAME}' already exists");
  } else {
    print("❌ Error creating admin user: " + e);
    quit(1);
  }
}

// Create application database and user
use ${MONGO_APP_DATABASE};
try {
  db.createUser({
    user: "${MONGO_APP_USERNAME}",
    pwd: "${MONGO_APP_PASSWORD}",
    roles: [
      { role: "readWrite", db: "${MONGO_APP_DATABASE}" }
    ]
  });
  print("✓ Application user '${MONGO_APP_USERNAME}' created for database '${MONGO_APP_DATABASE}'");
} catch (e) {
  if (e.code === 51003) {
    print("✓ Application user '${MONGO_APP_USERNAME}' already exists");
  } else {
    print("❌ Error creating application user: " + e);
    quit(1);
  }
}

print("");
print("✓ All users created successfully");
EOF

echo ""
echo "Running seed script..."
echo ""

# Run seed script (no auth required in Phase 1)
mongosh --host mongo1:27017 "${MONGO_APP_DATABASE}" /scripts/seed.js

echo ""
echo "=== Phase 1 Initialization Complete ==="
echo ""
echo "Replica Set Name: ${MONGO_REPLICA_SET_NAME}"
echo "Admin User: ${MONGO_INITDB_ROOT_USERNAME}"
echo "Application Database: ${MONGO_APP_DATABASE}"
echo "Application User: ${MONGO_APP_USERNAME}"
echo ""
echo "⚠️  IMPORTANT: Authentication is NOT yet enabled!"
echo "   Run Phase 2 to enable full authentication:"
echo "   docker-compose down && docker-compose up -d"
echo ""
echo "Connection String (Phase 1 - No Auth):"
echo "mongodb://mongo1:27017,mongo2:27017,mongo3:27017/${MONGO_APP_DATABASE}?replicaSet=${MONGO_REPLICA_SET_NAME}"
echo ""
echo "Connection String (Phase 2 - With Auth):"
echo "mongodb://${MONGO_APP_USERNAME}:${MONGO_APP_PASSWORD}@mongo1:27017,mongo2:27017,mongo3:27017/${MONGO_APP_DATABASE}?replicaSet=${MONGO_REPLICA_SET_NAME}&authSource=${MONGO_APP_DATABASE}"
echo ""
