class SessionUser {
  const SessionUser(this.email);
  final String email;
}

enum SessionStatus { active, expired, unavailable }

abstract interface class AuthRepository {
  Future<SessionStatus> checkSession();
  Future<void> clearSession();
  Future<String?> turnstileSiteKey();
  Future<SessionUser> login(
    String email,
    String password, {
    String? turnstileToken,
  });
  Future<void> logout();
}

typedef Challenge = Future<String?> Function(String siteKey);

class SignIn {
  const SignIn(this.repository);
  final AuthRepository repository;
  Future<SessionUser?> call(
    String email,
    String password,
    Challenge verify,
  ) async {
    final key = await repository.turnstileSiteKey();
    String? token;
    if (key != null) {
      token = await verify(key);
      if (token == null || token.trim().isEmpty) return null;
    }
    return repository.login(
      email.trim().toLowerCase(),
      password,
      turnstileToken: token,
    );
  }
}
