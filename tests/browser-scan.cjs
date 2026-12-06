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

  // Hybrid PQC KEM (X25519MLKEM768 + classical X25519/prime256v1 fallback) -> PQC READY (SOURCE VERIFIED).
  await scanFileList([
    new File(['groups = ["X25519MLKEM768", "X25519", "prime256v1"]\n'], 'tls_check.py')
  ], scope);
  assert.equal(state.findings.length, 0);
  assert.equal(state.pqcSignals.length, 1);
  assert.equal(state.pqcSignals[0].algorithm, 'X25519MLKEM768');
  assert.equal(state.hybridFindings.length, 1);
  assert.equal(getElement('verdictBadge').textContent, 'PQC READY (SOURCE VERIFIED)');

  // Family separation: PQC KEM in a file does NOT waive unrelated ES256 signing in the same file.
  await scanFileList([
    new File(['groups = ["X25519MLKEM768", "X25519"]\n' + jwt + '\n'], 'mixed.go')
  ], scope);
  assert.equal(state.findings.length, 1);
  assert.equal(state.findings[0].tier, 'P1');
  assert.equal(state.findings[0].algorithm, 'ECDSA ES256');
  assert.equal(state.hybridFindings.length, 1);

  // Hybrid PQC Signing (ML-DSA-65 + Ed25519) -> PQC READY, while P0 / private keys are NEVER waived.
  await scanFileList([
    new File(['sig_alg = ["ML-DSA-65", "Ed25519"]\n'], 'updater.py')
  ], scope);
  assert.equal(state.findings.length, 0);
  assert.equal(state.pqcSignals[0].algorithm, 'ML-DSA-65');
  assert.equal(state.hybridFindings.length, 1);
  assert.equal(getElement('verdictBadge').textContent, 'PQC READY (SOURCE VERIFIED)');

  await scanFileList([
    new File(['sig_alg = ["ML-DSA-65", "Ed25519"]\nmin_tls = "TLSv1.2"\n'], 'hybrid_with_p0.py')
  ], scope);
  assert.equal(state.findings.length, 1);
  assert.equal(state.findings[0].tier, 'P0');

  // Comment-only PQC TODOs must NOT count as implemented PQC or waive classical ECC findings.
  await scanFileList([
    new File(['# TODO: migrate to ML-DSA-65\nsig = "Ed25519"\n'], 'todo_only.py')
  ], scope);
  assert.equal(state.pqcSignals.length, 0);
  assert.equal(state.hybridFindings.length, 0);
  assert.equal(state.findings.length, 1);
  assert.equal(state.findings[0].tier, 'P1');

  // Test filename & .venv-* & formal/ noise filters + non-security P3 classification.
  function vfile(rel, content) {
    const f = new File([content], rel.split('/').pop());
    f._relPath = 'repo/' + rel;
    return f;
  }
  await scanFileList([
    vfile('.venv-tools/lib/ec.py', 'curve = "P-256"\n'),
    vfile('.claude/worktrees/agent-old/legacy.py', 'curve = "P-256"\n'),
    vfile('.worktrees/old/legacy.py', 'alg = "Ed25519"\n'),
    vfile('src/test_auth.py', 'alg = "Ed25519"\n'),
    vfile('src/redact_vectors.json', '-----BEGIN RSA PRIVATE KEY-----\nTEST\n-----END RSA PRIVATE KEY-----\n'),
    vfile('formal/Rollover.tla', 'Key == "Ed25519"\n'),
    vfile('src/hash.py', 'import hashlib\nchecksum = hashlib.md5(b"x", usedforsecurity=False).hexdigest()\ngit_id = hashlib.sha1(b"blob " + b"0\\0").hexdigest()\n'),
    vfile('src/ws.py', 'WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"\naccept = hashlib.sha1(key).digest()\n'),
    vfile('src/real_p3.py', 'cipher = "AES-128-GCM"\n')
  ], { repoName: 'repo' });
  assert.equal(state.privateKeys.length, 0);
  assert.equal(state.findings.length, 1);
  assert.equal(state.findings[0].tier, 'P3');
  assert.equal(state.findings[0].algorithm, 'AES-128');
  assert.equal(state.reviewedFindings.length, 3);
  assert.equal(state.testFindings.length, 3);

  // .pqc-audit.json: valid exception moves finding to reviewedFindings; expired & KEY exceptions fail closed; ignore_paths skips non-crypto datasets.
  const policyJson = JSON.stringify({
    schema: 'airgap-pqc-audit/exceptions/1',
    exceptions: [
      { path: 'src/oauth.ts', tier: 'P2', algorithm: 'RSA RS256', category: 'vendor-locked', reason: 'Google OAuth2 service-account token endpoint requires RS256.', review_by: '2099-12-31' },
      { path: 'src/expired.ts', tier: 'P2', algorithm: 'RSA RS256', reason: 'Expired vendor exception should fail closed and remain actionable.', review_by: '2020-01-01' },
      { path: 'src/leaked.pem', tier: 'KEY', reason: 'Attempt to waive leaked private key must always be refused.', review_by: '2099-12-31' }
    ],
    ignore_paths: [
      { path: 'data/catalog.json', reason: 'Generated non-crypto UI catalog bundle exceeding 1.5 MB.' }
    ]
  });
  await scanFileList([
    vfile('.pqc-audit.json', policyJson),
    vfile('src/pqc.py', 'alg = "ML-DSA-65"\n'),
    vfile('src/oauth.ts', 'const alg = "RS256"; // ' + sentinel + '\n'),
    vfile('src/expired.ts', 'const alg = "RS256";\n'),
    vfile('src/leaked.pem', '-----BEGIN PRIVATE KEY-----\n' + sentinel + '\n-----END PRIVATE KEY-----\n'),
    vfile('data/catalog.json', ' '.repeat(1600000))
  ], { repoName: 'repo' });
  assert.equal(state.omissions, 0);
  assert.equal(state.ignoredByPolicy, 1);
  assert.equal(state.reviewedFindings.length, 1);
  assert.equal(state.reviewedFindings[0].tier, 'EXEMPT');
  assert.equal(state.privateKeys.length, 1);
  assert.ok(state.findings.some(f => f.location.endsWith('src/expired.ts:1')));
  assert.ok(state.policyWarnings.some(w => /Expired/.test(w)));
  assert.ok(state.policyWarnings.some(w => /private key headers cannot be excepted/.test(w)));
  for (const output of [buildCbom(), buildScanSnapshot(), buildMarkdownReport()]) {
    assert.ok(!JSON.stringify(output).includes(sentinel));
  }

  // The report includes findings beyond table and prompt limits, across all filters.
  await scanFileList([
    ...Array.from({ length: 205 }, (_, i) => vfile('src/auth-' + i + '.ts', jwt)),
    vfile('src/old.ts', 'const alg = "MD5";'),
    vfile('tests/auth.ts', jwt),
    vfile('README.md', 'Uses ES256'),
    vfile('src/pqc.py', 'alg = "ML-DSA-65"')
  ], { repoName: 'full-report' });
  state.filter = 'P3';
  const fullReport = buildMarkdownReport();
  assert.equal((fullReport.match(/src\/auth-\d+\.ts:1/g) || []).length, 205);
  for (const entry of ['Wave 0', 'Wave 4', 'src/old.ts:1', 'tests/auth.ts:1', 'README.md:1', 'src/pqc.py:1']) {
    assert.ok(fullReport.includes(entry), entry);
  }
  assert.ok(buildMarkdownReport().includes('## Remediation Plan'));

  // Re-verify clean PQC READY CBOM validates against CycloneDX 1.6 schema too.
  await scanFileList([
    vfile('.pqc-audit.json', JSON.stringify({
      schema: 'airgap-pqc-audit/exceptions/1',
      exceptions: [
        { path: 'src/oauth.ts', tier: 'P2', algorithm: 'RSA RS256', category: 'vendor-locked', reason: 'Google OAuth2 service-account token endpoint requires RS256.', review_by: '2099-12-31' }
      ]
    })),
    vfile('src/updater.py', 'hybrid = ("ML-DSA-65", "Ed25519")\n'),
    vfile('src/oauth.ts', 'const alg = "RS256";\n')
  ], { repoName: 'repo' });
  assert.equal(state.findings.length, 0);
  assert.equal(getElement('verdictBadge').textContent, 'PQC READY (SOURCE VERIFIED)');
  const pqcCbom = buildCbom();
  assert.ok(pqcCbom.components.some(c => c.name === 'ML-DSA-65'));

  if (process.argv.includes('--cbom')) process.stdout.write(JSON.stringify(cbom));
  else if (process.argv.includes('--pqc-cbom')) process.stdout.write(JSON.stringify(pqcCbom));
  else process.stdout.write('Browser scanner regressions passed.\n');
}

main().catch(error => {
  process.stderr.write(String(error.stack) + '\n');
  process.exitCode = 1;
});
