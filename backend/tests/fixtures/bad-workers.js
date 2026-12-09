/**
 * Misbehaving text-extraction workers for queue tests; the behaviour is chosen by
 * the first worker argument (`configureTextQueue({ workerArgv: ['hang'] })`).
 */
import { parentPort } from 'node:worker_threads';

const mode = process.argv[2];

if (mode === 'hang') {
  // eslint-disable-next-line no-constant-condition, no-empty
  while (true) {}
} else if (mode === 'crash') {
  throw new Error('parser crashed');
} else if (mode === 'oom') {
  const keep = [];
  // eslint-disable-next-line no-constant-condition
  while (true) keep.push(new Array(1e5).fill(Math.random()));
} else if (mode === 'slow') {
  setTimeout(() => {
    parentPort.postMessage({
      status: 'ready',
      chunks: [{ position: 0, location_kind: null, location: null, text: 'slow text', norm: 'slow text' }],
    });
  }, 400);
}
