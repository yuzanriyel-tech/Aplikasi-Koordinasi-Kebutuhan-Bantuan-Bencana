const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const { signToken, verifyToken } = require('../src/auth');

function b64url(input) {
  return Buffer.from(input)
    .toString('base64')
    .replaceAll('+', '-')
    .replaceAll('/', '_')
    .replaceAll('=', '');
}

function signRaw(payload) {
  const secret =
    process.env.TOKEN_SECRET || 'poskosync-dev-secret-change-in-prod';
  const header = b64url(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const body = b64url(JSON.stringify(payload));
  const sig = crypto
    .createHmac('sha256', secret)
    .update(`${header}.${body}`)
    .digest('base64')
    .replaceAll('+', '-')
    .replaceAll('/', '_')
    .replaceAll('=', '');
  return `${header}.${body}.${sig}`;
}

test('Token: berlaku, kedaluwarsa ditolak, dipalsukan ditolak', () => {
  const token = signToken({ phone: '081234567890' });
  const payload = verifyToken(token);
  assert.equal(payload.phone, '081234567890');
  assert.ok(payload.exp > payload.iat, 'token harus punya masa berlaku');

  const now = Math.floor(Date.now() / 1000);
  const expired = signRaw({ phone: '0811', iat: now - 100, exp: now - 10 });
  assert.equal(verifyToken(expired), null);

  const legacy = signRaw({ phone: '0812', iat: now });
  assert.equal(verifyToken(legacy).phone, '0812');

  const tampered = token.slice(0, -2) + (token.endsWith('AA') ? 'BB' : 'AA');
  assert.equal(verifyToken(tampered), null);
});
