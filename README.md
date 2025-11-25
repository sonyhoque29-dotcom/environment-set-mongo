# MongoDB 8 Replica Set Cluster

A production-ready MongoDB 8 replica-set cluster using Docker Compose with a single custom Dockerfile as the base image.

## Features

✅ **Single Image Pattern** - All MongoDB nodes use the same custom Docker image  
✅ **3-Node Replica Set** - High availability with automatic failover  
✅ **Authentication Enabled** - Secure cluster with keyfile authentication  
✅ **Health Checks** - Built-in health monitoring using mongosh  
✅ **Retry Loops** - Smart initialization without fixed timeouts  
✅ **Idempotent Seeding** - Safe and repeatable data initialization  
✅ **Limited Privileges** - Application user with restricted permissions  

## Architecture

```
┌─────────────────────────────────────────────────────┐
│                 Docker Network                       │
│                 (mongo-cluster)                      │
│                                                      │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐          │
│  │  mongo1  │  │  mongo2  │  │  mongo3  │          │
│  │ (Primary)│  │(Secondary)│ │(Secondary)│          │
│  │  :27017  │  │  :27017  │  │  :27017  │          │
│  └────┬─────┘  └────┬─────┘  └────┬─────┘          │
│       │             │             │                 │
│       └─────────────┴─────────────┘                 │
│                     │                               │
│              ┌──────▼──────┐                        │
│              │ mongo-init  │                        │
│              │ (Init Only) │                        │
│              └─────────────┘                        │
└─────────────────────────────────────────────────────┘
```

## Prerequisites

- Docker Engine 20.10+
- Docker Compose 2.0+
- At least 4GB of available RAM

## Project Structure

```
mongodb-replica-set/
├── Dockerfile                 # Custom MongoDB 8 image
├── docker-compose.yml         # 3-node cluster + init container
├── .env                       # Environment configuration
├── replica.key                # Keyfile for replica set auth
├── scripts/
│   ├── init-replset.sh       # Replica set initialization
│   └── seed.js               # Initial data seeding
└── README.md                 # This file
```

## Quick Start

### 1. Generate Replica Keyfile

First, generate a secure keyfile for replica set authentication:

**On Linux/Mac:**
```bash
openssl rand -base64 756 > replica.key
chmod 400 replica.key
```

**On Windows (PowerShell):**
```powershell
# Generate random bytes and encode to base64
$bytes = New-Object byte[] 756
(New-Object Security.Cryptography.RNGCryptoServiceProvider).GetBytes($bytes)
[Convert]::ToBase64String($bytes) | Out-File -Encoding ASCII replica.key

# Set read-only permissions
icacls replica.key /inheritance:r /grant:r "$($env:USERNAME):(R)"
```

### 2. Configure Environment

Review and modify `.env` file with your desired credentials:

```env
MONGO_INITDB_ROOT_USERNAME=admin
MONGO_INITDB_ROOT_PASSWORD=secureRootPassword123
MONGO_APP_DATABASE=myappdb
MONGO_APP_USERNAME=appuser
MONGO_APP_PASSWORD=secureAppPassword456
MONGO_REPLICA_SET_NAME=rs0
```

> **⚠️ IMPORTANT:** Change the default passwords before deploying to production!

### 3. Build and Start the Cluster

```bash
# Build the custom MongoDB image
docker-compose build

# Start all services
docker-compose up -d

# View logs
docker-compose logs -f
```

The initialization process will:
1. Start 3 MongoDB nodes (mongo1, mongo2, mongo3)
2. Wait for all nodes to be healthy
3. Initialize the replica set
4. Create admin and application users
5. Seed initial data
6. Exit cleanly

### 4. Verify the Cluster

Check replica set status:

```bash
docker exec -it mongo1 mongosh -u admin -p secureRootPassword123 --authenticationDatabase admin --eval "rs.status()"
```

Check seeded data:

```bash
docker exec -it mongo1 mongosh -u appuser -p secureAppPassword456 --authenticationDatabase myappdb myappdb --eval "db.users.find().pretty()"
```

## Connection Strings

### Application Connection (Recommended)

Use this connection string in your applications:

```
mongodb://appuser:secureAppPassword456@localhost:27017,localhost:27018,localhost:27019/myappdb?replicaSet=rs0&authSource=myappdb
```

**Note:** If connecting from within Docker network, use container names:

```
mongodb://appuser:secureAppPassword456@mongo1:27017,mongo2:27017,mongo3:27017/myappdb?replicaSet=rs0&authSource=myappdb
```

### Admin Connection (For Management)

```
mongodb://admin:secureRootPassword123@localhost:27017,localhost:27018,localhost:27019/admin?replicaSet=rs0&authSource=admin
```

## Exposed Ports

By default, MongoDB ports are **not exposed** to the host. To expose them, add port mappings to `docker-compose.yml`:

```yaml
services:
  mongo1:
    ports:
      - "27017:27017"
  mongo2:
    ports:
      - "27018:27017"
  mongo3:
    ports:
      - "27019:27017"
```

## Data Persistence

Data is persisted in named Docker volumes:
- `mongo1-data` - mongo1 database files
- `mongo2-data` - mongo2 database files
- `mongo3-data` - mongo3 database files

To completely reset the cluster:

```bash
docker-compose down -v
```

## Seeded Data

The cluster includes sample data:

### Users Collection
- 3 sample users (admin and regular users)
- Indexed by username and email

### Products Collection
- 5 sample products (electronics and accessories)
- Indexed by category and tags
- Full-text search enabled

All seed operations use `updateOne` with `upsert: true` for idempotency.

## Useful Commands

### View Logs
```bash
# All services
docker-compose logs -f

# Specific service
docker-compose logs -f mongo1
docker-compose logs -f mongo-init
```

### Connect to MongoDB Shell
```bash
# As admin
docker exec -it mongo1 mongosh -u admin -p secureRootPassword123 --authenticationDatabase admin

# As application user
docker exec -it mongo1 mongosh -u appuser -p secureAppPassword456 --authenticationDatabase myappdb myappdb
```

### Check Replica Set Status
```bash
docker exec -it mongo1 mongosh -u admin -p secureRootPassword123 --authenticationDatabase admin --eval "rs.status()"
```

### Restart the Cluster
```bash
docker-compose restart
```

### Stop the Cluster
```bash
docker-compose down
```

### Rebuild and Restart
```bash
docker-compose down
docker-compose build --no-cache
docker-compose up -d
```

## Security Best Practices

✅ **Keyfile Authentication** - Replica set members authenticate using shared keyfile  
✅ **User Authentication** - All connections require username/password  
✅ **Limited Privileges** - Application user has only readWrite role  
✅ **No Root Exposure** - Root credentials not used by applications  
✅ **Network Isolation** - Dedicated Docker network  

### Production Recommendations

1. **Change Default Passwords** - Use strong, unique passwords
2. **Use Secrets Management** - Store credentials in Docker secrets or vault
3. **Enable TLS/SSL** - Encrypt data in transit
4. **Regular Backups** - Implement automated backup strategy
5. **Monitor Resources** - Set up monitoring and alerting
6. **Update Regularly** - Keep MongoDB and Docker images updated

## Troubleshooting

### Init Container Fails

Check logs:
```bash
docker-compose logs mongo-init
```

Common issues:
- Nodes not healthy: Wait longer or check node logs
- Authentication errors: Verify credentials in `.env`
- Network issues: Ensure all containers are on same network

### Replica Set Not Initializing

1. Check if nodes are running:
   ```bash
   docker-compose ps
   ```

2. Verify health status:
   ```bash
   docker inspect mongo1 | grep -A 10 Health
   ```

3. Manually initialize (if needed):
   ```bash
   docker exec -it mongo1 mongosh --eval "rs.initiate()"
   ```

### Connection Refused

- Ensure containers are running: `docker-compose ps`
- Check if ports are exposed (if connecting from host)
- Verify network connectivity: `docker network inspect mongodb-replica-set_mongo-cluster`

## License

This project is provided as-is for educational and production use.

## Support

For MongoDB documentation, visit: https://docs.mongodb.com/manual/

For Docker Compose reference, visit: https://docs.docker.com/compose/
