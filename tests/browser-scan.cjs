const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

const html = fs.readFileSync('docs/index.html', 'utf8');
const elements = new Map();
function getElement(id) {
  if (!elements.has(id)) {
    elements.set(id, {
      classList: { add() {}, remove() {}, toggle() {} },
      dataset: {},
      style: {},
      events: {},
      addEventListener(type, action) { this.events[type] = action; },
      setAttribute() {},
      appendChild() {},
      querySelectorAll() { return []; }
    });
  }
  return elements.get(id);
}

const storage = new Map();
const document = {
  documentElement: getElement('html'),
  getElementById: getElement,
  createElement: () => getElement('temp'),
  querySelectorAll: () => [],
  addEventListener() {}
};
const context = vm.createContext({
  document, window: { addEventListener() {} }, File, Blob, TextDecoder, DecompressionStream,
  sessionStorage: { getItem: key => storage.get(key), setItem: (key, value) => storage.set(key, value) },
  setTimeout, performance
});
const script = html.match(/<script>([\s\S]*?)<\/script>/)[1];
const end = script.lastIndexOf('})();');
vm.runInContext(script.slice(0, end) + `
  globalThis.audit = {
    state, scanFileList, buildCbom, buildScanSnapshot, buildMarkdownReport,
    buildSingleFindingFixPrompt, buildWaveFixPrompt, buildZdrPrompt, readVaultOrAttestationFile
  };
})();`, context);

const {
  state, scanFileList, buildCbom, buildScanSnapshot, buildMarkdownReport,
  buildSingleFindingFixPrompt, buildWaveFixPrompt, buildZdrPrompt, readVaultOrAttestationFile
} = context.audit;
const scope = { repoName: 'fixture' };
const jwt = 'token := jwt.NewWithClaims(jwt.SigningMethodES256, claims)';
const sentinel = 'FAKE_AUDIT_CREDENTIAL';

async function main() {
  await scanFileList([new File([jwt, ' // password=', sentinel], 'jwt.go')], scope);
  assert.equal(state.findings[0].tier, 'P1');
  assert.equal(state.findings[0].location, 'jwt.go:1');
  assert.equal(buildCbom().components[0].name, 'ECDSA ES256');
  for (const output of [buildCbom(), buildScanSnapshot(), buildMarkdownReport(),
    buildSingleFindingFixPrompt(state.findings[0]), buildWaveFixPrompt(), buildZdrPrompt()]) {
    assert.ok(!JSON.stringify(output).includes(sentinel));
  }

  await scanFileList([new File(['// header\n', jwt], 'jwt.go')], scope);
  assert.match(getElement('diffBanner').textContent, /0 no longer detected · 0 newly detected · 1 still detected/);
  const snapshot = buildScanSnapshot();
  const cbom = buildCbom();
  assert.deepEqual((await readVaultOrAttestationFile(new File([JSON.stringify(cbom)], 'bom.json'))).findings
    .map(f => [f.tier, f.location, f.algorithm]), snapshot.findings.map(f => [f.tier, f.location, f.algorithm]));

  const prior = [...storage.values()];
  await scanFileList([new File([jwt, ' '.repeat(1500000)], 'jwt.go')], scope);
  assert.equal(state.scannedFiles, 0);
  assert.equal(getElement('verdictBadge').textContent, 'INCOMPLETE SCAN');
  assert.equal(buildScanSnapshot().omissions, 1);
  assert.equal(buildScanSnapshot().complete, false);
  assert.deepEqual([...storage.values()], prior);

  await scanFileList([{ name: 'jwt.go', size: 50, text: async () => { throw Error('read failed'); } }], scope);
  assert.equal(state.scannedFiles, 0);
  assert.equal(buildScanSnapshot().complete, false);

  await scanFileList([new File(['const x = 1;'], 'jwt.go')], scope);
  assert.equal(getElement('verdictBadge').textContent, 'NO DIRECT MATCHES');
  assert.match(getElement('diffBanner').textContent, /1 no longer detected/);

  getElement('demoBtn').events.click({ stopPropagation() {} });
  while (state.scanning) await new Promise(resolve => setTimeout(resolve, 5));
  assert.equal(state.source, 'sample');
  assert.ok(state.findings.some(f => f.tier === 'P1' && f.location === 'internal/auth/jwt.go:28'));
  assert.ok(state.findings.some(f => f.tier === 'P0'));
  assert.equal(buildScanSnapshot().complete, false);
  if (process.argv.includes('--cbom')) process.stdout.write(JSON.stringify(cbom));
  else process.stdout.write('Browser scanner regressions passed.\n');
}

main().catch(error => {
  process.stderr.write(String(error.stack) + '\n');
  process.exitCode = 1;
});
