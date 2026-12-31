import test from 'node:test';
import { strict as assert } from 'node:assert';
import { decode } from './dish.mjs';

function reply(hex) {
  const body = Buffer.from(hex, 'hex');
  return Buffer.concat([Buffer.from([0xa2,0x7d,body.length]),body]);
}

test('Reads uptime and latency in seconds and drops device metadata', () => {
  const result = decode(reply('0a060a047465737412030896018d3f0000a041'));
  assert.equal(result.uptime_seconds,150);
  assert.equal(result.pop_ping_latency_seconds,0.02);
  assert.equal(result.outage,0);
  assert(!JSON.stringify(result).includes('test'));
  assert.equal(result.fraction_obstructed,undefined);
});
test('An outage remains distinct from a missing reply', () => {
  const result = decode(reply('12020801b23f00'));
  assert.equal(result.outage,1);
  assert.equal(result.pop_ping_latency_seconds,undefined);
});
test('Rejects truncated, malformed and unexpected messages', () => {
  for (const msg of [Buffer.alloc(0),reply(''),reply('1202'),reply('1280'),reply('1002'),reply('120208ff')])
    assert.throws(() => decode(msg));
});

import { decodeOutages } from './dish.mjs';

function number(n) {
  n=BigInt(n);
  const bytes=[];
  while (n>=128n) {
    bytes.push(Number(n%128n)+128);
    n>>=7n;
  }
  return [...bytes,Number(n)];
}
function msg(key,bytes) {return [...number(key*8+2),...number(bytes.length),...bytes];}
const now=1800000000000000000n;
function event(reason,age,duration) {
  return msg(1,[16,reason,24,...number(now-age),32,...number(duration),...msg(12,[65,66,67])]);
}
function history(...entries) {
  return Buffer.from(msg(2006,msg(1011,[...entries.flat(),24,...number(now)])));
}
test('History includes subsecond events once and ignores loss warnings and unfinished events',()=>{
  const short=event(8,3000000000n,420007820n);
  const data=history(event(12,5000000000n,2000000000n),short,short,
    event(9,1000000000n,0),event(4,1000000000n,18446744073709551615n),
    event(2,90000000000n,56828794632n),event(7,1500000000000000n,3000000000n));
  assert.deepEqual(decodeOutages(data),[
    {start:1799999997000,duration:420,reason:'No downlink'},
    {start:1799999910000,duration:56829,reason:'Startup'}
  ]);
});
test('An empty event log differs from missing history',()=>{
  assert.deepEqual(decodeOutages(history()),[]);
  assert.throws(()=>decodeOutages(Buffer.alloc(0)));
});
