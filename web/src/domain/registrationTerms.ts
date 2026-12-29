/**
 * Pure helper for extracting and validating `m.login.terms` UIAA policy links.
 * Strictly enforces HTTPS URLs (matching iOS `RegistrationPortTests.swift`).
 */

export interface TermsPolicy {
  key: string;
  name: string;
  url: string;
}

export function extractTermsPolicies(params: Record<string, unknown> | undefined): TermsPolicy[] | null {
  const terms = params?.['m.login.terms'];
  if (!terms || typeof terms !== 'object' || Array.isArray(terms)) return null;
  const policiesObj = (terms as { policies?: unknown }).policies;
  if (!policiesObj || typeof policiesObj !== 'object' || Array.isArray(policiesObj)) return null;

  const result: TermsPolicy[] = [];
  for (const [key, rawPolicy] of Object.entries(policiesObj as Record<string, unknown>)) {
    if (!rawPolicy || typeof rawPolicy !== 'object' || Array.isArray(rawPolicy)) continue;
    const policy = rawPolicy as Record<string, unknown>;
    const localized =
      (policy.en && typeof policy.en === 'object' ? policy.en : null) ??
      Object.entries(policy).find(([k, v]) => k !== 'version' && v && typeof v === 'object')?.[1];
    if (!localized || typeof localized !== 'object') return null;
    const loc = localized as { name?: unknown; url?: unknown };
    const rawUrl = typeof loc.url === 'string' ? loc.url.trim() : '';
    let parsed: URL;
    try {
      parsed = new URL(rawUrl);
    } catch {
      return null;
    }
    if (parsed.protocol !== 'https:') return null;
    const name = typeof loc.name === 'string' && loc.name.trim() ? loc.name.trim() : key;
    result.push({ key, name, url: parsed.href });
  }
  return result.length > 0 ? result : null;
}
