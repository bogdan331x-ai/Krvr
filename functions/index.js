const { randomBytes } = require('node:crypto');
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, Timestamp } = require('firebase-admin/firestore');
const { onCall, onRequest, HttpsError } = require('firebase-functions/v2/https');
const { defineSecret, defineString } = require('firebase-functions/params');

initializeApp();
const db = getFirestore();
const clientId = defineString('STRAVA_CLIENT_ID');
const callbackUrl = defineString('STRAVA_CALLBACK_URL');
const clientSecret = defineSecret('STRAVA_CLIENT_SECRET');
const states = db.collection('_stravaOAuthStates');
const statePattern = /^[a-f0-9]{64}$/;

function requireUser(request) {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in first.');
  return request.auth.uid;
}

async function exchange(parameters) {
  const response = await fetch('https://www.strava.com/oauth/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      client_id: clientId.value(),
      client_secret: clientSecret.value(),
      ...parameters,
    }),
    signal: AbortSignal.timeout(15000),
  });
  if (!response.ok) {
    throw new HttpsError(
      response.status === 429 ? 'resource-exhausted' :
        response.status >= 500 ? 'unavailable' : 'failed-precondition',
      'Strava token exchange failed. Please try again or reconnect.',
    );
  }
  const result = await response.json();
  if (typeof result.access_token !== 'string' ||
      typeof result.refresh_token !== 'string' ||
      !Number.isInteger(result.expires_at)) {
    throw new HttpsError('internal', 'Strava returned an invalid token response.');
  }
  return result;
}

exports.stravaStart = onCall(async (request) => {
  const uid = requireUser(request);
  const redirect = callbackUrl.value();
  if (redirect !== 'https://stravacallback-ed5cpn4jha-uc.a.run.app') {
    throw new HttpsError('failed-precondition', 'STRAVA_CALLBACK_URL must match the configured Strava callback.');
  }
  const state = randomBytes(32).toString('hex');
  await states.doc(state).create({
    uid,
    status: 'pending',
    expiresAt: Timestamp.fromMillis(Date.now() + 10 * 60 * 1000),
  });
  const url = new URL('https://www.strava.com/oauth/mobile/authorize');
  url.search = new URLSearchParams({
    client_id: clientId.value(),
    redirect_uri: redirect,
    response_type: 'code',
    approval_prompt: 'auto',
    scope: 'activity:write,activity:read',
    state,
  }).toString();
  return { state, url: url.toString() };
});

exports.stravaCallback = onRequest(async (req, res) => {
  res.set('Cache-Control', 'no-store');
  const state = req.query.state;
  if (typeof state !== 'string' || !statePattern.test(state)) {
    res.status(400).send('Invalid authorization state.');
    return;
  }
  const ref = states.doc(state);
  const scope = typeof req.query.scope === 'string' ? req.query.scope.split(/[,\s]+/) : [];
  const code = req.query.code;
  const granted = typeof code === 'string' && code.length > 0 && code.length < 1024 &&
      scope.includes('activity:write') &&
      (scope.includes('activity:read') || scope.includes('activity:read_all')) &&
      !req.query.error;
  const updated = await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const data = snapshot.data();
    if (!data || data.status !== 'pending' || data.expiresAt.toMillis() <= Date.now()) return false;
    transaction.update(ref, granted ? { status: 'authorized', code } : { status: 'denied' });
    return true;
  });
  if (!updated) {
    res.status(400).send('Authorization expired. Return to Krvr and reconnect.');
    return;
  }
  const link = `krvr://oauth/strava?state=${state}`;
  res.type('html').send(`<!doctype html><meta name="viewport" content="width=device-width, initial-scale=1"><meta http-equiv="refresh" content="0;url=${link}"><title>Return to Krvr</title><p>Return to Krvr to finish connecting Strava.</p><p><a href="${link}">Open Krvr</a></p>`);
});

exports.stravaFinish = onCall({ secrets: [clientSecret] }, async (request) => {
  const uid = requireUser(request);
  const state = request.data?.state;
  if (typeof state !== 'string' || !statePattern.test(state)) {
    throw new HttpsError('invalid-argument', 'Invalid authorization state.');
  }
  const ref = states.doc(state);
  const result = await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const data = snapshot.data();
    if (!data || data.uid !== uid || data.expiresAt.toMillis() <= Date.now()) {
      throw new HttpsError('permission-denied', 'Authorization expired or belongs to another account.');
    }
    if (data.status === 'complete') return { tokens: data.tokens };
    if (data.status !== 'authorized') {
      throw new HttpsError('failed-precondition', 'Strava authorization is incomplete or was denied.');
    }
    transaction.update(ref, { status: 'processing' });
    return { code: data.code };
  });
  if (result.tokens) return result.tokens;
  try {
    const tokens = await exchange({ grant_type: 'authorization_code', code: result.code });
    await ref.update({ status: 'complete', tokens, code: null });
    return tokens;
  } catch (error) {
    await ref.update({ status: 'failed', code: null });
    throw error;
  }
});

exports.stravaAcknowledge = onCall(async (request) => {
  const uid = requireUser(request);
  const state = request.data?.state;
  if (typeof state !== 'string' || !statePattern.test(state)) {
    throw new HttpsError('invalid-argument', 'Invalid authorization state.');
  }
  const ref = states.doc(state);
  await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    if (snapshot.data()?.uid !== uid) throw new HttpsError('permission-denied', 'Invalid authorization state.');
    transaction.delete(ref);
  });
});

exports.stravaRefresh = onCall({ secrets: [clientSecret] }, async (request) => {
  requireUser(request);
  const token = request.data?.refreshToken;
  if (typeof token !== 'string' || token.length === 0 || token.length > 1024) {
    throw new HttpsError('invalid-argument', 'Invalid refresh token.');
  }
  return exchange({ grant_type: 'refresh_token', refresh_token: token });
});

exports.stravaActivities = onCall({ region: 'us-central1', secrets: [clientSecret] }, async (request) => {
  requireUser(request);
  const { accessToken, refreshToken, page, perPage, after, before } = request.data || {};
  if (typeof accessToken !== 'string' || accessToken.length === 0 || accessToken.length > 1024 ||
      typeof refreshToken !== 'string' || refreshToken.length === 0 || refreshToken.length > 1024 ||
      !Number.isSafeInteger(page) || page < 1 ||
      !Number.isInteger(perPage) || perPage < 1 || perPage > 200 ||
      (after != null && (!Number.isSafeInteger(after) || after < 0)) ||
      (before != null && (!Number.isSafeInteger(before) || before < 0))) {
    throw new HttpsError('invalid-argument', 'Invalid Strava activity request.');
  }
  const url = new URL('https://www.strava.com/api/v3/athlete/activities');
  url.searchParams.set('page', String(page));
  url.searchParams.set('per_page', String(perPage));
  if (after != null) url.searchParams.set('after', String(after));
  if (before != null) url.searchParams.set('before', String(before));

  async function load(token) {
    return fetch(url, {
      headers: { Authorization: `Bearer ${token}` },
      signal: AbortSignal.timeout(15000),
    });
  }

  let refreshed = null;
  try {
    let response = await load(accessToken);
    if (response.status === 401) {
      refreshed = await exchange({ grant_type: 'refresh_token', refresh_token: refreshToken });
      response = await load(refreshed.access_token);
    }
    if (response.status === 429) {
      const retryAfter = Number(response.headers.get('retry-after'));
      return {
        status: 'rate_limited',
        retryAfter: Number.isSafeInteger(retryAfter) && retryAfter > 0 ? retryAfter : null,
        tokens: refreshed,
      };
    }
    if (response.status === 401 || response.status === 403) {
      return { status: 'unauthorized', tokens: refreshed };
    }
    if (!response.ok) {
      return { status: 'unavailable', tokens: refreshed };
    }
    const activities = await response.json();
    if (!Array.isArray(activities)) {
      return { status: 'invalid_response', tokens: refreshed };
    }
    return {
      status: 'ok',
      tokens: refreshed,
      activities: activities.map((activity) => ({
        id: activity.id,
        name: activity.name,
        sport_type: activity.sport_type || activity.type,
        start_date: activity.start_date,
        distance: activity.distance,
        moving_time: activity.moving_time,
        elapsed_time: activity.elapsed_time,
        total_elevation_gain: activity.total_elevation_gain,
        average_speed: activity.average_speed,
        max_speed: activity.max_speed,
      })),
    };
  } catch (error) {
    if (error instanceof HttpsError) throw error;
    return { status: 'unavailable', tokens: refreshed };
  }
});