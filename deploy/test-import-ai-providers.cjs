// Windows-only, credential-free HTTP fixture for the DPAPI importer.
const assert = require('node:assert/strict');
const http = require('node:http');
const path = require('node:path');
const { spawn } = require('node:child_process');

async function main() {
  assert.equal(process.platform, 'win32', 'DPAPI importer checks require Windows');
  const state = { paths: [], bodyOK: false, authOK: false };
  const server = http.createServer(async (request, response) => {
    let body = '';
    for await (const chunk of request) body += chunk;
    state.paths.push(request.url);
    if (request.url === '/api/v1/fixture/ok') {
      state.bodyOK = JSON.parse(body).api_key === 'fixture-import-canary-not-a-real-api-key';
      state.authOK = request.headers.authorization === 'Bearer fixture-access-token';
      response.end(JSON.stringify({ success: true, data: { marker: state.bodyOK && state.authOK ? 'fixture' : 'invalid' } }));
    } else if (request.url === '/api/v1/fixture/redirect') {
      response.writeHead(302, { Location: '/must-not-follow' });
      response.end();
    } else if (request.url === '/api/v1/fixture/error') {
      response.writeHead(409);
      response.end(JSON.stringify({ error: 'fixture-import-canary-not-a-real-api-key' }));
    } else if (request.url === '/api/v1/fixture/oversized') {
      response.end(JSON.stringify({ success: true, data: { padding: 'x'.repeat(1048577) } }));
    } else {
      response.writeHead(500);
      response.end();
    }
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  try {
    const windows = process.env.SystemRoot || 'C:/Windows';
    const result = await new Promise((resolve, reject) => {
      const child = spawn(path.join(windows, 'System32/rtk.exe'), [
        'proxy', path.join(windows, 'System32/WindowsPowerShell/v1.0/powershell.exe'),
        '-NoProfile', '-File', path.join(__dirname, 'test-import-ai-providers.ps1'),
        '-TransportBase', `http://127.0.0.1:${server.address().port}/api/v1`,
      ], { cwd: path.dirname(__dirname), windowsHide: true, stdio: ['ignore', 'pipe', 'pipe'], timeout: 60000 });
      let stdout = '';
      let stderr = '';
      child.stdout.on('data', (chunk) => { stdout += chunk; });
      child.stderr.on('data', (chunk) => { stderr += chunk; });
      child.once('error', reject);
      child.once('close', (code) => resolve({ code, stdout, stderr }));
    });
    assert.equal(result.code, 0, result.stderr);
    assert.equal(state.bodyOK, true, 'fake credential body received correctly');
    assert.equal(state.authOK, true, 'fake bearer header received correctly');
    assert.equal(state.paths.length, 4, 'exactly four loopback requests; no redirect follow');
    assert.equal(state.paths.includes('/must-not-follow'), false);
    process.stdout.write(result.stdout);
    process.stdout.write('PASS: HTTP fixture verified fake bearer/body, error redaction, size cap, and redirect rejection.\n');
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
}

main().catch(() => {
  process.stderr.write('Importer fixture failed. No provider or production endpoint was used.\n');
  process.exitCode = 1;
});
