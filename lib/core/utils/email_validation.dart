final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+$');

bool isValidEmail(String email) => _emailPattern.hasMatch(email.trim());
