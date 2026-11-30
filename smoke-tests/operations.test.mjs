// Health and API description endpoints. None of these count toward the gateway's rate limit.

import assert from 'node:assert/strict';
import { describe, test } from 'node:test';

import { assertResponse } from './lib/assertions.mjs';
import { BACKENDS, call, targets } from './lib/targets.mjs';

for (const target of targets) {
  describe(`operations on ${target.name}`, () => {
    if (target.isGateway) {
      // /health is not routed through the gateway; Kong uses it itself for its health checks.
      test('GET /docs serves Swagger UI', async () => {
        const response = await call(target, 'GET', '/docs/');
        assert.equal(response.status, 200);
        assert.match(response.headers.get('content-type') || '', /^text\/html/);
        assert.match(response.text, /swagger/i);
      });

      for (const name of BACKENDS) {
        test(`GET /openapi/${name}.json returns ${name}'s own OpenAPI document`, async () => {
          const response = await call(target, 'GET', `/openapi/${name}.json`);
          assert.equal(response.status, 200);
          assert.match(response.headers.get('content-type') || '', /^application\/json/);
          assert.equal(response.headers.get('x-backend'), name);
          assert.match(response.body.openapi, /^3\./);
          assert.ok(response.body.paths['/api/v1/todos'], 'the document should describe /api/v1/todos');
        });
      }
      return;
    }

    test('GET /health reports ok', async () => {
      const response = await call(target, 'GET', '/health');
      assertResponse(target, response, 200);
      assert.deepEqual(response.body, { status: 'ok' });
    });

    test('GET /openapi.json returns its own OpenAPI document', async () => {
      const response = await call(target, 'GET', '/openapi.json');
      assertResponse(target, response, 200, null);
      assert.match(response.headers.get('content-type') || '', /^application\/json/);
      assert.match(response.body.openapi, /^3\./);
      assert.ok(response.body.paths['/api/v1/todos'], 'the document should describe /api/v1/todos');
    });
  });
}
