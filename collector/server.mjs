import http from 'node:http';
import net from 'node:net';
import { readStatus, readOutages } from './dish.mjs';

// Read in the background so history never blocks the 3-second status scrape.
// Prometheus retains the event labels even if a dish reboot clears its log.
let lastHistory = 0;
const published = new Map();
async function refreshLog() {
  try {
    const events = await readOutages();
    lastHistory = Date.now();
    for (const e of events) {
      if (!published.has(e.start)) published.set(e.start, {...e, firstSeen:lastHistory});
    }
    for (const [key,e] of published) {
      if (lastHistory - e.start > 14 * 86400000) published.delete(key);
    }
  } catch {
    // Do not fabricate a restoration or an outage when the dish cannot be read.
  }
}
refreshLog();
setInterval(refreshLog, 60000);

function logMetrics() {
  const now = Date.now();
  const lines = ['starlink_dish_history_last_success_seconds ' + Math.floor(lastHistory / 1000)];
  for (const e of published.values()) {
    // Repeat briefly each hour to cover missed scrapes and Prometheus restarts.
    if ((now - e.firstSeen) % 3600000 < 60000)
      lines.push(`starlink_outage_event{start_ms="${e.start}",duration_ms="${e.duration}",reason="${e.reason}"} 1`);
  }
  return lines;
}

let pending;
http.createServer(async (req, res) => {
  if (req.method !== 'GET' || req.url !== '/metrics') return res.writeHead(404).end();
  res.setHeader('Content-Type','text/plain; version=0.0.4; charset=utf-8');
  try {
    pending ??= readStatus().finally(() => { pending = undefined; });
    const metrics = await pending;
    const lines = Object.entries(metrics).filter(([,v]) => Number.isFinite(v))
      .map(([name, value]) => 'starlink_dish_' + name + ' ' + value);
    res.end(['starlink_dish_up 1', ...lines, ...logMetrics(), ''].join('\n'));
  } catch {
    res.end(['starlink_dish_up 0', ...logMetrics(), ''].join('\n'));
  }
}).listen(9817, '0.0.0.0');

// Only this fixed TCP forward is published. Grafana remains on the isolated network.
net.createServer(client => {
  const backend = net.connect(3000, 'grafana');
  const close = () => { client.destroy(); backend.destroy(); };
  for (const s of [client,backend]) {
    s.on('error', close).on('close', close).setTimeout(300000, close);
  }
  client.pipe(backend).pipe(client);
}).listen(13000, '0.0.0.0');
