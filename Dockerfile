# Use official MongoDB 8 base image
FROM mongo:8

# Install necessary tools
RUN apt-get update && \
    apt-get install -y bash curl && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

# Prepare /scripts directory
RUN mkdir -p /scripts

# Copy init scripts into the image
COPY scripts/init-replset.sh /scripts/init-replset.sh
COPY scripts/seed.js /scripts/seed.js

# Copy replica.key and set strict permissions
COPY replica.key /data/replica.key
RUN chmod 400 /data/replica.key && chown mongodb:mongodb /data/replica.key

# Make scripts executable
RUN chmod +x /scripts/init-replset.sh

# Set default entrypoint (inherited from base image)
# The base image already sets ENTRYPOINT ["docker-entrypoint.sh"]
# and CMD ["mongod"]
