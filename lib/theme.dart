import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

/// Тёмная тема включена (переключается в профиле и хранится в аккаунте).
final ValueNotifier<bool> darkMode = ValueNotifier<bool>(false);

/// Системная панель Android (кнопки внизу) и статус-бар: цвет как у приложения, а не чёрный.
void applySystemBars(bool dark) {
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    systemNavigationBarColor: dark ? const Color(0xFF0B1F1A) : const Color(0xFFF1F1F1),
    systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
    systemNavigationBarDividerColor: Colors.transparent,
  ));
}

/// Подключает цвета системных панелей к тёмной теме; вызвать один раз при запуске.
void initSystemBars() {
  applySystemBars(darkMode.value);
  darkMode.addListener(() => applySystemBars(darkMode.value));
}

/// Фирменные цвета TAJBozor (из макета). Нейтральные цвета меняются в тёмной теме.
class AppColors {
  static const primary = Color(0xFF0E7C66);
  static const deep = Color(0xFF0A5C4B);
  static const saffron = Color(0xFFF5A524);
  static const ruby = Color(0xFFD62D4A);

  static bool get _dark => darkMode.value;

  static Color get ink => _dark ? Colors.white : const Color(0xFF0B1F1A);
  /// Заголовки и акцентный текст: белый в тёмной теме, тёмно-зелёный в светлой.
  static Color get title => _dark ? Colors.white : deep;
  static Color get background => _dark ? const Color(0xFF0C1513) : const Color(0xFFF4F7F6);
  static Color get mint => _dark ? const Color(0xFF16302A) : const Color(0xFFEAF2EF);
  static Color get muted => _dark ? const Color(0xFFD2E0DB) : const Color(0xFF5C6F68);

  /// Поверхность карточек и полей (белая в светлой теме).
  static Color get surface => _dark ? const Color(0xFF15221F) : Colors.white;
  /// Светлые плитки и поля (остаются светлыми в тёмной теме): текст на них тёмно-серый.
  static const Color lightFill = Color(0xFFF1F1F1);
  static const Color onLight = Color(0xFF3A403D);
  static const Color hintOnLight = Color(0xFF7A827F);
  static Color get line => _dark ? const Color(0xFF26403A) : const Color(0xFFE3ECE9);
}

/// Светлая или тёмная тема в одной сборке. Вызывается при каждом построении MaterialApp.
ThemeData buildAppTheme({bool dark = false}) {
  final bg = dark ? const Color(0xFF0C1513) : const Color(0xFFF4F7F6);
  final ink = dark ? Colors.white : const Color(0xFF0B1F1A);
  final muted = dark ? const Color(0xFFD2E0DB) : const Color(0xFF5C6F68);
  final mint = dark ? const Color(0xFF16302A) : const Color(0xFFEAF2EF);
  final surface = dark ? const Color(0xFF15221F) : Colors.white;
  final line = dark ? const Color(0xFF26403A) : const Color(0xFFE3ECE9);

  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: AppColors.primary,
    surface: surface,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    // Без волны-подсветки при нажатии: реакция кнопок мгновенная.
    splashFactory: NoSplash.splashFactory,
  );
  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w800),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      indicatorColor: mint,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: states.contains(WidgetState.selected) ? AppColors.primary : muted,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        shape: ContinuousRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        side: BorderSide(color: line),
        shape: ContinuousRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      hintStyle: TextStyle(color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: surface,
        selectedBackgroundColor: mint,
        selectedForegroundColor: dark ? const Color(0xFFBFE8DC) : AppColors.deep,
        side: BorderSide(color: line),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    dividerTheme: DividerThemeData(color: line, space: 1),
    // Окна в стиле Instagram: крупные скругления, заголовок по центру, без тени.
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      alignment: Alignment.center,
      shape: ContinuousRectangleBorder(borderRadius: BorderRadius.circular(28)),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      // Текст окон зелёный, как на сайте (в тёмной теме остаётся светлым)
      titleTextStyle: TextStyle(
        color: dark ? Colors.white : AppColors.deep,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
      contentTextStyle: TextStyle(
        color: dark ? Colors.white : AppColors.deep,
        fontSize: 15,
        height: 1.35,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const ContinuousRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: ContinuousRectangleBorder(borderRadius: BorderRadius.circular(18)),
      textStyle: TextStyle(color: ink, fontSize: 15),
    ),
    // Всплывающие уведомления в фирменном стиле: тёмно-зелёная плашка с золотой каймой.
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.deep,
      elevation: 0,
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
      actionTextColor: const Color(0xFFFFE08A),
      shape: ContinuousRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0x88E0A526)),
      ),
    ),
  );
}

/// Тёмная тема (тот же стиль, что и светлая).
ThemeData buildDarkTheme() => buildAppTheme(dark: true);

/// Карточка с мягкой тенью (белая в светлой теме, тёмно-зелёная в тёмной).
BoxDecoration cardDecoration({double radius = 20}) => ShapeDecoration(color: AppColors.surface, shape: ContinuousRectangleBorder(borderRadius: BorderRadius.circular(radius)), boxShadow: [
        BoxShadow(
          color: const Color(0xFF0B1F1A).withValues(alpha: 0.06),
          blurRadius: 24,
          spreadRadius: -4,
          offset: const Offset(0, 10),
        ),
      ]);
