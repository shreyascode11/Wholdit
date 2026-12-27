// Makes the film on the website: site/images/install.mp4 and its first picture.
//   node scripts/video/make.mjs <folder>              needs Google Chrome and ffmpeg
//   node scripts/video/make.mjs <folder> 1.5 8 12     only these seconds, as pictures
// It draws scene.html frame by frame, so the result is the same on every Mac.
import { spawn } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';

const root = path.resolve(import.meta.dirname, '../..'), [out, ...only] = process.argv.slice(2);
if (!out) { console.error('Usage: node scripts/video/make.mjs <folder> [seconds…]'); process.exit(1); }
const FPS = 30, PAGES = 4, work = mkdtempSync(path.join(tmpdir(), 'wholdit-film-'));
mkdirSync(out, { recursive: true });

const types = { '.html': 'text/html', '.webp': 'image/webp', '.png': 'image/png', '.woff2': 'font/woff2' };
const server = createServer(async (ask, answer) => {
  const file = path.join(root, path.normalize(new URL(ask.url, 'http://x').pathname));
  try { const data = await readFile(file); answer.writeHead(200, { 'content-type': types[path.extname(file)] ?? 'application/octet-stream' }).end(data); } catch { answer.writeHead(404).end(); }
});
await new Promise(done => server.listen(0, '127.0.0.1', done));

const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${work}/chrome`, '--no-first-run', '--hide-scrollbars', '--force-color-profile=srgb', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
const address = await new Promise((done, fail) => { let text = ''; chrome.stderr.on('data', d => { text += d; const m = text.match(/ws:\/\/\S+/); if (m) done(m[0]); }); chrome.on('exit', () => fail(new Error(text))); });
const socket = new WebSocket(address), waiting = new Map(); let last = 0;
await new Promise(done => socket.addEventListener('open', done));
socket.addEventListener('message', ({ data }) => { const m = JSON.parse(data), w = waiting.get(m.id); if (w) { waiting.delete(m.id); m.error ? w[1](new Error(m.error.message)) : w[0](m.result); } });
const call = (method, params = {}, sessionId) => new Promise((done, fail) => { waiting.set(++last, [done, fail]); socket.send(JSON.stringify({ id: last, method, params, sessionId })); });

async function open() {
  const { browserContextId } = await call('Target.createBrowserContext'); // a window of its own: Chrome draws only the tab in front
  const { targetId } = await call('Target.createTarget', { url: 'about:blank', browserContextId });
  const { sessionId } = await call('Target.attachToTarget', { targetId, flatten: true });
  await call('Emulation.setDeviceMetricsOverride', { width: 1200, height: 900, deviceScaleFactor: 1, mobile: false }, sessionId);
  await call('Page.navigate', { url: `http://127.0.0.1:${server.address().port}/scripts/video/scene.html` }, sessionId);
  const run = async expression => { const r = await call('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true }, sessionId); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description ?? r.exceptionDetails.text); return r.result.value; };
  for (let i = 0; i < 100 && !await run("document.readyState === 'complete' && typeof seek === 'function'"); i++) await new Promise(done => setTimeout(done, 50));
  await run("seek(34); Promise.all([document.fonts.load('800 58px \"Baloo 2\"'), document.fonts.load('700 30px \"Baloo 2\"'), ...[...document.images].map(i => i.decode())])");
  await call('Page.captureScreenshot', {}, sessionId); // loads the picture of the last scene
  return { run, shot: async (code, file) => { await run(code); writeFileSync(file, Buffer.from((await call('Page.captureScreenshot', { format: 'png', optimizeForSpeed: true }, sessionId)).data, 'base64')); } };
}
const ffmpeg = args => new Promise((done, fail) => spawn('ffmpeg', ['-hide_banner', '-loglevel', 'error', '-y', ...args], { stdio: 'inherit' }).on('exit', code => code ? fail(new Error('ffmpeg failed')) : done()));

try {
  if (only.length) {
    const page = await open();
    for (const t of only) await page.shot(t === 'poster' ? 'poster()' : `seek(${Number(t)})`, path.join(out, `${t}.png`));
  } else {
    const pages = await Promise.all(Array.from({ length: PAGES }, open)), frames = Math.round(await pages[0].run('LENGTH') * FPS);
    await pages[0].shot('poster()', `${work}/poster.png`);
    let next = 0;
    await Promise.all(pages.map(async page => { while (next < frames) { const n = next++; await page.shot(`seek(${n / FPS})`, `${work}/${String(n).padStart(5, '0')}.png`); } }));
    await ffmpeg(['-framerate', String(FPS), '-i', `${work}/%05d.png`, '-vf', 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p', '-c:v', 'libx264', '-preset', 'slow', '-crf', '23', '-tune', 'animation', '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', '-movflags', '+faststart', '-map_metadata', '-1', path.join(out, 'install.mp4')]);
    await ffmpeg(['-i', `${work}/poster.png`, '-q:v', '3', '-map_metadata', '-1', path.join(out, 'install.jpg')]);
    console.log(`✓ ${frames / FPS} seconds, in ${path.resolve(out)}`);
  }
} finally {
  chrome.removeAllListeners('exit'); chrome.kill(); server.close(); socket.close();
  await new Promise(done => setTimeout(done, 500));
  rmSync(work, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
}
