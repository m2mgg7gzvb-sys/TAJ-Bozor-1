import 'package:flutter/material.dart';
import 'ig_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'lang_store.dart';
import 'theme.dart';
import 'green_button.dart';

const _kOnboardKey = 'lang_onboarded';
bool _onboardingShown = false;

/// Один раз после входа/регистрации: выбор языка. Закрыть без выбора и «Продолжить» нельзя.
Future<void> maybeShowLanguageOnboarding(BuildContext context) async {
  if (_onboardingShown) return;
  // Гостю не показываем: окно появится после входа или регистрации
  if (Supabase.instance.client.auth.currentUser == null) return;
  _onboardingShown = true;
  try {
    final p = await SharedPreferences.getInstance();
    if (p.getBool(_kOnboardKey) == true) return;
  } catch (_) {
    return;
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _LanguageDialog(),
  );
  try {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kOnboardKey, true);
  } catch (_) {
    // Не критично: окно могло бы появиться снова при следующем запуске
  }
}

class _LanguageDialog extends StatefulWidget {
  const _LanguageDialog();

  @override
  State<_LanguageDialog> createState() => _LanguageDialogState();
}

class _LanguageDialogState extends State<_LanguageDialog> {
  /// null — ничего не выбрано; false — русский; true — таджикский.
  bool? _choice;

  Future<void> _confirm() async {
    final choice = _choice;
    if (choice == null) return;
    await setLang(choice);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: IgAlertDialog(
        title: const Text(
          'Выберите язык\nЗабонро интихоб кунед',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final opt in const [(false, 'Русский'), (true, 'Тоҷикӣ')])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _choice = opt.$1),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _choice == opt.$1 ? AppColors.primary : Colors.black12,
                        width: _choice == opt.$1 ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            opt.$2,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (_choice == opt.$1)
                          const Icon(Icons.check_circle_rounded, color: AppColors.primary),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        actions: [
          GreenButton(
            onPressed: _choice == null ? null : _confirm,
            child: Text(tr('Продолжить', 'Идома додан')),
          ),
        ],
      ),
    );
  }
}
