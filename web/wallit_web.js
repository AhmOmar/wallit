// أدوات نسخة الويب: قفل Face ID، والتثبيت على آيفون، وحماية البيانات من المسح.
(() => {
  const LOCK_KEY = 'wallit_lock_credential';
  const random = (n) => crypto.getRandomValues(new Uint8Array(n));
  const toB64 = (buf) => btoa(String.fromCharCode(...new Uint8Array(buf)));
  const fromB64 = (s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));

  // نطلب من المتصفح ميمسحش البيانات لوحده لما المساحة تقل.
  navigator.storage?.persist?.().catch(() => {});

  const standalone = () => navigator.standalone === true || matchMedia('(display-mode: standalone)').matches;
  // آيباد بيعرّف نفسه على إنه ماك، فبنفرّقه باللمس.
  const isIos = () =>
    /iPhone|iPad|iPod/.test(navigator.userAgent) ||
    (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);

  window.wallitWeb = {
    offerIosInstall: () => isIos() && !standalone(),

    lockAvailable: async () => {
      try {
        return !!(await window.PublicKeyCredential?.isUserVerifyingPlatformAuthenticatorAvailable());
      } catch (_) {
        return false;
      }
    },
    lockEnrolled: () => localStorage.getItem(LOCK_KEY) !== null,
    lockEnroll: async () => {
      try {
        const cred = await navigator.credentials.create({
          publicKey: {
            challenge: random(32),
            rp: { name: 'Walletak' },
            user: { id: random(16), name: 'Walletak', displayName: 'Walletak' },
            pubKeyCredParams: [{ type: 'public-key', alg: -7 }, { type: 'public-key', alg: -257 }],
            authenticatorSelection: { authenticatorAttachment: 'platform', userVerification: 'required' },
            timeout: 60000,
          },
        });
        if (!cred) return false;
        localStorage.setItem(LOCK_KEY, toB64(cred.rawId));
        return true;
      } catch (_) {
        return false;
      }
    },
    lockUnlock: async () => {
      try {
        const cred = await navigator.credentials.get({
          publicKey: {
            challenge: random(32),
            allowCredentials: [{ type: 'public-key', id: fromB64(localStorage.getItem(LOCK_KEY)), transports: ['internal'] }],
            userVerification: 'required',
            timeout: 60000,
          },
        });
        return !!cred;
      } catch (_) {
        return false;
      }
    },
  };
})();
