# MongoDB 8 Replica Set - Command Reference

Complete reference guide for all commands used in the MongoDB 8 replica-set cluster deployment and management.

---

## Table of Contents

1. [Deployment Commands](#deployment-commands)
2. [Verification Commands](#verification-commands)
3. [Management Commands](#management-commands)
4. [Troubleshooting Commands](#troubleshooting-commands)
5. [Backup & Restore Commands](#backup--restore-commands)
6. [Security Commands](#security-commands)
7. [Monitoring Commands](#monitoring-commands)

---

## Deployment Commands

### Generate Replica Keyfile

**Windows (PowerShell):**
```powershell
# Generate 756-byte base64 encoded keyfile
$bytes = New-Object byte[] 756
(New-Object Security.Cryptography.RNGCryptoServiceProvider).GetBytes($bytes)
[Convert]::ToBase64String($bytes) | Out-File -Encoding ASCII -NoNewline replica.key

# Set read-only permissions
icacls replica.key /inheritance:r /grant:r "$($env:USERNAME):(R)"
```

**Linux/Mac:**
```bash
# Generate keyfile
openssl rand -base64 756 > replica.key

# Set permissions
chmod 400 replica.key
```

---

### Phase 1: Initialize Without Authentication

**Build Docker Images:**
```bash
docker-compose -f docker-compose-init.yml build
```

**Start Phase 1 Cluster:**
```bash
docker-compose -f docker-compose-init.yml up -d
```

**Monitor Initialization:**
```bash
# Follow logs in real-time
docker-compose -f docker-compose-init.yml logs -f mongo-init

# View last 50 lines
docker logs mongo-init --tail 50

# Check all services
docker-compose -f docker-compose-init.yml logs -f
```

**Check Initialization Status:**
```bash
# Check if init container completed
docker inspect -f '{{.State.Status}}' mongo-init

# Check exit code (0 = success)
docker inspect -f '{{.State.ExitCode}}' mongo-init

# Check container status
docker ps -a --filter "name=mongo-init"
```

---

### Phase 2: Enable Authentication

**Stop Phase 1:**
```bash
docker-compose -f docker-compose-init.yml stop
```

**Start Phase 2 with Authentication:**
```bash
docker-compose up -d mongo1 mongo2 mongo3
```

**Verify All Nodes Started:**
```bash
docker-compose ps
```

---

## Verification Commands

### Check Replica Set Status

**As Admin:**
```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "rs.status()"
```

**Compact View (Member States):**
```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --quiet \
  --eval "rs.status().members.forEach(m => print(m.name + ': ' + m.stateStr))"
```

**Expected Output:**
```
mongo1:27017: PRIMARY
mongo2:27017: SECONDARY
mongo3:27017: SECONDARY
```

---

### Check Replica Set Configuration

```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "rs.conf()"
```

---

### Verify Data Seeding

**Count Documents:**
```bash
docker exec mongo1 mongosh -u appuser -p secureAppPassword456 \
  --authenticationDatabase myappdb myappdb \
  --quiet \
  --eval "print('Users: ' + db.users.countDocuments()); print('Products: ' + db.products.countDocuments());"
```

**View Users:**
```bash
docker exec mongo1 mongosh -u appuser -p secureAppPassword456 \
  --authenticationDatabase myappdb myappdb \
  --eval "db.users.find().pretty()"
```

**View Products:**
```bash
docker exec mongo1 mongosh -u appuser -p secureAppPassword456 \
  --authenticationDatabase myappdb myappdb \
  --eval "db.products.find().pretty()"
```

---

### Test Authentication Enforcement

**Try Unauthenticated Access (Should Fail):**
```bash
docker exec mongo1 mongosh --eval "db.users.find()"
```

**Expected Output:**
```
MongoServerError: Command find requires authentication
```

---

### Check Indexes

```bash
docker exec mongo1 mongosh -u appuser -p secureAppPassword456 \
  --authenticationDatabase myappdb myappdb \
  --eval "db.users.getIndexes()"
```

---

## Management Commands

### Connect to MongoDB Shell

**As Admin:**
```bash
docker exec -it mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin
```

**As Application User:**
```bash
docker exec -it mongo1 mongosh -u appuser -p secureAppPassword456 \
  --authenticationDatabase myappdb myappdb
```

**Connect to Specific Node:**
```bash
# Connect to mongo2
docker exec -it mongo2 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin

# Connect to mongo3
docker exec -it mongo3 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin
```

---

### Restart Cluster

**Restart All Services:**
```bash
docker-compose restart
```

**Restart Specific Node:**
```bash
docker-compose restart mongo1
docker-compose restart mongo2
docker-compose restart mongo3
```

**Graceful Restart:**
```bash
# Stop all
docker-compose stop

# Start all
docker-compose up -d
```

---

### Stop Cluster

**Stop All Services:**
```bash
docker-compose down
```

**Stop Without Removing Volumes (Data Persists):**
```bash
docker-compose stop
```

**Stop and Remove Volumes (⚠️ DELETES ALL DATA):**
```bash
docker-compose down -v
```

---

### View Logs

**All Services:**
```bash
docker-compose logs -f
```

**Specific Service:**
```bash
docker-compose logs -f mongo1
docker-compose logs -f mongo2
docker-compose logs -f mongo3
docker-compose logs -f mongo-init
```

**Last N Lines:**
```bash
docker logs mongo1 --tail 100
```

**Save Logs to File:**
```bash
docker logs mongo1 > mongo1-logs.txt 2>&1
```

---

### Check Container Status

**All Containers:**
```bash
docker ps -a
```

**MongoDB Containers Only:**
```bash
docker ps --filter "name=mongo"
```

**Check Health Status:**
```bash
docker inspect mongo1 | grep -A 10 Health
```

---

## Troubleshooting Commands

### Check Container Logs for Errors

```bash
# Check for errors in mongo1
docker logs mongo1 2>&1 | grep -i error

# Check for authentication issues
docker logs mongo1 2>&1 | grep -i auth

# Check for keyfile issues
docker logs mongo1 2>&1 | grep -i keyfile
```

---

### Verify Network Connectivity

**Check Docker Network:**
```bash
docker network ls
docker network inspect mongodb-replica-set_mongo-cluster
```

**Test Connectivity Between Nodes:**
```bash
# From mongo1 to mongo2
docker exec mongo1 ping -c 3 mongo2

# From mongo1 to mongo3
docker exec mongo1 ping -c 3 mongo3
```

---

### Check Volumes

**List Volumes:**
```bash
docker volume ls | grep mongodb-replica-set
```

**Inspect Volume:**
```bash
docker volume inspect mongodb-replica-set_mongo1-data
```

**Check Volume Size:**
```bash
docker system df -v | grep mongodb-replica-set
```

---

### Force Replica Set Reconfiguration

**If Primary Election Fails:**
```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "rs.reconfig(rs.conf(), {force: true})"
```

---

### Check Replica Lag

```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "rs.printSecondaryReplicationInfo()"
```

---

### View Oplog Status

```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "rs.printReplicationInfo()"
```

---

## Backup & Restore Commands

### Backup from Secondary Node

**Full Backup:**
```bash
# Backup from mongo2 (secondary)
docker exec mongo2 mongodump --out=/backup \
  -u admin -p secureRootPassword123 \
  --authenticationDatabase admin

# Copy backup to host
docker cp mongo2:/backup ./backup-$(date +%Y%m%d)
```

**Backup Specific Database:**
```bash
docker exec mongo2 mongodump --db=myappdb --out=/backup \
  -u admin -p secureRootPassword123 \
  --authenticationDatabase admin
```

**Backup Specific Collection:**
```bash
docker exec mongo2 mongodump --db=myappdb --collection=users --out=/backup \
  -u admin -p secureRootPassword123 \
  --authenticationDatabase admin
```

---

### Restore from Backup

**Restore Full Backup:**
```bash
# Copy backup to container
docker cp ./backup mongo1:/backup

# Restore
docker exec mongo1 mongorestore /backup \
  -u admin -p secureRootPassword123 \
  --authenticationDatabase admin
```

**Restore Specific Database:**
```bash
docker exec mongo1 mongorestore --db=myappdb /backup/myappdb \
  -u admin -p secureRootPassword123 \
  --authenticationDatabase admin
```

---

## Security Commands

### Change User Password

**Change Admin Password:**
```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "db.changeUserPassword('admin', 'newSecurePassword')"
```

**Change App User Password:**
```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "db.getSiblingDB('myappdb').changeUserPassword('appuser', 'newAppPassword')"
```

---

### Create Additional Users

**Create Read-Only User:**
```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "
    db.getSiblingDB('myappdb').createUser({
      user: 'readonly',
      pwd: 'readonlyPassword',
      roles: [{ role: 'read', db: 'myappdb' }]
    })
  "
```

**Create Admin User for Specific Database:**
```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "
    db.getSiblingDB('myappdb').createUser({
      user: 'dbadmin',
      pwd: 'dbadminPassword',
      roles: [{ role: 'dbAdmin', db: 'myappdb' }]
    })
  "
```

---

### List Users

**All Users:**
```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "db.getSiblingDB('admin').getUsers()"
```

**Users in Specific Database:**
```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "db.getSiblingDB('myappdb').getUsers()"
```

---

### Drop User

```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "db.getSiblingDB('myappdb').dropUser('username')"
```

---

## Monitoring Commands

### Server Status

```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "db.serverStatus()"
```

---

### Current Operations

```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "db.currentOp()"
```

---

### Database Statistics

```bash
docker exec mongo1 mongosh -u appuser -p secureAppPassword456 \
  --authenticationDatabase myappdb myappdb \
  --eval "db.stats()"
```

---

### Collection Statistics

```bash
docker exec mongo1 mongosh -u appuser -p secureAppPassword456 \
  --authenticationDatabase myappdb myappdb \
  --eval "db.users.stats()"
```

---

### Check Disk Usage

```bash
# MongoDB disk usage
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "db.adminCommand({dbStats: 1})"

# Docker volume disk usage
docker system df -v
```

---

### Monitor Connections

```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "db.serverStatus().connections"
```

---

## Failover Testing Commands

### Simulate Primary Failure

**Stop Primary:**
```bash
# Identify primary first
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --quiet \
  --eval "rs.status().members.find(m => m.stateStr === 'PRIMARY').name"

# Stop mongo1 (if it's primary)
docker stop mongo1
```

**Wait for New Primary Election:**
```bash
# Wait 30 seconds
sleep 30

# Check new primary
docker exec mongo2 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "rs.status().members.forEach(m => print(m.name + ': ' + m.stateStr))"
```

**Restart Failed Node:**
```bash
docker start mongo1

# Verify it rejoins as secondary
sleep 10
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "rs.status().members.find(m => m.self).stateStr"
```

---

## Maintenance Commands

### Compact Database

```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "db.runCommand({compact: 'users'})"
```

---

### Repair Database

```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "db.repairDatabase()"
```

---

### Drop Database

**⚠️ CAUTION: This deletes all data in the database**
```bash
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --eval "db.getSiblingDB('myappdb').dropDatabase()"
```

---

### Drop Collection

```bash
docker exec mongo1 mongosh -u appuser -p secureAppPassword456 \
  --authenticationDatabase myappdb myappdb \
  --eval "db.collectionName.drop()"
```

---

## Cleanup Commands

### Remove Stopped Containers

```bash
docker container prune -f
```

---

### Remove Unused Images

```bash
docker image prune -a -f
```

---

### Remove Unused Volumes

**⚠️ CAUTION: This may delete data**
```bash
docker volume prune -f
```

---

### Complete System Cleanup

**⚠️ CAUTION: This removes everything**
```bash
docker system prune -a --volumes -f
```

---

## Quick Reference

### Connection Strings

**Application (from Docker network):**
```
mongodb://appuser:secureAppPassword456@mongo1:27017,mongo2:27017,mongo3:27017/myappdb?replicaSet=rs0&authSource=myappdb
```

**Admin (from Docker network):**
```
mongodb://admin:secureRootPassword123@mongo1:27017,mongo2:27017,mongo3:27017/admin?replicaSet=rs0&authSource=admin
```

---

### Common Workflows

**Daily Health Check:**
```bash
# 1. Check cluster status
docker-compose ps

# 2. Check replica set status
docker exec mongo1 mongosh -u admin -p secureRootPassword123 \
  --authenticationDatabase admin \
  --quiet \
  --eval "rs.status().members.forEach(m => print(m.name + ': ' + m.stateStr))"

# 3. Check disk usage
docker system df

# 4. Check logs for errors
docker-compose logs --tail=100 | grep -i error
```

**Weekly Backup:**
```bash
# 1. Backup from secondary
docker exec mongo2 mongodump --out=/backup \
  -u admin -p secureRootPassword123 \
  --authenticationDatabase admin

# 2. Copy to host
docker cp mongo2:/backup ./backup-$(date +%Y%m%d)

# 3. Compress
tar -czf backup-$(date +%Y%m%d).tar.gz backup-$(date +%Y%m%d)

# 4. Upload to remote storage (example)
# aws s3 cp backup-$(date +%Y%m%d).tar.gz s3://my-bucket/mongodb-backups/
```

---

## Environment Variables Reference

| Variable | Default | Description |
|----------|---------|-------------|
| `MONGO_INITDB_ROOT_USERNAME` | admin | Root username |
| `MONGO_INITDB_ROOT_PASSWORD` | secureRootPassword123 | Root password |
| `MONGO_APP_DATABASE` | myappdb | Application database name |
| `MONGO_APP_USERNAME` | appuser | Application username |
| `MONGO_APP_PASSWORD` | secureAppPassword456 | Application password |
| `MONGO_REPLICA_SET_NAME` | rs0 | Replica set name |

---

## Exit Codes

| Code | Meaning |
|------|---------|
| 0 | Success |
| 1 | General error |
| 2 | Configuration error |
| 48 | Address already in use |
| 100 | Uncaught exception |

---

**Last Updated:** 2025-11-25  
**MongoDB Version:** 8.x  
**Docker Compose Version:** 3.8+
