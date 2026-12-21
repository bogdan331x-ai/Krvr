const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const callback = 'https://stravacallback-ed5cpn4jha-uc.a.run.app';

function loadFunctions(callbackValue, writes, fetchHandler) {
  class HttpsError extends Error {
    constructor(code, message) {
      super(message);
      this.code = code;
    }
  }
  const db = {
    collection: () => ({
      doc: () => ({ create: async (data) => writes.push(data) }),
    }),
    runTransaction: async (callback) => callback({
      get: async () => ({ data: () => ({
        status: 'pending',
        expiresAt: { toMillis: () => Date.now() + 60000 },
      }) }),
      update: (_, data) => writes.push(data),
    }),
  };
  const dependencies = {
    'firebase-admin/app': { initializeApp() {} },
    'firebase-admin/firestore': {
      getFirestore: () => db,
      Timestamp: { fromMillis: (value) => value },
    },
    'firebase-functions/v2/https': {
      onCall: (options, handler) => handler || options,
      onRequest: (handler) => handler,
      HttpsError,
    },
    'firebase-functions/params': {
      defineSecret: () => ({ value: () => 'server-test-secret' }),
      defineString: (name) => ({
        value: () => name === 'STRAVA_CLIENT_ID' ? '310436' : callbackValue,
      }),
    },
  };
  const module = { exports: {} };
  vm.runInNewContext(
    fs.readFileSync(path.join(__dirname, '..', 'index.js'), 'utf8'),
    {
      module,
      exports: module.exports,
      require: (name) => dependencies[name] || require(name),
      URL,
      URLSearchParams,
      AbortSignal,
      fetch: fetchHandler,
    },
  );
  return module.exports;
}

test('stravaStart sends the exact configured callback URI', async () => {
  const writes = [];
  const { stravaStart } = loadFunctions(callback, writes);
  const result = await stravaStart({ auth: { uid: 'user' } });
  const url = new URL(result.url);
  assert.equal(url.searchParams.get('redirect_uri'), callback);
  assert.equal(url.searchParams.get('client_id'), '310436');
  assert.equal(url.searchParams.get('state'), result.state);
  assert.equal(url.searchParams.get('scope'), 'activity:write,activity:read');
  assert.equal(writes.length, 1);
});

test('activities refresh once after 401 and forward pagination', async () => {
  const calls = [];
  const fetchHandler = async (url, options) => {
    calls.push({ url: String(url), options });
    if (calls.length === 1) return { status: 401 };
    if (calls.length === 2) {
      return {
        ok: true,
        json: async () => ({
          access_token: 'new-access',
          refresh_token: 'new-refresh',
          expires_at: 2000000000,
        }),
      };
    }
    return {
      ok: true,
      status: 200,
      json: async () => [{
        id: 123,
        name: 'Ski day',
        sport_type: 'AlpineSki',
        start_date: '2026-01-02T10:00:00Z',
        distance: 5000,
        moving_time: 600,
        elapsed_time: 700,
        total_elevation_gain: 50,
        average_speed: 4,
        max_speed: 8,
      }],
    };
  };
  const { stravaActivities } = loadFunctions(callback, [], fetchHandler);
  const result = await stravaActivities({
    auth: { uid: 'user' },
    data: { accessToken: 'old', refreshToken: 'refresh', page: 2, perPage: 30, after: 100, before: 200 },
  });
  assert.equal(result.status, 'ok');
  assert.equal(result.tokens.refresh_token, 'new-refresh');
  assert.equal(result.activities[0].id, 123);
  assert.equal(calls.length, 3);
  const url = new URL(calls[0].url);
  assert.equal(url.searchParams.get('page'), '2');
  assert.equal(url.searchParams.get('per_page'), '30');
  assert.equal(url.searchParams.get('after'), '100');
  assert.equal(url.searchParams.get('before'), '200');
  assert.equal(calls[2].options.headers.Authorization, 'Bearer new-access');
});

test('activities return rotated tokens even when the retry is rate limited', async () => {
  let calls = 0;
  const { stravaActivities } = loadFunctions(callback, [], async () => {
    calls++;
    if (calls === 1) return { status: 401 };
    if (calls === 2) {
      return {
        ok: true,
        json: async () => ({
          access_token: 'new-access',
          refresh_token: 'new-refresh',
          expires_at: 2000000000,
        }),
      };
    }
    return { status: 429, headers: { get: () => '120' } };
  });
  const result = await stravaActivities({
    auth: { uid: 'user' },
    data: { accessToken: 'old', refreshToken: 'refresh', page: 1, perPage: 30 },
  });
  assert.equal(result.status, 'rate_limited');
  assert.equal(result.retryAfter, 120);
  assert.equal(result.tokens.refresh_token, 'new-refresh');
  assert.equal(calls, 3);
});

test('activities refresh at most once and retain rotated tokens on a second 401', async () => {
  let calls = 0;
  const { stravaActivities } = loadFunctions(callback, [], async () => {
    calls++;
    if (calls === 2) {
      return {
        ok: true,
        json: async () => ({
          access_token: 'new-access',
          refresh_token: 'new-refresh',
          expires_at: 2000000000,
        }),
      };
    }
    return { status: 401 };
  });
  const result = await stravaActivities({
    auth: { uid: 'user' },
    data: { accessToken: 'old', refreshToken: 'refresh', page: 1, perPage: 30 },
  });
  assert.equal(result.status, 'unauthorized');
  assert.equal(result.tokens.refresh_token, 'new-refresh');
  assert.equal(calls, 3);
});

test('activities retain rotated tokens if the retry encounters a network error', async () => {
  let calls = 0;
  const { stravaActivities } = loadFunctions(callback, [], async () => {
    calls++;
    if (calls === 1) return { status: 401 };
    if (calls === 2) {
      return {
        ok: true,
        json: async () => ({
          access_token: 'new-access',
          refresh_token: 'new-refresh',
          expires_at: 2000000000,
        }),
      };
    }
    throw new Error('network unavailable');
  });
  const result = await stravaActivities({
    auth: { uid: 'user' },
    data: { accessToken: 'old', refreshToken: 'refresh', page: 1, perPage: 30 },
  });
  assert.equal(result.status, 'unavailable');
  assert.equal(result.tokens.refresh_token, 'new-refresh');
});

test('callback only authorizes when both read and write scopes were granted', async () => {
  for (const [scope, expected] of [
    ['activity:write,activity:read', 'authorized'],
    ['activity:write', 'denied'],
  ]) {
    const writes = [];
    const { stravaCallback } = loadFunctions(callback, writes);
    const response = {
      set() { return this; },
      type() { return this; },
      status() { return this; },
      send() { return this; },
    };
    await stravaCallback({
      query: { state: 'a'.repeat(64), code: 'code', scope },
    }, response);
    assert.equal(writes[0].status, expected);
  }
});

test('activities require authentication and valid pagination', async () => {
  const { stravaActivities } = loadFunctions(callback, [], async () => {
    throw new Error('unexpected request');
  });
  await assert.rejects(stravaActivities({}), (error) => error.code === 'unauthenticated');
  await assert.rejects(
    stravaActivities({ auth: { uid: 'user' }, data: {
      accessToken: 'token', refreshToken: 'refresh', page: 0, perPage: 201,
    } }),
    (error) => error.code === 'invalid-argument',
  );
});

test('stravaStart rejects a callback with a wrong host, path, slash or whitespace', async () => {
  for (const invalid of [
    'https://example.com',
    `${callback}/stravaFinish`,
    `${callback}/`,
    `${callback} `,
  ]) {
    const writes = [];
    const { stravaStart } = loadFunctions(invalid, writes);
    await assert.rejects(
      stravaStart({ auth: { uid: 'user' } }),
      (error) => error.code === 'failed-precondition',
    );
    assert.equal(writes.length, 0);
  }
});
