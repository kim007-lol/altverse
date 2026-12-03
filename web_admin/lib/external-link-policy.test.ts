import assert from 'node:assert/strict';
import { test } from 'node:test';
import { externalDomainListError, safeReviewUrl } from './external-link-policy.ts';

test('domain policy accepts domain lists, whitespace, and deliberate empty lists', () => {
  assert.equal(externalDomainListError([' Pages.Dev ', 'stories.example.com', '']), null);
  assert.equal(externalDomainListError([]), null);
});
test('domain policy reports URLs, wildcards, ports, IPs, and invalid labels', () => {
  for (const domain of ['https://pages.dev/', '*.example.com', 'example.com:443', '127.0.0.1', '-example.com', 'foo..bar']) {
    assert.ok(externalDomainListError([domain]), domain);
  }
});
test('review URLs preserve story route, hash, and trailing slash', () => {
  assert.equal(safeReviewUrl('https://story.pages.dev/chapter/#end'), 'https://story.pages.dev/chapter/#end');
});
test('review URL actions reject unsafe protocols and embedded credentials', () => {
  for (const url of ['javascript:alert(1)', 'http://example.com', 'https://user:pass@example.com', 'not-a-url']) {
    assert.equal(safeReviewUrl(url), null);
  }
});
