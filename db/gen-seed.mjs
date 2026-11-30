// Generates db/init/02-seed.sql: 45 todo items with fixed UUIDv7 ids whose timestamp part
// equals created_at. Deterministic: same output every run.
// Usage (from the repo root): node db/gen-seed.mjs > db/init/02-seed.sql && make db-reset
const titles = [
  "Buy groceries", "Renew passport", "Book dentist appointment", "Pay electricity bill",
  "Water the plants", "Call grandma", "Fix the leaking kitchen tap", "Plan weekend hike",
  "Clean the garage", "Write quarterly report", "Review pull requests", "Update CV",
  "Back up laptop", "Order birthday present for Sam", "Cancel unused gym membership",
  "Read 'Domain-Driven Design' chapter 4", "Prepare team retrospective", "Change car oil",
  "Schedule annual health check-up", "Sort out recycling", "Learn basic Rust ownership rules",
  "Replace smoke alarm battery", "Organise photo library", "Submit expense claim",
  "Buy new running shoes", "Defrost the freezer", "Try a new pasta recipe",
  "Set up home Wi-Fi mesh", "File tax return", "Return library books",
  "Draft blog post about API design", "Repaint the fence", "Plan holiday itinerary",
  "Upgrade phone OS", "Donate old clothes", "Fix squeaky bedroom door",
  "Write thank-you notes", "Research electric cars", "Clean out email inbox",
  "Book flights for conference", "Practise guitar for 30 minutes", "Vacuum the car",
  "Check tyre pressure", "Meal-prep for the week", "Archive old project files",
];
const descriptions = [
  "Milk, eggs, bread, coffee and some fruit.", null, "Ask about the wisdom tooth.",
  null, "Especially the ficus in the living room.", null, "Buy a new washer first.",
];
const priorities = ["low", "medium", "high"];

let state = 0x2545f491;
const rand = (bits) => {
  state = (Math.imul(state, 1103515245) + 12345) >>> 0;
  return state >>> (32 - bits);
};
const hex = (n, len) => n.toString(16).padStart(len, "0");

function uuidv7(ms) {
  const ts = hex(ms, 12);
  const randA = hex(rand(12), 3);
  const variant = hex(0x8 | rand(2), 1) + hex(rand(12), 3);
  const randB = hex(rand(24), 6) + hex(rand(24), 6);
  return `${ts.slice(0, 8)}-${ts.slice(8)}-7${randA}-${variant}-${randB}`;
}

const base = Date.UTC(2026, 9, 1, 8, 0, 0); // 2026-10-01T08:00:00.000Z
const iso = (ms) => new Date(ms).toISOString();
const sql = (v) => (v === null ? "NULL" : `'${String(v).replace(/'/g, "''")}'`);

const rows = titles.map((title, i) => {
  const created = base + i * 7 * 3600_000 + (i % 5) * 60_000 + i * 137;
  const completed = i % 3 === 0;
  const updated = completed ? created + 26 * 3600_000 : created;
  const due = i % 4 === 1 ? null : new Date(created + (3 + (i % 10)) * 86400_000).toISOString().slice(0, 10);
  return `  ('${uuidv7(created)}', ${sql(title)}, ${sql(descriptions[i % descriptions.length])}, '${priorities[i % 3]}', ${completed}, ${sql(due)}, '${iso(created)}', '${iso(updated)}')`;
});

console.log(`-- Seed data: ${rows.length} todo items with fixed UUIDv7 ids (timestamp part = created_at).
-- Generated deterministically; contract tests rely on these exact ids and values.
-- Runs only when the Postgres data volume is empty (see ADR-0003). Reseed with: make db-reset

INSERT INTO todo_items (id, title, description, priority, is_completed, due_date, created_at, updated_at) VALUES
${rows.join(",\n")};`);
