// Real-browser test of build/web: menu -> new world -> play. node tools/test_web.js OUT_DIR
const pw = require('playwright'), { devices } = pw, kind = process.env.BROWSER || 'chromium'; const http = require('http'), fs = require('fs'), path = require('path');
const out = process.argv[2] || 'build/web_test', mobile = process.argv[3] === 'mobile', join = process.argv[4]; fs.mkdirSync(out, { recursive: true });
const root = path.join(__dirname, '../build/web'), types = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.png': 'image/png', '.json': 'application/json' };
const srv = http.createServer((q, r) => { const f = path.join(root, path.normalize(q.url.split('?')[0]).replace(/\/$/, '/index.html')); if (!f.startsWith(root) || !fs.existsSync(f)) { r.writeHead(404); return r.end(); } r.writeHead(200, { 'content-type': types[path.extname(f)] || 'application/octet-stream' }); fs.createReadStream(f).pipe(r); });
(async () => {
  await new Promise(r => srv.listen(0, '127.0.0.1', r));
  const b = await pw[kind].launch(kind === 'chromium' ? { ...(process.env.SITE && process.env.HTTPS_PROXY ? { proxy: { server: process.env.HTTPS_PROXY } } : {}), args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'] } : kind === 'firefox' ? { headless: !process.env.DISPLAY, firefoxUserPrefs: { 'webgl.force-enabled': true, 'webgl.disabled': false } } : {});
  const ctx = await b.newContext(mobile ? { ...devices['Pixel 5 landscape'] } : { viewport: { width: 1280, height: 720 } }); const p = await ctx.newPage();
  const log = []; p.on('console', m => log.push(m.text())); p.on('pageerror', e => /Pointer lock requires the window to have focus/.test(e.message) ? 0 /* automation window is never focused */ : log.push('PAGEERROR ' + e.message));
  const has = async (s, ms) => { const t = Date.now(); while (Date.now() - t < ms) { if (log.some(l => l.includes(s))) return true; await p.waitForTimeout(200); } return false; };
  const n = (kind === 'chromium' ? '' : kind + '_') + (mobile ? 'mobile' : join ? 'join' : 'desktop'), shot = async s => p.screenshot({ path: `${out}/${n}_${s}.png` }), res = {};
  await p.goto(`${process.env.SITE || 'http://127.0.0.1:' + srv.address().port}/index.html?uitest=1${join ? '&join=' + encodeURIComponent(join) : ''}`);
  res.menu = await has('[OC] menu', 90000); await p.waitForTimeout(2500); await shot('1_menu');
  const vp = p.viewportSize(), tap = async (x, y) => mobile ? p.touchscreen.tap(x, y) : p.mouse.click(x, y);
  const at = async name => { const l = log.filter(l => l.startsWith('[OC] button ' + name + ' ')).pop(); if (!l) throw Error('no button ' + name); const [x, y] = l.split(' ').slice(-2).map(Number); await tap(x * vp.width, y * vp.height); };
  try {
    if (join) await at('접속'); else { await at('새로운-월드'); await p.waitForTimeout(1500); await shot('2_new'); await at('월드-만들기'); }
    res.world = await has('[OC] world ready', 120000); await p.waitForTimeout(5000); await shot('3_world');
    if (join) res.synced = await has('[OC] world ready', 1);
    if (!mobile) { await p.mouse.click(640, 360); await p.keyboard.down('w'); await p.waitForTimeout(1200); await p.keyboard.up('w'); await p.keyboard.press('e'); await p.waitForTimeout(1200); await shot('4_inventory'); }
  } catch (e) { log.push('TEST ' + e.message); }
  const bad = log.filter(l => /SCRIPT ERROR|PAGEERROR|Parse Error|TEST |ERROR/.test(l));
  console.log(n, JSON.stringify(res), 'errors', bad.length); bad.slice(0, 8).forEach(l => console.log('  ', l.slice(0, 300))); console.log('  ', log.filter(l => l.includes('[OC] world') || l.includes('[OC] menu')).join(' | '));
  if (bad.length || !res.world) console.log('   last output:\n    ' + log.slice(-12).map(l => l.slice(0, 200)).join('\n    '));
  fs.writeFileSync(`${out}/${n}.log`, log.join('\n')); fs.writeFileSync(`${out}/${n}.json`, JSON.stringify({ ...res, errors: bad.length })); await b.close(); srv.close(); process.exit(res.menu && res.world && !bad.length ? 0 : 1);
})();
