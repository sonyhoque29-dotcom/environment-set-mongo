# Two-Phase MongoDB Replica Set Deployment Script
# This script automates the two-phase initialization process

Write-Host "=== MongoDB 8 Replica Set - Two-Phase Deployment ===" -ForegroundColor Cyan
Write-Host ""

# Phase 1: Initialize without authentication
Write-Host "PHASE 1: Initializing Replica Set (No Auth)" -ForegroundColor Yellow
Write-Host "=============================================" -ForegroundColor Yellow
Write-Host ""

Write-Host "Building Docker images..." -ForegroundColor Cyan
docker-compose -f docker-compose-init.yml build

if ($LASTEXITCODE -ne 0) {
    Write-Host "Build failed" -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "Starting MongoDB cluster (Phase 1)..." -ForegroundColor Cyan
docker-compose -f docker-compose-init.yml up -d

if ($LASTEXITCODE -ne 0) {
    Write-Host "Failed to start cluster" -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "Waiting for initialization to complete..." -ForegroundColor Cyan
Write-Host "(This may take 1-2 minutes)" -ForegroundColor Yellow
Write-Host ""

# Wait for mongo-init to complete
$maxWait = 180  # 3 minutes
$waited = 0
$completed = $false

while ($waited -lt $maxWait) {
    $status = docker inspect -f '{{.State.Status}}' mongo-init 2>$null
    
    if ($status -eq "exited") {
        $exitCode = docker inspect -f '{{.State.ExitCode}}' mongo-init 2>$null
        if ($exitCode -eq "0") {
            $completed = $true
            break
        }
        else {
            Write-Host "Initialization failed with exit code: $exitCode" -ForegroundColor Red
            Write-Host ""
            Write-Host "Logs:" -ForegroundColor Yellow
            docker logs mongo-init
            docker-compose -f docker-compose-init.yml down
            exit 1
        }
    }
    
    Start-Sleep -Seconds 2
    $waited += 2
    
    if ($waited % 10 -eq 0) {
        Write-Host "Still waiting... ($waited/$maxWait seconds)" -ForegroundColor Gray
    }
}

if (-not $completed) {
    Write-Host "Initialization timeout" -ForegroundColor Red
    docker logs mongo-init
    docker-compose -f docker-compose-init.yml down
    exit 1
}

Write-Host "Phase 1 complete!" -ForegroundColor Green
Write-Host ""

# Show initialization logs
Write-Host "Initialization Summary:" -ForegroundColor Cyan
docker logs mongo-init 2>&1 | Select-String -Pattern "Replica Set Name|Application|complete"

Write-Host ""
Write-Host ""

# Phase 2: Restart with authentication
Write-Host "PHASE 2: Enabling Authentication" -ForegroundColor Yellow
Write-Host "=================================" -ForegroundColor Yellow
Write-Host ""

Write-Host "Stopping Phase 1 containers..." -ForegroundColor Yellow
docker-compose -f docker-compose-init.yml stop

Write-Host "Containers stopped" -ForegroundColor Green
Write-Host ""

Write-Host "Starting cluster with authentication enabled..." -ForegroundColor Cyan
docker-compose up -d mongo1 mongo2 mongo3

if ($LASTEXITCODE -ne 0) {
    Write-Host "Failed to start Phase 2" -ForegroundColor Red
    exit 1
}

Write-Host ""
Write-Host "Waiting for nodes to be healthy..." -ForegroundColor Cyan
Start-Sleep -Seconds 10

Write-Host "Phase 2 complete!" -ForegroundColor Green
Write-Host ""
Write-Host ""

# Verification
Write-Host "VERIFICATION" -ForegroundColor Yellow
Write-Host "============" -ForegroundColor Yellow
Write-Host ""

Write-Host "Checking cluster status..." -ForegroundColor Cyan
$envContent = Get-Content .env
$MONGO_INITDB_ROOT_USERNAME = ($envContent | Select-String "MONGO_INITDB_ROOT_USERNAME" | ForEach-Object { $_ -replace "MONGO_INITDB_ROOT_USERNAME=", "" }).ToString().Trim()
$MONGO_INITDB_ROOT_PASSWORD = ($envContent | Select-String "MONGO_INITDB_ROOT_PASSWORD" | ForEach-Object { $_ -replace "MONGO_INITDB_ROOT_PASSWORD=", "" }).ToString().Trim()
$MONGO_APP_DATABASE = ($envContent | Select-String "MONGO_APP_DATABASE" | ForEach-Object { $_ -replace "MONGO_APP_DATABASE=", "" }).ToString().Trim()
$MONGO_APP_USERNAME = ($envContent | Select-String "MONGO_APP_USERNAME" | ForEach-Object { $_ -replace "MONGO_APP_USERNAME=", "" }).ToString().Trim()
$MONGO_APP_PASSWORD = ($envContent | Select-String "MONGO_APP_PASSWORD" | ForEach-Object { $_ -replace "MONGO_APP_PASSWORD=", "" }).ToString().Trim()

docker exec mongo1 mongosh -u $MONGO_INITDB_ROOT_USERNAME -p $MONGO_INITDB_ROOT_PASSWORD --authenticationDatabase admin --quiet --eval "rs.status().members.forEach(m => print(m.name + ': ' + m.stateStr))"

Write-Host ""
Write-Host "Checking seeded data..." -ForegroundColor Cyan
docker exec mongo1 mongosh -u $MONGO_APP_USERNAME -p $MONGO_APP_PASSWORD --authenticationDatabase $MONGO_APP_DATABASE $MONGO_APP_DATABASE --quiet --eval "print('Users: ' + db.users.countDocuments()); print('Products: ' + db.products.countDocuments());"

Write-Host ""
Write-Host ""
Write-Host "=== Deployment Complete ===" -ForegroundColor Green
Write-Host ""
Write-Host "Replica set initialized" -ForegroundColor Green
Write-Host "Users created" -ForegroundColor Green
Write-Host "Data seeded" -ForegroundColor Green
Write-Host "Authentication enabled" -ForegroundColor Green
Write-Host "Keyfile security active" -ForegroundColor Green
Write-Host ""
Write-Host "Connection String:" -ForegroundColor Cyan
$connStr = "mongodb://$MONGO_APP_USERNAME:$MONGO_APP_PASSWORD@mongo1:27017,mongo2:27017,mongo3:27017/$MONGO_APP_DATABASE?replicaSet=rs0&authSource=$MONGO_APP_DATABASE"
Write-Host $connStr -ForegroundColor White
Write-Host ""
Write-Host "Admin Connection:" -ForegroundColor Cyan
Write-Host "docker exec -it mongo1 mongosh -u $MONGO_INITDB_ROOT_USERNAME -p $MONGO_INITDB_ROOT_PASSWORD --authenticationDatabase admin" -ForegroundColor White
Write-Host ""
