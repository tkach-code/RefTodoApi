// Runs before the tests: is every target in this run up? Stops with one clear line per target that
// isn't, instead of a page of failed tests. Never starts anything: that's `make up`'s job.
// Backends answer /health (which also checks the database); the gateway answers /docs, which
// needs no API key and doesn't count toward the rate limit.

import { targets } from './lib/targets.mjs';

const problems = [];

for (const target of targets) {
  const path = target.isGateway ? '/docs/' : '/health';
  try {
    const response = await fetch(target.url + path, { signal: AbortSignal.timeout(5000) });
    if (response.status !== 200) problems.push(`${target.name} answered ${response.status} on ${path} at ${target.url}`);
  } catch (error) {
    problems.push(`${target.name} isn't reachable at ${target.url} (${error.cause?.code || error.name})`);
  }
}

if (problems.length > 0) {
  for (const problem of problems) console.error(`✖ ${problem}`);
  console.error('Start the stack with `make up` (or `make <backend>-up` for one backend), then re-run.');
  process.exit(1);
}

console.log(`Smoke suite against: ${targets.map((target) => `${target.name} (${target.url})`).join(', ')}`);
