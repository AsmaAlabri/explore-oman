import 'package:flutter/material.dart';

import 'app_settings.dart';

String _t(String en, String ar) => AppSettings.instance.isArabic ? ar : en;

/// Accounts created before this date are not forced to verify their
/// email (so existing test accounts keep working). Every account
/// created on or after it must click the link sent to its email.
final DateTime verificationRequiredFrom = DateTime(2026, 11, 30);

/// Confirmation pop-up used for every accept / reject / delete action,
/// so nobody changes something by an accidental tap.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String? confirmLabel,
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(_t('Cancel', 'إلغاء')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: danger ? Colors.red[700] : Colors.green[700],
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(confirmLabel ?? _t('Confirm', 'تأكيد')),
        ),
      ],
    ),
  );
  return result == true;
}

/// Small "EN | عربي" button. Tapping it switches the language of the
/// whole app and the choice is saved on the device.
class LanguageToggleButton extends StatelessWidget {
  const LanguageToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (context, _) {
        final isArabic = AppSettings.instance.isArabic;
        return Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => AppSettings.instance.toggleLanguage(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.language, size: 18, color: Colors.brown),
                  const SizedBox(width: 6),
                  Text(
                    isArabic ? 'English' : 'العربية',
                    style: const TextStyle(
                      color: Colors.brown,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Text-field look used on the login / register pages: white box, dark
/// text, so it stays readable on top of the background photo.
InputDecoration readableDecoration(String hint, {Widget? suffixIcon}) {
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFF616161), fontSize: 15),
    filled: true,
    fillColor: Colors.white,
    suffixIcon: suffixIcon,
    errorStyle: const TextStyle(
      color: Color(0xFFFFCDD2),
      fontWeight: FontWeight.bold,
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
  );
}

const TextStyle readableFieldStyle = TextStyle(
  color: Color(0xFF212121),
  fontSize: 16,
  fontWeight: FontWeight.w500,
);