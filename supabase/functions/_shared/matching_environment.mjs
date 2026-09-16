// Hosted matching must never cross the staging/production Firebase boundary.
export function assertMatchingEnvironment(supabaseUrl, firebaseProjectId) {
 const expected = {
  'https://uuqaqgqjsmtjgkocgblq.supabase.co': 'servly-stg-260902-2320-225',
  'https://pyovisnvclkzqdzohawg.supabase.co': 'servly-c4e80',
 }[supabaseUrl?.replace(/\/$/, '')];
 if (expected && firebaseProjectId !== expected) {
  throw new Error('Matching backend environment mismatch.');
 }
}
