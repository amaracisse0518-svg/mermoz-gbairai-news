// Mermoz Gbairai News — envoie une notification à tous les téléphones abonnés.
// Appelé par Supabase (Database Webhook) quand un gbairai ou une annonce est créé.
//
// Variables à mettre dans Vercel → Settings → Environment Variables :
//   SUPABASE_URL          https://xxxx.supabase.co
//   SUPABASE_SERVICE_KEY  la clé « service_role » (secrète, JAMAIS dans config.js)
//   VAPID_PUBLIC_KEY      la clé publique (la même que dans config.js)
//   VAPID_PRIVATE_KEY     la clé privée (secrète)
//   WEBHOOK_SECRET        un mot de passe, le même que dans le webhook Supabase
const webpush = require('web-push');

const env = k => (process.env[k] || '').trim();
const COOLDOWN_MS = 5 * 60 * 1000;   // gbairais : au plus 1 notification toutes les 5 min
let lastGbairai = 0;

async function db(path, opts = {}) {
  const r = await fetch(env('SUPABASE_URL') + '/rest/v1/' + path, {
    ...opts,
    headers: { apikey: env('SUPABASE_SERVICE_KEY'), Authorization: 'Bearer ' + env('SUPABASE_SERVICE_KEY'), 'Content-Type': 'application/json', ...(opts.headers || {}) }
  });
  if (!r.ok) throw new Error('Supabase ' + r.status + ' ' + (await r.text()));
  return r.status === 204 ? null : r.json();
}

module.exports = async (req, res) => {
  if (req.method !== 'POST') return res.status(405).json({ error: 'POST seulement' });
  if (!env('WEBHOOK_SECRET') || req.headers['x-webhook-secret'] !== env('WEBHOOK_SECRET')) return res.status(401).json({ error: 'secret invalide' });
  for (const k of ['SUPABASE_URL', 'SUPABASE_SERVICE_KEY', 'VAPID_PUBLIC_KEY', 'VAPID_PRIVATE_KEY'])
    if (!env(k)) return res.status(500).json({ error: 'variable manquante : ' + k });

  let body = req.body;
  if (typeof body === 'string') { try { body = JSON.parse(body); } catch (e) { body = {}; } }
  const { type, table, record } = body || {};
  if (type !== 'INSERT' || !record) return res.status(200).json({ skipped: 'pas une création' });

  let msg;
  if (table === 'announcements') {
    const urgent = record.kind === 'urgent';
    msg = { title: urgent ? '🚨 Urgent · Administration' : '📢 Annonce · Administration', body: String(record.body || '').slice(0, 160), tag: 'annonce-' + record.id, url: '/#top' };
  } else if (table === 'gbairais') {
    if (record.hidden) return res.status(200).json({ skipped: 'masqué' });
    const [s] = await db('settings?id=eq.1&select=mode');
    if (s && s.mode === 'closed') return res.status(200).json({ skipped: 'plateforme fermée' });
    if (Date.now() - lastGbairai < COOLDOWN_MS) return res.status(200).json({ skipped: 'trop rapproché' });
    lastGbairai = Date.now();
    // Le texte du gbairai n'est jamais mis dans la notification : il n'est pas encore modéré.
    msg = { title: 'Nouveau gbairai 👀', body: 'Ça parle au lycée… viens voir !', tag: 'gbairai', url: '/#fil' };
  } else {
    return res.status(200).json({ skipped: 'table ignorée' });
  }

  webpush.setVapidDetails('mailto:admin@mermoz-gbairai.app', env('VAPID_PUBLIC_KEY'), env('VAPID_PRIVATE_KEY'));
  const subs = await db('push_subs?select=endpoint,p256dh,auth&limit=20000');
  const payload = JSON.stringify(msg);
  let sent = 0; const dead = [];
  for (let i = 0; i < subs.length; i += 50) {
    await Promise.all(subs.slice(i, i + 50).map(s =>
      webpush.sendNotification({ endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } }, payload, { TTL: 6 * 3600, urgency: table === 'announcements' ? 'high' : 'normal' })
        .then(() => { sent++; })
        .catch(e => { if (e.statusCode === 404 || e.statusCode === 410) dead.push(s.endpoint); })
    ));
  }
  // On oublie les téléphones qui ont désinstallé l'appli ou refusé les notifications
  for (const ep of dead) { try { await db('push_subs?endpoint=eq.' + encodeURIComponent(ep), { method: 'DELETE' }); } catch (e) {} }
  return res.status(200).json({ sent, removed: dead.length, total: subs.length });
};
