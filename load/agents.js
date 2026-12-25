// Each virtual user is one agent with its own actor:
//   send a request (wakes the actor) -> stay awake -> suspend -> rest -> repeat
import http from 'k6/http';
import { sleep } from 'k6';
import { Counter, Rate, Trend } from 'k6/metrics';

const ACTORS = Number(__ENV.ACTORS || 4);
const DURATION = Number(__ENV.DURATION || 60); // seconds
const REST = Number(__ENV.REST || 10); // average rest between requests, seconds
const AWAKE = Number(__ENV.AWAKE || 1); // time awake after the answer, seconds
const RUN = __ENV.RUN || 'last';

const okRate = new Rate('agent_success');
const under1s = new Rate('agent_under_1s'); // successful requests only
const wait = new Trend('agent_response_ms'); // successful requests only
const suspendFailed = new Counter('agent_suspend_failed');

export const options = {
  scenarios: {
    agents: {
      executor: 'constant-vus',
      vus: ACTORS,
      duration: `${DURATION}s`,
      gracefulStop: '30s',
    },
  },
  summaryTrendStats: ['avg', 'med', 'p(95)', 'max'],
};

function suspend(actor) {
  for (let i = 0; i < 3; i++) {
    const r = http.post(`http://127.0.0.1:9900/suspend/${actor}`, null, { timeout: '30s' });
    if (r.status === 200) return;
  }
  suspendFailed.add(1); // this actor keeps its worker busy
}

export default function () {
  // Spread the first requests, so that all agents do not start at once.
  if (__ITER === 0) sleep(Math.random() * REST);

  const res = http.get(`http://127.0.0.1:${18000 + __VU}/`, { timeout: '30s' });
  const ok = res.status === 200;
  okRate.add(ok);
  if (ok) {
    wait.add(res.timings.duration);
    under1s.add(res.timings.duration < 1000);
    sleep(AWAKE);
    suspend(`p${__VU}`);
  }
  sleep(REST * (0.5 + Math.random())); // between half and 1.5 times REST
}

export function handleSummary(data) {
  const v = (name) => (data.metrics[name] ? data.metrics[name].values : {});
  const s = v('agent_success');
  const w = v('agent_response_ms');
  const out = {
    requests: (s.passes || 0) + (s.fails || 0),
    ok: s.passes || 0,
    under_1s: v('agent_under_1s').passes || 0,
    p50_ms: Math.round(w.med || 0),
    p95_ms: Math.round(w['p(95)'] || 0),
    max_ms: Math.round(w.max || 0),
    suspend_failed: v('agent_suspend_failed').count || 0,
  };
  return { [`results/raw/${RUN}.json`]: JSON.stringify(out, null, 2) + '\n' };
}
