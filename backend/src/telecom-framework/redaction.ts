// Privacy-by-default redaction helpers (§10.8, G6).
// Ensures phone numbers and SIP user parts never appear raw in logs or audit summaries.

export function redactPhone(value: string | undefined | null): string {
  if (!value) return "[none]";
  const digits = value.replace(/[^\d+]/g, "");
  if (digits.length <= 4) return "****";
  return `${digits.slice(0, digits.startsWith("+") ? 3 : 2)}****${digits.slice(-2)}`;
}

export function redactSipUri(uri: string | undefined | null): string {
  if (!uri) return "[none]";
  const match = uri.match(/^(sips?:)([^@]+)@(.+)$/i);
  if (!match) return redactPhone(uri);
  const [, scheme, user, host] = match;
  const maskedUser = user.length <= 2 ? "**" : `${user.slice(0, 1)}***${user.slice(-1)}`;
  return `${scheme}${maskedUser}@${host}`;
}

export function redactDestination(target: string | undefined | null): string {
  if (!target) return "[none]";
  if (/^sips?:/i.test(target)) return redactSipUri(target);
  if (/^\d{2,6}$/.test(target.trim())) return `ext:${target.trim().slice(0, 1)}**${target.trim().slice(-1)}`;
  return redactPhone(target);
}
