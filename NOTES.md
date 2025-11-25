# MongoDB 8 Replica Set - Codebase Notes

## 📋 Overview

This codebase implements a **production-ready MongoDB 8 replica-set cluster** using Docker Compose with a single custom Dockerfile pattern. All three MongoDB nodes are built from the same image, ensuring consistency across the cluster.

---

## 🏗️ Architecture Pattern

### Single Image Pattern
- **Why?** Ensures all nodes run identical MongoDB configurations
- **How?** One `Dockerfile` builds the base image used by all services
- **Benefit:** No configuration drift between nodes

### Replica Set Topology
```
mongo1 (Priority: 2) → Preferred PRIMARY
mongo2 (Priority: 1) → SECONDARY
mongo3 (Priority: 1) → SECONDARY
```

**Priority Explanation:**
- Higher priority = more likely to become PRIMARY
- mongo1 has priority 2, so it's preferred for PRIMARY role
- If mongo1 fails, mongo2 or mongo3 will be elected

---

## 📁 File-by-File Breakdown

### 1. `Dockerfile`
**Purpose:** Custom MongoDB 8 base image with initialization scripts

**Key Sections:**
```dockerfile
FROM mongo:8                    # Official MongoDB 8 image
RUN apt-get install bash curl   # Add scripting tools
COPY scripts/*.sh /scripts/     # Bundle init scripts
RUN chmod +x /scripts/*.sh      # Make executable
```

**Why bash + curl?**
- `bash`: Required for init-replset.sh script
- `curl`: Useful for health checks and debugging

**Inherited from base image:**
- `ENTRYPOINT ["docker-entrypoint.sh"]`
- `CMD ["mongod"]`

---

### 2. `docker-compose.yml`
**Purpose:** Orchestrate 3-node cluster + initialization

#### Service: mongo1, mongo2, mongo3

**Command Breakdown:**
```yaml
command: mongod --replSet rs0 --bind_ip_all --auth --keyFile /data/replica.key
```

| Flag | Purpose |
|------|---------|
| `--replSet rs0` | Enable replica set mode with name "rs0" |
| `--bind_ip_all` | Listen on all network interfaces (required for Docker) |
| `--auth` | Enable authentication (security) |
| `--keyFile /data/replica.key` | Shared secret for inter-node auth |

**Health Check Explained:**
```yaml
healthcheck:
  test: mongosh --quiet --eval "db.adminCommand('ping')"
  interval: 10s      # Check every 10 seconds
  timeout: 5s        # Fail if no response in 5s
  retries: 5         # Try 5 times before marking unhealthy
  start_period: 40s  # Grace period during startup
```

**Why this matters:**
- `mongo-init` depends on all nodes being healthy
- Prevents initialization before MongoDB is ready
- Automatic recovery detection

**Volume Strategy:**
```yaml
volumes:
  - mongo1-data:/data/db          # Database files
  - mongo1-config:/data/configdb  # MongoDB config
  - ./replica.key:/data/replica.key:ro  # Read-only keyfile
```

**Why separate volumes?**
- Data persistence across container restarts
- Each node has independent storage
- Config separation for easier backups

#### Service: mongo-init

**Dependency Chain:**
```yaml
depends_on:
  mongo1:
    condition: service_healthy  # Wait for health check to pass
  mongo2:
    condition: service_healthy
  mongo3:
    condition: service_healthy
```

**Why `restart: "no"`?**
- Init should run once and exit
- Re-running could cause conflicts
- Idempotent scripts handle re-initialization if needed

---

### 3. `.env`
**Purpose:** Centralized configuration (never commit with real passwords!)

**User Roles Explained:**

| User | Role | Purpose | Database |
|------|------|---------|----------|
| `admin` | `root` | Full cluster management | `admin` |
| `appuser` | `readWrite` | Application operations only | `myappdb` |

**Security Principle:**
- Applications should NEVER use `admin` credentials
- `appuser` can only read/write to `myappdb`
- Root access is for DBA operations only

**Production Checklist:**
- [ ] Change `MONGO_INITDB_ROOT_PASSWORD`
- [ ] Change `MONGO_APP_PASSWORD`
- [ ] Use Docker secrets or vault
- [ ] Never commit `.env` to git

---

### 4. `replica.key`
**Purpose:** Shared secret for replica set member authentication

**Format:** 756 bytes of base64-encoded random data

**Security Requirements:**
- Must be identical on all nodes
- Read-only permissions (400 on Linux, restricted on Windows)
- Never expose publicly

**Generation (Windows):**
```powershell
$bytes = New-Object byte[] 756
(New-Object Security.Cryptography.RNGCryptoServiceProvider).GetBytes($bytes)
[Convert]::ToBase64String($bytes) | Out-File -Encoding ASCII -NoNewline replica.key
```

**Why 756 bytes?**
- MongoDB requirement for keyfile authentication
- Provides sufficient entropy for security

---

### 5. `scripts/init-replset.sh`
**Purpose:** One-time replica set initialization

#### Flow Diagram
```
┌─────────────────────────────────────┐
│ 1. Wait for all nodes (retry loop) │
└──────────────┬──────────────────────┘
               ▼
┌─────────────────────────────────────┐
│ 2. Initialize replica set           │
│    rs.initiate({...})                │
└──────────────┬──────────────────────┘
               ▼
┌─────────────────────────────────────┐
│ 3. Wait for PRIMARY election        │
└──────────────┬──────────────────────┘
               ▼
┌─────────────────────────────────────┐
│ 4. Create admin user                │
└──────────────┬──────────────────────┘
               ▼
┌─────────────────────────────────────┐
│ 5. Create application user          │
└──────────────┬──────────────────────┘
               ▼
┌─────────────────────────────────────┐
│ 6. Run seed script                  │
└─────────────────────────────────────┘
```

#### Key Patterns

**1. Retry Loop (No Fixed Sleep):**
```bash
until check_mongo_ready "mongo1:27017"; do
  echo "Waiting for mongo1..."
done
```

**Why no sleep?**
- Faster initialization when nodes are ready
- No arbitrary timeout guessing
- More reliable than `sleep 30`

**2. Idempotent User Creation:**
```javascript
try {
  db.createUser({...});
} catch (e) {
  if (e.code === 51003) {  // User already exists
    print("User already exists");
  } else {
    throw e;
  }
}
```

**Why this matters:**
- Safe to re-run initialization
- Handles partial failures gracefully
- No manual cleanup needed

**3. Authentication Flow:**
```javascript
// Before auth is enabled
rs.initiate({...});

// After replica set is initialized, create admin
use admin;
db.createUser({...});

// Now authenticate for further operations
db.auth("admin", "password");
```

**Critical:** User creation must happen BEFORE `--auth` takes full effect during first boot.

---

### 6. `scripts/seed.js`
**Purpose:** Populate initial data (safe to re-run)

#### Idempotent Pattern
```javascript
db.users.updateOne(
  { _id: user._id },        // Find by ID
  { $set: user },           // Update all fields
  { upsert: true }          // Create if doesn't exist
);
```

**Why upsert?**
- Re-running won't create duplicates
- Updates existing records with new data
- Safe for development and production

#### Seeded Collections

**Users Collection:**
```javascript
{
  _id: "user001",
  username: "john_doe",
  email: "john.doe@example.com",
  role: "admin",
  createdAt: ISODate("2024-01-01T00:00:00Z")
}
```

**Indexes:**
- `username` (unique) - Fast login lookups
- `email` (unique) - Prevent duplicate emails

**Products Collection:**
```javascript
{
  _id: "prod001",
  name: "Laptop Pro 15",
  category: "Electronics",
  price: 1299.99,
  stock: 50,
  tags: ["laptop", "computer"]
}
```

**Indexes:**
- `category` - Filter by category
- `tags` - Array index for tag searches
- Text index on `name` + `description` - Full-text search

---

## 🔐 Security Architecture

### Authentication Layers

**Layer 1: Keyfile Authentication (Inter-node)**
```
mongo1 ←─────keyfile─────→ mongo2
  ↑                           ↑
  └──────────keyfile──────────┘
              ↓
            mongo3
```

**Layer 2: User Authentication (Client)**
```
Application → username/password → MongoDB
```

### Authorization Model

```
┌─────────────────────────────────────┐
│         admin (root role)           │
│  - Create users                     │
│  - Manage replica set               │
│  - All databases                    │
└─────────────────────────────────────┘
                 ▲
                 │ DBA only
                 │
┌─────────────────────────────────────┐
│   appuser (readWrite on myappdb)    │
│  - Read/write myappdb only          │
│  - Cannot create users              │
│  - Cannot access admin database     │
└─────────────────────────────────────┘
                 ▲
                 │ Applications use this
```

---

## 🚀 Deployment Workflow

### Initial Setup
```bash
1. Generate replica.key
2. Review/update .env
3. docker-compose build
4. docker-compose up -d
5. Monitor: docker-compose logs -f mongo-init
```

### Verification Steps
```bash
# Check cluster status
docker exec -it mongo1 mongosh -u admin -p <password> \
  --authenticationDatabase admin \
  --eval "rs.status()"

# Verify data
docker exec -it mongo1 mongosh -u appuser -p <password> \
  --authenticationDatabase myappdb myappdb \
  --eval "db.users.find().pretty()"
```

### Common Operations

**View Logs:**
```bash
docker-compose logs -f mongo1
docker-compose logs -f mongo-init
```

**Restart Cluster:**
```bash
docker-compose restart
```

**Complete Reset (⚠️ DELETES DATA):**
```bash
docker-compose down -v
```

**Rebuild Image:**
```bash
docker-compose build --no-cache
docker-compose up -d
```

---

## 🔧 Troubleshooting Guide

### Issue: Init container fails

**Check:**
```bash
docker-compose logs mongo-init
```

**Common causes:**
1. Nodes not healthy → Wait longer
2. Network issues → Check `docker network ls`
3. Keyfile permissions → Regenerate replica.key

### Issue: Cannot connect from application

**Checklist:**
- [ ] Using `appuser` credentials (not admin)
- [ ] Correct database in connection string
- [ ] `authSource=myappdb` parameter included
- [ ] All three hosts in connection string
- [ ] `replicaSet=rs0` parameter included

**Correct connection string:**
```
mongodb://appuser:password@mongo1:27017,mongo2:27017,mongo3:27017/myappdb?replicaSet=rs0&authSource=myappdb
```

### Issue: Replica set not electing primary

**Debug:**
```bash
docker exec -it mongo1 mongosh --eval "rs.status()"
```

**Look for:**
- All members in `STARTUP` or `SECONDARY` state
- Network connectivity issues
- Clock skew between containers

**Fix:**
```bash
# Force reconfiguration
docker exec -it mongo1 mongosh --eval "rs.reconfig(rs.conf(), {force: true})"
```

---

## 📊 Monitoring & Maintenance

### Health Checks

**Built-in Docker health:**
```bash
docker inspect mongo1 | grep -A 10 Health
```

**Manual health check:**
```bash
docker exec -it mongo1 mongosh --eval "db.adminCommand('ping')"
```

### Backup Strategy

**Recommended approach:**
```bash
# Backup from secondary to avoid impacting primary
docker exec mongo2 mongodump --out=/backup --authenticationDatabase admin -u admin -p <password>
docker cp mongo2:/backup ./backup-$(date +%Y%m%d)
```

### Performance Monitoring

**Check replica lag:**
```javascript
rs.status().members.forEach(m => {
  print(m.name + ": " + m.optimeDate);
});
```

**Check oplog size:**
```javascript
use local;
db.oplog.rs.stats();
```

---

## 🎯 Best Practices Implemented

### ✅ Production-Ready Features

1. **High Availability**
   - 3-node replica set
   - Automatic failover
   - Data redundancy

2. **Security**
   - Authentication required
   - Keyfile for inter-node auth
   - Least privilege principle (appuser)

3. **Reliability**
   - Health checks on all nodes
   - Retry loops (no fixed timeouts)
   - Idempotent initialization

4. **Maintainability**
   - Single image pattern
   - Environment-based configuration
   - Comprehensive documentation

### ⚠️ Production Enhancements Needed

1. **TLS/SSL Encryption**
   - Add certificates to Dockerfile
   - Update mongod command with `--tlsMode`
   - Configure client connections

2. **Resource Limits**
   ```yaml
   deploy:
     resources:
       limits:
         cpus: '2'
         memory: 4G
   ```

3. **Monitoring Integration**
   - Prometheus exporter
   - Grafana dashboards
   - Alerting rules

4. **Backup Automation**
   - Scheduled mongodump
   - Off-site storage
   - Restore testing

---

## 🔄 Failover Behavior

### Scenario: Primary (mongo1) Fails

```
Before:
mongo1 (PRIMARY) ✓
mongo2 (SECONDARY) ✓
mongo3 (SECONDARY) ✓

mongo1 crashes ❌

After (~10-30 seconds):
mongo1 (DOWN) ❌
mongo2 (PRIMARY) ✓  ← Elected
mongo3 (SECONDARY) ✓

mongo1 recovers ✓

Final:
mongo1 (SECONDARY) ✓  ← Lower priority now
mongo2 (PRIMARY) ✓     ← Stays primary
mongo3 (SECONDARY) ✓
```

**Election time:** Typically 10-30 seconds
**Data loss:** None (writes to majority are safe)
**Application impact:** Brief connection errors, then automatic reconnection

---

## 📝 Configuration Reference

### Environment Variables

| Variable | Default | Purpose |
|----------|---------|---------|
| `MONGO_INITDB_ROOT_USERNAME` | admin | Root user |
| `MONGO_INITDB_ROOT_PASSWORD` | secureRootPassword123 | Root password |
| `MONGO_APP_DATABASE` | myappdb | Application database |
| `MONGO_APP_USERNAME` | appuser | Application user |
| `MONGO_APP_PASSWORD` | secureAppPassword456 | App password |
| `MONGO_REPLICA_SET_NAME` | rs0 | Replica set name |

### Port Mapping (if exposed)

| Container | Internal | External (suggested) |
|-----------|----------|---------------------|
| mongo1 | 27017 | 27017 |
| mongo2 | 27017 | 27018 |
| mongo3 | 27017 | 27019 |

---

## 🧪 Testing Checklist

### Functional Tests
- [ ] All nodes start successfully
- [ ] Replica set initializes
- [ ] Primary elected
- [ ] Users created
- [ ] Data seeded
- [ ] Can connect with appuser
- [ ] Cannot access admin DB with appuser

### Failover Tests
- [ ] Stop primary, verify new election
- [ ] Restart stopped node, verify rejoins
- [ ] Stop two nodes, verify cluster read-only

### Security Tests
- [ ] Cannot connect without auth
- [ ] appuser cannot create users
- [ ] Keyfile required for replication

---

## 📚 Additional Resources

**MongoDB Documentation:**
- [Replica Set Configuration](https://docs.mongodb.com/manual/replication/)
- [Security Checklist](https://docs.mongodb.com/manual/administration/security-checklist/)
- [Connection Strings](https://docs.mongodb.com/manual/reference/connection-string/)

**Docker Compose:**
- [Health Checks](https://docs.docker.com/compose/compose-file/compose-file-v3/#healthcheck)
- [Depends On](https://docs.docker.com/compose/compose-file/compose-file-v3/#depends_on)

---

## 🎓 Key Takeaways

1. **Single Image = Consistency**: All nodes built from same Dockerfile
2. **Health Checks = Reliability**: Wait for services to be truly ready
3. **Retry Loops > Sleep**: Dynamic waiting beats fixed timeouts
4. **Idempotency = Safety**: Scripts can be re-run without issues
5. **Least Privilege = Security**: Applications use limited-access user
6. **Documentation = Maintainability**: Future you will thank present you

---

**Last Updated:** 2025-11-25  
**MongoDB Version:** 8.x  
**Docker Compose Version:** 3.8
