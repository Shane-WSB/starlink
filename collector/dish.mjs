// The dish's local GetStatus RPC. No reflection, credentials, or write commands.
import { connect } from 'node:http2';

export function readStatus() {
  return request('0000000003e23e00', decode); // get_status (field 1004)
}

export function readOutages() {
  return request('0000000003fa3e00', decodeOutages); // get_history (field 1007)
}

function request(frame, parse) {
  return new Promise((resolve, reject) => {
    const session = connect('http://192.168.100.1:9200');
    const timer = setTimeout(() => fail(new Error('Dish timeout')), 2100);
    function fail(err) {
      clearTimeout(timer);
      session.destroy();
      reject(err);
    }
    session.on('error', fail);
    const stream = session.request({
      ':method': 'POST', ':path': '/SpaceX.API.Device.Device/Handle',
      'content-type': 'application/grpc', te: 'trailers', 'grpc-timeout': '2S'
    });
    let status, size = 0;
    const parts = [];
    stream.on('error', fail);
    stream.on('response', h => { status = h['grpc-status']; });
    stream.on('trailers', h => { status = h['grpc-status']; });
    stream.on('data', part => {
      size += part.length;
      if (size > 1048576) return fail(new Error('Oversized reply'));
      parts.push(part);
    });
    stream.on('end', () => {
      clearTimeout(timer);
      session.close();
      try {
        const buf = Buffer.concat(parts);
        if (status !== '0' || size < 5 || buf[0] !== 0 || buf.readUInt32BE(1) !== size - 5)
          throw new Error('Invalid status reply');
        resolve(parse(buf.subarray(5)));
      } catch (err) { fail(err); }
    });
    stream.end(Buffer.from(frame,'hex'));
  });
}

// Decode only the requested numeric fields. Skip all identifiers and metadata.
function fields(buf, schema, repeated) {
  const out = {};
  let pos = 0;
  function varint() {
    let value = 0;
    for (let shift = 0; shift < 70 && pos < buf.length; shift += 7) {
      const b = buf[pos++];
      value += (b & 127) * 2 ** shift;
      if (b < 128) return value;
    }
    throw new Error('Invalid integer');
  }
  while (pos < buf.length) {
    const tag = varint(), key = Math.floor(tag / 8), type = tag % 8;
    const expected = schema[key];
    if (!key || (expected !== undefined && expected !== type)) throw new Error('Unexpected field');
    let value;
    if (type === 0) value = varint();
    else if (type === 1) pos += 8;
    else if (type === 2) {
      const n = varint();
      value = buf.subarray(pos, pos+n);
      pos += n;
    } else if (type === 5) {
      value = buf.readFloatLE(pos);
      pos += 4;
    } else throw new Error('Unknown wire type');
    if (pos > buf.length) throw new Error('Truncated message');
    if (key === repeated) (out[key] ??= []).push(value);
    else if (expected !== undefined) out[key] = value;
  }
  return out;
}

// Only EVENT_REASON_OUTAGE_* codes. Packet-loss warnings are not outages.
const reasons = new Map([
  [1,'Unknown'],[2,'Startup'],[3,'Stowed'],[4,'Thermal shutdown'],
  [5,'No schedule'],[6,'No satellites'],[7,'Obstructed'],[8,'No downlink'],
  [9,'No ping replies'],[10,'Sleeping'],[11,'Motion restriction'],
  [19,'Searching for sky'],[50,'Radio disabled']
]);

export function decodeOutages(reply) {
  // The event log uses Unix nanoseconds. The separate outages list uses GPS time.
  const history = fields(reply, {2006:2})[2006];
  const log = history && fields(history, {1011:2})[1011];
  if (!log) throw new Error('Dish event log unavailable');
  const data = fields(log, {1:2,3:0}, 1);
  const now = data[3] / 1e6;
  if (!(now > 1.5e12)) throw new Error('Missing event log clock');
  const events = new Map();
  for (const item of data[1] ?? []) {
    const event = fields(item, {2:0,3:0,4:0});
    const reason = reasons.get(event[2]);
    const start = Math.round(event[3] / 1e6);
    const duration = Math.round(event[4] / 1e6);
    if (!reason || !(start >= now - 14 * 86400000 && duration > 0 && start + duration <= now + 1)) continue;
    events.set(start, { start, duration, reason });
  }
  return [...events.values()].sort((a,b) => b.start - a.start);
}

export function decode(reply) {
  const status = fields(reply, {2004:2})[2004];
  if (!status) throw new Error('Missing dish status');
  const s = fields(status, {2:2,1003:5,1004:2,1005:2,1007:5,1008:5,1009:5,1014:2,1016:0,1057:5});
  if (!s[2]) throw new Error('Missing device state');
  const state = fields(s[2], {1:0});
  const m = {
    uptime_seconds: state[1] ?? 0, outage: Number(!!s[1014]),
    pop_ping_drop_ratio: s[1003] ?? 0, downlink_bps: s[1007] ?? 0, uplink_bps: s[1008] ?? 0,
    ethernet_mbps: s[1016] ?? 0
  };
  if (s[1009] !== undefined) m.pop_ping_latency_seconds = s[1009] / 1000;
  if (s[1057] !== undefined) m.signal_quality = s[1057];
  if (s[1004]) {
    const o = fields(s[1004], {1:5,5:0,11:0});
    m.currently_obstructed = o[5] ?? 0;
    if (o[11]) m.fraction_obstructed = o[1] ?? 0;
  }
  if (s[1005]) {
    const alerts = fields(s[1005], {1:0,2:0,3:0,5:0,6:0,9:0,18:0,23:0});
    m.alert_motors_stuck = alerts[1] ?? 0;
    m.alert_thermal_shutdown = alerts[2] ?? 0;
    m.alert_thermal_throttle = alerts[3] ?? 0;
    m.alert_mast_not_near_vertical = alerts[5] ?? 0;
    m.alert_ethernet = alerts[6] || alerts[18] || alerts[23] || 0;
    m.heating = alerts[9] ?? 0;
  }
  return m;
}
