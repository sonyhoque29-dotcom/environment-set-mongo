# Quick start script for MongoDB Replica Set Cluster (Windows PowerShell)

Write-Host "=== MongoDB 8 Replica Set Cluster - Quick Start ===" -ForegroundColor Cyan
Write-Host ""

# Check if replica.key exists
if (-not (Test-Path "replica.key")) {
    Write-Host "⚠️  replica.key not found. Generating..." -ForegroundColor Yellow
    $bytes = New-Object byte[] 756
    (New-Object Security.Cryptography.RNGCryptoServiceProvider).GetBytes($bytes)
    [Convert]::ToBase64String($bytes) | Out-File -Encoding ASCII -NoNewline replica.key
    icacls replica.key /inheritance:r /grant:r "$($env:USERNAME):(R)" | Out-Null
    Write-Host "✓ replica.key generated" -ForegroundColor Green
} else {
    Write-Host "✓ replica.key exists" -ForegroundColor Green
}

Write-Host ""
Write-Host "Building custom MongoDB image..." -ForegroundColor Cyan
docker-compose build

Write-Host ""
Write-Host "Starting MongoDB cluster..." -ForegroundColor Cyan
docker-compose up -d

Write-Host ""
Write-Host "Waiting for initialization to complete..." -ForegroundColor Cyan
Write-Host "(This may take 1-2 minutes)" -ForegroundColor Yellow
Write-Host ""

# Follow logs until mongo-init completes
docker-compose logs -f mongo-init

Write-Host ""
Write-Host "=== Cluster Ready ===" -ForegroundColor Green
Write-Host ""
Write-Host "Verify replica set status:" -ForegroundColor Cyan
Write-Host '  docker exec -it mongo1 mongosh -u admin -p secureRootPassword123 --authenticationDatabase admin --eval "rs.status()"' -ForegroundColor White
Write-Host ""
Write-Host "Check seeded data:" -ForegroundColor Cyan
Write-Host '  docker exec -it mongo1 mongosh -u appuser -p secureAppPassword456 --authenticationDatabase myappdb myappdb --eval "db.users.find().pretty()"' -ForegroundColor White
Write-Host ""
Write-Host "Connection string:" -ForegroundColor Cyan
Write-Host "  mongodb://appuser:secureAppPassword456@mongo1:27017,mongo2:27017,mongo3:27017/myappdb?replicaSet=rs0&authSource=myappdb" -ForegroundColor White
Write-Host ""
