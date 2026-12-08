/// Password validation rules and security checks for Drishti accounts.
class PasswordValidator {
  static const int minLength = 8;
  static const int maxLength = 128;

  /// Whether the password meets the minimum length requirement.
  static bool hasMinLength(String password) => password.length >= minLength;

  /// Whether the password contains at least one uppercase letter (A-Z).
  static bool hasUppercase(String password) => RegExp(r'[A-Z]').hasMatch(password);

  /// Whether the password contains at least one numeric digit (0-9).
  static bool hasNumber(String password) => RegExp(r'[0-9]').hasMatch(password);

  /// Whether the password contains at least one special character/symbol.
  static bool hasSymbol(String password) =>
      RegExp(r'''[!@#$%^&*(),.?":{}|<>_\-+=~/\\\[\];'`]''').hasMatch(password);

  /// Returns a specific, friendly validation error message or null if valid.
  static String? validate(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please enter a password.';
    }
    if (!hasMinLength(value)) {
      return 'Password must be at least $minLength characters long.';
    }
    if (value.length > maxLength) {
      return 'Password must be at most $maxLength characters long.';
    }
    if (!hasUppercase(value)) {
      return 'Must include at least one capital letter (A-Z).';
    }
    if (!hasNumber(value)) {
      return 'Must include at least one number (0-9).';
    }
    if (!hasSymbol(value)) {
      return 'Must include at least one symbol (e.g. @, #, \$, %).';
    }
    return null;
  }
}
