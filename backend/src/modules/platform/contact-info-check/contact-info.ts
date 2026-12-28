const APPS = /whatsapp|instagram|snapchat|telegram|tiktok/;

// A nickname cannot hold "@" or ".", so look for phone numbers and app names.
export function nicknameHasContactInfo(nickname: string): boolean {
  const plain = nickname.toLowerCase().replaceAll('_', '');
  return /\d{7,}/.test(plain) || APPS.test(plain);
}

// Free text: emails, phone numbers, @handles, links and app names.
export function textHasContactInfo(text: string): boolean {
  const plain = text.toLowerCase();
  return (
    APPS.test(plain) ||
    /[^\s@]+@[^\s@]+\.[a-z]{2,}/.test(plain) ||
    /(^|\s)@\w{3,}/.test(plain) ||
    /(\d[\s().-]*){7,}/.test(plain) ||
    /https?:\/\/|www\.|wa\.me|t\.me\//.test(plain)
  );
}
