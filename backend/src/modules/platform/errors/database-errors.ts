// Tells "the database cannot serve this right now" apart from "our code is wrong".
const NETWORK_CODES = new Set([
  'ECONNREFUSED',
  'ECONNRESET',
  'ETIMEDOUT',
  'ENOTFOUND',
  'EHOSTUNREACH',
  'EAI_AGAIN',
  'EPIPE',
]);

// SQLSTATE: connection lost, out of resources, cancelled or shutting down,
// lock timeout, idle transaction timeout, serialization failure, deadlock.
const RETRYABLE_SQLSTATE = /^(08...|53...|57...|55P03|25P03|40001|40P01)$/;

const DRIVER_MESSAGES = [
  'timeout exceeded when trying to connect',
  'Connection terminated',
  'Query read timeout',
  'not queryable',
];

export function errorCode(error: unknown): string | undefined {
  const code = (error as { code?: unknown } | null)?.code;
  return typeof code === 'string' ? code : undefined;
}

export function isDatabaseUnavailable(error: unknown): boolean {
  const code = errorCode(error);
  if (code && (NETWORK_CODES.has(code) || RETRYABLE_SQLSTATE.test(code))) {
    return true;
  }
  return error instanceof Error && DRIVER_MESSAGES.some((text) => error.message.includes(text));
}

export function isUniqueViolation(error: unknown): boolean {
  return errorCode(error) === '23505';
}
