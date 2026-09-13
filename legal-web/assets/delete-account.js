import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.57.4';
import { initializeApp } from 'https://www.gstatic.com/firebasejs/12.17.0/firebase-app.js';
import {
  getAuth,
  inMemoryPersistence,
  setPersistence,
  signInWithCustomToken,
  signOut as firebaseSignOut,
} from 'https://www.gstatic.com/firebasejs/12.17.0/firebase-auth.js';
import {
  getFirestore,
  doc,
  serverTimestamp,
  setDoc,
} from 'https://www.gstatic.com/firebasejs/12.17.0/firebase-firestore.js';

const SUPABASE_URL = 'https://pyovisnvclkzqdzohawg.supabase.co';
const SUPABASE_PUBLISHABLE_KEY = 'sb_publishable_5gTYfnYSlLvmPJKfMm11KQ_m8S00jMx';

const firebaseConfig = {
  apiKey: 'AIzaSyCZccF-iugNLAuIBAcjy_O6GZpjt5kprEg',
  appId: '1:902907788712:web:c76be20cf5af96826e319d',
  messagingSenderId: '902907788712',
  projectId: 'servly-c4e80',
  authDomain: 'servly-c4e80.firebaseapp.com',
  storageBucket: 'servly-c4e80.firebasestorage.app',
  measurementId: 'G-KJNHQ30QNT',
};

const supabase = createClient(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, {
  auth: {
    persistSession: false,
    autoRefreshToken: false,
    detectSessionInUrl: false,
  },
});

const firebaseApp = initializeApp(firebaseConfig);
const firebaseAuth = getAuth(firebaseApp);
const firestore = getFirestore(firebaseApp);
await setPersistence(firebaseAuth, inMemoryPersistence);

const form = document.getElementById('delete-form');
const phoneInput = document.getElementById('phone');
const passwordInput = document.getElementById('password');
const confirmAccount = document.getElementById('confirm-account');
const confirmBookings = document.getElementById('confirm-bookings');
const submitButton = document.getElementById('submit-button');
const statusBox = document.getElementById('status');

function normalizePakistaniPhone(raw) {
  const compact = String(raw ?? '').trim().replace(/[()\s.-]/g, '');
  if (/^\+923\d{9}$/.test(compact)) return compact;
  if (/^923\d{9}$/.test(compact)) return `+${compact}`;
  if (/^00923\d{9}$/.test(compact)) return `+${compact.slice(2)}`;
  if (/^03\d{9}$/.test(compact)) return `+92${compact.slice(1)}`;
  return null;
}

function setStatus(kind, message) {
  statusBox.className = `status show ${kind}`;
  statusBox.textContent = message;
}

function friendlyError(error) {
  const raw = `${error?.code ?? ''} ${error?.message ?? ''}`.toLowerCase();
  if (raw.includes('invalid login credentials') || raw.includes('invalid credentials')) {
    return 'The phone number or password is incorrect.';
  }
  if (raw.includes('permission-denied') || raw.includes('missing or insufficient permissions')) {
    return 'The deletion request could not be accepted. Complete any active booking or job, make sure you are using the correct Servly account, and try again.';
  }
  if (raw.includes('already-exists') || raw.includes('already exists')) {
    return 'A deletion request already exists for this account.';
  }
  if (raw.includes('too many') || raw.includes('rate')) {
    return 'Too many attempts. Please try again later.';
  }
  return 'Unable to submit the deletion request right now. Please try again.';
}

async function bridgeToFirebase(accessToken) {
  const response = await fetch(`${SUPABASE_URL}/functions/v1/firebase-auth-bridge`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      apikey: SUPABASE_PUBLISHABLE_KEY,
      'Content-Type': 'application/json',
    },
    body: '{}',
  });

  const payload = await response.json().catch(() => ({}));
  if (!response.ok || typeof payload.firebaseCustomToken !== 'string') {
    throw new Error(payload.error || 'Unable to verify the Servly account.');
  }
  return payload.firebaseCustomToken;
}

async function clearSessions() {
  try { await firebaseSignOut(firebaseAuth); } catch (_) {}
  try { await supabase.auth.signOut({ scope: 'local' }); } catch (_) {}
}

form.addEventListener('submit', async (event) => {
  event.preventDefault();
  if (submitButton.disabled) return;

  const phone = normalizePakistaniPhone(phoneInput.value);
  const password = passwordInput.value;

  if (!phone) {
    setStatus('error', 'Enter a valid Pakistani mobile number, for example +92 3XX XXXXXXX.');
    return;
  }
  if (password.length < 8 || password.length > 128) {
    setStatus('error', 'Enter your Servly password.');
    return;
  }
  if (!confirmAccount.checked || !confirmBookings.checked) {
    setStatus('error', 'Confirm both deletion acknowledgements before continuing.');
    return;
  }

  submitButton.disabled = true;
  setStatus('info', 'Verifying your Servly account and submitting the deletion request…');

  try {
    await clearSessions();

    const { data, error } = await supabase.auth.signInWithPassword({
      phone,
      password,
    });
    if (error || !data?.session?.access_token || !data?.user?.id) {
      throw error || new Error('Authentication failed.');
    }

    const firebaseCustomToken = await bridgeToFirebase(data.session.access_token);
    const credential = await signInWithCustomToken(firebaseAuth, firebaseCustomToken);

    if (!credential.user?.uid || credential.user.uid !== data.user.id) {
      throw new Error('Servly identity mapping mismatch.');
    }

    const requestRef = doc(firestore, 'account_deletion_requests', credential.user.uid);

    await setDoc(requestRef, {
      userId: credential.user.uid,
      status: 'pending',
      requestedAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });

    passwordInput.value = '';
    confirmAccount.checked = false;
    confirmBookings.checked = false;
    setStatus(
      'success',
      'Deletion request submitted. Servly will process it through the same protected deletion pipeline used by the mobile app.'
    );
  } catch (error) {
    setStatus('error', friendlyError(error));
  } finally {
    await clearSessions();
    passwordInput.value = '';
    submitButton.disabled = false;
  }
});
