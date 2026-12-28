import 'package:flutter/foundation.dart';
import 'dart:async';
import 'taj_toast.dart';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_phone.dart';
import 'auth_intent.dart';
import 'auth_screen.dart';
import 'telegram_login.dart';
import 'glass_widgets.dart';
import 'nav_state.dart';
import 'theme.dart';

/// Адрес сайта, куда возвращается вход через Apple и Google.
const _siteUrl = 'https://app.tajbozor.pro';
/// Схема приложения: после входа Google возвращает сюда, а не в браузер.
const _appRedirect = 'com.tajbozor.app://login-callback';

/// Экран входа поверх вкладки. Закрывается сам, как только человек вошёл.
class LoginRoute extends StatefulWidget {
  const LoginRoute({super.key, required this.child});

  final Widget child;

  @override
  State<LoginRoute> createState() => _LoginRouteState();
}

class _LoginRouteState extends State<LoginRoute> {
  StreamSubscription<AuthState>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      if (state.session != null && mounted) {
        // Даём показать галочку «подтверждено», потом закрываем экран входа.
        Future.delayed(const Duration(milliseconds: 1300), () {
          if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
        });
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Вход для гостя: сначала логотип и название по центру, затем сразу
/// открывается окно «Войти» с кнопками.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, this.onSkip});

  /// Что делать по «Пропустить». Если не задано, открывается вкладка «Поиск».
  final VoidCallback? onSkip;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );
  StreamSubscription<AuthState>? _sub;

  @override
  void initState() {
    super.initState();
    _c.forward();
    // После перезагрузки страницы продолжаем ждать подтверждения из Telegram
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) resumeTelegramLogin(context);
    });
    _sub = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      if (state.session != null && mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _c.dispose();
    super.dispose();
  }

  Animation<double> _part(double begin, double end, [Curve curve = Curves.easeOut]) {
    return CurvedAnimation(parent: _c, curve: Interval(begin, end, curve: curve));
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => LoginRoute(child: page)));
  }

  void _openEmail(bool register) {
    _push(
      Scaffold(
        appBar: AppBar(),
        body: SafeArea(child: AuthScreen(startRegister: register)),
      ),
    );
  }

  void _openPhone(bool register) => _push(PhoneAuthScreen(register: register));

  void _skip() {
    if (widget.onSkip != null) {
      widget.onSkip!();
    } else {
      tabIndex.value = 0;
    }
  }

  Future<void> _oauth(OAuthProvider provider, bool register) async {
    await rememberAuthIntent(register: register);
    try {
      // prompt=select_account: Google каждый раз спрашивает, каким аккаунтом войти.
      await Supabase.instance.client.auth.signInWithOAuth(
        provider,
        redirectTo: kIsWeb ? _siteUrl : _appRedirect,
        queryParams: const {'prompt': 'select_account'},
      );
    } catch (_) {
      if (!mounted) return;
      showTajToast(
        const SnackBar(content: Text('Вход через этот сервис пока не подключён')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations && _c.value < 1) {
      _c.value = 1;
    }

    return Material(
      type: MaterialType.transparency,
      child: Container(
      width: double.infinity,
      height: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0B6A57), Color(0xFF063A30)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Stack(
        children: [
          // Фото памятника справа вверху, плавно гаснет к левому и нижнему краю.
          Align(
            alignment: Alignment.topRight,
            child: FractionallySizedBox(
              widthFactor: 0.78,
              heightFactor: 0.62,
              child: ShaderMask(
                shaderCallback: (rect) => const LinearGradient(
                  colors: [Colors.transparent, Colors.white],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ).createShader(rect),
                blendMode: BlendMode.dstIn,
                child: Opacity(
                  opacity: 0.55,
                  child: Image.asset('assets/welcome_bg.jpg', fit: BoxFit.cover, alignment: Alignment.topRight),
                ),
              ),
            ),
          ),
          const Positioned.fill(child: CustomPaint(painter: _DarkWavesPainter())),
          SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ScaleTransition(
                      scale: Tween<double>(begin: 0.4, end: 1).animate(_part(0, 0.45, Curves.elasticOut)),
                      child: FadeTransition(
                        opacity: _part(0, 0.2),
                        child: Image.asset('assets/logo.png', width: 92, height: 92),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FadeTransition(
                      opacity: _part(0.35, 0.7),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'TAJ Bozor',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          // Двойная золотая линия под названием, как в макете.
                          Container(height: 3, color: const Color(0xFFF5C842)),
                          const SizedBox(height: 2),
                          Container(height: 3, color: const Color(0xFFF5C842)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SlideTransition(
              position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
                  .animate(_part(0.75, 1, Curves.easeOutCubic)),
              // Окно входа не закрывает заголовок: занимает не больше 68% высоты экрана,
              // а если не помещается, прокручивается внутри себя.
              child: LayoutBuilder(
                builder: (context, constraints) => ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: constraints.maxHeight * 0.68),
                  child: SingleChildScrollView(
                    child: _Sheet(
                      onApple: (r) => _oauth(OAuthProvider.apple, r),
                      onGoogle: (r) => _oauth(OAuthProvider.google, r),
                      onPhone: _openPhone,
                      onEmail: _openEmail,
                      onSkip: _skip,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
          ),
        ],
      ),
    ),
    );
  }
}

class _Sheet extends StatefulWidget {
  const _Sheet({
    required this.onApple,
    required this.onGoogle,
    required this.onPhone,
    required this.onEmail,
    required this.onSkip,
  });

  final ValueChanged<bool> onApple;
  final ValueChanged<bool> onGoogle;
  final ValueChanged<bool> onPhone;
  final ValueChanged<bool> onEmail;
  final VoidCallback onSkip;

  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  bool _register = false; // false — вход, true — регистрация

  @override
  Widget build(BuildContext context) {
    final onApple = widget.onApple;
    final onGoogle = widget.onGoogle;
    final onPhone = widget.onPhone;
    final onEmail = widget.onEmail;
    final onSkip = widget.onSkip;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(44)),
        boxShadow: [
          BoxShadow(
            color: AppColors.deep.withValues(alpha: 0.35),
            blurRadius: 36,
            spreadRadius: -6,
            offset: const Offset(0, -10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlassTabs(
            light: true,
            labels: const ['Вход', 'Регистрация'],
            selected: _register ? 1 : 0,
            onChanged: (i) => setState(() => _register = i == 1),
          ),
          const SizedBox(height: 18),
          Text(
            _register ? 'Создать аккаунт' : 'Войти',
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Color(0xFF0B1F1A)),
          ),
          const SizedBox(height: 4),
          Text(
            _register
                ? 'Аккаунт создастся автоматически при первом входе'
                : 'Войдите, чтобы публиковать объявления и писать продавцам',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF5C6F68), fontSize: 13),
          ),
          const SizedBox(height: 10),
          // Тонкая зелёная линия-разделитель, как в макете.
          Container(
            height: 2,
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.transparent, AppColors.primary, Colors.transparent],
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Все кнопки входа одного цвета; порядок и подписи зависят от вкладки.
          _PillButton(
            label: _register ? 'Зарегистрироваться через Apple' : 'Продолжить с Apple',
            icon: ColorFiltered(
              colorFilter: const ColorFilter.mode(AppColors.deep, BlendMode.srcIn),
              child: Image.asset('assets/icons/apple_logo.png', height: 22),
            ),
            filled: false,
            onPressed: () => onApple(_register),
          ),
          const SizedBox(height: 6),
          _PillButton(
            label: _register ? 'Зарегистрироваться через Google' : 'Продолжить с Google',
            icon: Image.asset('assets/icons/google_logo.png', height: 20),
            filled: false,
            onPressed: () => onGoogle(_register),
          ),
          // Вход через WhatsApp и Telegram через бота: открывается чат, вход подтверждается сам
          const SizedBox(height: 6),
          _PillButton(
            label: _register ? 'Зарегистрироваться через WhatsApp' : 'Продолжить с WhatsApp',
            icon: Image.asset('assets/icons/whatsapp_logo.png', height: 22),
            filled: false,
            onPressed: () => startWhatsappLogin(context, register: _register),
          ),
          const SizedBox(height: 6),
          _PillButton(
            label: _register ? 'Зарегистрироваться через Telegram' : 'Продолжить с Telegram',
            icon: Image.asset('assets/icons/telegram_logo.png', height: 22),
            filled: false,
            onPressed: () => startTelegramLogin(context, register: _register),
          ),
          const SizedBox(height: 6),
          _PillButton(
            label: _register ? 'Зарегистрироваться по номеру' : 'Войти по номеру',
            filled: false,
            icon: const Icon(Icons.phone_rounded, color: AppColors.deep, size: 20),
            onPressed: () => onPhone(_register),
          ),
          const SizedBox(height: 6),
          _PillButton(
            label: _register ? 'Зарегистрироваться по почте' : 'Войти по почте',
            icon: const Icon(Icons.mail_outline_rounded, color: AppColors.deep, size: 20),
            filled: false,
            onPressed: () => onEmail(_register),
          ),
          TextButton(
            onPressed: onSkip,
            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 4)),
            child: const Text(
              'Пропустить',
              style: TextStyle(color: AppColors.primary, fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            'Продолжая, вы принимаете условия использования\nи политику конфиденциальности TAJ Bozor',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 11, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// Кнопка-капсула: зелёная заливка с мягким свечением или белое стекло с обводкой.
class _PillButton extends StatelessWidget {
  const _PillButton({required this.label, required this.filled, required this.onPressed, this.icon});

  final String label;
  final bool filled;
  final VoidCallback onPressed;
  final Widget? icon;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(30);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: filled ? 0.45 : 0.18),
            blurRadius: filled ? 20 : 14,
            spreadRadius: -3,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: Ink(
          height: 42,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: filled
                ? const LinearGradient(
                    colors: [AppColors.primary, AppColors.deep],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  )
                : const LinearGradient(
                    colors: [Colors.white, Color(0xFFEEF4F2)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
            border: filled ? null : Border.all(color: AppColors.primary.withValues(alpha: 0.12)),
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: onPressed,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[icon!, const SizedBox(width: 10)],
                  Text(
                    label,
                    style: TextStyle(
                      color: filled ? Colors.white : AppColors.deep,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Волны на зелёном фоне входа: светлые дуги сверху и тёмные холмы снизу.
class _DarkWavesPainter extends CustomPainter {
  const _DarkWavesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    // Светлая дуга сверху.
    final arc1 = Path()
      ..moveTo(0, h * 0.20)
      ..quadraticBezierTo(w * 0.5, h * 0.02, w, h * 0.22)
      ..lineTo(w, 0)
      ..lineTo(0, 0)
      ..close();
    canvas.drawPath(arc1, Paint()..color = Colors.white.withValues(alpha: 0.07));
    final arc2 = Path()
      ..moveTo(0, h * 0.30)
      ..quadraticBezierTo(w * 0.55, h * 0.12, w, h * 0.34)
      ..lineTo(w, h * 0.10)
      ..quadraticBezierTo(w * 0.5, 0, 0, h * 0.14)
      ..close();
    canvas.drawPath(arc2, Paint()..color = Colors.white.withValues(alpha: 0.05));
    // Тёмные холмы внизу.
    final hill1 = Path()
      ..moveTo(0, h * 0.58)
      ..quadraticBezierTo(w * 0.35, h * 0.46, w * 0.7, h * 0.62)
      ..quadraticBezierTo(w * 0.9, h * 0.70, w, h * 0.66)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(hill1, Paint()..color = Colors.black.withValues(alpha: 0.18));
    final hill2 = Path()
      ..moveTo(0, h * 0.78)
      ..quadraticBezierTo(w * 0.5, h * 0.70, w, h * 0.82)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(hill2, Paint()..color = Colors.black.withValues(alpha: 0.14));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
