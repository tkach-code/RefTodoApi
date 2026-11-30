// Which targets this run checks, where they are, and one request helper shared by every test file.
//
// SMOKE_TARGET   all (default) | gateway | dotnet | node | rust | go
// SMOKE_HOSTS    localhost (default: run on the host, e.g. from VS Code, against the published ports)
//                | compose (run in the `smoke` container, against compose service names)
// SMOKE_BASE_URL overrides the URL when SMOKE_TARGET names one target, e.g. a backend run on the host
//                (http://host.docker.internal:5001 from the container)
// API_KEY        sent as X-API-Key to the gateway only (default demo-api-key)

export const BACKENDS = ['dotnet', 'node', 'rust', 'go'];

const URLS = {
  // The ports compose publishes on the host (see compose.yaml).
  localhost: {
    gateway: 'http://localhost:8000',
    dotnet: 'http://localhost:5001',
    node: 'http://localhost:5002',
    rust: 'http://localhost:5003',
    go: 'http://localhost:5004',
  },
  // Service names on the compose network, for the `smoke` container.
  compose: {
    gateway: 'http://kong:8000',
    dotnet: 'http://dotnet:8080',
    node: 'http://node:8080',
    rust: 'http://rust:8080',
    go: 'http://go:8080',
  },
};

const hosts = process.env.SMOKE_HOSTS || 'localhost';
if (!(hosts in URLS)) throw new Error(`SMOKE_HOSTS must be localhost or compose; got "${hosts}"`);
const DEFAULT_URLS = URLS[hosts];

const API_KEY = process.env.API_KEY || 'demo-api-key';
const selected = process.env.SMOKE_TARGET || 'all';

if (selected !== 'all' && !(selected in DEFAULT_URLS)) {
  throw new Error(`SMOKE_TARGET must be all, gateway, ${BACKENDS.join(', ')}; got "${selected}"`);
}
if (process.env.SMOKE_BASE_URL && selected === 'all') {
  throw new Error('SMOKE_BASE_URL needs SMOKE_TARGET set to a single target');
}

/** @typedef {{ name: string, url: string, isGateway: boolean }} Target */

/** @type {Target[]} The targets this run checks, gateway last so its requests come after the backends'. */
export const targets = (selected === 'all' ? [...BACKENDS, 'gateway'] : [selected]).map((name) => ({
  name,
  url: (selected !== 'all' && process.env.SMOKE_BASE_URL) || DEFAULT_URLS[name],
  isGateway: name === 'gateway',
}));

/** True when every backend is in this run: the cross-backend test needs all four. */
export const allBackendsSelected = selected === 'all';

/** @param {string} name */
export function backend(name) {
  return { name, url: DEFAULT_URLS[name], isGateway: false };
}

/**
 * One HTTP request. Adds the API key for the gateway, turns a gateway 429 into a clear failure, and
 * returns the parsed JSON body (or null) next to the raw response.
 *
 * @param {Target} target
 * @param {string} method
 * @param {string} path
 * @param {{ json?: unknown, contentType?: string }} [options]
 */
export async function call(target, method, path, { json, contentType = 'application/json' } = {}) {
  const headers = {};
  if (target.isGateway && path.startsWith('/api/')) headers['X-API-Key'] = API_KEY;
  if (json !== undefined) headers['Content-Type'] = contentType;

  const response = await fetch(target.url + path, {
    method,
    headers,
    body: json === undefined ? undefined : JSON.stringify(json),
  });

  if (target.isGateway && response.status === 429) {
    throw new Error(
      'gateway rate limit hit (60 requests/minute, shared with test-contract, test-distribution and ' +
        'test-failover): wait a minute and re-run',
    );
  }

  const text = await response.text();
  const isJson = (response.headers.get('content-type') || '').includes('json');
  const body = isJson && text ? JSON.parse(text) : null;
  return { status: response.status, headers: response.headers, body, text };
}

/**
 * Deletes todo items a failed test left behind. For the gateway it goes straight to a backend (same
 * database): that costs none of the rate-limit budget and still works after a 429. Never fails the
 * run itself; it prints what it couldn't remove.
 *
 * @param {Target} target
 * @param {Iterable<string>} ids
 */
export async function cleanUp(target, ids) {
  const via = target.isGateway ? backend('dotnet') : target;
  const failed = [];
  for (const id of ids) {
    try {
      const response = await call(via, 'DELETE', `/api/v1/todos/${id}`);
      if (response.status !== 204 && response.status !== 404) failed.push(id);
    } catch {
      failed.push(id);
    }
  }
  if (failed.length > 0) {
    console.error(`Could not delete smoke todo items ${failed.join(', ')}: see smoke-tests/README.md`);
  }
}

/** A title no other run uses, so leftovers from a failed run are easy to spot and never collide. */
export function uniqueTitle(label) {
  return `smoke ${label} ${crypto.randomUUID().slice(0, 8)}`;
}
