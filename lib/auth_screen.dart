import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'otp_code_view.dart';
import 'theme.dart';
import 'green_button.dart';

/// Тестовый аккаунт для проверки в Google Play: вход по паролю без кода из письма,
/// потому что ревьюер не может открыть почту.
const _reviewEmail = 'review@example.com';

/// Вход и регистрация по почте.
/// Вход: почта + пароль → пароль проверяется → код из письма → вход.
/// Регистрация: имя + почта + пароль → код из письма → вход и пароль сохраняется.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.startRegister = false});

  /// true — открыть сразу регистрацию.
  final bool startRegister;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _codeStep = false;
  bool _loading = false;
  bool _showPassword = false;
  String? _error;
  bool _isRegister = false;

  /// Пароль регистрации: сохраняем в аккаунт после подтверждения кода.
  String? _pendingPassword;

  SupabaseClient get _db => Supabase.instance.client;

  static const _minPassword = 8;

  @override
  void initState() {
    super.initState();
    _isRegister = widget.startRegister;
  }

  bool _validEmail(String v) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(v);

  /// Проверяет пароль отдельным клиентом без сохранения сессии.
  /// Основной клиент не входит в аккаунт до подтверждения кода.
  Future<bool> _checkPassword(String email, String password) async {
    final checker = SupabaseClient(
      AppConfig.supabaseUrl,
      AppConfig.supabaseKey,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    try {
      await checker.auth.signInWithPassword(email: email, password: password);
      return true;
    } on AuthException {
      return false;
    }
  }

  Future<void> _sendCode() async {
    final email = _emailCtrl.text.trim();
    final name = _nameCtrl.text.trim();
    final password = _passwordCtrl.text;
    final isReview = !_isRegister && email.toLowerCase() == _reviewEmail;

    if (_isRegister && name.length < 2) {
      setState(() => _error = 'Укажите имя');
      return;
    }
    if (!_validEmail(email)) {
      setState(() => _error = 'Проверьте почту');
      return;
    }
    if (password.isEmpty || (!isReview && password.length < _minPassword)) {
      setState(() => _error = 'Пароль не короче $_minPassword символов');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (isReview) {
        // Ревьюер Google Play входит сразу, без кода.
        await _db.auth.signInWithPassword(email: email, password: password);
        return;
      }
      if (_isRegister) {
        await _db.auth.signInWithOtp(
          email: email,
          shouldCreateUser: true,
          data: {'name': name},
        );
        _pendingPassword = password;
      } else {
        final ok = await _checkPassword(email, password);
        if (!ok) {
          setState(() => _error = 'Неверная почта или пароль');
          return;
        }
        await _db.auth.signInWithOtp(email: email, shouldCreateUser: false);
      }
      setState(() => _codeStep = true);
    } on AuthException catch (e) {
      setState(() => _error = isReview ? 'Неверный пароль' : e.message);
    } catch (_) {
      setState(() => _error = 'Не удалось войти. Проверьте сеть');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Проверяет код из письма. Возвращает null, если код верный, иначе текст ошибки.
  Future<String?> _verifyCode(String code) async {
    try {
      await _db.auth.verifyOTP(
        type: OtpType.email,
        email: _emailCtrl.text.trim(),
        token: code,
      );
      final pending = _pendingPassword;
      if (_isRegister && pending != null) {
        try {
          await _db.auth.updateUser(UserAttributes(password: pending));
        } catch (_) {
          // Аккаунт создан; пароль можно будет задать позже.
        }
        _pendingPassword = null;
      }
      // Успешный вход перехватит RootGate через onAuthStateChange.
      return null;
    } on AuthException {
      return 'Код неверный или устарел. Попробуйте ещё раз';
    } catch (_) {
      return 'Не удалось проверить код. Проверьте сеть';
    }
  }

  /// Отправляет код повторно. Возвращает null при успехе.
  Future<String?> _resendCode() async {
    try {
      await _db.auth.signInWithOtp(
        email: _emailCtrl.text.trim(),
        shouldCreateUser: _isRegister,
        data: _isRegister ? {'name': _nameCtrl.text.trim()} : null,
      );
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Не удалось отправить код. Проверьте сеть';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_codeStep) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: OtpCodeView(
              email: _emailCtrl.text.trim(),
              onVerify: _verifyCode,
              onResend: _resendCode,
              onChangeEmail: () => setState(() {
                _codeStep = false;
                _error = null;
              }),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 40),
              Text(
                _isRegister ? 'Регистрация' : 'Вход',
                style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                _isRegister
                    ? 'Укажите имя, почту и пароль. Код придёт на почту'
                    : 'Введите почту и пароль. Код придёт на почту',
                style: theme.textTheme.bodyMedium?.copyWith(color: Colors.black54),
              ),
              const SizedBox(height: 24),
              if (_isRegister) ...[
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Имя'),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Почта'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordCtrl,
                obscureText: !_showPassword,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'Пароль',
                  suffixIcon: IconButton(
                    tooltip: _showPassword ? 'Скрыть пароль' : 'Показать пароль',
                    icon: Icon(
                      _showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                    ),
                    onPressed: () => setState(() => _showPassword = !_showPassword),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 20),
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.35),
                      blurRadius: 18,
                      spreadRadius: -2,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: GreenButton(
                  height: 54,
                  onPressed: _loading ? null : _sendCode,
                  child: _loading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Дальше'),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => setState(() {
                  _isRegister = !_isRegister;
                  _error = null;
                }),
                child: Text(_isRegister ? 'Уже есть аккаунт? Войти' : 'Нет аккаунта? Зарегистрироваться'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
