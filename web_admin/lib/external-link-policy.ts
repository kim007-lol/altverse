/** Keep configuration editable as one domain per line; normalize on the server. */
export function externalDomainListError(domains: string[]): string | null {
  const label = /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/i;
  for (const raw of domains) {
    const domain = raw.trim().replace(/\.$/, '');
    if (!domain) continue;
    const labels = domain.split('.');
    if (domain.length > 253 || labels.length < 2 || labels.some((part) => !label.test(part)) ||
        /^\d+(?:\.\d+)+$/.test(domain)) {
      return `Domain "${raw.trim()}" tidak valid. Isi satu domain per baris, tanpa https://, jalur, port, atau wildcard.`;
    }
  }
  return null;
}

export function safeReviewUrl(raw: string): string | null {
  try {
    const url = new URL(raw);
    return url.protocol === 'https:' && !url.username && !url.password ? url.href : null;
  } catch { return null; }
}
