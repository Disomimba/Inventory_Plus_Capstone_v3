// supabase_flutter includes passkeys_web, which registers before main() runs.
// Inventory Plus does not expose passkey sign-in. Keep the plugin's required
// JavaScript interface present while reporting passkeys as unavailable.
(function (global) {
  function unavailable() {
    return Promise.reject(JSON.stringify({
      code: 'not_supported',
      message: 'Passkey sign-in is not available in Inventory Plus.',
      details: '',
    }));
  }

  global.PasskeyAuthenticator = {
    init: function () {},
    register: unavailable,
    login: unavailable,
    cancelCurrentAuthenticatorOperation: function () {},
    hasPasskeySupport: function () { return false; },
    isUserVerifyingPlatformAuthenticatorAvailable: function () {
      return Promise.resolve(false);
    },
    isConditionalMediationAvailable: function () {
      return Promise.resolve(false);
    },
  };
})(window);
