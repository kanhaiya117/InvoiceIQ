sealed class AppException implements Exception {
  const AppException(this.message);
  final String message;

  @override
  String toString() => message;
}

class NetworkException extends AppException {
  const NetworkException(super.message);
}

class AuthException extends AppException {
  const AuthException(super.message);
}

class FileException extends AppException {
  const FileException(super.message);
}

class AiParsingException extends AppException {
  const AiParsingException(super.message);
}

class DatabaseException extends AppException {
  const DatabaseException(super.message);
}

class ValidationException extends AppException {
  const ValidationException(super.message);
}
