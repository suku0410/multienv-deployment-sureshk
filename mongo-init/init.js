// Runs once, when the MongoDB volume is first created.
// Adds sample tickets so the /dev and /prod pages are not empty on first start.
const now = new Date();

db = db.getSiblingDB("tickets_dev");
db.todos.insertMany([
  { title: "[DEV] Fix login bug", description: "500 error on login page", completed: false, created_at: now },
  { title: "[DEV] Add dark mode", description: "UI experiment", completed: false, created_at: now },
  { title: "[DEV] Refactor ticket model", description: "Clean up fields", completed: true, created_at: now },
]);

db = db.getSiblingDB("tickets_prod");
db.todos.insertMany([
  { title: "[PROD] Customer password reset failing", description: "Reported by support", completed: false, created_at: now },
  { title: "[PROD] Invoice PDF missing logo", description: "All customers affected", completed: true, created_at: now },
]);
