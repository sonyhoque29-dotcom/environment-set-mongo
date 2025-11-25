// Idempotent seed script for initial data
// Uses updateOne with upsert to ensure safe and repeatable operations

print("=== Seeding Initial Data ===");

// Create collections if they don't exist
db.createCollection("users");
db.createCollection("products");

// Seed users collection
print("Seeding users...");

const users = [
  {
    _id: "user001",
    username: "john_doe",
    email: "john.doe@example.com",
    firstName: "John",
    lastName: "Doe",
    role: "admin",
    createdAt: new Date("2024-01-01T00:00:00Z")
  },
  {
    _id: "user002",
    username: "jane_smith",
    email: "jane.smith@example.com",
    firstName: "Jane",
    lastName: "Smith",
    role: "user",
    createdAt: new Date("2024-01-02T00:00:00Z")
  },
  {
    _id: "user003",
    username: "bob_wilson",
    email: "bob.wilson@example.com",
    firstName: "Bob",
    lastName: "Wilson",
    role: "user",
    createdAt: new Date("2024-01-03T00:00:00Z")
  }
];

users.forEach(user => {
  db.users.updateOne(
    { _id: user._id },
    { $set: user },
    { upsert: true }
  );
});

print(`✓ Seeded ${users.length} users`);

// Seed products collection
print("Seeding products...");

const products = [
  {
    _id: "prod001",
    name: "Laptop Pro 15",
    category: "Electronics",
    price: 1299.99,
    stock: 50,
    description: "High-performance laptop with 15-inch display",
    tags: ["laptop", "computer", "electronics"],
    createdAt: new Date("2024-01-01T00:00:00Z")
  },
  {
    _id: "prod002",
    name: "Wireless Mouse",
    category: "Accessories",
    price: 29.99,
    stock: 200,
    description: "Ergonomic wireless mouse with precision tracking",
    tags: ["mouse", "wireless", "accessories"],
    createdAt: new Date("2024-01-01T00:00:00Z")
  },
  {
    _id: "prod003",
    name: "USB-C Hub",
    category: "Accessories",
    price: 49.99,
    stock: 150,
    description: "Multi-port USB-C hub with HDMI and ethernet",
    tags: ["usb-c", "hub", "accessories"],
    createdAt: new Date("2024-01-01T00:00:00Z")
  },
  {
    _id: "prod004",
    name: "Mechanical Keyboard",
    category: "Accessories",
    price: 89.99,
    stock: 75,
    description: "RGB mechanical keyboard with blue switches",
    tags: ["keyboard", "mechanical", "rgb"],
    createdAt: new Date("2024-01-02T00:00:00Z")
  },
  {
    _id: "prod005",
    name: "4K Monitor",
    category: "Electronics",
    price: 399.99,
    stock: 30,
    description: "27-inch 4K UHD monitor with HDR support",
    tags: ["monitor", "4k", "display"],
    createdAt: new Date("2024-01-02T00:00:00Z")
  }
];

products.forEach(product => {
  db.products.updateOne(
    { _id: product._id },
    { $set: product },
    { upsert: true }
  );
});

print(`✓ Seeded ${products.length} products`);

// Create indexes for better query performance
print("Creating indexes...");

db.users.createIndex({ username: 1 }, { unique: true });
db.users.createIndex({ email: 1 }, { unique: true });
db.products.createIndex({ category: 1 });
db.products.createIndex({ tags: 1 });
db.products.createIndex({ name: "text", description: "text" });

print("✓ Indexes created");

// Verify seeded data
const userCount = db.users.countDocuments();
const productCount = db.products.countDocuments();

print("");
print("=== Seed Summary ===");
print(`Total Users: ${userCount}`);
print(`Total Products: ${productCount}`);
print("✓ Seeding complete");
