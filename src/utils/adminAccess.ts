const parseAdminEmails = (rawValue?: string): string[] => {
  if (!rawValue) return [];
  return rawValue
    .split(',')
    .map((email) => email.trim().toLowerCase())
    .filter(Boolean);
};

const adminEmails = parseAdminEmails(import.meta.env.VITE_ADMIN_EMAILS);

export const isAdminUser = (email?: string | null, role?: string | null): boolean => {
  if (role === 'admin') return true;
  if (!email) return false;
  return adminEmails.includes(email.toLowerCase());
};
