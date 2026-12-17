String passwordResetErrorMessage(String code) => switch (code) {
  'invalid-email' => 'Enter a valid email address.',
  'too-many-requests' =>
    'Too many reset requests. Please wait a few minutes and try again.',
  'network-request-failed' => 'Check your internet connection and try again.',
  'user-token-expired' ||
  'unauthenticated' => 'Your session has expired. Please sign in again.',
  _ => 'We couldn\'t send the reset email. Please try again later.',
};
