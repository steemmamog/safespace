// A nickname cannot hold "@" or ".", so look for phone numbers and app names.
export function nicknameHasContactInfo(nickname: string): boolean {
  const plain = nickname.toLowerCase().replaceAll('_', '');
  return /\d{7,}/.test(plain) || /whatsapp|instagram|snapchat|telegram|tiktok/.test(plain);
}
