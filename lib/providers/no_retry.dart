/// Retry policy for providers that open local files: report the first failure.
///
/// Riverpod's default retries ten times over ~40 s, staying in the loading state
/// throughout. Our failures (no permission, corrupt file) don't fix themselves,
/// so that only hides the error.
Duration? noRetry(int retryCount, Object error) => null;
