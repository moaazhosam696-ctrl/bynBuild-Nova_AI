// Cloudflare Worker + D1: قاعدة بيانات مستخدمي AI Chat.
// POST /register          (Authorization: Bearer <Google access token>)  تسجيل/تحديث المستخدم
// GET  /admin             صفحة عرض المستخدمين (تطلب مفتاح المشرف)
// GET  /admin/users       ?q=&limit=&offset=   (x-admin-key)
// GET  /admin/stats       (x-admin-key)

const J = (o, s = 200) =>
  new Response(JSON.stringify(o), { status: s, headers: { 'content-type': 'application/json; charset=utf-8' } });

function isAdmin(req, env) {
  const k = req.headers.get('x-admin-key') || '';
  const a = new TextEncoder().encode(k);
  const b = new TextEncoder().encode(env.ADMIN_KEY || '');
  if (!env.ADMIN_KEY || a.length !== b.length) return false;
  return crypto.subtle.timingSafeEqual(a, b);
}

const s = (v, n) => (typeof v === 'string' ? v.slice(0, n) : '');

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    const p = url.pathname.replace(/\/+$/, '') || '/';
    try {
      if (p === '/' ) return J({ ok: true, service: 'ai-chat-users' });

      if (p === '/register' && req.method === 'POST') {
        const m = /^Bearer\s+(.+)$/i.exec(req.headers.get('authorization') || '');
        if (!m) return J({ error: 'missing token' }, 401);
        const r = await fetch('https://www.googleapis.com/oauth2/v3/userinfo', {
          headers: { authorization: 'Bearer ' + m[1] },
        });
        if (!r.ok) return J({ error: 'invalid token' }, 401);
        const g = await r.json();
        if (!g.sub || !g.email) return J({ error: 'invalid profile' }, 401);
        let b = {};
        try { b = await req.json(); } catch (_) {}
        const now = Date.now();
        await env.DB.prepare(
          `INSERT INTO users (id,email,name,picture,created_at,last_login,login_count,app_version,platform,lang)
           VALUES (?1,?2,?3,?4,?5,?5,1,?6,?7,?8)
           ON CONFLICT(id) DO UPDATE SET email=?2,name=?3,picture=?4,last_login=?5,
             login_count=login_count+1,app_version=?6,platform=?7,lang=?8`
        ).bind(g.sub, g.email, s(g.name, 200), s(g.picture, 500), now,
               s(b.version, 40), s(b.platform, 20), s(b.lang, 10)).run();
        const row = await env.DB.prepare('SELECT created_at, login_count FROM users WHERE id=?1').bind(g.sub).first();
        return J({ ok: true, user: { id: g.sub, email: g.email, name: g.name || '', created_at: row.created_at, login_count: row.login_count } });
      }

      if (p === '/admin' && req.method === 'GET') {
        return new Response(ADMIN_HTML, { headers: { 'content-type': 'text/html; charset=utf-8' } });
      }

      if (p.startsWith('/admin/')) {
        if (!isAdmin(req, env)) return J({ error: 'forbidden' }, 403);
        if (p === '/admin/stats') {
          const now = Date.now(), wk = now - 7 * 864e5, day = now - 864e5;
          const q = await env.DB.prepare(
            'SELECT COUNT(*) total, SUM(created_at>?1) new7, SUM(last_login>?1) active7, SUM(last_login>?2) active1 FROM users'
          ).bind(wk, day).first();
          return J({ total: q.total || 0, new_7d: q.new7 || 0, active_7d: q.active7 || 0, active_24h: q.active1 || 0 });
        }
        if (p === '/admin/users') {
          const limit = Math.min(Math.max(parseInt(url.searchParams.get('limit') || '50', 10) || 50, 1), 200);
          const offset = Math.max(parseInt(url.searchParams.get('offset') || '0', 10) || 0, 0);
          const q = '%' + (url.searchParams.get('q') || '').trim() + '%';
          const rows = await env.DB.prepare(
            'SELECT * FROM users WHERE email LIKE ?1 OR name LIKE ?1 ORDER BY last_login DESC LIMIT ?2 OFFSET ?3'
          ).bind(q, limit, offset).all();
          return J({ users: rows.results });
        }
      }
      return J({ error: 'not found' }, 404);
    } catch (e) {
      return J({ error: 'server error' }, 500);
    }
  },
};

const ADMIN_HTML = `<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>مستخدمو AI Chat</title>
<style>body{font-family:system-ui,sans-serif;margin:16px;background:#111;color:#eee}
input,button{padding:8px;border-radius:8px;border:1px solid #444;background:#222;color:#eee}
table{width:100%;border-collapse:collapse;margin-top:12px;font-size:14px}
td,th{border-bottom:1px solid #333;padding:6px;text-align:start}img{width:28px;height:28px;border-radius:50%}
.st{display:flex;gap:12px;flex-wrap:wrap;margin:12px 0}.st div{background:#1b1b1b;padding:10px 14px;border-radius:10px}</style>
<h2>مستخدمو AI Chat</h2>
<input id="k" type="password" placeholder="مفتاح المشرف"> <input id="q" placeholder="بحث بالبريد أو الاسم">
<button onclick="go()">عرض</button><div class="st" id="st"></div><div style="overflow:auto"><table id="t"></table></div>
<script>
const k=document.getElementById('k');k.value=sessionStorage.getItem('ak')||'';
const d=t=>t?new Date(t).toLocaleString('ar-EG'):'';
async function api(p){const r=await fetch(p,{headers:{'x-admin-key':k.value}});if(!r.ok)throw new Error(r.status);return r.json()}
async function go(){try{sessionStorage.setItem('ak',k.value);
const s=await api('/admin/stats');
document.getElementById('st').innerHTML=[['الإجمالي',s.total],['جدد (7 أيام)',s.new_7d],['نشطون (7 أيام)',s.active_7d],['نشطون (24 ساعة)',s.active_24h]].map(x=>'<div>'+x[0]+': <b>'+x[1]+'</b></div>').join('');
const u=await api('/admin/users?limit=200&q='+encodeURIComponent(document.getElementById('q').value));
const t=document.getElementById('t');t.innerHTML='<tr><th></th><th>الاسم</th><th>البريد</th><th>أول دخول</th><th>آخر دخول</th><th>مرات</th><th>الإصدار</th></tr>';
for(const x of u.users){const r=t.insertRow();r.innerHTML='<td></td><td></td><td></td><td></td><td></td><td></td><td></td>';
const c=r.cells;if(x.picture){const i=document.createElement('img');i.src=x.picture;i.referrerPolicy='no-referrer';c[0].append(i)}
c[1].textContent=x.name||'';c[2].textContent=x.email;c[3].textContent=d(x.created_at);c[4].textContent=d(x.last_login);c[5].textContent=x.login_count;c[6].textContent=x.app_version||''}
}catch(e){alert('تعذّر الجلب: مفتاح خاطئ أو خطأ في الخادم ('+e.message+')')}}
if(k.value)go();
</script></html>`;
