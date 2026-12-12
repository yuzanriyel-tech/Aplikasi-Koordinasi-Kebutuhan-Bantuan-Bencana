const crypto = require('node:crypto');

const TOKEN_SECRET =
  process.env.TOKEN_SECRET || 'poskosync-dev-secret-change-in-prod';
if (!process.env.TOKEN_SECRET) {
  console.warn(
    '[AUTH] TOKEN_SECRET belum diatur, memakai nilai bawaan (hanya untuk pengembangan). ' +
      'Isi variable TOKEN_SECRET di Railway.'
  );
}

// Masa berlaku token login (hari). Aplikasi meminta token baru tiap dibuka.
const TOKEN_TTL_SECONDS =
  Number(process.env.TOKEN_TTL_DAYS || 30) * 24 * 60 * 60;

function base64UrlEncode(input) {
  return Buffer.from(input)
    .toString('base64')
    .replaceAll('+', '-')
    .replaceAll('/', '_')
    .replaceAll('=', '');
}

function base64UrlDecode(input) {
  const padded = input.replaceAll('-', '+').replaceAll('_', '/');
  return Buffer.from(padded, 'base64').toString('utf8');
}

function signToken(payload) {
  const header = base64UrlEncode(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const body = base64UrlEncode(
    JSON.stringify({
      ...payload,
      iat: Math.floor(Date.now() / 1000),
      exp: Math.floor(Date.now() / 1000) + TOKEN_TTL_SECONDS,
    })
  );
  const sig = crypto
    .createHmac('sha256', TOKEN_SECRET)
    .update(`${header}.${body}`)
    .digest('base64')
    .replaceAll('+', '-')
    .replaceAll('/', '_')
    .replaceAll('=', '');
  return `${header}.${body}.${sig}`;
}

function verifyToken(token) {
  if (!token || typeof token !== 'string') return null;
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  const [header, body, sig] = parts;
  const expected = crypto
    .createHmac('sha256', TOKEN_SECRET)
    .update(`${header}.${body}`)
    .digest('base64')
    .replaceAll('+', '-')
    .replaceAll('/', '_')
    .replaceAll('=', '');

  const sigBuf = Buffer.from(sig);
  const expBuf = Buffer.from(expected);
  if (
    sigBuf.length !== expBuf.length ||
    !crypto.timingSafeEqual(sigBuf, expBuf)
  ) {
    return null;
  }

  let payload;
  try {
    payload = JSON.parse(base64UrlDecode(body));
  } catch {
    return null;
  }
  // Token kedaluwarsa ditolak (token lama tanpa `exp` tetap diterima).
  if (payload.exp && Math.floor(Date.now() / 1000) > payload.exp) {
    return null;
  }
  return payload;
}

function requireAuth(req, res, next) {
  const header = req.headers.authorization || '';
  const match = /^Bearer\s+(.+)$/i.exec(header);
  if (!match) {
    return res
      .status(401)
      .json({ ok: false, message: 'Token autentikasi diperlukan.' });
  }
  const decoded = verifyToken(match[1]);
  if (!decoded || !decoded.phone) {
    return res
      .status(401)
      .json({ ok: false, message: 'Token autentikasi tidak valid.' });
  }
  req.user = decoded;
  return next();
}

module.exports = { signToken, verifyToken, requireAuth };
