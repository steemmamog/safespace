const RESERVED = new Set([
  'admin', 'administrator', 'moderator', 'mod', 'staff', 'official', 'system', 'root',
  'support', 'help', 'security', 'team', 'deleted', 'deleteduser', 'anonymous',
]);

// Underscores are ignored, so "ad_min" counts as "admin".
export function isReservedNickname(nickname: string): boolean {
  const plain = nickname.toLowerCase().replaceAll('_', '');
  return RESERVED.has(plain) || plain.includes('safespace');
}
