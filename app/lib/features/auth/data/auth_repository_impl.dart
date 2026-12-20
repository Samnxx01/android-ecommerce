import '../domain/auth.dart';
import 'auth_remote.dart';

class UserDto {
  const UserDto(this.correo);
  final String? correo;
  factory UserDto.fromJson(Map<String, dynamic> json) =>
      UserDto(json['correo'] is String ? json['correo'] as String : null);
  SessionUser toDomain(String fallback) => SessionUser(correo ?? fallback);
}

class AuthRepositoryImpl implements AuthRepository {
  const AuthRepositoryImpl(this.remote);
  final AuthRemote remote;
  @override
  Future<SessionStatus> checkSession() => remote.checkSession();
  @override
  Future<void> clearSession() => remote.clearSession();
  @override
  Future<String?> turnstileSiteKey() => remote.turnstileSiteKey();
  @override
  Future<void> logout() => remote.logout();
  @override
  Future<SessionUser> login(
    String email,
    String password, {
    String? turnstileToken,
  }) async {
    final data = await remote.login(
      email,
      password,
      turnstileToken: turnstileToken,
    );
    return UserDto.fromJson(data).toDomain(email);
  }
}
