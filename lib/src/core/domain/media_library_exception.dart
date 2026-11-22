/// Exception thrown by the media library service when an operation fails.
class MediaLibraryException implements Exception {
  const MediaLibraryException(
    this.message, {
    this.authenticationExpired = false,
    this.statusCode,
  });

  final String message;
  final bool authenticationExpired;
  final int? statusCode;

  @override
  String toString() => message;
}
