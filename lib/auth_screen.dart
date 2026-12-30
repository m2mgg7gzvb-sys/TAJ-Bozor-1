import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'notify_store.dart';
import 'otp_code_view.dart';
import 'taj_toast.dart';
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

  /// Режим «Забыли пароль»: вход по коду из письма, затем задаём новый пароль.
  bool _resetMode = false;

  /// Пароль регистрации: сохраняем в аккаунт после подтверждения кода.
  String? _pendingPassword;

  /// Когда отправили код регистрации: по этому моменту отличаем новый аккаунт от старого.
  DateTime? _registerStartedAt;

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
    final isReview = !_isRegister && !_resetMode && email.toLowerCase() == _reviewEmail;

    if (_resetMode) {
      if (!_validEmail(email)) {
        setState(() => _error = 'Проверьте почту');
        return;
      }
      setState(() {
        _loading = true;
        _error = null;
      });
      try {
        await _db.auth.signInWithOtp(email: email, shouldCreateUser: false);
        setState(() => _codeStep = true);
      } on AuthException catch (e) {
        setState(() => _error = e.message);
      } catch (_) {
        setState(() => _error = 'Не удалось отправить код. Проверьте сеть');
      } finally {
        if (mounted) setState(() => _loading = false);
      }
      return;
    }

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
        // Проверяем в базе до отправки кода: занятая почта не получает код и пароль не меняется.
        final taken = await _db.rpc('email_registered', params: {'p_email': email});
        if (taken == true) {
          setState(() => _error = 'Этот аккаунт уже зарегистрирован в TAJ Bozor. Перейдите в раздел Вход');
          return;
        }
        _registerStartedAt = DateTime.now();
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
      if (_resetMode) {
        // Вход по коду выполнен: сразу просим новый пароль (экран входа уже может закрыться)
        _resetMode = false;
        await Future<void>.delayed(const Duration(milliseconds: 400));
        _askNewPassword();
        return null;
      }
      if (_isRegister) {
        // Почта уже была зарегистрирована: аккаунт создан раньше, чем мы отправили код.
        // Тогда выходим и пароль не меняем.
        final start = _registerStartedAt;
        final created = DateTime.tryParse(_db.auth.currentUser?.createdAt ?? '');
        if (start != null &&
            created != null &&
            created.toUtc().isBefore(start.toUtc().subtract(const Duration(minutes: 1)))) {
          _pendingPassword = null;
          await _db.auth.signOut();
          return 'Аккаунт с этой почтой уже зарегистрирован. Войдите по почте и паролю';
        }
      }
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

  /// Диалог нового пароля после входа по коду. Открывается через корневой навигатор,
  /// потому что экран входа закрывается сразу после подтверждения кода.
  void _askNewPassword() {
    final ctx = appNavigatorKey.currentState?.overlay?.context;
    if (ctx == null) return;
    showDialog<void>(
      context: ctx,
      barrierDismissible: false,
      builder: (dctx) => _NewPasswordDialog(
        onSave: (password) async {
          try {
            await Supabase.instance.client.auth.updateUser(UserAttributes(password: password));
            if (dctx.mounted) Navigator.of(dctx).pop();
            showTajToast(const SnackBar(content: Text('Пароль сохранён')));
            return null;
          } on AuthException catch (e) {
            // Аккаунт с двухфакторной защитой: сервер требует подтверждение вторым фактором
            if (e.message.contains('AAL2') || e.message.toLowerCase().contains('mfa')) {
              return 'Для аккаунта с двухфакторной защитой пароль меняется на сайте';
            }
            return e.message;
          } catch (_) {
            return 'Не удалось сохранить пароль. Проверьте сеть';
          }
        },
      ),
    );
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
                _resetMode
                    ? 'Введите почту. Код придёт на почту, потом зададите новый пароль'
                    : _isRegister
                        ? 'Укажите имя, почту и пароль. Код придёт на почту'
                        : 'Введите почту и пароль. Код придёт на почту',
                style: theme.textTheme.bodyMedium?.copyWith(color: Colors.black54),
              ),
              const SizedBox(height: 24),
              if (_isRegister && !_resetMode) ...[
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
              if (!_resetMode) TextField(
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
              if (_resetMode)
                TextButton(
                  onPressed: () => setState(() {
                    _resetMode = false;
                    _error = null;
                  }),
                  child: const Text('Вернуться ко входу'),
                )
              else ...[
                if (!_isRegister)
                  TextButton(
                    onPressed: () => setState(() {
                      _resetMode = true;
                      _error = null;
                    }),
                    child: const Text('Забыли пароль?'),
                  ),
                TextButton(
                  onPressed: () => setState(() {
                    _isRegister = !_isRegister;
                    _error = null;
                  }),
                  child: Text(_isRegister ? 'Уже есть аккаунт? Войти' : 'Нет аккаунта? Зарегистрироваться'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Новый пароль после входа по коду из письма.
class _NewPasswordDialog extends StatefulWidget {
  const _NewPasswordDialog({required this.onSave});

  /// Возвращает null при успехе или текст ошибки.
  final Future<String?> Function(String password) onSave;

  @override
  State<_NewPasswordDialog> createState() => _NewPasswordDialogState();
}

class _NewPasswordDialogState extends State<_NewPasswordDialog> {
  final _ctrl = TextEditingController();
  String? _error;
  bool _saving = false;
  bool _showPassword = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_ctrl.text.length < 8) {
      setState(() => _error = 'Пароль не короче 8 символов');
      return;
    }
    setState(() => _saving = true);
    final err = await widget.onSave(_ctrl.text);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Новый пароль'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _ctrl,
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
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Сохранить'),
        ),
      ],
    );
  }
}
