// The JS `error.isUserFacing` flag (1.24.8): the error already told the user
// why (a toast or the premium sheet), so callers don't report or toast it again.

abstract interface class UserFacingError {}

/// `Object.assign(new Error(message), { isUserFacing: true })`
class UserFacingException implements Exception, UserFacingError {
  const UserFacingException(this.message);

  final String message;

  @override
  String toString() => message;
}

bool isUserFacing(Object? error) => error is UserFacingError;
