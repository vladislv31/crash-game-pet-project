/** Random 128-bit ID. Not crypto.randomUUID: browsers offer it only on HTTPS and localhost, and the EC2 server is plain HTTP (ADR-0012). */
export function createRequestId(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  return Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('');
}
